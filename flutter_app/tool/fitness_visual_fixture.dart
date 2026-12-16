// Development-only entry point for populated fitness screen screenshots.
// Run with: flutter build web -t tool/fitness_visual_fixture.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:proto/core/theme/proto_theme.dart';
import 'package:proto/features/activity/data/activity_controller.dart';
import 'package:proto/features/activity/data/activity_sources.dart';
import 'package:proto/features/activity/data/activity_store.dart';
import 'package:proto/features/activity/domain/activity_models.dart';
import 'package:proto/features/activity/presentation/activity_screen.dart';
import 'package:proto/features/health/presentation/health_dashboard_screen.dart';
import 'package:proto/features/nutrition/data/food_provider.dart';
import 'package:proto/features/nutrition/data/nutrition_controller.dart';
import 'package:proto/features/nutrition/data/nutrition_store.dart';
import 'package:proto/features/nutrition/domain/nutrition_models.dart';
import 'package:proto/features/nutrition/presentation/nutrition_screen.dart';
import 'package:proto/features/workouts/data/workout_controller.dart';
import 'package:proto/features/workouts/data/workout_store.dart';
import 'package:proto/features/workouts/domain/workout_models.dart';
import 'package:proto/features/workouts/presentation/workout_screen.dart';
import 'package:sembast/sembast_memory.dart';

class _HealthSource implements HealthStepSource {
  _HealthSource(this.days, this.connected);
  final List<StepDay> days;
  final bool connected;
  @override
  Future<HealthReadResult> readWeek({
    required bool requestAccess,
    DateTime? now,
  }) async => connected
      ? HealthReadResult(SourceAvailability.ready, days: days)
      : const HealthReadResult(
          SourceAvailability.unavailable,
          message: 'Health source disconnected.',
        );
}

class _GpsSource implements GpsSource {
  final StreamController<RoutePoint> points =
      StreamController<RoutePoint>.broadcast();
  @override
  Future<SourceAvailability> requestAccess() async => SourceAvailability.ready;
  @override
  Stream<RoutePoint> track(ActivityKind kind) => points.stream;
}

class _FoodSource implements FoodProvider {
  @override
  Future<Food?> barcode(String code) async => null;
  @override
  Future<List<Food>> search(String query) async => [];
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.now();
  final query = Uri.base.queryParameters;
  final connected = query['source'] != 'disconnected';
  final activeGps = query['activity'] == 'active';
  final today = localDay(now);

  final activityStore = SembastActivityStore(
    await newDatabaseFactoryMemory().openDatabase('visual-activity'),
  );
  final nutritionStore = SembastNutritionStore(
    await newDatabaseFactoryMemory().openDatabase('visual-nutrition'),
  );
  final workoutStore = SembastWorkoutStore(
    await newDatabaseFactoryMemory().openDatabase('visual-workouts'),
  );

  final stepDays = <StepDay>[];
  final counts = [5800, 7200, 6350, 9100, 7650, 10420, 8420];
  for (var i = 0; i < 7; i++) {
    final date = DateTime(now.year, now.month, now.day - (6 - i));
    final day = StepDay(
      localDate: localDay(date),
      steps: counts[i],
      source: StepSource.healthConnect,
      readAt: date.add(const Duration(hours: 18)),
    );
    stepDays.add(day);
    await activityStore.saveStepDay(day);
  }
  await activityStore.saveGoal(today, 10000);
  for (final (kind, daysAgo, metres, minutes) in [
    (ActivityKind.walking, 0, 2800.0, 34),
    (ActivityKind.running, 0, 5210.0, 29),
    (ActivityKind.walking, 2, 3400.0, 42),
  ]) {
    final start = DateTime(now.year, now.month, now.day - daysAgo, 7);
    final session = ActivitySession.begin(kind, start)
      ..distanceMeters = metres
      ..accumulated = Duration(minutes: minutes)
      ..resumedAt = null
      ..status = ActivityStatus.finished
      ..endedAt = start.add(Duration(minutes: minutes)).toUtc();
    await activityStore.saveSession(session);
  }

