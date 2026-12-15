# Native fitness and nutrition integration plan

No Flutter package, permission, or tracking screen is added in Milestone 1.

| Need | Candidate approach | Device/platform considerations |
|---|---|---|
| Steps and platform workouts | Evaluate Flutter `health` for Health Connect and HealthKit | Check supported OS, Health Connect availability, user consent per type, history limits, and native build compatibility. Evaluate `pedometer` only for direct live sensor steps; avoid adding sensor and platform totals together. |
| GPS sessions | Evaluate `geolocator` for active walking/running/cycling and a native-backed background solution | Start/stop explicitly; request precise location only when needed. Android foreground service and notification rules; iOS location background mode and user-facing indicator. Test lock, battery, OS termination, and permission revocation. |
| Offline sync | Local durable queue plus Proto idempotent import APIs | Stable client/source IDs, timestamps and timezone, update/deletion events, bounded reread after expired platform cursor, retries without duplication. |
| Workout logs | Proto-owned local drafts and backend records | Do not merge imported HealthKit/Health Connect workouts with Proto sessions without source mapping. |
| Food database | Evaluate USDA FoodData Central plus a licensed Indian-food/brand source | Check coverage, units, serving conversion, missing nutrients, provenance, update cadence, and commercial terms. Do not infer absent micronutrients as zero. |

Recommended permissions to evaluate, not add yet: Android Health Connect type-specific read/write permissions and optional background/history reads; `ACTIVITY_RECOGNITION` for direct sensors; fine/foreground location and applicable foreground-service declarations for route tracking. On iOS, HealthKit capability and usage descriptions, optional background delivery entitlement, Motion usage description for direct steps, and foreground/background location usage descriptions and modes. Both platforms require real-device tests; emulators are insufficient for step and background behavior.

Health and route data should be encrypted in transit and at rest, scoped to the owner, minimized, exportable, and deletable under a documented retention policy. A denied permission must leave manual workout and nutrition logging available. Health import must require explicit user consent and must not feed commerce personalization without separate consent.

Sources: [Health Connect reads](https://developer.android.com/health-and-fitness/health-connect/read-data), [Health Connect sync](https://developer.android.com/health-and-fitness/health-connect/sync-data), [HealthKit authorization](https://developer.apple.com/documentation/HealthKit/authorizing-access-to-health-data), [Android background location](https://developer.android.com/develop/sensors-and-location/location/background), [Flutter health](https://pub.dev/packages/health), [Flutter geolocator](https://pub.dev/packages/geolocator), [USDA FoodData Central](https://fdc.nal.usda.gov/api-guide/).
