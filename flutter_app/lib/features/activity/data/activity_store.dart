import 'package:sembast/sembast.dart';

import '../domain/activity_models.dart';
import 'activity_database_io.dart'
    if (dart.library.js_interop) 'activity_database_web.dart'
    as platform;

abstract interface class ActivityStore {
  Future<List<ActivitySession>> loadSessions();
  Future<List<StepDay>> loadStepDays();
  Future<Map<String, int>> loadGoalHistory();
  Future<void> saveSession(ActivitySession session, {RoutePoint? newPoint});
  Future<void> deleteSession(String id);
  Future<void> saveStepDay(StepDay day);
  Future<void> saveGoal(String localDate, int steps);
  Future<void> close();
}

Future<ActivityStore> openActivityStore() async =>
    SembastActivityStore(await platform.openActivityDatabase());

class SembastActivityStore implements ActivityStore {
  SembastActivityStore(this.database);
  final Database database;
  static final _sessions = stringMapStoreFactory.store('sessions');
  static final _points = stringMapStoreFactory.store('route_points');
  static final _stepDays = stringMapStoreFactory.store('step_days');
  static final _settings = stringMapStoreFactory.store('settings');

  @override
  Future<List<ActivitySession>> loadSessions() async {
    final records = await _sessions.find(database);
    final sessions = <String, ActivitySession>{};
    for (final record in records) {
      try {
        final session = ActivitySession.fromJson(
          Map<String, Object?>.from(record.value),
        );
        sessions[session.id] = session;
      } catch (_) {
        // An invalid individual record cannot erase the remaining local history.
      }
    }
    final route = await _points.find(
      database,
      finder: Finder(sortOrders: [SortOrder('sequence')]),
    );
    for (final record in route) {
      try {
        final value = record.value;
        final session = sessions[value['sessionId']];
        if (session != null) {
          session.points.add(
            RoutePoint.fromJson(
              Map<String, Object?>.from(value['point'] as Map),
            ),
          );
        }
      } catch (_) {
        // Ignore one malformed route point.
      }
    }
    return sessions.values.toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
  }

  @override
  Future<List<StepDay>> loadStepDays() async {
    final records = await _stepDays.find(database);
    return records
        .map((record) {
          try {
            return StepDay.fromJson(Map<String, Object?>.from(record.value));
          } catch (_) {
            return null;
          }
        })
        .whereType<StepDay>()
        .toList();
  }

  @override
  Future<Map<String, int>> loadGoalHistory() async {
    final value = await _settings.record('step_goals').get(database);
    if (value == null) return {};
    return value.map((key, entry) => MapEntry(key, entry as int));
  }

  @override
  Future<void> saveSession(
    ActivitySession session, {
    RoutePoint? newPoint,
  }) async {
    // A later GPS callback may append another point while this transaction
    // waits. Capture the exact record and sequence before the first await.
    final snapshot = session.toJson(includePoints: false);
    final sequence = newPoint == null ? null : session.points.indexOf(newPoint);
    if (newPoint != null && sequence == -1) {
      throw StateError('Route point is not in the session.');
    }
    final pointSnapshot = newPoint?.toJson();
    await database.transaction((txn) async {
      await _sessions.record(session.id).put(txn, snapshot);
      if (newPoint != null) {
        await _points.record('${session.id}:$sequence').put(txn, {
          'sessionId': session.id,
          'sequence': sequence,
          'point': pointSnapshot,
        });
      }
    });
  }

  @override
  Future<void> deleteSession(String id) async {
    await database.transaction((txn) async {
      await _sessions.record(id).delete(txn);
      await _points.delete(
        txn,
        finder: Finder(filter: Filter.equals('sessionId', id)),
      );
    });
  }

  @override
  Future<void> saveStepDay(StepDay day) => _stepDays
      .record('${day.source.name}:${day.localDate}')
      .put(database, day.toJson())
      .then((_) {});

  @override
  Future<void> saveGoal(String localDate, int steps) async {
    await database.transaction((txn) async {
      final current =
          await _settings.record('step_goals').get(txn) ?? <String, Object?>{};
      await _settings.record('step_goals').put(txn, {
        ...current,
        localDate: steps,
      });
    });
  }

  @override
  Future<void> close() => database.close();
}
