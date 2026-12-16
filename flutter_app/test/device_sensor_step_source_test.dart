import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proto/features/activity/data/device_sensor_step_source.dart';
import 'package:proto/features/activity/domain/activity_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.proto.proto/steps');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'reads local sensor totals and keeps a missing day distinct from zero',
    () async {
      String? called;
      messenger.setMockMethodCallHandler(channel, (call) async {
        called = call.method;
        return <String, Object?>{
          'availability': 'ready',
          'startDate': '2026-12-13',
          'days': <String, int>{'2026-12-13': 0, '2026-12-14': 8420},
        };
      });
      final source = DeviceSensorStepSource();
      final result = await source.readWeek(
        requestAccess: false,
        now: DateTime(2026, 12, 15, 9),
      );
      expect(called, 'snapshot');
      expect(result.availability, SourceAvailability.ready);
      expect(
        result.days.singleWhere((day) => day.localDate == '2026-12-13').steps,
        0,
      );
      expect(
        result.days.singleWhere((day) => day.localDate == '2026-12-14').steps,
        8420,
      );
      expect(
        result.days.singleWhere((day) => day.localDate == '2026-12-15').steps,
        isNull,
      );
      expect(
        result.days.every((day) => day.source == StepSource.deviceSensor),
        isTrue,
      );
    },
  );

  test(
    'start requests native permission; denial and missing sensor are distinct',
    () async {
      var status = 'denied';
      String? called;
      messenger.setMockMethodCallHandler(channel, (call) async {
        called = call.method;
        return <String, Object?>{
          'availability': status,
          'message': status == 'denied'
              ? 'Allow Physical activity.'
              : 'No sensor.',
          'days': <String, int>{},
        };
      });
      final source = DeviceSensorStepSource();
      final denied = await source.readWeek(requestAccess: true);
      expect(called, 'start');
      expect(denied.availability, SourceAvailability.denied);
      expect(denied.message, contains('Physical activity'));
      status = 'unsupported';
      final unsupported = await source.readWeek(requestAccess: false);
      expect(called, 'snapshot');
      expect(unsupported.availability, SourceAvailability.unsupported);
    },
  );

  test(
    'native query failure returns an error without invented steps',
    () async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => throw PlatformException(code: 'sensor_failed'),
      );
      final result = await DeviceSensorStepSource().readWeek(
        requestAccess: false,
      );
      expect(result.availability, SourceAvailability.error);
      expect(result.days, isEmpty);
    },
  );
}
