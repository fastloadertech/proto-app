# Proposed Proto PostgreSQL schema

[`prisma/schema.prisma`](../prisma/schema.prisma) is a design deliverable. No migration or database creation has occurred. Prisma groups models by domain comments. Every table has a UUID key except no special join-key tables; domain-specific external IDs and client keys support deduplication. Most mutable records have creation and update timestamps.

| Domain | Models |
|---|---|
| Identity | `User`, `UserProfile`, `UserPreference`, `HealthConsent`, `ConnectedDevice`, `UserGoal` |
| Commerce | `Category`, `Product`, `InventoryReference`, `Address`, `Cart`, `CartItem`, `Order`, `OrderItem`, `Payment`, `Coupon`, `CouponRedemption` |
| Activity | `ActivitySession`, `GpsRoutePoint`, `StepRecord`, `StepDailyAggregate`, `ActivityGoal`, `HealthSourceRecord`, `SyncCursor` |
| Workouts | `ExerciseCategory`, `Exercise`, `WorkoutPlan`, `WorkoutPlanExercise`, `ScheduledWorkout`, `WorkoutSession`, `ExerciseLog`, `SetLog` |
| Nutrition | `Food`, `Nutrient`, `FoodNutrient`, `ServingSize`, `Meal`, `MealItem`, `NutritionTarget`, `WaterIntake` |
| Platform | `Notification`, `DeviceRegistration`, `AuditLog`, `IntegrationEvent` |

## Key design rules

- Commerce prices and nutrient values use exact decimal types. Orders keep immutable item prices and address snapshots; meal items keep nutrient snapshots. Payment attempts are separate from orders.
- `Order(userId, idempotencyKey)`, client keys on activity/workout/meal/water records, and source-specific external IDs prevent repeated offline submissions and imports. The server must reject the same idempotency key with a different request hash.
- GPS points have `(sessionId, sequence)` uniqueness. Step aggregates are unique per user, local date, and source. Data provenance is retained in health source records. Sync cursors are unique per user, source key, and data type; expired platform cursors must trigger bounded rereads and deduplication.
- User-owned health and diary records cascade on account deletion. Financial orders and redemptions restrict deletion; an approved retention and anonymization workflow must handle them before removing a user. Audit and integration records must avoid unnecessary personal payloads.
- The schema expresses uniqueness and relations. Additional SQL checks are needed before migration for positive quantities, nonnegative prices and distances, valid coordinates, chronological intervals, percentage bounds, one default address per user, and one active goal/target per interval. Prisma schema syntax cannot express all of these checks.
- `IntegrationEvent` is a proposed transactional outbox. Loader references appear as opaque IDs in event payloads or future mapping records, never cross-database foreign keys.

## Before any migration

Review data retention, personally identifiable route precision, nutritional source licensing, unit conversions, index cardinality, order cancellation and stock invariants, and how existing commerce data will migrate. Produce a reviewed SQL migration and test against a new Proto staging database only after separate approval. Do not point this schema at Loader's database.
