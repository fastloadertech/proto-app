import 'package:flutter_test/flutter_test.dart';
import 'package:proto/features/activity/domain/activity_models.dart';

RoutePoint point(double lat, double lon, DateTime at, {double accuracy = 5, int segment = 0}) =>
    RoutePoint(latitude: lat, longitude: lon, accuracyMeters: accuracy,
      recordedAt: at, segment: segment);

void main() {
  test('distance, pace, speed and active-time estimate use measured units', () {
    final at = DateTime.utc(2026, 12, 14, 10);
    final a = point(0, 0, at);
    final b = point(.001, 0, at.add(const Duration(seconds: 60)));
    expect(ActivityMath.distanceMeters(a, b), closeTo(111.2, 1));
    expect(ActivityMath.paceMinutesPerKm(1000, const Duration(minutes: 5)), 5);
    expect(ActivityMath.speedKmPerHour(1000, const Duration(minutes: 3)), 20);
    expect(ActivityMath.paceMinutesPerKm(0, const Duration(minutes: 5)), isNull);
    expect(ActivityMath.estimatedKcal(ActivityKind.walking, const Duration(hours: 1)),
      closeTo(245, .1));
  });

  test('poor accuracy, duplicates, stale, backwards, and implausible jumps are rejected', () {
    final at = DateTime.utc(2026, 12, 14, 10);
    final first = point(12, 77, at);
    expect(ActivityMath.acceptsPoint(null, first, ActivityKind.walking, now: at), isTrue);
    expect(ActivityMath.acceptsPoint(null, point(12, 77, at, accuracy: 80),
      ActivityKind.walking, now: at), isFalse);
    expect(ActivityMath.acceptsPoint(first, first, ActivityKind.walking, now: at), isFalse);
    expect(ActivityMath.acceptsPoint(first, point(12, 77.01,
      at.add(const Duration(seconds: 1))), ActivityKind.walking,
      now: at.add(const Duration(seconds: 1))), isFalse);
    expect(ActivityMath.acceptsPoint(null, point(12, 77,
      at.subtract(const Duration(minutes: 1))), ActivityKind.walking, now: at), isFalse);
  });

  test('pausing freezes duration and resuming starts a distinct route segment', () {
    final at = DateTime.utc(2026, 12, 14, 10);
    final session = ActivitySession.begin(ActivityKind.walking, at);
    expect(session.addPoint(point(12, 77, at), now: at), isTrue);
    expect(session.addPoint(point(12.0005, 77, at.add(const Duration(seconds: 30))),
      now: at.add(const Duration(seconds: 30))), isTrue);
    final firstDistance = session.distanceMeters;
    session.pause(at.add(const Duration(minutes: 1)));
    expect(session.durationAt(at.add(const Duration(minutes: 5))), const Duration(minutes: 1));
    session.resume(at.add(const Duration(minutes: 5)));
    expect(session.addPoint(point(13, 78, at.add(const Duration(minutes: 5)),
      segment: session.segmentIndex), now: at.add(const Duration(minutes: 5))), isTrue);
    expect(session.distanceMeters, firstDistance);
    session.finish(at.add(const Duration(minutes: 6)));
    expect(session.accumulated, const Duration(minutes: 2));
    expect(session.status, ActivityStatus.finished);
    final decoded = ActivitySession.fromJson(session.toJson());
    expect(decoded.points.length, 3);
    expect(decoded.points.last.segment, 1);
  });
}
