import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proto/features/activity/data/activity_controller.dart';
import 'package:proto/features/activity/data/activity_sources.dart';
import 'package:proto/features/activity/data/activity_store.dart';
import 'package:proto/features/activity/data/health_source_native.dart';
import 'package:proto/features/activity/domain/activity_models.dart';
import 'package:proto/features/activity/presentation/activity_screen.dart';
import 'package:proto/features/health/domain/health_dashboard_data.dart';
import 'package:proto/features/nutrition/data/food_provider.dart';
import 'package:proto/features/nutrition/data/nutrition_controller.dart';
import 'package:proto/features/nutrition/data/nutrition_store.dart';
import 'package:proto/features/nutrition/domain/nutrition_models.dart';
import 'package:proto/features/workouts/data/workout_controller.dart';
import 'package:proto/features/workouts/data/workout_store.dart';
import 'package:sembast/sembast_memory.dart';

class _StepHealth implements HealthStepSource {
  int steps = 8420;
  bool? lastRequestAccess;
  @override
  Future<HealthReadResult> readWeek({
    required bool requestAccess,
    DateTime? now,
  }) async {
    lastRequestAccess = requestAccess;
    return HealthReadResult(
      SourceAvailability.ready,
      days: [
        StepDay(
          localDate: localDay(now!.toLocal()),
          steps: steps,
          source: StepSource.deviceSensor,
          readAt: now.toUtc(),
        ),
      ],
    );
  }
}

class _NoGps implements GpsSource {
  @override
  Future<SourceAvailability> requestAccess() async =>
      SourceAvailability.unavailable;
  @override
  Stream<RoutePoint> track(ActivityKind kind) =>
      const Stream<RoutePoint>.empty();
}

class _NoFood implements FoodProvider {
  @override
  Future<Food?> barcode(String code) async => null;
  @override
  Future<List<Food>> search(String query) async => [];
}

void main() {
  test(
    'seven local day windows are contiguous across month and year boundaries',
    () {
      final now = DateTime(2027, 1, 2, 13, 45);
      final windows = stepReadWindows(now);
      expect(windows, hasLength(7));
      expect(windows.first.localDate, '2026-12-27');
      expect(windows.last.localDate, '2027-01-02');
      expect(windows.last.start, DateTime(2027, 1, 2));
      expect(windows.last.end, now);
      for (var index = 0; index < windows.length - 1; index++) {
        expect(windows[index].end, windows[index + 1].start);
        expect(windows[index].start.isBefore(windows[index].end), isTrue);
      }
    },
  );

  test('UTC input is converted to device-local calendar windows', () {
    final instant = DateTime.utc(2026, 12, 31, 23, 30);
    final windows = stepReadWindows(instant);
    final local = instant.toLocal();
    expect(
      windows.last.localDate,
      '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}',
    );
    expect(windows.last.start, DateTime(local.year, local.month, local.day));
    expect(windows.last.end, local);
  });

  testWidgets(
    'opening Activity refreshes granted steps and button refreshes again',
    (tester) async {
      final now = DateTime.now();
      final health = _StepHealth();
      final store = SembastActivityStore(
        await newDatabaseFactoryMemory().openDatabase('screen-refresh'),
      );
      final controller = ActivityController(
        openStore: () async => store,
        health: health,
        gps: _NoGps(),
        clock: () => now,
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(home: ActivityScreen(controller: controller)),
      );
      await tester.pumpAndSettle();
      expect(health.lastRequestAccess, isFalse);
      expect(controller.summaryFor(now).steps, 8420);
      health.steps = 9000;
      final button = find.text('Start / refresh device steps');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(health.lastRequestAccess, isTrue);
      expect(controller.summaryFor(now).steps, 9000);
    },
  );

  test(
    'dashboard reflects refreshed steps without adding GPS metrics',
    () async {
      final now = DateTime(2026, 12, 14, 10);
      final factory = newDatabaseFactoryMemory();
      final health = _StepHealth();
      final activity = ActivityController(
        openStore: () async => SembastActivityStore(
          await factory.openDatabase('dashboard-step-activity'),
        ),
        health: health,
        gps: _NoGps(),
        clock: () => now,
      );
      final nutrition = NutritionController(
        openStore: () async => SembastNutritionStore(
          await factory.openDatabase('dashboard-step-nutrition'),
        ),
        provider: _NoFood(),
      );
      final workouts = WorkoutController(
        openStore: () async => SembastWorkoutStore(
          await factory.openDatabase('dashboard-step-workouts'),
        ),
        clock: () => now,
      );
      final dashboard = HealthDashboardData(
        activity: activity,
        nutrition: nutrition,
        workouts: workouts,
      );
      await Future.wait([activity.load(), nutrition.load(), workouts.load()]);
      expect(dashboard.day(now).activity.steps, isNull);
      await activity.refreshSteps(requestAccess: false);
      expect(dashboard.day(now).activity.steps, 8420);
      expect(dashboard.day(now).activity.stepSource, StepSource.deviceSensor);
      expect(dashboard.day(now).gpsSessions, isEmpty);
      health.steps = 9000;
      await activity.refreshSteps(requestAccess: false);
      expect(dashboard.day(now).activity.steps, 9000);
      activity.dispose();
      nutrition.dispose();
      workouts.dispose();
    },
  );
}
