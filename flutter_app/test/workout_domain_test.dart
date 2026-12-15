import 'package:flutter_test/flutter_test.dart';
import 'package:proto/features/workouts/domain/workout_analytics.dart';
import 'package:proto/features/workouts/domain/workout_models.dart';

void main() {
  final exercise = Exercise(
    id: 'press',
    name: 'Bench press',
    primary: MuscleGroup.chest,
    equipment: Equipment.barbell,
    type: ExerciseType.strength,
    instructions: 'Press the bar.',
  );
  final variation = Exercise(
    id: 'incline',
    name: 'Incline press',
    primary: MuscleGroup.chest,
    equipment: Equipment.barbell,
    type: ExerciseType.strength,
    instructions: 'Press on an incline.',
  );

  test('finished completed sets drive volume and records by exercise id', () {
    final at = DateTime.utc(2026, 12, 14, 10);
    final plan = PlannedExercise(
      exercise: exercise,
      targetSets: 2,
      targetReps: 8,
    );
    final session = WorkoutSession.begin('Push', [plan], at);
    session.exercises.single.sets[0] = WorkoutSet(
      reps: 8,
      weightKg: 60,
      completed: true,
    );
    session.exercises.single.sets[1] = WorkoutSet(reps: 8, weightKg: 100);
    session.finish(at.add(const Duration(minutes: 40)));
    expect(session.volumeKg, 480);
    expect(session.completedSets, 1);
    expect(session.accumulated, const Duration(minutes: 40));

    final other = WorkoutSession.begin('Incline', [
      PlannedExercise(exercise: variation, targetSets: 1, targetReps: 5),
    ], at);
    other.exercises.single.sets[0] = WorkoutSet(
      reps: 5,
      weightKg: 80,
      completed: true,
    );
    other.finish(at.add(const Duration(minutes: 20)));
    final records = WorkoutAnalytics.records([session, other]);
    expect(records['press']?.bestWeightKg, 60);
    expect(records['press']?.bestReps, 8);
    expect(records['press']?.estimatedOneRepMaxKg, 76);
    expect(records['incline']?.bestWeightKg, 80);
    expect(
      WorkoutAnalytics.previousSet([session, other], 'press')?.weightKg,
      60,
    );
    expect(WorkoutAnalytics.lastFourWeeks([session, other], at).last.count, 2);
    expect(
      WorkoutAnalytics.lastFourWeeks([session, other], at).last.volumeKg,
      880,
    );
    expect(
      WorkoutAnalytics.records([
        WorkoutSession.begin('Unfinished', [plan], at),
      ]),
      isEmpty,
    );
  });

  test('plan and session snapshots survive later library changes', () {
    final item = PlannedExercise(
      exercise: exercise,
      targetSets: 2,
      targetReps: 8,
      suggestedWeightKg: 50,
    );
    final plan = WorkoutPlan(
      name: 'Push',
      days: [
        WorkoutPlanDay(weekday: 1, label: 'Monday', exercises: [item]),
      ],
    );
    final duplicate = plan.duplicate();
    expect(duplicate.id, isNot(plan.id));
    expect(duplicate.days.single.id, isNot(plan.days.single.id));
    expect(duplicate.days.single.exercises.single.id, isNot(item.id));
    final session = WorkoutSession.begin(
      'Push',
      plan.days.single.exercises,
      DateTime.utc(2026, 12, 14),
    );
    final restored = WorkoutSession.fromJson(session.toJson());
    expect(restored.exercises.single.planned.exercise.name, 'Bench press');
    expect(restored.exercises.single.sets.first.weightKg, 50);
    expect(exercise.copy(name: 'Renamed').name, 'Renamed');
    expect(restored.exercises.single.planned.exercise.name, 'Bench press');
  });
}
