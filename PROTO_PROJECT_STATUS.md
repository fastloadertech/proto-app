# PROTO project status and master roadmap

Audit date: 16 December 2026. Scope: the canonical `flutter_app/` and independent `proto_backend/`. This is a source and test audit, not a physical-device or deployed-service certification. No Loader application, database, API, or infrastructure was inspected or changed.

## 1. Executive summary

Proto has a substantial local-first Flutter health and fitness application and a separate NestJS backend foundation. Activity, workouts, nutrition, and the unified health dashboard have real local controllers, persistence, and automated tests. The redesigned screens have populated visual fixtures and mobile-size screenshots. Commerce has a functional demo journey with optional integrations to an older shared service; its default data, order fulfilment, and payments are simulated. The Proto-owned backend exposes a health endpoint and a tightly guarded **development-only** nutrition photo-recognition endpoint. Its Prisma schema is a proposal; there is no implemented database-backed account, sync, commerce, or fitness API.

No audited feature is production ready end to end. In particular, physical Android step retrieval has not been reproduced or verified here, no physical iOS verification is evidenced, no live WhatsApp OTP or payment provider is connected, and no cloud synchronization exists. The immediate next implementation milestone should diagnose and verify physical-device activity/step behavior while closing local health-data reliability gaps. Identity and cloud work can follow in dependency order; commerce can advance in parallel where it does not depend on shared identity and payments.

**Status vocabulary:** *Implemented* means functioning code exists; *partial* means the user journey has a gap; *UI only/mock* means displayed behavior or data is simulated. *Automated tests*, *device verified*, and *production ready* are independent judgments. A passing widget or unit test never establishes physical-device behavior.

## 2. Actual architecture and project structure

- `flutter_app/lib/app/proto_app.dart` composes feature controllers and routes. `MainShell` provides Shop, Categories, Bag, You, and Health navigation; dedicated Activity, Nutrition, Workout, and Health routes remain. Controllers use `ChangeNotifier` and repository/store abstractions. Health, activity, workout, and nutrition data are aggregated in Flutter rather than through a shared backend.
- Health/fitness storage uses separate Sembast databases, including `proto_activity_v1.db` and `proto_workouts_v1` on native platforms, and a web IndexedDB adapter. Commerce defaults to in-memory repositories. Those local stores are not shared across devices, do not establish backup, and are not a cloud sync system.
- `flutter_app/lib/core/api/api_config.dart` provides opt-in flags for the older shared commerce API; all live auth/catalog/order/delivery flags default to false. `proto_service_client.dart` defines a separate origin for the independent Proto service but only a health response; it is not a deployed fitness client. Production origins are not configured by default.
- UI has a charcoal/lime `ProtoColors` design system, reusable fitness widgets, and the isolated `tool/fitness_visual_fixture.dart`. Screens provide loading, permission, empty, and error states, but integration reliability still needs device testing.
- Android uses `FlutterFragmentActivity`, Health Connect step read, location and foreground-service permissions, camera, minSdk 26, compileSdk 37, NDK 28.2.13676358, Gradle 9.3.1, AGP 9.1, Kotlin 2.4, and `kotlin.incremental=false` to avoid cross-drive Kotlin incremental-cache failures. iOS declares HealthKit, location/background location, camera/gallery, and a HealthKit entitlement. Platform declarations alone do not prove permission flows work on devices.
- `proto_backend/` is NestJS 11/TypeScript with configuration validation, a global validation pipe and exception filter, CORS, a fail-closed auth guard, OpenAPI, health and recognition controllers, and proposed Prisma/PostgreSQL models. The module names for auth, users, commerce, activity, workouts, dashboard, and notifications are empty boundaries rather than working APIs.

## 3. Feature-by-feature implementation matrix

