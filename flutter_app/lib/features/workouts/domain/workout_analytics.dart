import 'workout_models.dart';

class PersonalRecord {
  const PersonalRecord({
    required this.exerciseId,
    required this.exerciseName,
    this.bestWeightKg,
    this.bestReps,
    this.estimatedOneRepMaxKg,
    this.bestVolumeKg = 0,
  });
  final String exerciseId, exerciseName;
  final double? bestWeightKg, estimatedOneRepMaxKg;
  final int? bestReps;
  final double bestVolumeKg;
}

class WorkoutWeek {
  const WorkoutWeek(this.monday, this.count, this.volumeKg, this.duration);
  final String monday;
  final int count;
  final double volumeKg;
  final Duration duration;
}

abstract final class WorkoutAnalytics {
  static List<WorkoutSession> completed(Iterable<WorkoutSession> sessions) =>
      sessions.where((s) => s.status == WorkoutStatus.finished).toList();
  static String mondayOf(DateTime day) =>
      workoutDay(DateTime(day.year, day.month, day.day - (day.weekday - 1)));
  static List<WorkoutWeek> lastFourWeeks(
    Iterable<WorkoutSession> sessions,
    DateTime now,
  ) {
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    final finished = completed(sessions);
    return List.generate(4, (index) {
      final key = workoutDay(DateTime(
        monday.year, monday.month, monday.day - (3 - index) * 7));
      final matches = finished.where(
        (s) => mondayOf(DateTime.parse(s.localDate)) == key,
      );
      return WorkoutWeek(
        key,
        matches.length,
        matches.fold(0, (sum, s) => sum + s.volumeKg),
        matches.fold(Duration.zero, (sum, s) => sum + s.accumulated),
      );
    });
  }

  static Map<String, PersonalRecord> records(
    Iterable<WorkoutSession> sessions,
  ) {
    final output = <String, PersonalRecord>{};
    for (final session in completed(sessions)) {
      for (final exercise in session.exercises.where((e) => !e.skipped)) {
        final id = exercise.planned.exercise.id;
        final old = output[id];
        double? bestWeight = old?.bestWeightKg;
        int? bestReps = old?.bestReps;
        double? bestOneRep = old?.estimatedOneRepMaxKg;
        var bestVolume = old?.bestVolumeKg ?? 0.0;
        for (final set in exercise.sets.where((s) => s.completed)) {
          if (set.weightKg > 0 &&
              (bestWeight == null || set.weightKg > bestWeight)) {
            bestWeight = set.weightKg;
          }
          if (set.reps > 0 && (bestReps == null || set.reps > bestReps)) {
            bestReps = set.reps;
          }
          final estimate = set.estimatedOneRepMaxKg;
          if (estimate != null &&
              (bestOneRep == null || estimate > bestOneRep)) {
            bestOneRep = estimate;
          }
          if (set.volumeKg > bestVolume) bestVolume = set.volumeKg;
        }
        if (bestWeight != null || bestReps != null || bestVolume > 0) {
          output[id] = PersonalRecord(
            exerciseId: id,
            exerciseName: exercise.planned.exercise.name,
            bestWeightKg: bestWeight,
            bestReps: bestReps,
            estimatedOneRepMaxKg: bestOneRep,
            bestVolumeKg: bestVolume,
          );
        }
      }
    }
    return output;
  }

  static List<(DateTime, double)> volumeForExercise(
    Iterable<WorkoutSession> sessions,
    String exerciseId,
  ) {
    return [
      for (final session in completed(sessions))
        for (final exercise in session.exercises.where(
          (e) => e.planned.exercise.id == exerciseId && !e.skipped,
        ))
          (session.startedAt, exercise.volumeKg),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
  }

  static WorkoutSet? previousSet(
    Iterable<WorkoutSession> sessions,
    String exerciseId,
  ) {
    final ordered = completed(sessions)
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    for (final session in ordered) {
      for (final exercise in session.exercises.where(
        (e) => e.planned.exercise.id == exerciseId && !e.skipped,
      )) {
        final sets = exercise.sets.where((s) => s.completed).toList();
        if (sets.isNotEmpty) return sets.last;
      }
    }
    return null;
  }
}
