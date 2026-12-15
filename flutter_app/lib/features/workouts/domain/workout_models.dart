import 'package:uuid/uuid.dart';

enum MuscleGroup {
  chest,
  back,
  shoulders,
  biceps,
  triceps,
  legs,
  glutes,
  core,
  cardio,
  fullBody,
}

enum Equipment {
  bodyweight,
  dumbbell,
  barbell,
  machine,
  resistanceBand,
  cable,
  cardioMachine,
}

enum ExerciseType { strength, timed, cardio }

enum Difficulty { beginner, intermediate, advanced }

enum WorkoutStatus { recording, paused, finished }

String workoutDay(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class Exercise {
  Exercise({
    required this.id,
    required this.name,
    required this.primary,
    required this.equipment,
    required this.type,
    required this.instructions,
    this.secondary = const [],
    this.difficulty = Difficulty.beginner,
    this.variations = const [],
    this.recommendedSets = 3,
    this.recommendedReps = 10,
    this.custom = false,
  });
  final String id, name, instructions;
  final MuscleGroup primary;
  final List<MuscleGroup> secondary;
  final Equipment equipment;
  final ExerciseType type;
  final Difficulty difficulty;
  final List<String> variations;
  final int recommendedSets, recommendedReps;
  final bool custom;
  Exercise copy({
    String? name,
    MuscleGroup? primary,
    List<MuscleGroup>? secondary,
    Equipment? equipment,
    ExerciseType? type,
    String? instructions,
    Difficulty? difficulty,
    List<String>? variations,
    int? recommendedSets,
    int? recommendedReps,
  }) => Exercise(
    id: id,
    name: name ?? this.name,
    primary: primary ?? this.primary,
    secondary: secondary ?? this.secondary,
    equipment: equipment ?? this.equipment,
    type: type ?? this.type,
    instructions: instructions ?? this.instructions,
    difficulty: difficulty ?? this.difficulty,
    variations: variations ?? this.variations,
    recommendedSets: recommendedSets ?? this.recommendedSets,
    recommendedReps: recommendedReps ?? this.recommendedReps,
    custom: custom,
  );
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'primary': primary.name,
    'secondary': secondary.map((m) => m.name).toList(),
    'equipment': equipment.name,
    'type': type.name,
    'instructions': instructions,
    'difficulty': difficulty.name,
    'variations': variations,
    'recommendedSets': recommendedSets,
    'recommendedReps': recommendedReps,
    'custom': custom,
  };
  factory Exercise.fromJson(Map<String, Object?> json) => Exercise(
    id: json['id'] as String,
    name: json['name'] as String,
    primary: MuscleGroup.values.byName(json['primary'] as String),
    secondary: ((json['secondary'] as List?) ?? [])
        .map((v) => MuscleGroup.values.byName(v as String))
        .toList(),
    equipment: Equipment.values.byName(json['equipment'] as String),
    type: ExerciseType.values.byName(json['type'] as String),
    instructions: json['instructions'] as String,
    difficulty: Difficulty.values.byName(json['difficulty'] as String),
    variations: ((json['variations'] as List?) ?? []).cast<String>(),
    recommendedSets: json['recommendedSets'] as int,
    recommendedReps: json['recommendedReps'] as int,
    custom: json['custom'] as bool? ?? false,
  );
}