| Feature | Current implementation | Automated tests | Device verified | Production ready | Remaining work | Dependencies |
|---|---|---|---|---|---|---|
| Navigation and design | Implemented Flutter routes, shell, reusable dark/lime fitness components | Route, shell, responsive widget tests | No physical-device evidence | No | Accessibility, long text, native interaction checks | Flutter platform builds |
| Android Health Connect steps | Partial: reads seven daily totals and stores snapshots after explicit refresh | Activity controller/domain/widget tests with fakes | **No; reported physical failure** | No | Reproduce provider/permission/data-source behavior; refresh policy | Health Connect, step-writing app, permission |
| iOS HealthKit steps | Partial native adapter and entitlement | Mocked controller coverage | No | No | Real HealthKit permission, source and background checks | iOS device, HealthKit data |
| Walking/running/cycling GPS | Implemented local live sessions, distance, pace, elapsed time and estimated calories | Activity domain/controller/screen tests | No | No | Field accuracy, battery/background and interruption validation | Location services/permission |
| Activity goals/history | Implemented dated goals, sessions and seven-day history | Activity tests | No | No | Source reconciliation, longer-term analytics, sync | Reliable steps/GPS |
| Exercise library/plans | Implemented built-in searchable text exercises/templates and custom plans | Workout domain/controller/screen tests | No | No | Exercise instructions/media, content review, account sync | Exercise content/licensing |
| Live workouts | Implemented sets, reps, weights, timed work, rest, pause/resume, notes and recovery | Workout tests | No | No | Device interruption and timer validation | Local store, notifications if background |
| Workout history/analytics | Implemented session history, weekly volume/consistency and estimated 1RM | Workout tests | No | No | Cross-device history, data quality and trend validation | Reliable session data |
| Food diary/manual foods | Implemented local foods, meal snapshots, serving conversions and favourites | Nutrition domain/store/controller/screen tests | No | No | Cloud sync, data review/export/deletion | Food provenance |
| Calories/macros/fibre | Implemented kcal, protein, carbs, fat, fibre with unknown values preserved in nutrition | Nutrition tests | No | No | Broader micronutrients, source quality, clinical review | Trusted composition data |
| Water, recipes, saved meals | Implemented local dated water/goals, recipes, saved meals | Nutrition tests | No | No | Device and sync validation | Local persistence |
| Search/barcode | Partial: Open Food Facts search/barcode, scanner and typed fallback | Provider/screen tests with mocks | No | No | Live coverage, offline fallback, scan devices, provenance | Open Food Facts/network/camera |
| Photo food recognition | Development-only opt-in image flow with uncertain candidates and review | Flutter nutrition and backend recognition tests | No | No | Production provider, quality/evaluation, privacy and cost controls | AI provider, USDA, secure backend |
| Unified health dashboard | Implemented controller aggregation, dated summaries, goal editing, charts and rule-based insights | Dashboard widget/domain tests | No | No | Device accuracy, atomic goal writes, sync | Activity/nutrition/workout data |
| Shop catalogue/search | Demo/local catalogue by default; optional older shared API | Commerce/controller/catalog tests | No | No | Proto-owned catalogue, product data governance | Inventory/catalogue backend |
| Bag/checkout/address | Demo in-memory journey; optional older shared order API | Shopping/checkout tests | No | No | Durable cart/address, real payment, idempotency | Identity, orders, payment |
| Orders/delivery/returns | Local simulated status; optional shared order/delivery API; returns/refunds incomplete | Order/delivery/reliability tests | No | No | Real fulfilment, cancellation/refund flows | Orders, payment, logistics |
| WhatsApp OTP/accounts | No Proto implementation; local demo auth and opt-in shared development code are separate | Shared/demo auth tests only | No | No | Meta template, OTP, sessions, profile and consent | Meta Cloud API, database |
| Proto cloud sync | No working sync/API or database | No sync integration tests | No | No | Local-first sync, conflict rules, backup, deletion | Identity, database, APIs |
| AI agents/coaching | No orchestrator or production agents; only development nutrition recognition and rule-based insights | Recognition tests only | No | No | See section 14 | Auth, consent, reliable cloud data |

## 4. What works today

