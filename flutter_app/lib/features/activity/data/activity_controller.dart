import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/activity_models.dart';
import 'activity_sources.dart';
import 'activity_store.dart';

class ActivityController extends ChangeNotifier {
  ActivityController({
    required Future<ActivityStore> Function() openStore,
    required HealthStepSource health,
    required GpsSource gps,
    DateTime Function()? clock,
  }) : _openStore = openStore,
       _health = health,
       _gps = gps,
       _clock = clock ?? DateTime.now;

  final Future<ActivityStore> Function() _openStore;
  final HealthStepSource _health;
  final GpsSource _gps;
  final DateTime Function() _clock;
  ActivityStore? _store;
  Future<void>? _loading;
  StreamSubscription<RoutePoint>? _location;
  StreamSubscription<void>? _stepUpdates;
  Timer? _ticker;
  DateTime? _lastAcceptedLocationAt;
  double? gpsAccuracyMeters;
  DateTime? gpsLastFixAt;
  final List<ActivitySession> _sessions = [];
  final Map<String, StepDay> _stepDays = {};
  final Map<String, int> _goals = {};
  ActivitySession? _active;
  bool _disposed = false;
  bool busy = false;
  bool loaded = false;
  SourceAvailability? healthAvailability;
  SourceAvailability? gpsAvailability;
  String? message;

