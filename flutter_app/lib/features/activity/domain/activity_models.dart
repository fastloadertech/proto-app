import 'dart:math' as math;

import 'package:uuid/uuid.dart';

enum ActivityKind { walking, running, cycling }
enum ActivityStatus { recording, paused, finished }
enum StepSource { healthConnect, healthKit, deviceSensor }
enum SourceAvailability { ready, denied, unavailable, unsupported, error }

String localDay(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class RoutePoint {
  const RoutePoint({required this.latitude, required this.longitude,
    required this.accuracyMeters, required this.recordedAt, this.segment = 0});
  final double latitude;
  final double longitude;
  final double accuracyMeters;
  final DateTime recordedAt;
  final int segment;

  Map<String, Object?> toJson() => {
    'latitude': latitude, 'longitude': longitude,
    'accuracyMeters': accuracyMeters, 'recordedAt': recordedAt.toUtc().toIso8601String(),
    'segment': segment,
  };
  factory RoutePoint.fromJson(Map<String, Object?> json) => RoutePoint(
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    accuracyMeters: (json['accuracyMeters'] as num).toDouble(),
    recordedAt: DateTime.parse(json['recordedAt'] as String).toUtc(),
    segment: (json['segment'] as int?) ?? 0,
  );
}

abstract final class ActivityMath {
  static double distanceMeters(RoutePoint a, RoutePoint b) {
    final lat1 = a.latitude * math.pi / 180;
    final lat2 = b.latitude * math.pi / 180;
    final dLat = (b.latitude - a.latitude) * math.pi / 180;
    final dLon = (b.longitude - a.longitude) * math.pi / 180;
    final h = math.pow(math.sin(dLat / 2), 2) +
        math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(dLon / 2), 2);
    return 12742000 * math.asin(math.sqrt(h.clamp(0, 1)));
  }

  static double? paceMinutesPerKm(double meters, Duration duration) =>
      meters < 100 || duration.inSeconds <= 0 ? null :
      duration.inSeconds / 60 / (meters / 1000);
  static double? speedKmPerHour(double meters, Duration duration) =>
      meters < 100 || duration.inSeconds <= 0 ? null :
      (meters / 1000) / (duration.inSeconds / 3600);

  /// MET-based estimate with a visible 70 kg assumption until body weight is configured.
  static double estimatedKcal(ActivityKind kind, Duration duration) {
    final met = switch (kind) {
      ActivityKind.walking => 3.5, ActivityKind.running => 8.0,
      ActivityKind.cycling => 6.0,
    };
    return met * 70 * duration.inSeconds / 3600;
  }

  static bool acceptsPoint(RoutePoint? previous, RoutePoint next, ActivityKind kind,
      {DateTime? now}) {
    final clock = (now ?? DateTime.now()).toUtc();
    if (!next.latitude.isFinite || !next.longitude.isFinite ||
        next.latitude.abs() > 90 || next.longitude.abs() > 180 ||
        !next.accuracyMeters.isFinite || next.accuracyMeters < 0 ||
        next.accuracyMeters > 40 ||
        next.recordedAt.isAfter(clock.add(const Duration(seconds: 5))) ||
        clock.difference(next.recordedAt) > const Duration(seconds: 45)) return false;
    if (previous == null) return true;
    final elapsed = next.recordedAt.difference(previous.recordedAt).inMilliseconds / 1000;
    if (elapsed <= 0) return false;
    final meters = distanceMeters(previous, next);
    if (meters < 3) return false;
    final maxSpeed = switch (kind) {
      ActivityKind.walking => 7.0, ActivityKind.running => 12.0,
      ActivityKind.cycling => 22.0,
    };
    return meters / elapsed <= maxSpeed;
  }
}

class ActivitySession {
  ActivitySession({required this.id, required this.kind, required this.status,
    required this.startedAt, required this.localDate, required this.startOffsetMinutes,
    this.endedAt, this.accumulated = Duration.zero, this.resumedAt,
    this.distanceMeters = 0, this.segmentIndex = 0, List<RoutePoint> points = const []})
      : points = List<RoutePoint>.from(points);

  factory ActivitySession.begin(ActivityKind kind, DateTime now) => ActivitySession(
    id: const Uuid().v4(), kind: kind, status: ActivityStatus.recording,
    startedAt: now.toUtc(), localDate: localDay(now.toLocal()),
    startOffsetMinutes: now.timeZoneOffset.inMinutes, resumedAt: now.toUtc(),
  );