In Flutter, local activity session recording, local workout planning/logging/history, nutrition logging/water/recipes, and dashboard aggregation are backed by real controller and store code. Health Connect/HealthKit step **read requests** and Open Food Facts lookups are coded, subject to platform/provider availability. Commerce demo browsing, bag, checkout, profile/preferences and simulated orders work without a backend. The independent backend starts with a public health endpoint, OpenAPI, guarded routes, and optional development recognition under strict local constraints. Existing fixture screenshots demonstrate populated layouts at 360×800, 390×844, 412×915, and 430×932, plus some active/disconnected detail states; these are web fixture renders, not physical-device proofs.

## 5. What is partially implemented

- Steps depend on Health Connect/HealthKit data and an explicit Activity refresh. There is no direct phone pedometer collection, source onboarding, or dependable automatic sync. GPS tracking has recovery logic but its background behavior and distance accuracy need field verification. Calories use a 70 kg MET estimate, not measured energy expenditure.
- Nutrition search/barcode depends on community data; macro values may be incomplete. Photo recognition returns suggestions with uncertain portions and unknown nutrients; it is limited to development. Indian food hints are not a validated composition database. The client does not offer a complete micronutrient model.
- Workout plans/logs/analytics are local. Exercise instructions/media and personalized adaptation are absent. Dashboard goal saves span separate stores and can partially complete if one write fails.
- Commerce offers optional integration with a shared service but no Proto-owned durable commerce stack. The optional API product mapping can convert missing protein/serving/rating fields to zero, obscuring unknown data.

## 6. What is UI-only or mocked

Default commerce authentication, catalogue/order state, delivery state, and payment selection are demo behavior. The displayed card/UPI/pay-on-delivery choice does not execute a charge. A product image or price in the local catalogue is not evidence of live inventory or an enforceable offer. Nutrition AI suggestions are development-only and must be reviewed by the user before diary updates. No central AI Coach is wired to the application. Feature-shaped Prisma models and empty Nest modules are design scaffolding, not functioning APIs.

## 7. Automated test coverage

Flutter has 36 test files covering app navigation, commerce state and API adapters, activity, workouts, nutrition, dashboard and responsive widgets. A previous task in this conversation actually completed `flutter test` with **184 passed, 0 failed**, `flutter analyze` with no issues, `flutter build web`, and `flutter build apk --debug` successfully. Those are **prior verification**, not re-executed in this audit. The prior APK path was `flutter_app/build/app/outputs/flutter-apk/app-debug.apk`; its current existence/version was not certified here. This audit ran `node node_modules/typescript/bin/tsc --noEmit -p tsconfig.json` (exit 0) and `node --test test/infrastructure.test.cjs test/nutrition-recognition.test.cjs` (7 passed, 0 failed, exit 0) in `proto_backend/`. Tests use mocks/local HTTP; no live Meta, food, AI, payment, database, or device integration is established. No skipped backend tests were reported. Tests that could change data/configuration, migrations, package installation, and external-provider calls were not run under this audit's restrictions.

## 8. Physical-device verification

**None established by this audit.** Previous fixture screenshots in `flutter_app/docs/mobile-visual/` use mobile viewport dimensions, but do not prove native Android/iOS permissions, Health Connect/HealthKit reads, GPS background operation, scanner/camera behavior, persistent storage across upgrades, or push notifications. The reported Android step failure remains open. No physical device was available or exercised for this audit.

## 9. Not implemented

Proto-owned account/WhatsApp OTP endpoints, database provisioning and migrations, cloud sync, multi-device conflict handling, account export/deletion, production AI orchestration/agents, production photo recognition, live payments, inventory reservation, refunds/returns, fulfilment integration, push notifications, production observability and deployment are absent. The backend has no working activity/workout/nutrition diary, dashboard, commerce, user or notification CRUD APIs. No production end-to-end journey is demonstrated.

## 10. Known bugs and technical debt