class PlannedExercise {
  PlannedExercise({
    String? id,
    required this.exercise,
    required this.targetSets,
    required this.targetReps,
    this.suggestedWeightKg,
    this.restSeconds = 90,
  }) : id = id ?? const Uuid().v4() {
    if (targetSets < 1 ||
        targetSets > 20 ||
        targetReps < 0 ||
        targetReps > 1000 ||
        restSeconds < 0 ||
        restSeconds > 3600 ||
        (suggestedWeightKg != null &&
            (!suggestedWeightKg!.isFinite || suggestedWeightKg! < 0))) {
      throw const FormatException('Invalid planned exercise targets.');
    }
  }
  final String id;
  final Exercise exercise; // snapshot, so library edits do not rewrite plans
  final int targetSets, targetReps, restSeconds;
  final double? suggestedWeightKg;
  Map<String, Object?> toJson() => {
    'id': id,
    'exercise': exercise.toJson(),
    'targetSets': targetSets,
    'targetReps': targetReps,
    'suggestedWeightKg': suggestedWeightKg,
    'restSeconds': restSeconds,
  };
  factory PlannedExercise.fromJson(Map<String, Object?> json) =>
      PlannedExercise(
        id: json['id'] as String,
        exercise: Exercise.fromJson(
          Map<String, Object?>.from(json['exercise'] as Map),
        ),
        targetSets: json['targetSets'] as int,
        targetReps: json['targetReps'] as int,
        suggestedWeightKg: (json['suggestedWeightKg'] as num?)?.toDouble(),
        restSeconds: json['restSeconds'] as int? ?? 90,
      );
}

class WorkoutPlanDay {
  WorkoutPlanDay({
    String? id,
    required this.weekday,
    required this.label,
    required this.exercises,
  }) : id = id ?? const Uuid().v4() {
    if (weekday < 1 || weekday > 7)
      throw const FormatException('Invalid weekday.');
  }
  final String id, label;
  final int weekday; // ISO Monday=1 ... Sunday=7
  final List<PlannedExercise> exercises;
  Map<String, Object?> toJson() => {
    'id': id,
    'weekday': weekday,
    'label': label,
    'exercises': exercises.map((e) => e.toJson()).toList(),
  };
  factory WorkoutPlanDay.fromJson(Map<String, Object?> json) => WorkoutPlanDay(
    id: json['id'] as String,
    weekday: json['weekday'] as int,
    label: json['label'] as String,
    exercises: (json['exercises'] as List)
        .map(
          (v) => PlannedExercise.fromJson(Map<String, Object?>.from(v as Map)),
        )
        .toList(),
  );
}

class WorkoutPlan {
  WorkoutPlan({
    String? id,
    required this.name,
    required this.days,
    this.builtIn = false,
  }) : id = id ?? const Uuid().v4();
  final String id, name;
  final List<WorkoutPlanDay> days;
  final bool builtIn;
  WorkoutPlan duplicate({String? name}) => WorkoutPlan(
    name: name ?? '${this.name} copy',
    days: days
        .map(
          (day) => WorkoutPlanDay(
            weekday: day.weekday,
            label: day.label,
            exercises: day.exercises
                .map(
                  (item) => PlannedExercise(
                    exercise: item.exercise,
                    targetSets: item.targetSets,
                    targetReps: item.targetReps,
                    suggestedWeightKg: item.suggestedWeightKg,
                    restSeconds: item.restSeconds,
                  ),
                )
                .toList(),
          ),
        )
        .toList(),
  );
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'days': days.map((d) => d.toJson()).toList(),
    'builtIn': builtIn,
  };
  factory WorkoutPlan.fromJson(Map<String, Object?> json) => WorkoutPlan(
    id: json['id'] as String,
    name: json['name'] as String,
    days: (json['days'] as List)
        .map(
          (v) => WorkoutPlanDay.fromJson(Map<String, Object?>.from(v as Map)),
        )
        .toList(),
    builtIn: json['builtIn'] as bool? ?? false,
  );
}

