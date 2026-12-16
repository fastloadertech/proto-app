import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:proto/features/activity/data/activity_controller.dart';
import 'package:proto/features/activity/data/activity_sources.dart';
import 'package:proto/features/activity/data/activity_store.dart';
import 'package:proto/features/activity/domain/activity_models.dart';
import 'package:sembast/sembast_memory.dart';

class _Health implements HealthStepSource {
  HealthReadResult result = const HealthReadResult(
    SourceAvailability.unavailable,
  );
  bool? lastRequestAccess;
  int reads = 0;
  bool fail = false;
  @override
  Future<HealthReadResult> readWeek({
    required bool requestAccess,
    DateTime? now,
  }) async {
    lastRequestAccess = requestAccess;
    reads++;
    if (fail) throw StateError('read failed');
    return result;
  }
}

class _Gps implements GpsSource {
  SourceAvailability access = SourceAvailability.ready;
  final StreamController<RoutePoint> positions =
      StreamController<RoutePoint>.broadcast();
  @override
  Future<SourceAvailability> requestAccess() async => access;
  @override
  Stream<RoutePoint> track(ActivityKind kind) => positions.stream;
}

void main() {
  test(
    'local store restores sessions, route points, goals, and health snapshots',
    () async {
      final factory = newDatabaseFactoryMemory();
      final db = await factory.openDatabase('activity-test');
      final store = SembastActivityStore(db);
      final at = DateTime.utc(2026, 12, 14, 10);
      final session = ActivitySession.begin(ActivityKind.running, at);
      final point = RoutePoint(
        latitude: 12,
        longitude: 77,
        accuracyMeters: 5,
        recordedAt: at,
      );
      session.addPoint(point, now: at);
      await store.saveSession(session, newPoint: point);
      await store.saveGoal('2026-12-14', 10000);
      await store.saveStepDay(
        StepDay(
          localDate: '2026-12-14',
          steps: 3210,
          source: StepSource.healthConnect,
          readAt: at,
        ),
      );
      final restored = SembastActivityStore(db);
      final sessions = await restored.loadSessions();
      expect(sessions.single.points.single.latitude, 12);
      expect(sessions.single.status, ActivityStatus.recording);
      expect((await restored.loadStepDays()).single.steps, 3210);
      expect((await restored.loadGoalHistory())['2026-12-14'], 10000);
      await store.close();
    },
  );

  test(
    'restores an interrupted recording paused without accruing unobserved time',
    () async {
      final db = await newDatabaseFactoryMemory().openDatabase('interrupted');
      final store = SembastActivityStore(db);
      final at = DateTime.utc(2026, 12, 14, 10);
      await store.saveSession(ActivitySession.begin(ActivityKind.cycling, at));
      final controller = ActivityController(
        openStore: () async => store,
        health: _Health(),
        gps: _Gps(),
        clock: () => at.add(const Duration(hours: 1)),
      );
      await controller.load();
      expect(controller.active?.status, ActivityStatus.paused);
      expect(controller.liveDuration, Duration.zero);
      expect(controller.message, contains('restored paused'));
      controller.dispose();
    },
  );

  test(
    'denied GPS leaves no session; pause/resume/finish persists measured time',
    () async {
      final db = await newDatabaseFactoryMemory().openDatabase('tracking');
      final store = SembastActivityStore(db);
      final gps = _Gps()..access = SourceAvailability.denied;
      final health = _Health();
      var at = DateTime.utc(2026, 12, 14, 10);
      final controller = ActivityController(
        openStore: () async => store,
        health: health,
        gps: gps,
        clock: () => at,
      );
      expect(await controller.start(ActivityKind.walking), isFalse);
      expect(controller.sessions, isEmpty);
      expect(controller.message, contains('denied'));
      gps.access = SourceAvailability.ready;
      expect(await controller.start(ActivityKind.walking), isTrue);
      gps.positions.add(
        RoutePoint(
          latitude: 12,
          longitude: 77,
          accuracyMeters: 5,
          recordedAt: at,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      at = at.add(const Duration(minutes: 1));
      await controller.pause();
      expect(controller.liveDuration, const Duration(minutes: 1));
      at = at.add(const Duration(minutes: 5));
      expect(await controller.resume(), isTrue);
      at = at.add(const Duration(minutes: 1));
      final finished = await controller.finish();
      expect(finished?.accumulated, const Duration(minutes: 2));
      expect(finished?.points.length, 1);
      expect(
        (await store.loadSessions()).single.status,
        ActivityStatus.finished,
      );
      controller.dispose();
      await gps.positions.close();
    },
  );

  test(
    'health snapshots replace duplicates and daily goals carry forward',
    () async {
      final db = await newDatabaseFactoryMemory().openDatabase('steps');
      final store = SembastActivityStore(db);
      final health = _Health();
      var at = DateTime(2026, 12, 14, 10);
      final controller = ActivityController(
        openStore: () async => store,
        health: health,
        gps: _Gps(),
        clock: () => at,
      );
      await controller.load();
      await controller.setGoal(9000);
      health.result = HealthReadResult(
        SourceAvailability.ready,
        days: [
          StepDay(
            localDate: localDay(at),
            steps: 1000,
            source: StepSource.healthConnect,
            readAt: at,
          ),
          StepDay(
            localDate: localDay(at),
            steps: 1200,
            source: StepSource.healthConnect,
            readAt: at.add(const Duration(minutes: 1)),
          ),
        ],
      );
      await controller.refreshSteps();
      expect(controller.summaryFor(at).steps, 1200);
      expect(controller.summaryFor(at).stepGoal, 9000);
      at = at.add(const Duration(days: 1));
      expect(controller.summaryFor(at).stepGoal, 9000);
      health.result = const HealthReadResult(SourceAvailability.unavailable);
      await controller.refreshSteps();
      expect(
        controller.summaryFor(at.subtract(const Duration(days: 1))).steps,
        1200,
      );
      expect(controller.summaryFor(at).steps, isNull);
      expect(controller.week.length, 7);
      controller.dispose();
    },
  );
  test(
    'refresh replaces old readings with missing data and preserves a real zero',
    () async {
      final db = await newDatabaseFactoryMemory().openDatabase(
        'missing-vs-zero',
      );
      final store = SembastActivityStore(db);
      final health = _Health();
      final at = DateTime(2026, 12, 14, 10);
      final key = localDay(at);
      final controller = ActivityController(
        openStore: () async => store,
        health: health,
        gps: _Gps(),
        clock: () => at,
      );
      await controller.load();
      health.result = HealthReadResult(
        SourceAvailability.ready,
        days: [
          StepDay(
            localDate: key,
            steps: 8420,
            source: StepSource.healthConnect,
            readAt: at,
          ),
        ],
      );
      await controller.refreshSteps(requestAccess: false);
      expect(health.lastRequestAccess, isFalse);
      expect(controller.summaryFor(at).steps, 8420);
      health.result = HealthReadResult(
        SourceAvailability.ready,
        days: [
          StepDay(
            localDate: key,
            steps: null,
            source: StepSource.healthConnect,
            readAt: at.add(const Duration(minutes: 1)),
          ),
        ],
        message: 'No step records were found for today.',
      );
      await controller.refreshSteps();
      expect(controller.summaryFor(at).steps, isNull);
      expect(controller.message, contains('No step records'));
      expect((await store.loadStepDays()).single.steps, isNull);
      health.result = HealthReadResult(
        SourceAvailability.ready,
        days: [
          StepDay(
            localDate: key,
            steps: 0,
            source: StepSource.healthConnect,
            readAt: at.add(const Duration(minutes: 2)),
          ),
        ],
      );
      await controller.refreshSteps();
      expect(controller.summaryFor(at).steps, 0);
      expect((await store.loadStepDays()).single.steps, 0);
      expect(health.reads, 3);
      controller.dispose();
    },
  );

  test(
    'denied, unavailable and query errors do not overwrite saved steps',
    () async {
      final db = await newDatabaseFactoryMemory().openDatabase('health-errors');
      final store = SembastActivityStore(db);
      final health = _Health();
      final at = DateTime(2026, 12, 14, 10);
      final controller = ActivityController(
        openStore: () async => store,
        health: health,
        gps: _Gps(),
        clock: () => at,
      );
      await controller.load();
      health.result = HealthReadResult(
        SourceAvailability.ready,
        days: [
          StepDay(
            localDate: localDay(at),
            steps: 3200,
            source: StepSource.healthConnect,
            readAt: at,
          ),
        ],
      );
      await controller.refreshSteps();
      for (final state in [
        SourceAvailability.denied,
        SourceAvailability.unavailable,
        SourceAvailability.error,
      ]) {
        health.result = HealthReadResult(state, message: state.name);
        await controller.refreshSteps();
        expect(controller.healthAvailability, state);
        expect(controller.message, state.name);
        expect(controller.summaryFor(at).steps, 3200);
      }
      health.fail = true;
      await controller.refreshSteps();
      expect(controller.healthAvailability, SourceAvailability.error);
      expect(controller.summaryFor(at).steps, 3200);
      controller.dispose();
    },
  );

  test(
    'device sensor takes precedence while preserving older imported records',
    () async {
      final db = await newDatabaseFactoryMemory().openDatabase(
        'sensor-priority',
      );
      final store = SembastActivityStore(db);
      final at = DateTime(2026, 12, 14, 10);
      final key = localDay(at);
      await store.saveStepDay(
        StepDay(
          localDate: key,
          steps: 5000,
          source: StepSource.healthConnect,
          readAt: at,
        ),
      );
      final health = _Health();
      final controller = ActivityController(
        openStore: () async => store,
        health: health,
        gps: _Gps(),
        clock: () => at,
      );
      await controller.load();
      health.result = HealthReadResult(
        SourceAvailability.ready,
        days: [
          StepDay(
            localDate: key,
            steps: 20,
            source: StepSource.deviceSensor,
            readAt: at.subtract(const Duration(minutes: 1)),
          ),
        ],
      );
      await controller.refreshSteps(requestAccess: false);
      expect(controller.summaryFor(at).steps, 20);
      expect(controller.summaryFor(at).stepSource, StepSource.deviceSensor);
      expect((await store.loadStepDays()).length, 2);
      controller.dispose();
    },
  );
}
