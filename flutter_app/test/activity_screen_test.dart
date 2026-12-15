import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proto/app/proto_app.dart';
import 'package:proto/features/activity/data/activity_controller.dart';
import 'package:proto/features/activity/data/activity_sources.dart';
import 'package:proto/features/activity/data/activity_store.dart';
import 'package:proto/features/activity/domain/activity_models.dart';
import 'package:proto/features/activity/presentation/activity_screen.dart';
import 'package:sembast/sembast_memory.dart';

class _NoHealth implements HealthStepSource {
  @override
  Future<HealthReadResult> readWeek({required bool requestAccess, DateTime? now}) async =>
      const HealthReadResult(SourceAvailability.unavailable,
        message: 'Health service is unavailable.');
}
class _Gps implements GpsSource {
  final StreamController<RoutePoint> positions = StreamController<RoutePoint>.broadcast();
  @override
  Future<SourceAvailability> requestAccess() async => SourceAvailability.ready;
  @override
  Stream<RoutePoint> track(ActivityKind kind) => positions.stream;
}

void main() {
  testWidgets('guest can open activity, record, pause, finish, and view details', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final db = await newDatabaseFactoryMemory().openDatabase('activity-widget');
    final gps = _Gps();
    final controller = ActivityController(
      openStore: () async => SembastActivityStore(db),
      health: _NoHealth(), gps: gps,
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
    await tester.ensureVisible(find.text('Activity • steps and GPS'));
    await tester.tap(find.text('Activity • steps and GPS'));
    await tester.pumpAndSettle();
    expect(find.byType(ActivityScreen), findsOneWidget);
    expect(find.textContaining('No health source'), findsOneWidget);
    expect(controller.sessions, isEmpty);
    expect(controller.canRecord, isTrue);
    final walkingButton = find.byKey(const ValueKey('activity-start-walking'));
    await tester.scrollUntilVisible(walkingButton, 250);
    await tester.tap(walkingButton);
    await tester.pumpAndSettle();
    expect(controller.active?.status, ActivityStatus.recording);
    await tester.ensureVisible(find.text('Pause'));
    expect(find.text('Pause'), findsOneWidget);
    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('Finish activity?'), findsOneWidget);
    await tester.tap(find.descendant(
      of: find.byType(AlertDialog), matching: find.text('Finish')));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(controller.active, isNull);
    expect(find.byType(ActivityDetailScreen), findsOneWidget);
    expect(find.text('Recorded route points: 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
