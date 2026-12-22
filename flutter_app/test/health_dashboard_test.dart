import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proto/app/proto_app.dart';
import 'package:proto/features/activity/data/activity_controller.dart';
import 'package:proto/features/activity/data/activity_sources.dart';
import 'package:proto/features/activity/data/activity_store.dart';
import 'package:proto/features/activity/presentation/activity_screen.dart';
import 'package:proto/features/activity/domain/activity_models.dart';
import 'package:proto/features/health/domain/health_dashboard_data.dart';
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

class _Health implements HealthStepSource {
  @override
  Future<HealthReadResult> readWeek({
    required bool requestAccess,
    DateTime? now,
  }) async => const HealthReadResult(SourceAvailability.unavailable);
}

class _Gps implements GpsSource {
  @override
  Future<SourceAvailability> requestAccess() async =>
      SourceAvailability.unavailable;
  @override
  Stream<RoutePoint> track(ActivityKind kind) =>
      const Stream<RoutePoint>.empty();
}

class _Food implements FoodProvider {
  @override
  Future<Food?> barcode(String code) async => null;
  @override
  Future<List<Food>> search(String query) async => [];
}

class _Fixture {
  _Fixture(
    this.activity,
    this.nutrition,
    this.workouts,
    this.activityStore,
    this.now,
  );
  final ActivityController activity;
  final NutritionController nutrition;
  final WorkoutController workouts;
  final SembastActivityStore activityStore;
  final DateTime now;
  HealthDashboardData get data => HealthDashboardData(
    activity: activity,
    nutrition: nutrition,
    workouts: workouts,
  );
  Future<void> load() async =>
      Future.wait([activity.load(), nutrition.load(), workouts.load()]);
  void dispose() {
    activity.dispose();
    nutrition.dispose();
    workouts.dispose();
  }
}

var _fixtureSequence = 0;
Future<_Fixture> _fixture() async {
  final sequence = _fixtureSequence++;
  // Weekly targets apply to the current week; keep this fixture in that week.
  final today = DateTime.now();
  final now = DateTime(today.year, today.month, today.day, 10);
  final activityStore = SembastActivityStore(
    await newDatabaseFactoryMemory().openDatabase('health-a-$sequence'),
  );
  final nutritionStore = SembastNutritionStore(
    await newDatabaseFactoryMemory().openDatabase('health-n-$sequence'),
  );
  final workoutStore = SembastWorkoutStore(
    await newDatabaseFactoryMemory().openDatabase('health-w-$sequence'),
  );
  return _Fixture(
    ActivityController(
      openStore: () async => activityStore,
      health: _Health(),
      gps: _Gps(),
      clock: () => now,
    ),
    NutritionController(
      openStore: () async => nutritionStore,
      provider: _Food(),
    ),
    WorkoutController(openStore: () async => workoutStore, clock: () => now),
    activityStore,
    now,
  );
}

