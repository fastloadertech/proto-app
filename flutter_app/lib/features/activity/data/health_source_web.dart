import '../domain/activity_models.dart';
import 'activity_sources.dart';

HealthStepSource createHealthStepSource() => _UnsupportedHealthStepSource();

class _UnsupportedHealthStepSource implements HealthStepSource {
  @override
  Future<HealthReadResult> readWeek({required bool requestAccess, DateTime? now}) async =>
      const HealthReadResult(SourceAvailability.unsupported,
          message: 'Device steps require the Android app. Apple Health is available in the iOS app.');
}
