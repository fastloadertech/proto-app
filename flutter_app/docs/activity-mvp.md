# Activity MVP (Milestone 2)

## What works

Home opens the Activity dashboard for guests and signed-in users. It shows today's health steps, source, goal and progress; Proto GPS walking distance, active duration and estimated calories; seven days of history; and saved activities. Goals apply from the day they are set and carry forward. A user can start walking, running or cycling, pause, resume, and confirm Finish. Live and saved views show duration, distance, average pace or speed, an offline route trace, and route point count.

The route trace is a local, north-up coordinate plot with an approximate scale, not a street map. It makes no tile or coordinate requests. Distance uses accepted GPS points within a continuous segment. GPS sessions never add to the Health Connect or HealthKit step total, so overlapping tracking cannot double-count steps. Walking distance and active time on the dashboard specifically mean Proto GPS sessions; they are not inferred from device steps. Calorie values use activity MET factors and an assumed 70 kg body weight, so they are estimates rather than measured expenditure.

## Data flow and persistence

`ActivityScreen → ActivityController → HealthStepSource / GpsSource → ActivityStore`. The health adapter reads seven daily step snapshots on demand. The GPS adapter streams positions only during an active session. Sembast stores sessions, route points, step snapshots and goal history in separate records. Native data lives in the app documents directory; web data lives in browser IndexedDB. Session IDs are UUIDs; timestamps are UTC, with the start local date and UTC offset saved separately. Route points record latitude, longitude, accuracy, time and segment. Points and their parent session update in one database transaction. A recording found after restart opens paused; uncheckpointed time after process death is not counted. Recording time is checkpointed every five seconds.

There is no account association or sync. The models keep stable IDs, sources, time and units for a later idempotent Proto import API, but no API route is assumed or called. Local records are currently **not encrypted at rest** and there is no in-app export or delete control. Device backup and browser storage policies can affect retention. Before collecting sensitive route histories in production, add protected storage, user deletion/export, a retention policy, and backend ownership/consent controls.

## Packages

- `health` reads Android Health Connect or iOS HealthKit steps without writing health data.
- `geolocator` supplies location permissions and GPS streams, including Android foreground notification and iOS background location settings.
- `sembast` and `sembast_web` persist structured records on native devices and web.
- `path_provider` selects the native app documents directory.
- `uuid` creates stable client session identifiers for persistence and future sync.

The application requires Dart 3.12 or newer. The Android project uses compile SDK 37 for the selected `health` version. Resolve dependencies with `flutter pub get` before building.

## Permissions and platform behavior

**Android:** Health Connect `READ_STEPS` is requested only when the user taps Connect / refresh steps. The Health Connect provider must be available. Fine and coarse location are declared, but location is requested when a GPS session starts or resumes. Precise location is required to record a route. `FOREGROUND_SERVICE` and `FOREGROUND_SERVICE_LOCATION` support a persistent notification during tracking. No Android background location permission or background health read permission is requested. The Health Connect permission rationale intent is registered.

**iOS:** HealthKit entitlement and read usage text permit step reads; the update usage text is required by the plugin although Proto does not write health records. When-in-use and always-and-when-in-use location descriptions explain route recording across app switches or screen locks. Location background mode is enabled for a user-started session. iOS does not reveal whether HealthKit read access was denied, so zero steps can mean either no data or no read permission; the app tells users to check Health permissions. No motion sensor permission is requested because this MVP does not read direct pedometer data.

**Web:** GPS depends on browser permission and an active page; health steps are unsupported. The dashboard shows an unavailable or unsupported source rather than sample readings. Browser storage can be cleared by the browser or user.

Android foreground and iOS background configuration provide a path for tracking while switching apps or locking the screen, subject to OS restrictions. They do not guarantee survival after OS termination, battery restrictions or permission revocation. Such cases require physical-device testing. The recording auto-pauses after a prolonged gap in accurate GPS updates, a stream error, or stream completion. Accuracy over 40 m, stale or duplicate points, impossible speed and invalid coordinates are rejected; gaps and manual pauses split the route instead of drawing a straight line across them. Finish requires confirmation.

## Verify on devices

1. On an Android device with Health Connect, grant and deny step read access separately. Compare seven days of totals against Health Connect, including an empty day. Repeat on an iPhone with HealthKit and inspect the zero/denied ambiguity.
2. Grant precise location, then record walk, run and cycle sessions. Pause and resume, switch apps, lock the screen, interrupt GPS, revoke location, and terminate/reopen the app. Check notification or background indicator, persisted duration, route segments and distance. Repeat with coarse/approximate or denied location.
3. Check route/history persistence across restart, date and time-zone boundaries, offline use, and browser storage clearing. Test a low-storage write failure and recovery before relying on long sessions.

Automated domain and store tests are in `test/activity_domain_test.dart` and `test/activity_controller_test.dart`; the guest navigation and recording UI test is in `test/activity_screen_test.dart`. Physical-device behavior has not yet been verified.
