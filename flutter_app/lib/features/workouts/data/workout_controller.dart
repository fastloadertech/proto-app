import 'dart:async';
import 'package:flutter/foundation.dart';
import '../domain/workout_analytics.dart';
import '../domain/workout_models.dart';
import 'exercise_library.dart';
import 'workout_store.dart';

class WorkoutController extends ChangeNotifier {
  WorkoutController({
    required Future<WorkoutStore> Function() openStore,
    DateTime Function()? clock,
  }) : _openStore = openStore,
       _clock = clock ?? DateTime.now;
  final Future<WorkoutStore> Function() _openStore;
  final DateTime Function() _clock;
  WorkoutStore? _store;
  Future<void>? _loading;
  Future<void> _writeQueue = Future<void>.value();
  Timer? _ticker;
  bool _disposed = false;
  bool loaded = false;
  String? message;
  final List<Exercise> _custom = [];
  final List<WorkoutPlan> _plans = [];
  final List<WorkoutSession> _sessions = [];
  WorkoutSession? _active;
  int? _weeklyTarget;

  Future<void> load() => _loading ??= _load();
  Future<void> _load() async {
    try {
      _store = await _openStore();
      _custom.addAll(await _store!.customExercises());
      _plans.addAll(await _store!.plans());
      _sessions.addAll(await _store!.sessions());
      _weeklyTarget = await _store!.weeklyTarget();
      _sessions.sort((a, b) => b.startedAt.compareTo(a.startedAt));
      for (final session in _sessions.where(
        (s) => s.status != WorkoutStatus.finished,
      )) {
        if (session.status == WorkoutStatus.recording) {
          // Only elapsed time saved at the last checkpoint is trusted after process death.
          session.status = WorkoutStatus.paused;
          session.resumedAt = null;
          session.rest?.startedAt = null;
          await _store!.putSession(session);
          message =
              'An interrupted workout was restored paused. Resume when ready.';
        }
        _active ??= session;
      }
    } catch (_) {
      _store = null;
      message =
          'Workout storage is unavailable. Recording is disabled to protect your data.';
    }
    loaded = true;
    _notify();
  }

  bool get canWrite => loaded && _store != null;
  int? get weeklyTarget => _weeklyTarget;
  Future<void> setWeeklyTarget(int? target) async {
    await _ready();
    if (target != null && (target < 1 || target > 14)) {
      throw ArgumentError('Choose 1 to 14 workouts per week.');
    }
    await _serial(() => _store!.putWeeklyTarget(target));
    _weeklyTarget = target;
    _notify();
  }

