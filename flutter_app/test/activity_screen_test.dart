import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proto/app/proto_app.dart';
import 'package:proto/features/activity/data/activity_controller.dart';
import 'package:proto/features/activity/data/activity_sources.dart';
import 'package:proto/features/activity/data/activity_store.dart';
import 'package:proto/features/activity/domain/activity_models.dart';
import 'package:proto/features/activity/presentation/activity_screen.dart';
import 'package:proto/features/activity/presentation/live_activity_screen.dart';
import 'package:sembast/sembast_memory.dart';

class _NoHealth implements HealthStepSource {
  @override
  Future<HealthReadResult> readWeek({
    required bool requestAccess,
    DateTime? now,
  }) async => const HealthReadResult(
    SourceAvailability.unavailable,
    message: 'Health service is unavailable.',
  );
}

class _Gps implements GpsSource {
  final StreamController<RoutePoint> positions =
      StreamController<RoutePoint>.broadcast();
  @override
  Future<SourceAvailability> requestAccess() async => SourceAvailability.ready;
  @override
  Stream<RoutePoint> track(ActivityKind kind) => positions.stream;
}

class _StepHistoryStore implements ActivityStore {
  _StepHistoryStore(this.days);
  final List<StepDay> days;
  @override
  Future<List<ActivitySession>> loadSessions() async => [];
  @override
  Future<List<StepDay>> loadStepDays() async => days;
  @override
  Future<Map<String, int>> loadGoalHistory() async => {};
  @override
  Future<void> close() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('activity chart shows the seven most recent recorded days', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final now = DateTime.now();
    final counts = [5800, 7200, 6350, 9100, 7650, 10420, 8420];
    final store = _StepHistoryStore([
      for (var index = 0; index < counts.length; index++)
        StepDay(
          localDate: localDay(
            DateTime(now.year, now.month, now.day - (6 - index)),
          ),
          steps: counts[index],
          source: StepSource.healthConnect,
          readAt: now,
        ),
    ]);
    final controller = ActivityController(
      openStore: () async => store,
      health: _NoHealth(),
      gps: _Gps(),
      clock: () => now,
    );
    addTearDown(controller.dispose);
    for (final size in [
      const Size(360, 800),
      const Size(390, 844),
      const Size(412, 915),
      const Size(430, 932),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(home: ActivityScreen(controller: controller)),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('5800'), 250);
      expect(find.text('5800'), findsOneWidget);
      expect(find.text('7200'), findsOneWidget);
      expect(find.text('10420'), findsOneWidget);
      expect(find.textContaining('8420'), findsWidgets);
      expect(tester.takeException(), isNull, reason: '${size.width} px');
    }
  });

  testWidgets(
    'guest can open activity, record, pause, finish, and view details',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final db = await newDatabaseFactoryMemory().openDatabase(
        'activity-widget',
      );
      final gps = _Gps();
      final controller = ActivityController(
        openStore: () async => SembastActivityStore(db),
        health: _NoHealth(),
        gps: gps,
      );
      addTearDown(controller.dispose);
      addTearDown(gps.positions.close);
      await tester.pumpWidget(ProtoApp(activityController: controller));
      await tester.pump(const Duration(milliseconds: 1400));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Explore as guest'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Explore as guest'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('home-quick-activity')),
      );
      await tester.tap(find.byKey(const ValueKey('home-quick-activity')));
      await tester.pumpAndSettle();
      expect(find.byType(ActivityScreen), findsOneWidget);
      expect(find.textContaining('No health source'), findsOneWidget);
      expect(controller.sessions, isEmpty);
      expect(controller.canRecord, isTrue);
      final walkingButton = find.byKey(
        const ValueKey('activity-start-walking'),
      );
      await tester.scrollUntilVisible(walkingButton, 250);
      await tester.tap(walkingButton);
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(controller.active?.status, ActivityStatus.recording);
      expect(find.byType(LiveActivityScreen), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Pause'),
        250,
        scrollable: find.descendant(
          of: find.byType(LiveActivityScreen),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Pause'), findsOneWidget);
      await tester.tap(find.text('Pause'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      expect(find.text('Finish activity?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Finish'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(controller.active, isNull);
      expect(find.byType(ActivityDetailScreen), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Recorded route points: 0'),
        250,
        scrollable: find.descendant(
          of: find.byType(ActivityDetailScreen),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Recorded route points: 0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
