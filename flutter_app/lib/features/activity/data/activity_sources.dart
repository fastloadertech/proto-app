import '../domain/activity_models.dart';

abstract interface class HealthStepSource {
  Future<HealthReadResult> readWeek({required bool requestAccess, DateTime? now});
}

abstract interface class GpsSource {
  Future<SourceAvailability> requestAccess();
  Stream<RoutePoint> track(ActivityKind kind);
}