1. Android physical-device steps reportedly did not calculate; the root cause has not been reproduced. Activity loading restores local snapshots but does not automatically fetch fresh steps.
2. Missing Health Connect steps may reflect unavailable provider, denied permission, no step-writing source, stale local snapshot, or exclusion of manually entered data (`includeManualEntry: false`). These are hypotheses requiring device evidence.
3. Optional live commerce mapping turns some absent nutrition/product values into zero; unknown should be preserved and labelled.
4. Dashboard edits three separate stores without a cross-store transaction; partial success requires explicit recovery.
5. Local-only health stores lack account-linked backup, sync, export/deletion and migration strategy. Commerce demo repositories reset with process lifetime.
6. Cross-drive Kotlin incremental compilation was disabled at project level in `android/gradle.properties`; this is an environment workaround already present. Future Kotlin/Gradle upgrades should be verified without changing application architecture.

## 11. Android steps issue investigation

The native path is `ActivityScreen` → `ActivityController.refreshSteps()` → native health source → `health.Health` permission/status checks → `getTotalStepsInInterval(day, end, includeManualEntry: false)` for seven days → local snapshots → Activity/dashboard summaries. Android declares `android.permission.health.READ_STEPS` and a Health Connect rationale/query. `ActivityScreen.initState()` calls `controller.load()` only; the user must tap the Connect/refresh control to request access and update snapshots. Dashboard refreshes with `requestAccess: false`, so it cannot initiate a missing permission grant. There is no direct step sensor reader; Health Connect must contain step records from a source app. Missing data is kept null in Activity/dashboard rather than fabricated as zero.

**Exact reproduction/verification plan for the next implementation milestone:** on a physical supported Android phone, install the same debug build and record OS, Health Connect version/status, Proto version, timezone, and step-writing app. Confirm Health Connect itself shows recorded non-manual steps for today and prior days. Open Activity before permission, record state; tap Connect/refresh, grant `READ_STEPS`, and compare all seven Proto totals to Health Connect automatic-source totals with matching day boundaries. Revoke permission and retry; repeat with no writer and with manually entered steps to test the exclusion rule. Restart the app and compare Activity versus Dashboard before and after manual refresh. Record SDK availability, permission result, each interval and returned total via a diagnostic build/logging approved in that milestone; test denial, provider unavailable, date rollover and background/foreground transitions. The current audit cannot identify a single confirmed cause or claim a fix.

## 12. External providers and credentials

| Dependency | Current state | Future configuration/action |
|---|---|---|
| Health Connect / HealthKit | Native read adapters; user/provider data and permission required | Device availability, consent, source attribution and tests; no server credential |
| GPS/location | Geolocator and manifest/Info.plist declarations | Device permissions and background policy verification |
| Open Food Facts | Client search/barcode integration | Network reliability, attribution, quality review; no secret shown here |
| OpenAI vision + USDA FoodData Central | Development backend recognition only | `PROTO_AI_DEV_ENABLED`, `PROTO_AI_DEV_TOKEN`, `OPENAI_API_KEY`, `OPENAI_VISION_MODEL`, `USDA_FDC_API_KEY`; production policy/provider design needed |
| Official Meta WhatsApp Business Platform Cloud API | Not integrated | Business account, approved authentication template, access credential, webhook verification, phone configuration and cost/rate policy; no contact made |
| Managed database/cloud | Prisma schema only | `PROTO_DATABASE_URL`, hosting, backups, migrations and secret manager |
| Proto backend/client origins | Development defaults only | `PROTO_SERVICE_API_BASE_URL`, `PROTO_SERVICE_PRODUCTION_API_BASE_URL`, `PROTO_BACKEND_PORT`, `PROTO_CORS_ORIGINS`; secure deployed endpoints |
| Shared commerce API | Opt-in legacy/shared adapter; not Proto-owned | `PROTO_API_BASE_URL`, `PROTO_PRODUCTION_API_BASE_URL`, `PROTO_LIVE_AUTH`, `PROTO_LIVE_CATALOG`, `PROTO_LIVE_ORDERS`, `PROTO_LIVE_DELIVERY_STATUS`; migration plan that leaves Loader unchanged |
| Payment/logistics/push | No production integration | Provider accounts, webhook secrets, fulfilment contracts, device messaging; provider selection pending |