  final String id;
  final ActivityKind kind;
  ActivityStatus status;
  final DateTime startedAt;
  final String localDate;
  final int startOffsetMinutes;
  DateTime? endedAt;
  Duration accumulated;
  DateTime? resumedAt;
  double distanceMeters;
  int segmentIndex;
  final List<RoutePoint> points;

  Duration durationAt(DateTime now) {
    if (status != ActivityStatus.recording || resumedAt == null) return accumulated;
    final extra = now.toUtc().difference(resumedAt!);
    return accumulated + (extra.isNegative ? Duration.zero : extra);
  }

  void pause(DateTime now) {
    if (status != ActivityStatus.recording) return;
    accumulated = durationAt(now);
    resumedAt = null;
    status = ActivityStatus.paused;
  }
  void resume(DateTime now) {
    if (status != ActivityStatus.paused) return;
    segmentIndex++;
    resumedAt = now.toUtc();
    status = ActivityStatus.recording;
  }
  void finish(DateTime now) {
    pause(now);
    status = ActivityStatus.finished;
    endedAt = now.toUtc();
  }
  bool addPoint(RoutePoint point, {DateTime? now}) {
    final previous = points.isNotEmpty && points.last.segment == point.segment
        ? points.last : null;
    if (status != ActivityStatus.recording ||
        !ActivityMath.acceptsPoint(previous, point, kind, now: now)) {
      return false;
    }
    if (previous != null) distanceMeters += ActivityMath.distanceMeters(previous, point);
    points.add(point);
    return true;
  }

  double get estimatedKcal => ActivityMath.estimatedKcal(kind, accumulated);
  Map<String, Object?> toJson({bool includePoints = true}) => {
    'id': id, 'kind': kind.name, 'status': status.name,
    'startedAt': startedAt.toIso8601String(), 'localDate': localDate,
    'startOffsetMinutes': startOffsetMinutes, 'endedAt': endedAt?.toIso8601String(),
    'accumulatedMs': accumulated.inMilliseconds,
    'resumedAt': resumedAt?.toIso8601String(), 'distanceMeters': distanceMeters,
    'segmentIndex': segmentIndex,
    if (includePoints) 'points': points.map((point) => point.toJson()).toList(),
  };
  factory ActivitySession.fromJson(Map<String, Object?> json) => ActivitySession(
    id: json['id'] as String, kind: ActivityKind.values.byName(json['kind'] as String),
    status: ActivityStatus.values.byName(json['status'] as String),
    startedAt: DateTime.parse(json['startedAt'] as String).toUtc(),
    localDate: json['localDate'] as String,
    startOffsetMinutes: json['startOffsetMinutes'] as int,
    endedAt: json['endedAt'] == null ? null : DateTime.parse(json['endedAt'] as String).toUtc(),
    accumulated: Duration(milliseconds: json['accumulatedMs'] as int),
    resumedAt: json['resumedAt'] == null ? null : DateTime.parse(json['resumedAt'] as String).toUtc(),
    distanceMeters: (json['distanceMeters'] as num).toDouble(),
    segmentIndex: (json['segmentIndex'] as int?) ?? 0,
    points: ((json['points'] as List?) ?? const []).map((value) =>
        RoutePoint.fromJson(Map<String, Object?>.from(value as Map))).toList(),
  );
}

class StepDay {
  const StepDay({required this.localDate, required this.steps,
    required this.source, required this.readAt});
  final String localDate;
  /// Null means the source returned no records; zero is a measured zero.
  final int? steps;
  final StepSource source;
  final DateTime readAt;
  Map<String, Object?> toJson() => {
    'localDate': localDate, 'steps': steps, 'source': source.name,
    'readAt': readAt.toUtc().toIso8601String(),
  };
  factory StepDay.fromJson(Map<String, Object?> json) => StepDay(
    localDate: json['localDate'] as String, steps: json['steps'] as int?,
    source: StepSource.values.byName(json['source'] as String),
    readAt: DateTime.parse(json['readAt'] as String).toUtc(),
  );
}

class HealthReadResult {
  const HealthReadResult(this.availability, {this.days = const [], this.message});
  final SourceAvailability availability;
  final List<StepDay> days;
  final String? message;
}

class ActivityDaySummary {
  const ActivityDaySummary({required this.localDate, required this.stepGoal,
    this.steps, this.stepSource, this.walkingMeters = 0,
    this.activeDuration = Duration.zero, this.estimatedKcal = 0});
  final String localDate;
  final int stepGoal;
  final int? steps;
  final StepSource? stepSource;
  final double walkingMeters;
  final Duration activeDuration;
  final double estimatedKcal;
}
