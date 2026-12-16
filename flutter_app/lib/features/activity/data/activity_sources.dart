import '../domain/activity_models.dart';

abstract interface class HealthStepSource {
  Future<HealthReadResult> readWeek({required bool requestAccess, DateTime? now});
}

/// Sources with native background collection can notify Flutter of new totals.
abstract interface class StepEventSource {
  Stream<void> get updates;
}

abstract interface class GpsSource {
  Future<SourceAvailability> requestAccess();
  Stream<RoutePoint> track(ActivityKind kind);
}