Only environment-variable **names** are included. No values, credentials, messages, paid API calls or external account actions were used.

## 13. Backend and database readiness

NestJS 11 starts with validated environment, global request validation, sanitized errors, explicit CORS, OpenAPI, and a guard that rejects routes unless marked public. `GET /api/v1/health` is a liveness endpoint. `POST /api/v1/nutrition/recognize` is public at the decorator level but additionally requires development mode, loopback request, runtime token, payload type/size validation and an in-memory five-per-hour limit; it is disabled by default and in production. OpenAI Responses is called with storage disabled, and USDA exact-name candidates supply nutrients where matched; no image is stored by this code. This is not a production inference service or account-scoped rate limiter.

`prisma/schema.prisma` proposes PostgreSQL models for users/profile/consent, commerce, activity/source/sync, workouts, nutrition, notification and audit events. No Prisma migrations, instantiated Prisma client, provisioned database, backup/restore drill, or persisted API endpoint is evidenced. `PROTO_DATABASE_URL` is required by config for production but does not make persistence operational. Auth, users, commerce, activity, workouts, dashboard and notifications module boundaries contain no working controllers. Backend deployment readiness therefore stops at buildable infrastructure and two small test suites; production identity, authorization, data storage, observability, queues, webhook handling, and operations are missing.

## 14. AI ecosystem readiness

| Intended agent | Exists today / partial | Missing | Backend, Flutter, providers and complexity |
|---|---|---|---|
| Central Proto AI Orchestrator | None | Routing, consent-aware context, policy, memory boundaries, agent contracts and evaluation | Auth, cloud data APIs, orchestrator endpoint and transparent UI; provider credentials; **high** |
| Nutrition Intelligence | Development-only photo candidate extraction + USDA match; barcode/food search is non-agent functionality | Production model, robust portions, Indian foods, meal planning, provenance, evaluation | Secure image API, food database, confirmed diary mutation UI, OpenAI/alternative + USDA; **high** |
| Workout Intelligence | No agent; local plans/templates are deterministic | Personalized plans, adaptive progression, safety constraints | Workout history/goal APIs, plan proposal/review UI, model provider; **high** |
| Activity Intelligence | No agent; dashboard insights are local rules | Movement analysis, individualized goals and explanations | Accurate source-attributed steps/GPS, context API, insight review UI, model provider; **medium-high** |
| Proto Personal Coach | No agent | Cross-domain daily/weekly plan, approved adjustments, longitudinal context | Orchestrator + all specialists, consent, notifications, coach UI, model provider; **very high** |

No production prompt/version registry, agent authorization boundary, evaluation dataset, prompt-injection defense, cost budget, model telemetry, or user-context retrieval exists. The development recognition tests cover guards and candidate uncertainty, not real provider quality. Consequential diary, workout, or goal changes must remain proposals until a user confirms them.

## 15. Commerce readiness

The Shop has navigation, categories/search/details, product images/price display, bag and checkout screens, addresses, local order history and profile UI. The default repositories supply demo catalogue and in-memory state; there is no durable Proto catalogue, stock authority, offer engine, cart, order ledger, fulfilment or payment settlement. Optional older shared-service adapters can authenticate with a development code and read catalogue/orders/delivery, but flags default off, the auth token is memory-only, and this is not an independent Proto backend implementation. No actual charge, inventory reservation, shipment, cancellation/refund/return workflow or nutrition-to-product matching is verified. Payment screens should be labelled and tested as demo until a provider-backed transaction and webhook reconciliation exist. Commerce can progress with catalogue schema/content, product nutrient provenance, UX/accessibility, and contract tests in parallel; production checkout requires identity, durable orders, inventory, payment and fulfilment infrastructure.

## 16. Security and production-readiness gaps

