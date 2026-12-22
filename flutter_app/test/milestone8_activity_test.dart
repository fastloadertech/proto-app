import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proto/features/activity/data/activity_controller.dart';
import 'package:proto/features/activity/data/activity_sources.dart';
import 'package:proto/features/activity/data/activity_store.dart';
import 'package:proto/features/activity/domain/activity_models.dart';
import 'package:proto/features/activity/presentation/activity_share.dart';
import 'package:sembast/sembast_memory.dart';

class _NoSteps implements HealthStepSource {
  @override
  Future<HealthReadResult> readWeek({
    required bool requestAccess,
    DateTime? now,
  }) async => const HealthReadResult(SourceAvailability.unavailable);
}

class _Gps implements GpsSource {
  final points = StreamController<RoutePoint>.broadcast();
  @override
  Future<SourceAvailability> requestAccess() async => SourceAvailability.ready;
  @override
  Stream<RoutePoint> track(ActivityKind kind) => points.stream;
}

RoutePoint _point(
  double latitude,
  DateTime at, {
  double accuracy = 2,
  double? altitude,
  double? verticalAccuracy,
  int segment = 0,
}) => RoutePoint(
  latitude: latitude,
  longitude: 77,
  accuracyMeters: accuracy,
  recordedAt: at,
  altitudeMeters: altitude,
  verticalAccuracyMeters: verticalAccuracy,
  segment: segment,
);

ActivitySession _session(int count) {
  final at = DateTime.utc(2026, 12, 17, 6);
  final session = ActivitySession.begin(ActivityKind.running, at);
  for (var i = 0; i < count; i++) {
    session.addPoint(
      _point(12 + i * .00009, at.add(Duration(seconds: i * 5))),
      now: at.add(Duration(seconds: i * 5)),
    );
  }
  session.finish(at.add(Duration(seconds: count * 5)));
  return session;
}

