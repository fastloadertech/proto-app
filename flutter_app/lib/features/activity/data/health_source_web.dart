import '../domain/activity_models.dart';
import 'activity_sources.dart';

HealthStepSource createHealthStepSource() => _UnsupportedHealthStepSource();

class _UnsupportedHealthStepSource implements HealthStepSource {
  @override
  Future<HealthReadResult> readWeek({required bool requestAccess, DateTime? now}) async =>
      const HealthReadResult(SourceAvailability.unsupported,
          message: 'Health Connect and HealthKit are available in the Android and iOS apps.');
}