The backend's fail-closed guard, validation, restrictive development recognition endpoint and explicit CORS are useful foundations. They do not replace implemented user authentication, per-user authorization, secure token lifecycle, database row ownership, durable rate limiting, abuse monitoring, provider webhook verification, secret management, encrypted transport/storage and data-retention rules. Flutter local health data has no documented encryption, cloud backup, export/deletion or migration recovery. Consent must be granular for Health Connect/HealthKit, AI image use, cloud sync, notifications and commerce; avoid sending sensitive health context to AI without informed consent. Build/deployment need environment separation, automated releases, observability, incident response, data backup/restore and accessibility/performance validation. No production certification follows from a successful debug build or unit tests.

## 17. Feature dependency map

```mermaid
flowchart LR
  A[Physical-device steps/GPS and local data quality] --> B[Trusted health summaries]
  B --> C[Health cloud APIs and sync]
  D[Database provision + migrations] --> E[WhatsApp OTP + accounts]
  E --> C
  D --> C
  C --> F[Consent-aware AI orchestrator]
  F --> G[Nutrition, workout, activity agents]
  G --> H[Personal Coach]
  D --> I[Proto catalogue, orders and inventory]
  E --> J[Durable customer checkout]
  I --> J
  J --> K[Payment + fulfilment + returns]
```

Local health fixes and commerce catalogue/content work can proceed without cloud identity. Production AI and cross-device features require trustworthy data, consent, accounts and durable APIs. Commerce production orders require shared identity/database and provider integrations.

## 18. Risks and blockers

1. **Unreproduced Android step failure:** no physical-device evidence, source provenance or permission trace; automatic step availability is outside the app's direct control.
2. **No Proto-owned persistent backend:** schema exists without database/migrations/CRUD; sync, accounts and durable orders cannot proceed safely.
3. **No official WhatsApp OTP integration:** approved Meta template, credentials, anti-abuse controls and token lifecycle are all missing.
4. **Unvalidated nutrition/AI data:** community food gaps, uncertain portions, development-only provider, and absent production privacy/evaluation controls.
5. **Commerce settlement gap:** default demo repositories, no stock authority, payment reconciliation, fulfilment or refund process.

Secondary risks: local data loss across devices, background GPS battery/permission behavior, Android/iOS policy changes, incomplete accessibility, dashboard partial goal saves and absent operational monitoring. Provider costs and approvals may affect sequencing; no budget assumption is made.

## 19. Recommended implementation sequence

**Priority 1 — Health, fitness and nutrition completion.** First reproduce Android steps on a physical device, decide source/refresh behavior, and verify iOS HealthKit and GPS background recovery. Fix data provenance and stale snapshots; preserve null for unknown. Then complete device-backed workout recovery, nutrition source/Indian coverage and cross-screen consistency. This yields trustworthy local data before sync or AI.

**Priority 2 — Identity and cloud foundation.** Provision managed PostgreSQL and controlled migrations; implement server-side auth/authorization, consent/profile and official WhatsApp OTP with approved template; then design idempotent local-first sync and conflict rules, migration/export/deletion and multi-device tests. Guest mode remains useful before login.

**Priority 3 — AI ecosystem.** Establish consent-aware, account-scoped AI gateway, evaluation and cost controls. Productionize Nutrition Intelligence first because a guarded prototype exists; add Workout and Activity agents on validated histories. Add the orchestrator and Personal Coach only after agent contracts and reliable data are proven. All mutations require explicit approval.

**Priority 4 — Commerce in parallel.** Catalogue content, product nutrition provenance, search and UX/contract testing can advance alongside priorities 1–2. Durable cart, address and orders follow identity/database; stock/payment/webhooks/fulfilment/refunds follow order infrastructure. Do not mutate Loader or depend on its database as Proto's persistence layer.

**Priority 5 — Notifications, analytics and production readiness.** Add notification consent/scheduling only after account/device registration and useful events. Complete security review, observability, backups, accessibility, performance, device matrix, CI/CD, release policy and incident operations before claiming production readiness.

## 20. Suggested milestones and acceptance criteria

Each milestone below is a proposed **future** implementation gate; none is authorized or completed by this audit.

