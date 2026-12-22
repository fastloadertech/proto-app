# GPS activities and sharing (Milestone 8)

Proto records walking, running and cycling sessions locally. The Android GPS stream uses Geolocator's location foreground service while a session is active. Its persistent notification identifies that location is in use. Starting a session checks location services and requests precise location in context. No map tile or network request is needed to record or draw the route. The native `TYPE_STEP_COUNTER` service and step ledger are separate; GPS distance and calories never increment daily steps.

## Measurement and storage

- GPS points contain latitude, longitude, horizontal accuracy, UTC timestamp, segment, and optional altitude and vertical accuracy. Readings older than 45 seconds, over 40 m horizontal accuracy, out of order, duplicate, too close relative to accuracy, or requiring implausible travel speed are rejected.
- Distance uses great-circle distance between consecutive accepted points in the same segment. A pause, resume or gap longer than two minutes starts a new segment; the app never draws a straight line across that gap.
- Moving time sums intervals between accepted points when displacement is at least 0.35 m/s and the interval is at most 60 seconds. Active elapsed time is the time between start, pause and resume, excluding pauses. Total elapsed time includes pauses. Current and average pace/speed derive from accepted points and moving time; unavailable values are shown as unknown.
- Elevation gain is shown only when adjacent altitude measurements both have vertical accuracy no worse than 10 m and the climb exceeds their combined uncertainty and 3 m. This is an estimate from GPS altitude, not surveyed terrain.
- Calories are estimated from moving time, fixed MET values (walking 3.5, running 8.0, cycling 6.0), and an assumed 70 kg body mass. They are not measured energy expenditure.
- Session metadata and each accepted route point are written to the local Sembast activity database. A process interruption restores a recording paused at its last checkpoint; unobserved time is not credited. Discard and delete remove both metadata and route points. No authentication or cloud sync is involved.

## Background boundary

Android's merged manifest declares Geolocator's `location` foreground service and Proto declares fine/coarse location plus foreground-service location permission. The stream starts only after a user starts an activity. It can continue while the app is backgrounded and alive, subject to OS and manufacturer battery controls. A force stop, process kill, revoked location permission, disabled location services, or reboot can interrupt collection. Proto preserves recorded points and resumes only after the user reopens and explicitly resumes the paused session. It does not fabricate distance for a gap. The Android step-counter reboot service remains independent.

Reliable locked-screen, long-duration background and reboot behavior for GPS must be verified on the physical device. A passing APK build or automated test does not establish that behavior.

On 17 December 2026, a user test on Samsung SM-G781B confirmed a walking route trace, distance, pace, elevation gain, Pause, Resume and Finish. The same test reported working Share preview, Save image and Android share sheet. Longer background operation, Running, Cycling, GPS loss, airplane-mode use, reboot and privacy masks still need field checks.

## Route summary and sharing

The completed activity summary shows the full local route in a proportion-preserving dark plot with clear start and finish markers, plus distance, moving and total elapsed time, pace/speed, calories, and reliable elevation. The route plot does not use a paid or online map API.

The Share Activity preview offers Story (1080×1920), Portrait (1080×1350), and Square (1080×1080) PNG output in Route Focus and Performance Focus designs. The same painter renders preview and export from the actual saved route. The user can hide the route, trim up to 150 m or 10% of travel from each end on the image, hide estimated calories/elevation, and add an image title. These choices never change the private activity record. Hiding the route does not hide the distance, date, or other statistics; users should review those before sharing.

The existing Activity Card remains available with the same three formats, two designs, privacy controls, PNG export, Save, and native Share actions. The Activity Sticker option uses the same saved activity and route. Its CustomPainter draws only the route, distance, average pace or speed, duration, and small Proto branding. It exports a cropped PNG with transparent pixels and offers white text with a lime route, all white, and all black. Without GPS points, the export contains statistics only. The checkerboard and optional Story photograph are preview layers and are never embedded in the sticker PNG.

Android 10 and later Save writes a PNG to `Pictures/Proto` through MediaStore. Native Share and Copy also save a PNG there before handing its URI to the system chooser or clipboard. On iOS, Save uses PhotoKit add-only access, Share opens the system share sheet, and Copy puts PNG bytes on the pasteboard. Android 8–9 and web support preview but not native export. No paid map service or new Flutter package was added.

## Direct Instagram Stories configuration

The single source for Proto's **public** Meta App ID is `config/meta_app_id.json`. It contains only `PROTO_INSTAGRAM_APP_ID`; it contains no App Secret or access token. Flutter injects the value into both Android and iOS builds. From `flutter_app/`:

```powershell
flutter run --dart-define-from-file=config/meta_app_id.json
flutter build apk --debug --dart-define-from-file=config/meta_app_id.json
flutter build apk --release --dart-define-from-file=config/meta_app_id.json
```

On a Mac with Xcode, use the same file for iOS:

```sh
flutter build ios --debug --no-codesign --dart-define-from-file=config/meta_app_id.json
flutter build ios --release --dart-define-from-file=config/meta_app_id.json
```

For local builds without this file, or with a missing or nonnumeric App ID, the Instagram button opens native sharing instead. The same fallback applies when Instagram Stories cannot handle the PNG or opening its composer fails. Android passes the transparent PNG as a MediaStore `content://` interactive sticker URI, grants Instagram temporary read access, and starts the supported Stories intent. iOS places the PNG on the Stories pasteboard and opens the `instagram-stories://` URL with the App ID. A chosen Story photo is sent as the Story background, never baked into the transparent sticker PNG. Opening the composer is a handoff, not confirmation that Instagram displayed the sticker correctly or that the user posted. The user can cancel in Instagram without changing the activity in Proto. iOS native paths require an iPhone build and physical verification.

On 22 December 2026, the configured debug APK was installed on Samsung SM-G781B. The user reported that Instagram's Stories composer displayed the transparent activity sticker, cancelling returned safely to Proto, and the separate native Share action opened Android's share sheet. The user did not publish a Story. Direct iOS sharing remains unverified.
