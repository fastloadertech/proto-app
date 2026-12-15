import 'package:flutter_test/flutter_test.dart';
import 'package:proto/features/workouts/data/workout_controller.dart';
import 'package:proto/features/workouts/data/workout_store.dart';
import 'package:proto/features/workouts/domain/workout_models.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  final exercise = Exercise(
    id: 'custom-1',
    name: 'Cable row',
    primary: MuscleGroup.back,
    equipment: Equipment.cable,
    type: ExerciseType.strength,
    instructions: 'Pull toward your torso.',
    custom: true,
  );

  test(
    'stores plans, sessions and notes, and preserves history after deletion',
    () async {
      final db = await newDatabaseFactoryMemory().openDatabase('workout-crud');
      final store = SembastWorkoutStore(db);
      var now = DateTime.utc(2026, 12, 14, 10);
      final c = WorkoutController(
        openStore: () async => store,
        clock: () => now,
      );
      await c.load();
      await c.putExercise(exercise);
      final plan = WorkoutPlan(
        name: 'Back day',
        days: [
          WorkoutPlanDay(
            weekday: 1,
            label: 'Pull',
            exercises: [
              PlannedExercise(
                exercise: exercise,
                targetSets: 1,
                targetReps: 10,
                restSeconds: 30,
              ),
            ],
          ),
        ],
      );
      await c.putPlan(plan);
      await c.setWeeklyTarget(3);
      final duplicate = await c.duplicatePlan(plan);
      expect(c.plans.length, 2);
      expect(duplicate.id, isNot(plan.id));
      await c.startPlan(plan, plan.days.single);
      final live = c.active!;
      final set = live.exercises.single.sets.single;
      await c.updateSet(
        live.exercises.single.id,
        set.id,
        reps: 10,
        weightKg: 40,
        durationSeconds: 0,
        restSeconds: 30,
        note: 'Good form',
        completed: true,
      );
      expect(c.restRemainingSeconds, 30);
      await c.pauseRest();
      now = now.add(const Duration(minutes: 35));
      final finished = await c.finish();
      expect(finished.volumeKg, 400);
      expect(c.records['custom-1']?.bestWeightKg, 40);
      expect(c.thisWeek.count, 1);
      await c.editNotes(finished.id, 'Felt strong');
      await c.deleteExercise(exercise.id);
      await c.deletePlan(plan.id);
      expect(
        c.history.single.exercises.single.planned.exercise.name,
        'Cable row',
      );

      final restored = WorkoutController(
        openStore: () async => store,
        clock: () => now,
      );
      await restored.load();
      expect(restored.history.single.notes, 'Felt strong');
      expect(restored.history.single.volumeKg, 400);
      expect(restored.plans.single.id, duplicate.id);
      expect(restored.weeklyTarget, 3);
      expect(restored.customExercises, isEmpty);
      await restored.deleteFinished(finished.id);
      expect(restored.records, isEmpty);
      expect((await store.sessions()), isEmpty);
      c.dispose();
      restored.dispose();
    },
  );

  test(
    'interrupted recording reopens paused without unobserved duration',
    () async {
      final db = await newDatabaseFactoryMemory().openDatabase(
        'workout-resume',
      );
      final store = SembastWorkoutStore(db);
      final at = DateTime.utc(2026, 12, 14, 10);
      final c = WorkoutController(
        openStore: () async => store,
        clock: () => at,
      );
      await c.load();
      await c.startEmpty();
      final restored = WorkoutController(
        openStore: () async => store,
        clock: () => at.add(const Duration(hours: 2)),
      );
      await restored.load();
      expect(restored.active?.status, WorkoutStatus.paused);
      expect(restored.liveDuration, Duration.zero);
      expect(restored.message, contains('restored paused'));
      await restored.resume();
      expect(restored.active?.status, WorkoutStatus.recording);
      await restored.finish();
      expect(restored.history.single.accumulated, Duration.zero);
      c.dispose();
      restored.dispose();
    },
  );

  test('malformed local record does not hide valid records', () async {
    final db = await newDatabaseFactoryMemory().openDatabase(
      'workout-malformed',
    );
    final store = SembastWorkoutStore(db);
    await store.putExercise(exercise);
    await stringMapStoreFactory.store('custom_exercises').record('bad').put(
      db,
      {'id': 'bad', 'name': 'Broken'},
    );
    expect((await store.customExercises()).single.id, exercise.id);
    await store.close();
  });

  test(
    'exercise edits, ordering, rest controls, pause and empty sessions',
    () async {
      final db = await newDatabaseFactoryMemory().openDatabase(
        'workout-controls',
      );
      final store = SembastWorkoutStore(db);
      var now = DateTime.utc(2026, 12, 14, 10);
      final c = WorkoutController(
        openStore: () async => store,
        clock: () => now,
      );
      await c.load();
      await c.putExercise(exercise);
      await c.putExercise(exercise.copy(name: 'Seated cable row'));
      expect(c.customExercises.single.name, 'Seated cable row');
      final empty = await c.startEmpty();
      expect(empty.exercises, isEmpty);
      expect(empty.completedSets, 0);
      await c.addExercise(exercise);
      await c.addExercise(exercise.copy(name: 'Second movement'));
      final originalOrder = c.active!.exercises.map((e) => e.id).toList();
      await c.reorderExercise(0, 1);
      expect(c.active!.exercises.last.id, originalOrder.first);
      await c.startRest(90);
      now = now.add(const Duration(seconds: 20));
      expect(c.restRemainingSeconds, 70);
      await c.pauseRest();
      now = now.add(const Duration(seconds: 30));
      expect(c.restRemainingSeconds, 70);
      await c.resumeRest();
      now = now.add(const Duration(seconds: 10));
      expect(c.restRemainingSeconds, 60);
      await c.skipRest();
      expect(c.active!.rest, isNull);
      await c.pause();
      final paused = c.liveDuration;
      now = now.add(const Duration(hours: 1));
      expect(c.liveDuration, paused);
      await c.resume();
      now = now.add(const Duration(minutes: 2));
      expect(c.liveDuration, paused + const Duration(minutes: 2));
      await c.skipExercise(c.active!.exercises.first.id, true);
      expect(c.active!.exercises.first.done, isTrue);
      final finished = await c.finish();
      expect(finished.volumeKg, 0);
      expect(c.records, isEmpty);
      c.dispose();
    },
  );
}