| Milestone (priority) | Objective, scope and expected deliverables | Dependencies | Acceptance criteria and automated tests | Physical-device verification | Credentials/infrastructure and risks |
|---|---|---|---|---|---|
| M1: trusted local health (P1) | Diagnose Android steps; improve permission/source/refresh and data provenance; verify GPS recovery, workout persistence, nutrition unknowns and dashboard consistency. Deliver documented behavior and regression tests. | Existing Flutter controllers/stores, test devices | Correct seven-day totals against source, no false zero, no duplicate GPS totals, restart-safe sessions, consistent dashboard; unit/widget/integration tests for denial, absence, date rollover, interruption | Android Health Connect with writer and empty/denied states; iOS HealthKit; GPS foreground/background; 360–430 px UI | No provider credential; device availability, platform policies, battery/accuracy risk |
| M2: database and identity (P2) | Provision managed PostgreSQL, review Prisma schema/migrations, build Proto auth/users/profile/consent APIs, official WhatsApp OTP, token refresh/revoke. Deliver documented migrations and guest-to-account flow. | Backend security foundation; approved Meta account/template | OTP TTL/hash/rate limits, replay prevention, authorization isolation, migration rollback, profile/consent tests; API and security integration tests | Android/iOS signup, denial, reinstall and token renewal | `PROTO_DATABASE_URL`, Meta credentials/templates, managed secrets/hosting; provider approval/abuse risk |
| M3: local-first cloud sync (P2) | Implement versioned activity/workout/nutrition APIs, sync cursors, conflict resolution, export/deletion, backups and reconciliation. | M1 trustworthy local data, M2 account/database | Offline edits converge deterministically across two accounts/devices without data leakage or duplicate sessions; contract, conflict, migration and restore tests | Two physical devices, offline/online, timezone change, reinstall | Managed DB/storage/monitoring; merge and privacy risk |
| M4: nutrition intelligence (P3) | Production image inference, composition/portion provenance, Indian food evaluation, barcode reconciliation and user-confirmed diary proposals. | M3 data/consent, food catalogue, AI gateway | Measured benchmark accuracy, unknown-value preservation, explicit confirmation, safe failure, bounded cost; provider-mock, adversarial and evaluation tests | Camera/gallery/network/offline on Android/iOS | Model provider, USDA/food licence, secure image handling; bias/cost/privacy risk |
| M5: activity + workout intelligence (P3) | Specialized agents generate explainable movement insights and progressive workout proposals using validated histories. | M1/M3, AI gateway and consent | Recommendations grounded in source data, safety limits, no unapproved plan change; prompt/version and evaluation tests | Review/accept/reject flows on devices | Model provider and monitoring; unsafe recommendation risk |
| M6: orchestrator + coach (P3) | Coordinate specialized agents and deliver coherent daily/weekly plans with scoped context and approval. | M4/M5, consent/identity | Cross-domain consistency, provenance, privacy scope, explicit approvals and rollback; orchestration/evaluation tests | Device journeys with real histories | Model budget/telemetry; context leakage risk |
| C1: catalogue and content (P4, parallel with M1/M2) | Build Proto-owned product taxonomy, images, price/offer and nutrition provenance; improve Shop search/detail/accessibility. | Content rights and catalogue schema; database for persistence | No fabricated nutrition zero, valid prices/images, search/category contract tests | Android/iOS storefront and small-screen checks | Product/media rights, inventory feed; content-quality risk |
| C2: checkout and fulfilment (P4, after M2/C1) | Durable cart/address/order APIs, stock reservation, payment gateway/webhooks, shipment and cancellation/refund/return workflows. | Identity/database, C1, payment/logistics contracts | Idempotent orders, reconciled payments, stock correctness, auditable refunds; API/webhook/e2e tests | Full paid sandbox checkout and recovery on both platforms | Payment/logistics credentials and legal operations; financial/regulatory risk |
| R1: production release (P5) | Notifications, privacy controls, analytics, monitoring, CI/CD, backups, performance/accessibility and release runbooks. | Stable M3 and chosen AI/commerce scope | Security review, restore drill, load/error budgets, accessibility and release gates; CI regression and operational tests | Device matrix and release-candidate smoke tests | Hosting, push credentials, observability; operational risk |