  await nutritionStore.putGoals(
    today,
    const NutritionGoals(
      kcal: 2400,
      protein: 150,
      carbs: 250,
      fat: 70,
      fibre: 35,
      waterMl: 3000,
    ),
  );
  final meals = [
    (MealKind.breakfast, 'Protein oats', 420.0, 25.0, 50.0, 15.0, 8.0),
    (MealKind.lunch, 'Chicken rice bowl', 620.0, 45.0, 55.0, 22.0, 10.0),
    (MealKind.snacks, 'Whey shake', 240.0, 30.0, 18.0, 5.0, 2.0),
    (MealKind.dinner, 'Salmon and greens', 400.0, 12.0, 45.0, 16.0, 12.0),
  ];
  for (var i = 0; i < meals.length; i++) {
    final (kind, name, kcal, protein, carbs, fat, fibre) = meals[i];
    final food = Food(
      id: 'fixture-food-$i',
      name: name,
      source: 'Visual fixture',
      quality: NutritionQuality.userEntered,
      basis: FoodBasis.grams,
      per100: Nutrients(
        kcal: kcal,
        protein: protein,
        carbs: carbs,
        fat: fat,
        fibre: fibre,
      ),
    );
    await nutritionStore.putMeal(
      MealEntry(
        localDate: today,
        meal: kind,
        items: [MealItem(food: food, quantity: 100)],
      ),
    );
  }
  await nutritionStore.putWater(WaterEntry(localDate: today, millilitres: 750));
  await nutritionStore.putWater(WaterEntry(localDate: today, millilitres: 750));

  final planExercises =
      [
        ('Bench Press', MuscleGroup.chest, Equipment.barbell, 4, 8, 60.0),
        (
          'Incline Dumbbell Press',
          MuscleGroup.chest,
          Equipment.dumbbell,
          4,
          10,
          24.0,
        ),
        (
          'Shoulder Press',
          MuscleGroup.shoulders,
          Equipment.dumbbell,
          3,
          10,
          20.0,
        ),
        (
          'Lateral Raises',
          MuscleGroup.shoulders,
          Equipment.dumbbell,
          3,
          12,
          8.0,
        ),
      ].asMap().entries.map((entry) {
        final (name, muscle, equipment, sets, reps, weight) = entry.value;
        return PlannedExercise(
          id: 'fixture-plan-exercise-${entry.key}',
          exercise: Exercise(
            id: 'fixture-exercise-${entry.key}',
            name: name,
            primary: muscle,
            equipment: equipment,
            type: ExerciseType.strength,
            instructions: 'Controlled movement.',
          ),
          targetSets: sets,
          targetReps: reps,
          suggestedWeightKg: weight,
        );
      }).toList();
  final plan = WorkoutPlan(
    name: 'Push Day',
    days: [
      WorkoutPlanDay(
        weekday: now.weekday,
        label: 'Chest · Shoulders · Triceps',
        exercises: planExercises,
      ),
    ],
  );
  await workoutStore.putPlan(plan);
  await workoutStore.putWeeklyTarget(4);
  for (final daysAgo in [21, 14, 7, 3, 1, 0]) {
    final start = DateTime(now.year, now.month, now.day - daysAgo, 8);
    final session = WorkoutSession.begin(
      'Push Day',
      planExercises,
      start,
      planId: plan.id,
    );
    for (final exercise in session.exercises) {
      for (final set in exercise.sets) {
        set.completed = true;
      }
    }
    session.finish(start.add(const Duration(minutes: 45)));
    await workoutStore.putSession(session);
  }

  final activity = ActivityController(
    openStore: () async => activityStore,
    health: _HealthSource(stepDays, connected),
    gps: _GpsSource(),
    clock: () => now,
  );
  final nutrition = NutritionController(
    openStore: () async => nutritionStore,
    provider: _FoodSource(),
  );
  final workouts = WorkoutController(
    openStore: () async => workoutStore,
    clock: () => now,
  );
  await Future.wait([activity.load(), nutrition.load(), workouts.load()]);
  await activity.refreshSteps(requestAccess: false);
  if (activeGps) await activity.start(ActivityKind.running);
  if (query['workout'] == 'active') {
    await workouts.startPlan(plan, plan.days.single);
    final exercise = workouts.active!.exercises.first;
    final set = exercise.sets.first;
    await workouts.updateSet(
      exercise.id,
      set.id,
      reps: 8,
      weightKg: 60,
      durationSeconds: 0,
      restSeconds: 0,
      note: '',
      completed: true,
    );
  }

  final routes = <String, WidgetBuilder>{
    '/activity': (_) => ActivityScreen(controller: activity),
    '/nutrition': (_) => NutritionScreen(controller: nutrition),
    '/workouts': (_) => WorkoutScreen(
      controller: workouts,
      activity: activity,
      nutrition: nutrition,
    ),
    '/health': (_) => HealthDashboardScreen(
      activity: activity,
      nutrition: nutrition,
      workouts: workouts,
    ),
  };
  final screen = query['screen'] ?? 'activity';
  final home = switch (screen) {
    'nutrition' => NutritionScreen(controller: nutrition),
    'workouts' => WorkoutScreen(
      controller: workouts,
      activity: activity,
      nutrition: nutrition,
    ),
    'health' => HealthDashboardScreen(
      activity: activity,
      nutrition: nutrition,
      workouts: workouts,
    ),
    _ => ActivityScreen(controller: activity),
  };
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ProtoTheme.theme,
      home: home,
      routes: routes,
    ),
  );
}