class WorkoutSet {
  WorkoutSet({
    String? id,
    this.reps = 0,
    this.weightKg = 0,
    this.durationSeconds = 0,
    this.completed = false,
    this.note = '',
    this.restSeconds = 90,
  }) : id = id ?? const Uuid().v4() {
    if (reps < 0 ||
        reps > 1000 ||
        !weightKg.isFinite ||
        weightKg < 0 ||
        durationSeconds < 0 ||
        durationSeconds > 86400 ||
        restSeconds < 0 ||
        restSeconds > 3600) {
      throw const FormatException('Invalid workout set.');
    }
  }
  final String id;
  int reps, durationSeconds, restSeconds;
  double weightKg;
  bool completed;
  String note;
  double get volumeKg =>
      completed && reps > 0 && weightKg > 0 ? reps * weightKg : 0;
  double? get estimatedOneRepMaxKg =>
      completed && reps >= 1 && reps <= 10 && weightKg > 0
      ? weightKg * (1 + reps / 30)
      : null;
  Map<String, Object?> toJson() => {
    'id': id,
    'reps': reps,
    'weightKg': weightKg,
    'durationSeconds': durationSeconds,
    'completed': completed,
    'note': note,
    'restSeconds': restSeconds,
  };
  factory WorkoutSet.fromJson(Map<String, Object?> json) => WorkoutSet(
    id: json['id'] as String,
    reps: json['reps'] as int,
    weightKg: (json['weightKg'] as num).toDouble(),
    durationSeconds: json['durationSeconds'] as int,
    completed: json['completed'] as bool,
    note: json['note'] as String? ?? '',
    restSeconds: json['restSeconds'] as int? ?? 90,
  );
}

class SessionExercise {
  SessionExercise({
    String? id,
    required this.planned,
    List<WorkoutSet>? sets,
    this.skipped = false,
  }) : id = id ?? const Uuid().v4(),
       sets = sets ?? [];
  final String id;
  final PlannedExercise planned;
  final List<WorkoutSet> sets;
  bool skipped;
  int get completedSets => skipped ? 0 : sets.where((s) => s.completed).length;
  bool get done =>
      skipped || (sets.isNotEmpty && sets.every((s) => s.completed));
  double get volumeKg =>
      skipped ? 0 : sets.fold(0, (sum, set) => sum + set.volumeKg);
  Map<String, Object?> toJson() => {
    'id': id,
    'planned': planned.toJson(),
    'sets': sets.map((s) => s.toJson()).toList(),
    'skipped': skipped,
  };
  factory SessionExercise.fromJson(Map<String, Object?> json) =>
      SessionExercise(
        id: json['id'] as String,
        planned: PlannedExercise.fromJson(
          Map<String, Object?>.from(json['planned'] as Map),
        ),
        sets: (json['sets'] as List)
            .map(
              (v) => WorkoutSet.fromJson(Map<String, Object?>.from(v as Map)),
            )
            .toList(),
        skipped: json['skipped'] as bool? ?? false,
      );
}

class RestClock {
  RestClock({required this.remainingMs, this.startedAt, required this.totalMs});
  int remainingMs, totalMs;
  DateTime? startedAt;
  bool get running => startedAt != null;
  int remainingAt(DateTime now) => startedAt == null
      ? remainingMs
      : (remainingMs - now.toUtc().difference(startedAt!).inMilliseconds).clamp(
          0,
          totalMs,
        );
  void pause(DateTime now) {
    remainingMs = remainingAt(now);
    startedAt = null;
  }

  void resume(DateTime now) {
    if (remainingMs > 0) startedAt = now.toUtc();
  }

  Map<String, Object?> toJson() => {
    'remainingMs': remainingMs,
    'totalMs': totalMs,
    'startedAt': startedAt?.toIso8601String(),
  };
  factory RestClock.fromJson(Map<String, Object?> json) => RestClock(
    remainingMs: json['remainingMs'] as int,
    totalMs: json['totalMs'] as int,
    startedAt: json['startedAt'] == null
        ? null
        : DateTime.parse(json['startedAt'] as String).toUtc(),
  );
}