**Verification boundary:** current backend typecheck and 7 tests passed during this audit. Prior Flutter test/analyze/web/APK results are recorded from the earlier task. No physical-device test, provider call, database migration or production deployment was performed. This document is the only repository artifact created for the audit.

## 21. Milestone 8 implementation update (17 December 2026)

This section supersedes the GPS and sharing statements in the 16 December audit snapshot above. Proto now has a dedicated walking/running/cycling tracking screen, distinct moving and total elapsed time, stricter GPS filtering, reliable-only elevation gain, confirmed deletion of local activities, a larger proportion-preserving offline route plot, and completed-activity summaries. Share previews render the actual local route in Story, Portrait and Square formats with two Proto designs, route privacy controls, optional statistics, PNG export, Android MediaStore save and the native share sheet. The Android step-counter service and ledger were not changed. See `flutter_app/docs/gps-activity-sharing.md` for calculations, platform boundaries and privacy behavior.

Milestone 8 verification: `dart format` completed; `flutter analyze --no-pub` reported no issues; the full Flutter suite passed 207 tests; Android debug APK and Flutter web builds succeeded. An isolated mock fixture rendered both designs in all three export formats for visual inspection. The final APK was installed with `adb install -r --user 0` on the Samsung SM-G781B and launched without clearing app data.

The Share Activity extension adds an Activity Sticker mode without replacing Activity Card. It renders the local GPS route and key statistics into a cropped transparent PNG in three color variants, with statistics-only output when there is no GPS route. The same route privacy controls apply. The mode offers Save, Copy, native Share, and direct Instagram Stories when a Meta App ID is provided through `PROTO_INSTAGRAM_APP_ID` at build time; otherwise Instagram falls back to native Share. Android and iOS platform bridges are implemented. The sticker extension passed Flutter analysis, the full 211-test Flutter suite, the web build, and the Android debug APK build. Isolated populated mobile screenshots and sticker PNGs were generated; automated tests checked transparency, variants, and route privacy. The iOS bridge and direct Instagram handoff remain unverified on this Windows host; see `flutter_app/docs/gps-activity-sharing.md`.

The public Meta App ID for direct Instagram Stories is now in one build-time source, `flutter_app/config/meta_app_id.json`. Android checks that the Stories PNG intent resolves, passes a `content://` sticker URI with read access, and reports only that the composer handoff opened. iOS validates the numeric ID and uses its existing Stories pasteboard handoff. Tests cover injected configuration, invalid configuration, Android channel arguments, native fallback, and sticker privacy. Android composer display was user-verified; iOS compilation remains pending. Exact build commands are in `flutter_app/docs/gps-activity-sharing.md`.

Meta App ID verification on 22 December 2026: `dart format` and `flutter analyze --no-pub` completed cleanly; the configured Flutter suite passed 217 tests; configured Android debug APK and Flutter web builds succeeded. The configured APK was installed without clearing app data on Samsung SM-G781B, Proto launched, and Android resolved Instagram's `ADD_TO_STORY` PNG handler. The user reported that the transparent sticker appeared in the Instagram Stories composer, cancelling returned safely to Proto, and the separate native Share action opened Android's share sheet. The iOS native bridge has not been compiled or run on this Windows host.

The user physically tested a walking session on that Samsung and reported recorded distance, pace, elevation gain and a route trace. The user also reported that Pause, Resume, Finish, Share preview, Save image and the Android share sheet worked. These are user-observed results; no measured-distance comparison or long-duration field log was captured. Running, cycling, locked-screen/background continuity, airplane-mode GPS, interruption/reboot, signal loss, all export aspect ratios, location privacy options and step independence remain pending physical checks. Automated tests and builds do not establish those outcomes. No Proto backend, Loader, cloud sync, Health Connect or Samsung Health integration was added.