void main() {
  test(
    'missing sources stay unavailable and do not produce insights',
    () async {
      final f = await _fixture();
      await f.load();
      final day = f.data.day(f.now);
      expect(day.activity.steps, isNull);
      expect(day.nutrients, isNull);
      expect(day.waterMl, isNull);
      expect(day.stepProgress, isNull);
      expect(day.calorieProgress, isNull);
      expect(day.completedWorkoutCount, 0);
      expect(day.stepGoalIsUserDefined, isFalse);
      expect(f.data.insights(day), isEmpty);
      expect(f.data.trendThrough(f.now, 7), hasLength(7));
      expect(f.data.trendThrough(f.now, 7).first.activity.steps, isNull);
      f.dispose();
    },
  );

  test(
    'aggregates attributed steps, meals, GPS, workouts and user goals',
    () async {
      final f = await _fixture();
      final key = nutritionDay(f.now);
      await f.activityStore.saveStepDay(
        StepDay(
          localDate: key,
          steps: 9000,
          source: StepSource.healthConnect,
          readAt: f.now,
        ),
      );
      final route = ActivitySession.begin(ActivityKind.walking, f.now)
        ..distanceMeters = 1200
        ..accumulated = const Duration(minutes: 20)
        ..status = ActivityStatus.finished;
      await f.activityStore.saveSession(route);
      await f.load();
      await f.activity.setGoal(8000);
      await f.nutrition.putGoals(
        key,
        const NutritionGoals(kcal: 2000, protein: 100, waterMl: 2000),
      );
      final food = Food(
        id: 'oats',
        name: 'Oats',
        source: 'Manual',
        quality: NutritionQuality.userEntered,
        basis: FoodBasis.grams,
        per100: const Nutrients(kcal: 300, protein: 20, carbs: 50, fat: 5),
      );
      final meal = MealEntry(
        localDate: key,
        meal: MealKind.breakfast,
        items: [MealItem(food: food, quantity: 100)],
      );
      await f.nutrition.putMeal(meal);
      final water = WaterEntry(localDate: key, millilitres: 500);
      await f.nutrition.putWater(water);
      final exercise = Exercise(
        id: 'press',
        name: 'Press',
        primary: MuscleGroup.chest,
        equipment: Equipment.dumbbell,
        type: ExerciseType.strength,
        instructions: 'Press upward.',
      );
      final plan = WorkoutPlan(
        name: 'Push',
        days: [
          WorkoutPlanDay(
            weekday: f.now.weekday,
            label: 'Push day',
            exercises: [
              PlannedExercise(
                exercise: exercise,
                targetSets: 1,
                targetReps: 10,
              ),
            ],
          ),
        ],
      );
      await f.workouts.putPlan(plan);
      await f.workouts.setWeeklyTarget(3);
      await f.workouts.startPlan(plan, plan.days.single);
      expect(f.data.day(f.now).completedWorkoutCount, 0);
      final active = f.workouts.active!;
      await f.workouts.updateSet(
        active.exercises.single.id,
        active.exercises.single.sets.single.id,
        reps: 10,
        weightKg: 40,
        durationSeconds: 0,
        restSeconds: 0,
        note: '',
        completed: true,
      );
      await f.workouts.finish();
      final day = f.data.day(f.now);
      expect(day.activity.steps, 9000);
      expect(day.activity.stepSource, StepSource.healthConnect);
      expect(day.stepProgress, 1);
      expect(day.stepGoalIsUserDefined, isTrue);
      expect(day.distanceFor(ActivityKind.walking), 1200);
      expect(day.nutrients?.kcal, 300);
      expect(day.nutrients?.protein, 20);
      expect(day.waterMl, 500);
      expect(day.completedWorkoutCount, 1);
      expect(day.trainingVolumeKg, 400);
      expect(day.weeklyWorkoutCount, 1);
      expect(day.weeklyWorkoutTarget, 3);
      expect(day.scheduledWorkoutCompleted, isTrue);
      expect(
        f.data.insights(day).map((i) => i.text),
        containsAll([
          contains('step goal'),
          contains('protein'),
          contains('water'),
          contains('1 workout'),
        ]),
      );
      expect(f.data.trendThrough(f.now, 7).last.nutrients?.kcal, 300);
      await f.nutrition.putMeal(
        MealEntry(
          id: meal.id,
          localDate: key,
          meal: MealKind.breakfast,
          items: [MealItem(food: food, quantity: 200)],
          createdAt: meal.createdAt,
        ),
      );
      expect(f.data.day(f.now).nutrients?.kcal, 600);
      await f.workouts.setWeeklyTarget(2);
      expect(f.data.day(f.now).weeklyWorkoutTarget, 2);
      await f.nutrition.deleteMeal(meal.id);
      await f.nutrition.deleteWater(water.id);
      await f.workouts.deleteFinished(f.workouts.history.single.id);
      final after = f.data.day(f.now);
      expect(after.nutrients, isNull);
      expect(after.waterMl, isNull);
      expect(after.completedWorkoutCount, 0);
      expect(after.scheduledWorkoutCompleted, isFalse);
      expect(
        f.data.insights(after).map((i) => i.text),
        isNot(contains(contains('protein'))),
      );
      await f.workouts.startEmpty();
      await f.workouts.finish();
      expect(f.data.day(f.now).completedWorkoutCount, 1);
      expect(f.data.day(f.now).scheduledWorkoutCompleted, isFalse);
      f.dispose();
    },
  );

  testWidgets('dashboard shows empty states and navigates dates and ranges', (
    tester,
  ) async {
    final f = await _fixture();
    addTearDown(f.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        home: HealthDashboardScreen(
          activity: f.activity,
          nutrition: f.nutrition,
          workouts: f.workouts,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Health dashboard'), findsOneWidget);
    expect(find.text('Unavailable'), findsWidgets);
    await tester.tap(find.byTooltip('Previous day'));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsNothing);
    await tester.scrollUntilVisible(find.text('14 days'), 250);
    await tester.ensureVisible(find.text('14 days'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('14 days'));
    await tester.pumpAndSettle();
    expect(find.text('14 days'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('guest reaches Health from Proto Home', (tester) async {
    final f = await _fixture();
    addTearDown(f.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ProtoApp(
        activityController: f.activity,
        nutritionController: f.nutrition,
        workoutController: f.workouts,
      ),
    );
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Explore as guest'));
    await tester.tap(find.text('Explore as guest'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('home-quick-health')));
    await tester.tap(find.byKey(const ValueKey('home-quick-health')));
    await tester.pumpAndSettle();
    expect(find.byType(HealthDashboardScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('four fitness overviews fit narrow phones and desktop widths', (
    tester,
  ) async {
    final f = await _fixture();
    addTearDown(f.dispose);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final size in [
      const Size(320, 640),
      const Size(360, 800),
      const Size(390, 844),
      const Size(412, 915),
      const Size(430, 932),
      const Size(1440, 900),
    ]) {
      tester.view.physicalSize = size;
      for (final screen in <Widget>[
        ActivityScreen(controller: f.activity),
        NutritionScreen(controller: f.nutrition),
        WorkoutScreen(controller: f.workouts),
        HealthDashboardScreen(
          activity: f.activity,
          nutrition: f.nutrition,
          workouts: f.workouts,
        ),
      ]) {
        await tester.pumpWidget(MaterialApp(home: screen));
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: '${screen.runtimeType} at ${size.width} px',
        );
      }
    }
  });

  testWidgets('dashboard quick actions open the existing fitness routes', (
    tester,
  ) async {
    final f = await _fixture();
    addTearDown(f.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        home: HealthDashboardScreen(
          activity: f.activity,
          nutrition: f.nutrition,
          workouts: f.workouts,
        ),
        routes: {
          '/activity': (_) => ActivityScreen(controller: f.activity),
          '/nutrition': (_) => NutritionScreen(controller: f.nutrition),
          '/workouts': (_) => WorkoutScreen(controller: f.workouts),
        },
      ),
    );
    await tester.pumpAndSettle();
    for (final (label, screen) in [
      ('Record activity', ActivityScreen),
      ('Log food', NutritionScreen),
      ('Log water', NutritionScreen),
      ('Start workout', WorkoutScreen),
    ]) {
      await tester.scrollUntilVisible(find.text(label), 250);
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.byType(screen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });
}
