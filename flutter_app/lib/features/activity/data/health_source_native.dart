import 'dart:io';

import 'package:health/health.dart';

import '../domain/activity_models.dart';
import 'activity_sources.dart';
import 'device_sensor_step_source.dart';

HealthStepSource createHealthStepSource() =>
    Platform.isAndroid ? DeviceSensorStepSource() : IosHealthStepSource();

/// Each day uses local midnight; the current day ends at the read time.
List<({String localDate, DateTime start, DateTime end})> stepReadWindows(
    DateTime now) {
  final local = now.toLocal();
  return [
    for (var offset = 6; offset >= 0; offset--)
      (
        localDate: localDay(DateTime(local.year, local.month, local.day - offset)),
        start: DateTime(local.year, local.month, local.day - offset),
        end: offset == 0
            ? local
            : DateTime(local.year, local.month, local.day - offset + 1),
      ),
  ];
}

/// Existing iOS HealthKit path. Independent Core Motion support is a follow-up.
class IosHealthStepSource implements HealthStepSource {
  final Health _health = Health();

  @override
  Future<HealthReadResult> readWeek({required bool requestAccess, DateTime? now}) async {
    if (!Platform.isIOS) {
      return const HealthReadResult(SourceAvailability.unsupported);
    }
    try {
      await _health.configure();
      if (requestAccess) {
        final completed = await _health.requestAuthorization([HealthDataType.STEPS],
            permissions: [HealthDataAccess.READ]);
        if (!completed) {
          return const HealthReadResult(SourceAvailability.denied,
              message: 'Step access was not granted in Apple Health.');
        }
      }
      final clock = (now ?? DateTime.now()).toLocal();
      final days = <StepDay>[];
      for (final window in stepReadWindows(clock)) {
        final total = await _health.getTotalStepsInInterval(window.start, window.end);
        final hasRecords = total != 0 || (await _health.getHealthDataFromTypes(
          types: [HealthDataType.STEPS],
          startTime: window.start,
          endTime: window.end,
          limit: 1,
        )).isNotEmpty;
        days.add(StepDay(localDate: window.localDate,
          steps: hasRecords ? total : null,
          source: StepSource.healthKit,
          readAt: clock.toUtc()));
      }
      return HealthReadResult(SourceAvailability.ready, days: days,
        message: days.last.steps == null
          ? 'No readable steps today. HealthKit hides denied read access; check Health permissions.'
          : null);
    } on HealthException catch (error) {
      if (error.errorCode == HealthErrorCode.permissionDenied) {
        return const HealthReadResult(SourceAvailability.denied,
            message: 'Step access is denied in Apple Health.');
      }
      if (error.errorCode == HealthErrorCode.notSupported) {
        return const HealthReadResult(SourceAvailability.unsupported);
      }
      return const HealthReadResult(SourceAvailability.error,
          message: 'Apple Health steps could not be read. Try again.');
    } on UnsupportedError {
      return const HealthReadResult(SourceAvailability.unavailable,
          message: 'Apple Health is unavailable.');
    } catch (_) {
      return const HealthReadResult(SourceAvailability.error,
          message: 'Apple Health steps could not be read. Check permissions and retry.');
    }
  }
}