  List<ActivitySession> get sessions => List.unmodifiable(_sessions);
  ActivitySession? get active => _active;
  Duration get liveDuration => _active?.durationAt(_clock()) ?? Duration.zero;
  bool get canRecord => loaded && _store != null;
  bool get gpsFixRecent =>
      gpsLastFixAt != null &&
      _clock().difference(gpsLastFixAt!) < const Duration(seconds: 30);
  double? get currentSpeedKmPerHour {
    final points = _active?.points;
    if (points == null || points.length < 2 || !gpsFixRecent) return null;
    final a = points[points.length - 2];
    final b = points.last;
    if (a.segment != b.segment) return null;
    final seconds = b.recordedAt.difference(a.recordedAt).inMilliseconds / 1000;
    if (seconds <= 0 || seconds > 30) return null;
    return ActivityMath.distanceMeters(a, b) / seconds * 3.6;
  }

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      _store = await _openStore();
      _sessions
        ..clear()
        ..addAll(await _store!.loadSessions());
      for (final day in await _store!.loadStepDays()) {
        _stepDays['${day.source.name}:${day.localDate}'] = day;
      }
      _goals.addAll(await _store!.loadGoalHistory());
      for (final session in _sessions) {
        if (session.status == ActivityStatus.recording) {
          // Time since the last checkpoint cannot safely be attributed after a process death.
          session.pausedAt = session.resumedAt;
          session.status = ActivityStatus.paused;
          session.resumedAt = null;
          await _store!.saveSession(session);
          _active ??= session;
          message =
              'An interrupted activity was restored paused. Resume when ready.';
        } else if (session.status == ActivityStatus.paused) {
          _active ??= session;
        }
      }
      loaded = true;
      if (_health is StepEventSource) {
        _stepUpdates ??= (_health as StepEventSource).updates.listen(
          (_) => unawaited(refreshSteps(requestAccess: false)),
          onError: (_) {
            healthAvailability = SourceAvailability.error;
            message = 'Live step updates stopped. Reopen Activity to retry.';
            _notify();
          },
        );
      }
    } catch (_) {
      message =
          'Local activity storage is unavailable. Recording is disabled to protect your data.';
      loaded = true;
      _store = null;
    }
    _notify();
  }

  int goalFor(String day) {
    var goal = 8000;
    final keys = _goals.keys.where((key) => key.compareTo(day) <= 0).toList()
      ..sort();
    if (keys.isNotEmpty) goal = _goals[keys.last]!;
    return goal;
  }

  bool hasUserGoalFor(String day) =>
      _goals.keys.any((key) => key.compareTo(day) <= 0);

  Future<void> setGoal(int steps) async {
    await load();
    if (!canRecord || steps < 1000 || steps > 100000) {
      throw StateError('Set a goal between 1,000 and 100,000 steps.');
    }
    final day = localDay(_clock().toLocal());
    await _store!.saveGoal(day, steps);
    _goals[day] = steps;
    _notify();
  }

  ActivityDaySummary summaryFor(DateTime date) {
    final key = localDay(date.toLocal());
    final matches =
        _stepDays.values.where((day) => day.localDate == key).toList()
          ..sort((a, b) {
            if (a.source == StepSource.deviceSensor &&
                b.source != StepSource.deviceSensor)
              return -1;
            if (b.source == StepSource.deviceSensor &&
                a.source != StepSource.deviceSensor)
              return 1;
            return b.readAt.compareTo(a.readAt);
          });
    final stepDay = matches.isEmpty ? null : matches.first;
    var walk = 0.0;
    var seconds = 0;
    var kcal = 0.0;
    for (final session in _sessions.where((item) => item.localDate == key)) {
      if (session.kind == ActivityKind.walking) walk += session.distanceMeters;
      final duration = session == _active
          ? session.durationAt(_clock())
          : session.accumulated;
      seconds += duration.inSeconds;
      kcal += ActivityMath.estimatedKcal(session.kind, session.movingDuration);
    }
    return ActivityDaySummary(
      localDate: key,
      stepGoal: goalFor(key),
      steps: stepDay?.steps,
      stepSource: stepDay?.source,
      walkingMeters: walk,
      activeDuration: Duration(seconds: seconds),
      estimatedKcal: kcal,
    );
  }

  List<ActivityDaySummary> get week => List.generate(7, (index) {
    final now = _clock().toLocal();
    return summaryFor(DateTime(now.year, now.month, now.day - (6 - index)));
  });

  Future<void> refreshSteps({bool requestAccess = true}) async {
    await load();
    if (!canRecord || busy) return;
    busy = true;
    _notify();
    try {
      final result = await _health.readWeek(
        requestAccess: requestAccess,
        now: _clock(),
      );
      healthAvailability = result.availability;
      message = result.message;
      if (result.availability == SourceAvailability.ready ||
          result.days.any((day) => day.source == StepSource.deviceSensor)) {
        for (final day in result.days) {
          if (day.steps != null && day.steps! < 0) continue;
          final key = '${day.source.name}:${day.localDate}';
          if (_stepDays.containsKey(key) && _stepDays[key]!.steps == day.steps)
            continue;
          await _store!.saveStepDay(day);
          // Replace the source/day snapshot; never add imported and GPS steps.
          _stepDays[key] = day;
        }
      }
    } catch (_) {
      healthAvailability = SourceAvailability.error;
      message = 'Steps could not be read or saved. Try again later.';
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<bool> start(ActivityKind kind) async {
    await load();
    if (!canRecord || busy || _active != null) return false;
    busy = true;
    _notify();
    SourceAvailability access;
    try {
      access = await _gps.requestAccess();
    } catch (_) {
      access = SourceAvailability.unavailable;
    }
    gpsAvailability = access;
    if (access != SourceAvailability.ready) {
      message = access == SourceAvailability.denied
          ? 'Location permission was denied. Enable precise location to record a route.'
          : 'Precise location is unavailable. Check device location settings.';
      busy = false;
      _notify();
      return false;
    }
    final session = ActivitySession.begin(kind, _clock());
    gpsAccuracyMeters = null;
    gpsLastFixAt = null;
    try {
      await _store!.saveSession(session);
      _sessions.insert(0, session);
      _active = session;
      message = null;
      try {
        _listen(session);
      } catch (_) {
        await pause(reason: 'GPS could not start. Activity was saved paused.');
        busy = false;
        _notify();
        return false;
      }
      busy = false;
      _notify();
      return true;
    } catch (_) {
      message = 'Activity could not be saved. Recording did not start.';
      busy = false;
      _notify();
      return false;
    }
  }

  void _listen(ActivitySession session) {
    _ticker?.cancel();
    _lastAcceptedLocationAt = _clock();
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_lastAcceptedLocationAt != null &&
          _clock().difference(_lastAcceptedLocationAt!) >
              const Duration(seconds: 90)) {
        unawaited(
          pause(
            reason: 'GPS signal was lost. Activity was paused; retry Resume.',
          ),
        );
        return;
      }
      if (timer.tick % 5 == 0) unawaited(_checkpoint(session));
      _notify();
    });
    _location = _gps
        .track(session.kind)
        .listen(
          (raw) async {
            if (_active != session ||
                session.status != ActivityStatus.recording)
              return;
            if (!ActivityMath.acceptsPoint(
              null,
              raw,
              session.kind,
              now: _clock(),
            ))
              return;
            // A stationary but accurate fix still proves that GPS is alive.
            _lastAcceptedLocationAt = _clock();
            gpsAccuracyMeters = raw.accuracyMeters;
            gpsLastFixAt = _clock();
            if (session.points.isNotEmpty &&
                raw.recordedAt.difference(session.points.last.recordedAt) >
                    const Duration(minutes: 2)) {
              // Avoid drawing or measuring a straight line through a GPS interruption.
              session.segmentIndex++;
            }
            final point = RoutePoint(
              latitude: raw.latitude,
              longitude: raw.longitude,
              accuracyMeters: raw.accuracyMeters,
              recordedAt: raw.recordedAt,
              segment: session.segmentIndex,
              altitudeMeters: raw.altitudeMeters,
              verticalAccuracyMeters: raw.verticalAccuracyMeters,
            );
            if (!session.addPoint(point, now: _clock())) return;
            try {
              await _store!.saveSession(session, newPoint: point);
            } catch (_) {
              await pause(
                reason:
                    'Local storage failed. Recording was paused to protect the route.',
              );
            }
            _notify();
          },
          onError: (_) async {
            await pause(
              reason: 'GPS updates stopped. Activity was paused; retry Resume.',
            );
          },
          onDone: () async {
            await pause(
              reason: 'GPS updates ended. Activity was paused; retry Resume.',
            );
          },
        );
  }

  Future<void> _checkpoint(ActivitySession session) async {
    if (session.status != ActivityStatus.recording) return;
    final now = _clock();
    session.accumulated = session.durationAt(now);
    session.resumedAt = now.toUtc();
    try {
      await _store!.saveSession(session);
    } catch (_) {
      await pause(reason: 'Local storage failed. Recording was paused.');
    }
  }

  Future<void> pause({String? reason}) async {
    final session = _active;
    if (session == null || session.status != ActivityStatus.recording) return;
    _ticker?.cancel();
    await _location?.cancel();
    _location = null;
    session.pause(_clock());
    message = reason;
    try {
      await _store?.saveSession(session);
    } catch (_) {
      message = 'Activity paused, but local saving failed. Keep the app open.';
    }
    _notify();
  }

  Future<bool> resume() async {
    final session = _active;
    if (session == null || session.status != ActivityStatus.paused || busy)
      return false;
    busy = true;
    _notify();
    SourceAvailability access;
    try {
      access = await _gps.requestAccess();
    } catch (_) {
      access = SourceAvailability.unavailable;
    }
    gpsAvailability = access;
    if (access != SourceAvailability.ready) {
      message = 'Precise location is required to resume this activity.';
      busy = false;
      _notify();
      return false;
    }
    session.resume(_clock());
    try {
      await _store!.saveSession(session);
      try {
        _listen(session);
      } catch (_) {
        await pause(reason: 'GPS could not restart. Activity remains paused.');
        busy = false;
        _notify();
        return false;
      }
      message = null;
      busy = false;
      _notify();
      return true;
    } catch (_) {
      session.pause(_clock());
      message = 'Activity could not be saved. It remains paused.';
      busy = false;
      _notify();
      return false;
    }
  }

  Future<ActivitySession?> finish() async {
    final session = _active;
    if (session == null) return null;
    _ticker?.cancel();
    await _location?.cancel();
    _location = null;
    session.finish(_clock());
    try {
      await _store!.saveSession(session);
      _active = null;
      message = session.points.length < 2
          ? 'Saved with no measured route distance. GPS points were insufficient.'
          : null;
      _notify();
      return session;
    } catch (_) {
      session.status = ActivityStatus.paused;
      session.endedAt = null;
      _active = session;
      message =
          'Activity could not be saved. Keep the app open and retry Finish.';
      _notify();
      return null;
    }
  }

  Future<bool> discard() async {
    final session = _active;
    if (session == null || _store == null) return false;
    _ticker?.cancel();
    await _location?.cancel();
    _location = null;
    try {
      await _store!.deleteSession(session.id);
      _sessions.remove(session);
      _active = null;
      message = null;
      _notify();
      return true;
    } catch (_) {
      session.pause(_clock());
      message = 'Activity could not be discarded. It remains saved paused.';
      _notify();
      return false;
    }
  }

  Future<bool> deleteCompleted(String id) async {
    await load();
    final matches = _sessions.where(
      (item) => item.id == id && item.status == ActivityStatus.finished,
    );
    if (matches.isEmpty || _store == null) return false;
    try {
      await _store!.deleteSession(id);
      _sessions.removeWhere((item) => item.id == id);
      _notify();
      return true;
    } catch (_) {
      message = 'Activity could not be deleted. Try again.';
      _notify();
      return false;
    }
  }

  Future<void> renameCompleted(ActivitySession session, String? title) async {
    if (session.status != ActivityStatus.finished || _store == null) return;
    final previous = session.title;
    session.title = title?.trim().isEmpty == true ? null : title?.trim();
    try {
      await _store!.saveSession(session);
      _notify();
    } catch (_) {
      session.title = previous;
      rethrow;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    unawaited(_location?.cancel() ?? Future<void>.value());
    unawaited(_stepUpdates?.cancel() ?? Future<void>.value());
    if (_store != null) unawaited(_store!.close());
    super.dispose();
  }
}