  List<Exercise> get exercises =>
      List.unmodifiable([...builtInExercises, ..._custom]);
  List<Exercise> get customExercises => List.unmodifiable(_custom);
  List<WorkoutPlan> get plans => List.unmodifiable(_plans);
  List<WorkoutPlan> get templates => List.unmodifiable(builtInTemplates);
  List<WorkoutSession> get sessions => List.unmodifiable(_sessions);
  List<WorkoutSession> get history => List.unmodifiable(
    _sessions.where((s) => s.status == WorkoutStatus.finished),
  );
  WorkoutSession? get active => _active;
  Duration get liveDuration => _active?.durationAt(_clock()) ?? Duration.zero;
  int get restRemainingSeconds =>
      ((_active?.rest?.remainingAt(_clock()) ?? 0) / 1000).ceil();
  Map<String, PersonalRecord> get records => WorkoutAnalytics.records(history);
  List<WorkoutWeek> get lastFourWeeks =>
      WorkoutAnalytics.lastFourWeeks(history, _clock());
  WorkoutWeek get thisWeek => lastFourWeeks.last;
  Duration get totalTrainingDuration =>
      history.fold(Duration.zero, (sum, s) => sum + s.accumulated);
  List<WorkoutPlanDay> get todayScheduled => [
    for (final plan in _plans)
      for (final day in plan.days.where(
        (day) => day.weekday == _clock().weekday,
      ))
        day,
  ];
  int get activeWeeksLastFour =>
      lastFourWeeks.where((week) => week.count > 0).length;
  WorkoutSet? previousSet(String exerciseId) =>
      WorkoutAnalytics.previousSet(history, exerciseId);
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = Completer<T>();
    _writeQueue = _writeQueue.then((_) async {
      try {
        result.complete(await operation());
      } catch (error, stack) {
        result.completeError(error, stack);
      }
    });
    return result.future;
  }

  Future<void> _ready() async {
    await load();
    if (!canWrite) throw StateError(message ?? 'Workout storage unavailable.');
  }

  Future<void> putExercise(Exercise exercise) async {
    await _ready();
    if (!exercise.custom ||
        exercise.name.trim().isEmpty ||
        exercise.instructions.trim().isEmpty ||
        exercise.recommendedSets < 1 ||
        exercise.recommendedReps < 0)
      throw ArgumentError('Invalid custom exercise.');
    await _serial(() => _store!.putExercise(exercise));
    _custom.removeWhere((e) => e.id == exercise.id);
    _custom.add(exercise);
    _notify();
  }

  Future<void> deleteExercise(String id) async {
    await _ready();
    if (!_custom.any((e) => e.id == id))
      throw StateError('Only custom exercises can be deleted.');
    await _serial(() => _store!.deleteExercise(id));
    _custom.removeWhere((e) => e.id == id);
    _notify();
  }

  Future<void> putPlan(WorkoutPlan plan) async {
    await _ready();
    if (plan.builtIn ||
        plan.name.trim().isEmpty ||
        plan.days.isEmpty ||
        plan.days.any((day) => day.exercises.isEmpty))
      throw ArgumentError('Invalid workout plan.');
    await _serial(() => _store!.putPlan(plan));
    _plans.removeWhere((p) => p.id == plan.id);
    _plans.add(plan);
    _notify();
  }

  Future<void> deletePlan(String id) async {
    await _ready();
    await _serial(() => _store!.deletePlan(id));
    _plans.removeWhere((p) => p.id == id);
    _notify();
  }

  Future<WorkoutPlan> duplicatePlan(WorkoutPlan plan) async {
    final copy = plan.duplicate();
    await putPlan(copy);
    return copy;
  }

  Future<WorkoutSession> startEmpty() =>
      _start('Custom workout', const [], null);
  Future<WorkoutSession> startPlan(WorkoutPlan plan, WorkoutPlanDay day) =>
      _start('${plan.name} • ${day.label}', day.exercises, plan.id);
  Future<WorkoutSession> _start(
    String name,
    List<PlannedExercise> items,
    String? planId,
  ) async {
    await _ready();
    return _serial(() async {
      if (_active != null)
        throw StateError('Finish the current workout first.');
      final session = WorkoutSession.begin(
        name,
        items,
        _clock(),
        planId: planId,
      );
      await _store!.putSession(session);
      _sessions.insert(0, session);
      _active = session;
      message = null;
      _startTicker();
      _notify();
      return session;
    });
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      final active = _active;
      if (active == null || active.status != WorkoutStatus.recording) return;
      if (active.rest != null && active.rest!.remainingAt(_clock()) <= 0) {
        unawaited(skipRest());
      }
      if (timer.tick % 5 == 0) unawaited(_checkpoint());
      _notify();
    });
  }

  Future<void> _checkpoint() async {
    try {
      await _mutate((session) {
        if (session.status != WorkoutStatus.recording) return;
        final now = _clock();
        session.accumulated = session.durationAt(now);
        session.resumedAt = now.toUtc();
        final rest = session.rest;
        if (rest != null && rest.running) {
          rest.pause(now);
          rest.resume(now);
        }
      });
    } catch (_) {
      _ticker?.cancel();
      _active?.pause(_clock());
      message = 'Saving failed. Workout paused in memory; keep the app open.';
      _notify();
    }
  }

  Future<void> _mutate(void Function(WorkoutSession) change) async {
    await _ready();
    await _serial(() async {
      final current = _active;
      if (current == null) throw StateError('No active workout.');
      final updated = current.clone();
      change(updated);
      await _store!.putSession(updated);
      _replace(updated);
    });
  }

  void _replace(WorkoutSession value) {
    final index = _sessions.indexWhere((s) => s.id == value.id);
    if (index >= 0) _sessions[index] = value;
    _active = value;
    _notify();
  }

  Future<void> pause() async {
    if (_active?.status != WorkoutStatus.recording) return;
    await _mutate((s) => s.pause(_clock()));
    _ticker?.cancel();
  }

  Future<void> resume() async {
    if (_active?.status != WorkoutStatus.paused) return;
    await _mutate((s) => s.resume(_clock()));
    _startTicker();
  }

  Future<void> addExercise(Exercise exercise) => _mutate((s) {
    if (s.status == WorkoutStatus.finished)
      throw StateError('Workout has ended.');
    final planned = PlannedExercise(
      exercise: exercise,
      targetSets: exercise.recommendedSets,
      targetReps: exercise.recommendedReps,
    );
    s.exercises.add(
      SessionExercise(
        planned: planned,
        sets: List.generate(
          planned.targetSets,
          (_) => WorkoutSet(
            reps: planned.targetReps,
            restSeconds: planned.restSeconds,
          ),
        ),
      ),
    );
  });
  Future<void> removeExercise(String id) =>
      _mutate((s) => s.exercises.removeWhere((e) => e.id == id));
  Future<void> reorderExercise(int from, int to) => _mutate((s) {
    if (from < 0 ||
        from >= s.exercises.length ||
        to < 0 ||
        to >= s.exercises.length) {
      throw RangeError('Exercise order is out of range.');
    }
    s.exercises.insert(to, s.exercises.removeAt(from));
  });
  Future<void> skipExercise(String id, bool skipped) => _mutate((s) {
    s.exercises.firstWhere((e) => e.id == id).skipped = skipped;
  });
  Future<void> addSet(String exerciseId) => _mutate((s) {
    final exercise = s.exercises.firstWhere((e) => e.id == exerciseId);
    if (exercise.skipped) throw StateError('Unskip this exercise first.');
    final previous = exercise.sets.lastOrNull;
    exercise.sets.add(
      WorkoutSet(
        reps: previous?.reps ?? exercise.planned.targetReps,
        weightKg: previous?.weightKg ?? exercise.planned.suggestedWeightKg ?? 0,
        restSeconds: previous?.restSeconds ?? exercise.planned.restSeconds,
      ),
    );
  });
  Future<void> removeSet(String exerciseId, String setId) => _mutate((s) {
    s.exercises
        .firstWhere((e) => e.id == exerciseId)
        .sets
        .removeWhere((set) => set.id == setId);
  });
  Future<void> updateSet(
    String exerciseId,
    String setId, {
    required int reps,
    required double weightKg,
    required int durationSeconds,
    required int restSeconds,
    required String note,
    required bool completed,
  }) => _mutate((s) {
    final exercise = s.exercises.firstWhere((e) => e.id == exerciseId);
    if (exercise.skipped) throw StateError('Unskip this exercise first.');
    final index = exercise.sets.indexWhere((set) => set.id == setId);
    if (index < 0) throw StateError('Set not found.');
    if (completed && reps <= 0 && durationSeconds <= 0) {
      throw ArgumentError(
        'Enter repetitions or a timed duration before completing a set.',
      );
    }
    final old = exercise.sets[index];
    final value = WorkoutSet(
      id: old.id,
      reps: reps,
      weightKg: weightKg,
      durationSeconds: durationSeconds,
      restSeconds: restSeconds,
      note: note.trim(),
      completed: completed,
    );
    exercise.sets[index] = value;
    if (completed &&
        !old.completed &&
        restSeconds > 0 &&
        s.status == WorkoutStatus.recording) {
      s.rest = RestClock(
        remainingMs: restSeconds * 1000,
        totalMs: restSeconds * 1000,
        startedAt: _clock().toUtc(),
      );
    }
  });
  Future<void> startRest(int seconds) => _mutate((s) {
    if (seconds < 1 || seconds > 3600) throw ArgumentError.value(seconds);
    s.rest = RestClock(
      remainingMs: seconds * 1000,
      totalMs: seconds * 1000,
      startedAt: s.status == WorkoutStatus.recording ? _clock().toUtc() : null,
    );
  });
  Future<void> pauseRest() => _mutate((s) => s.rest?.pause(_clock()));
  Future<void> resumeRest() => _mutate((s) => s.rest?.resume(_clock()));
  Future<void> skipRest() => _mutate((s) => s.rest = null);
  Future<WorkoutSession> finish() async {
    await _ready();
    return _serial(() async {
      final current = _active;
      if (current == null) throw StateError('No active workout.');
      final updated = current.clone()..finish(_clock());
      await _store!.putSession(updated);
      final index = _sessions.indexWhere((s) => s.id == updated.id);
      if (index >= 0) _sessions[index] = updated;
      _active = null;
      _ticker?.cancel();
      _notify();
      return updated;
    });
  }

  Future<void> editNotes(String sessionId, String notes) async {
    await _ready();
    await _serial(() async {
      final index = _sessions.indexWhere((s) => s.id == sessionId);
      if (index < 0) throw StateError('Workout not found.');
      final updated = _sessions[index].clone()..notes = notes.trim();
      await _store!.putSession(updated);
      _sessions[index] = updated;
      if (_active?.id == sessionId) _active = updated;
      _notify();
    });
  }

  Future<void> deleteFinished(String id) async {
    await _ready();
    await _serial(() async {
      if (!_sessions.any(
        (s) => s.id == id && s.status == WorkoutStatus.finished,
      )) {
        throw StateError('Only finished workouts can be deleted.');
      }
      await _store!.deleteSession(id);
      _sessions.removeWhere((s) => s.id == id);
      _notify();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    if (_store != null) unawaited(_writeQueue.then((_) => _store!.close()));
    super.dispose();
  }
}