void main() {
  test('moving time, total elapsed and pauses remain distinct', () {
    final at = DateTime.utc(2026, 12, 17, 6);
    final session = ActivitySession.begin(ActivityKind.walking, at);
    expect(session.addPoint(_point(12, at), now: at), isTrue);
    expect(
      session.addPoint(
        _point(12.00009, at.add(const Duration(seconds: 10))),
        now: at.add(const Duration(seconds: 10)),
      ),
      isTrue,
    );
    expect(session.movingDuration, const Duration(seconds: 10));
    session.pause(at.add(const Duration(seconds: 20)));
    session.resume(at.add(const Duration(minutes: 2)));
    session.finish(at.add(const Duration(minutes: 3)));
    expect(session.accumulated, const Duration(minutes: 1, seconds: 20));
    expect(
      session.elapsedAt(at.add(const Duration(minutes: 3))),
      const Duration(minutes: 3),
    );
    expect(
      session.pauseIntervals.single.endedAt.difference(
        session.pauseIntervals.single.startedAt,
      ),
      const Duration(minutes: 1, seconds: 40),
    );
    final restored = ActivitySession.fromJson(session.toJson());
    expect(restored.movingDuration, const Duration(seconds: 10));
    expect(restored.pauseIntervals, hasLength(1));
  });

  test(
    'GPS rejects noise and implausible points; reliable climb is optional',
    () {
      final at = DateTime.utc(2026, 12, 17, 6);
      final session = ActivitySession.begin(ActivityKind.walking, at);
      expect(
        session.addPoint(
          _point(12, at, altitude: 100, verticalAccuracy: 2),
          now: at,
        ),
        isTrue,
      );
      expect(
        session.addPoint(
          _point(12.00001, at.add(const Duration(seconds: 5)), accuracy: 5),
          now: at.add(const Duration(seconds: 5)),
        ),
        isFalse,
      );
      expect(
        session.addPoint(
          _point(12.01, at.add(const Duration(seconds: 6))),
          now: at.add(const Duration(seconds: 6)),
        ),
        isFalse,
      );
      expect(
        session.addPoint(
          _point(
            12.00009,
            at.add(const Duration(seconds: 10)),
            altitude: 107,
            verticalAccuracy: 2,
          ),
          now: at.add(const Duration(seconds: 10)),
        ),
        isTrue,
      );
      expect(session.elevationGainMeters, closeTo(7, .01));
      expect(
        session.addPoint(
          _point(
            12.00018,
            at.add(const Duration(seconds: 20)),
            altitude: 120,
            verticalAccuracy: 30,
          ),
          now: at.add(const Duration(seconds: 20)),
        ),
        isTrue,
      );
      expect(session.elevationGainMeters, closeTo(7, .01));
      expect(session.points, hasLength(3));
    },
  );

  test(
    'route points are incremental, ordered and deleted without changing steps',
    () async {
      final db = await newDatabaseFactoryMemory().openDatabase('m8-storage');
      final store = SembastActivityStore(db);
      final session = _session(8);
      for (var i = 0; i < session.points.length; i++) {
        final partial = ActivitySession.fromJson(session.toJson());
        partial.points.removeRange(i + 1, partial.points.length);
        await store.saveSession(partial, newPoint: partial.points.last);
      }
      await store.saveSession(session);
      await store.saveStepDay(
        StepDay(
          localDate: session.localDate,
          steps: 195,
          source: StepSource.deviceSensor,
          readAt: session.startedAt,
        ),
      );
      final loaded = (await store.loadSessions()).single;
      expect(loaded.points.length, session.points.length);
      expect(
        loaded.points.map((point) => point.recordedAt).toList(),
        orderedEquals(session.points.map((point) => point.recordedAt)),
      );
      await store.deleteSession(session.id);
      expect(await store.loadSessions(), isEmpty);
      expect((await store.loadStepDays()).single.steps, 195);
      await store.close();
    },
  );

  test('overlapping route writes keep distinct sequence numbers', () async {
    final db = await newDatabaseFactoryMemory().openDatabase('m8-overlap');
    final store = SembastActivityStore(db);
    final session = _session(3);
    await Future.wait([
      for (final point in session.points)
        store.saveSession(session, newPoint: point),
    ]);
    final restored = (await store.loadSessions()).single;
    expect(
      restored.points.map((point) => point.latitude),
      orderedEquals(session.points.map((point) => point.latitude)),
    );
    await store.close();
  });

  test('controller discards active and deletes completed activities', () async {
    final db = await newDatabaseFactoryMemory().openDatabase('m8-controller');
    final store = SembastActivityStore(db);
    final gps = _Gps();
    final at = DateTime.utc(2026, 12, 17, 6);
    final controller = ActivityController(
      openStore: () async => store,
      health: _NoSteps(),
      gps: gps,
      clock: () => at,
    );
    expect(await controller.start(ActivityKind.walking), isTrue);
    expect(await controller.discard(), isTrue);
    expect(controller.sessions, isEmpty);
    expect(await controller.start(ActivityKind.running), isTrue);
    final saved = await controller.finish();
    expect(saved, isNotNull);
    expect(await controller.deleteCompleted(saved!.id), isTrue);
    expect(await store.loadSessions(), isEmpty);
    controller.dispose();
    await gps.points.close();
  });

  test('current speed uses short accepted GPS intervals', () async {
    final db = await newDatabaseFactoryMemory().openDatabase('m8-speed');
    final store = SembastActivityStore(db);
    final gps = _Gps();
    var at = DateTime.utc(2026, 12, 17, 6);
    final controller = ActivityController(
      openStore: () async => store,
      health: _NoSteps(),
      gps: gps,
      clock: () => at,
    );
    expect(await controller.start(ActivityKind.running), isTrue);
    gps.points.add(_point(12, at));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    at = at.add(const Duration(seconds: 5));
    gps.points.add(_point(12.00009, at));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.currentSpeedKmPerHour, closeTo(7.2, 1));
    await controller.discard();
    controller.dispose();
    await gps.points.close();
  });

  test('sharing masks ends or hides route without changing private points', () {
    final session = _session(30);
    final original = session.points.toList();
    final masked = routeForSharing(session, const ShareOptions(hideEnds: true));
    expect(masked.length, lessThan(original.length));
    expect(masked.first.latitude, greaterThan(original.first.latitude));
    expect(masked.last.latitude, lessThan(original.last.latitude));
    expect(
      routeForSharing(session, const ShareOptions(showRoute: false)),
      isEmpty,
    );
    expect(session.points, orderedEquals(original));
  });

  testWidgets('all image formats render real route at target resolution', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final session = _session(30);
      for (final format in ShareFormat.values) {
        final options = ShareOptions(format: format);
        final bytes = await renderShareImage(session, options);
        expect(bytes, isNotEmpty);
        final codec = await ui.instantiateImageCodec(bytes);
        final image = (await codec.getNextFrame()).image;
        expect(image.width, format.pixels.width.toInt());
        expect(image.height, format.pixels.height.toInt());
        image.dispose();
        codec.dispose();
      }
      final visible = await renderShareImage(session, const ShareOptions());
      final differentRoute = ActivitySession.fromJson(session.toJson());
      final original = differentRoute.points[15];
      differentRoute.points[15] = RoutePoint(
        latitude: original.latitude,
        longitude: original.longitude + .0006,
        accuracyMeters: original.accuracyMeters,
        recordedAt: original.recordedAt,
      );
      final changedRoute = await renderShareImage(
        differentRoute,
        const ShareOptions(),
      );
      final hidden = await renderShareImage(
        session,
        const ShareOptions(showRoute: false),
      );
      final trimmed = await renderShareImage(
        session,
        const ShareOptions(hideEnds: true),
      );
      final withoutCalories = await renderShareImage(
        session,
        const ShareOptions(showCalories: false),
      );
      expect(visible, isNot(orderedEquals(changedRoute)));
      expect(visible, isNot(orderedEquals(hidden)));
      expect(visible, isNot(orderedEquals(trimmed)));
      expect(visible, isNot(orderedEquals(withoutCalories)));
    });
  });

  testWidgets('share preview switches format and route privacy before export', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(home: ActivityShareScreen(session: _session(12))),
    );
    expect(find.text('Share Activity'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Square 1:1'), 250);
    await tester.ensureVisible(find.text('Square 1:1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Square 1:1'));
    await tester.pump();
    expect(
      tester
          .widget<ChoiceChip>(
            find.ancestor(
              of: find.text('Square 1:1'),
              matching: find.byType(ChoiceChip),
            ),
          )
          .selected,
      isTrue,
    );
    final routeSwitch = find.byWidgetPredicate(
      (widget) =>
          widget is SwitchListTile &&
          widget.key == const ValueKey('activity-share-show-route'),
    );
    await tester.scrollUntilVisible(
      routeSwitch,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(routeSwitch);
    await tester.pumpAndSettle();
    await tester.tap(routeSwitch);
    await tester.pump();
    expect(tester.widget<SwitchListTile>(routeSwitch).value, isFalse);
    expect(tester.takeException(), isNull);
  });
}
