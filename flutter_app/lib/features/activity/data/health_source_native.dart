import 'dart:io';

import 'package:health/health.dart';

import '../domain/activity_models.dart';
import 'activity_sources.dart';

HealthStepSource createHealthStepSource() => PlatformHealthStepSource();

class PlatformHealthStepSource implements HealthStepSource {
  final Health _health = Health();

  @override
  Future<HealthReadResult> readWeek({required bool requestAccess, DateTime? now}) async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return const HealthReadResult(SourceAvailability.unsupported);
    }
    try {
      await _health.configure();
      if (Platform.isAndroid) {
        final status = await _health.getHealthConnectSdkStatus();
        if (status != HealthConnectSdkStatus.sdkAvailable) {
          return HealthReadResult(SourceAvailability.unavailable,
            message: status == HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired
              ? 'Install or update Health Connect, then try again.'
              : 'Health Connect is unavailable on this device.');
        }
        final permitted = await _health.hasPermissions([HealthDataType.STEPS]);
        if (permitted != true && !requestAccess) {
          return const HealthReadResult(SourceAvailability.denied,
              message: 'Allow step access in Health Connect to show steps.');
        }
      }
      if (requestAccess) {
        final completed = await _health.requestAuthorization([HealthDataType.STEPS],
            permissions: [HealthDataAccess.READ]);
        if (!completed) {
          return const HealthReadResult(SourceAvailability.denied,
              message: 'Step access was not granted. You can continue recording GPS activities.');
        }
      }
      if (Platform.isAndroid &&
          await _health.hasPermissions([HealthDataType.STEPS]) != true) {
        return const HealthReadResult(SourceAvailability.denied,
            message: 'Allow step access in Health Connect to show steps.');
      }
      // iOS deliberately does not disclose whether read permission was denied.
      final clock = now ?? DateTime.now();
      final days = <StepDay>[];
      for (var offset = 6; offset >= 0; offset--) {
        final day = DateTime(clock.year, clock.month, clock.day - offset);
        final end = offset == 0 ? clock : DateTime(day.year, day.month, day.day + 1);
        final steps = await _health.getTotalStepsInInterval(day, end,
            includeManualEntry: false);
        days.add(StepDay(localDate: localDay(day), steps: steps,
          source: Platform.isAndroid ? StepSource.healthConnect : StepSource.healthKit,
          readAt: clock.toUtc()));
      }
      return HealthReadResult(SourceAvailability.ready, days: days,
        message: Platform.isIOS
          ? 'HealthKit does not reveal denied read access. If steps stay at 0, check Health permissions.'
          : null);
    } on HealthException catch (error) {
      if (error.errorCode == HealthErrorCode.permissionDenied) {
        return const HealthReadResult(SourceAvailability.denied,
            message: 'Step access is denied. Check health permissions and retry.');
      }
      if (error.errorCode == HealthErrorCode.notSupported) {
        return const HealthReadResult(SourceAvailability.unsupported);
      }
      return const HealthReadResult(SourceAvailability.error,
          message: 'Steps could not be read. Try again when the device is available.');
    } on UnsupportedError {
      return const HealthReadResult(SourceAvailability.unavailable,
          message: 'The device health service is unavailable.');
    } catch (_) {
      return const HealthReadResult(SourceAvailability.error,
          message: 'Steps could not be read. Check permissions and retry.');
    }
  }
}
