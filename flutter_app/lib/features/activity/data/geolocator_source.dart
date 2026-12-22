import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart' as geo;

import '../domain/activity_models.dart';
import 'activity_sources.dart';

class GeolocatorSource implements GpsSource {
  @override
  Future<SourceAvailability> requestAccess() async {
    try {
      if (!await geo.Geolocator.isLocationServiceEnabled()) {
        return SourceAvailability.unavailable;
      }
      var permission = await geo.Geolocator.checkPermission();
      if (permission == geo.LocationPermission.denied) {
        permission = await geo.Geolocator.requestPermission();
      }
      if (permission == geo.LocationPermission.denied ||
          permission == geo.LocationPermission.deniedForever) {
        return SourceAvailability.denied;
      }
      final accuracy = await geo.Geolocator.getLocationAccuracy();
      if (accuracy == geo.LocationAccuracyStatus.reduced) {
        return SourceAvailability.unavailable;
      }
      return SourceAvailability.ready;
    } catch (_) {
      return SourceAvailability.unavailable;
    }
  }

  @override
  Stream<RoutePoint> track(ActivityKind kind) {
    final geo.LocationSettings settings;
    if (defaultTargetPlatform == TargetPlatform.android && !kIsWeb) {
      settings = geo.AndroidSettings(
        accuracy: geo.LocationAccuracy.high,
        distanceFilter: 8,
        intervalDuration: const Duration(seconds: 5),
        foregroundNotificationConfig: const geo.ForegroundNotificationConfig(
          notificationTitle: 'Proto activity recording',
          notificationText: 'Location is used only during this activity.',
          notificationChannelName: 'Activity recording',
          setOngoing: true,
        ),
      );
    } else if (defaultTargetPlatform == TargetPlatform.iOS && !kIsWeb) {
      settings = geo.AppleSettings(
        accuracy: geo.LocationAccuracy.high,
        distanceFilter: 8,
        activityType: geo.ActivityType.fitness,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: true,
      );
    } else {
      // Browser GPS is foreground-only; the screen states that limitation.
      settings = const geo.LocationSettings(
        accuracy: geo.LocationAccuracy.high,
        distanceFilter: 8,
      );
    }
    return geo.Geolocator.getPositionStream(locationSettings: settings).map(
      (position) => RoutePoint(
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMeters: position.accuracy,
        recordedAt: position.timestamp.toUtc(),
        altitudeMeters: position.altitude,
        verticalAccuracyMeters: position.altitudeAccuracy,
      ),
    );
  }
}
