import 'dart:async';

import 'package:flutter/services.dart';

import '../domain/activity_models.dart';
import 'activity_sources.dart';

/// Android TYPE_STEP_COUNTER data from Proto's on-device foreground service.
/// The native ledger is authoritative while Sembast keeps the Flutter history.
class DeviceSensorStepSource implements HealthStepSource, StepEventSource {
  DeviceSensorStepSource({MethodChannel? channel, EventChannel? events})
    : _channel = channel ?? const MethodChannel('com.proto.proto/steps'),
      _events = events ?? const EventChannel('com.proto.proto/steps/events');

  final MethodChannel _channel;
  final EventChannel _events;

  @override
  Stream<void> get updates =>
      _events.receiveBroadcastStream().map<void>((_) {});

  @override
  Future<HealthReadResult> readWeek({
    required bool requestAccess,
    DateTime? now,
  }) async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        requestAccess ? 'start' : 'snapshot',
      );
      if (raw == null) {
        return const HealthReadResult(
          SourceAvailability.error,
          message: 'The device step sensor did not respond.',
        );
      }
      final state = Map<String, Object?>.from(raw);
      final availability = switch (state['availability']) {
        'ready' => SourceAvailability.ready,
        'denied' => SourceAvailability.denied,
        'unsupported' => SourceAvailability.unsupported,
        'unavailable' => SourceAvailability.unavailable,
        _ => SourceAvailability.error,
      };
      final recorded = Map<String, Object?>.from(
        (state['days'] as Map<Object?, Object?>?) ?? const {},
      );
      final clock = (now ?? DateTime.now()).toLocal();
      final today = localDay(clock);
      final startDate = state['startDate'] as String?;
      final dates = recorded.keys.toSet();
      if (startDate != null && startDate.compareTo(today) <= 0)
        dates.add(today);
      final days = <StepDay>[
        for (final date in dates)
          StepDay(
            localDate: date,
            steps: (recorded[date] as num?)?.toInt(),
            source: StepSource.deviceSensor,
            readAt: clock.toUtc(),
          ),
      ];
      return HealthReadResult(
        availability,
        days: days,
        message: state['message'] as String?,
      );
    } on PlatformException {
      return const HealthReadResult(
        SourceAvailability.error,
        message: 'The device step sensor could not be read. Retry in Activity.',
      );
    } catch (_) {
      return const HealthReadResult(
        SourceAvailability.error,
        message: 'Device step tracking is unavailable. Retry in Activity.',
      );
    }
  }
}
