import 'package:sembast/sembast.dart';
import '../domain/workout_models.dart';
import 'workout_database_io.dart'
    if (dart.library.js_interop) 'workout_database_web.dart'
    as platform;

abstract interface class WorkoutStore {
  Future<List<Exercise>> customExercises();
  Future<List<WorkoutPlan>> plans();
  Future<List<WorkoutSession>> sessions();
  Future<void> putExercise(Exercise value);
  Future<void> deleteExercise(String id);
  Future<void> putPlan(WorkoutPlan value);
  Future<void> deletePlan(String id);
  Future<void> putSession(WorkoutSession value);
  Future<void> deleteSession(String id);
  Future<int?> weeklyTarget();
  Future<void> putWeeklyTarget(int? target);
  Future<void> close();
}

Future<WorkoutStore> openWorkoutStore() async =>
    SembastWorkoutStore(await platform.openWorkoutDatabase());

class SembastWorkoutStore implements WorkoutStore {
  SembastWorkoutStore(this.database);
  final Database database;
  static final _exercises = stringMapStoreFactory.store('custom_exercises');
  static final _plans = stringMapStoreFactory.store('plans');
  static final _sessions = stringMapStoreFactory.store('sessions');
  static final _settings = stringMapStoreFactory.store('settings');

  Future<List<T>> _read<T>(
    StoreRef<String, Map<String, Object?>> store,
    T Function(Map<String, Object?>) parse,
  ) async {
    final records = await store.find(database);
    final result = <T>[];
    for (final record in records) {
      try {
        result.add(parse(Map<String, Object?>.from(record.value)));
      } catch (_) {
        /* Preserve valid history if one local record is malformed. */
      }
    }
    return result;
  }

  @override
  Future<List<Exercise>> customExercises() =>
      _read(_exercises, Exercise.fromJson);
  @override
  Future<List<WorkoutPlan>> plans() => _read(_plans, WorkoutPlan.fromJson);
  @override
  Future<List<WorkoutSession>> sessions() =>
      _read(_sessions, WorkoutSession.fromJson);
  @override
  Future<void> putExercise(Exercise value) async =>
      _exercises.record(value.id).put(database, value.toJson()).then((_) {});
  @override
  Future<void> deleteExercise(String id) async =>
      _exercises.record(id).delete(database).then((_) {});
  @override
  Future<void> putPlan(WorkoutPlan value) async =>
      _plans.record(value.id).put(database, value.toJson()).then((_) {});
  @override
  Future<void> deletePlan(String id) async =>
      _plans.record(id).delete(database).then((_) {});
  @override
  Future<void> putSession(WorkoutSession value) async =>
      _sessions.record(value.id).put(database, value.toJson()).then((_) {});
  @override
  Future<void> deleteSession(String id) async =>
      _sessions.record(id).delete(database).then((_) {});
  @override
  Future<int?> weeklyTarget() async {
    final value = await _settings.record('weekly_workouts').get(database);
    final target = value?['target'];
    return target is int && target >= 1 && target <= 14 ? target : null;
  }

  @override
  Future<void> putWeeklyTarget(int? target) async {
    if (target == null) {
      await _settings.record('weekly_workouts').delete(database);
    } else {
      await _settings.record('weekly_workouts').put(database, {
        'target': target,
      });
    }
  }

  @override
  Future<void> close() => database.close();
}