class WorkoutSession {
  WorkoutSession({
    required this.id,
    required this.name,
    required this.startedAt,
    required this.localDate,
    required this.startOffsetMinutes,
    required this.status,
    required this.exercises,
    this.planId,
    this.endedAt,
    this.accumulated = Duration.zero,
    this.resumedAt,
    this.notes = '',
    this.rest,
  });
  factory WorkoutSession.begin(
    String name,
    List<PlannedExercise> items,
    DateTime now, {
    String? planId,
  }) => WorkoutSession(
    id: const Uuid().v4(),
    name: name,
    startedAt: now.toUtc(),
    localDate: workoutDay(now.toLocal()),
    startOffsetMinutes: now.timeZoneOffset.inMinutes,
    status: WorkoutStatus.recording,
    planId: planId,
    resumedAt: now.toUtc(),
    exercises: items
        .map(
          (item) => SessionExercise(
            planned: item,
            sets: List.generate(
              item.targetSets,
              (_) => WorkoutSet(
                reps: item.targetReps,
                weightKg: item.suggestedWeightKg ?? 0,
                restSeconds: item.restSeconds,
              ),
            ),
          ),
        )
        .toList(),
  );
  final String id, name, localDate;
  final String? planId;
  final DateTime startedAt;
  final int startOffsetMinutes;
  DateTime? endedAt, resumedAt;
  WorkoutStatus status;
  Duration accumulated;
  String notes;
  RestClock? rest;
  final List<SessionExercise> exercises;
  Duration durationAt(DateTime now) {
    if (status != WorkoutStatus.recording || resumedAt == null)
      return accumulated;
    final elapsed = now.toUtc().difference(resumedAt!);
    return accumulated + (elapsed.isNegative ? Duration.zero : elapsed);
  }

  void pause(DateTime now) {
    if (status != WorkoutStatus.recording) return;
    accumulated = durationAt(now);
    resumedAt = null;
    status = WorkoutStatus.paused;
    rest?.pause(now);
  }

  void resume(DateTime now) {
    if (status != WorkoutStatus.paused) return;
    resumedAt = now.toUtc();
    status = WorkoutStatus.recording;
  }

  void finish(DateTime now) {
    pause(now);
    rest = null;
    status = WorkoutStatus.finished;
    endedAt = now.toUtc();
  }

  int get completedSets => exercises.fold(0, (sum, e) => sum + e.completedSets);
  int get remainingExercises => exercises.where((e) => !e.done).length;
  double get volumeKg => exercises.fold(0, (sum, e) => sum + e.volumeKg);
  WorkoutSession clone() => WorkoutSession.fromJson(toJson());
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'planId': planId,
    'startedAt': startedAt.toIso8601String(),
    'localDate': localDate,
    'startOffsetMinutes': startOffsetMinutes,
    'endedAt': endedAt?.toIso8601String(),
    'status': status.name,
    'accumulatedMs': accumulated.inMilliseconds,
    'resumedAt': resumedAt?.toIso8601String(),
    'notes': notes,
    'rest': rest?.toJson(),
    'exercises': exercises.map((e) => e.toJson()).toList(),
  };
  factory WorkoutSession.fromJson(Map<String, Object?> json) => WorkoutSession(
    id: json['id'] as String,
    name: json['name'] as String,
    planId: json['planId'] as String?,
    startedAt: DateTime.parse(json['startedAt'] as String).toUtc(),
    localDate: json['localDate'] as String,
    startOffsetMinutes: json['startOffsetMinutes'] as int,
    endedAt: json['endedAt'] == null
        ? null
        : DateTime.parse(json['endedAt'] as String).toUtc(),
    status: WorkoutStatus.values.byName(json['status'] as String),
    accumulated: Duration(milliseconds: json['accumulatedMs'] as int),
    resumedAt: json['resumedAt'] == null
        ? null
        : DateTime.parse(json['resumedAt'] as String).toUtc(),
    notes: json['notes'] as String? ?? '',
    rest: json['rest'] == null
        ? null
        : RestClock.fromJson(Map<String, Object?>.from(json['rest'] as Map)),
    exercises: (json['exercises'] as List)
        .map(
          (v) => SessionExercise.fromJson(Map<String, Object?>.from(v as Map)),
        )
        .toList(),
  );
}
