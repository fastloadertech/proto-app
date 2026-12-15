# Architecture and module boundaries

## Current state

`src/app.module.ts` registers authentication, users, commerce, activity, workouts, nutrition, dashboard, notifications, and health modules. Domain modules are empty boundaries in Milestone 1; they expose no pretend CRUD functionality. The health module is the only business-independent controller. Configuration is validated at startup, and the global validation pipe, error filter, and fail-closed auth guard are ready for future endpoints.

Proto's backend and database are independent of Loader. The existing Flutter commerce integrations still call the prior shared backend until an approved migration. The two environments must use different URLs and credentials. The design does not rely on cross-database joins or foreign keys.

## Later module ownership

| Module | Owns | May request from |
|---|---|---|
| Auth | Verified identity, sessions, role enforcement | Users |
| Users | Profiles, preferences, consent, devices, goals | Auth principal |
| Commerce | Catalog, cart, quote, inventory, order, payment, coupon | Auth, integration outbox |
| Activity | Steps, sessions, route points, import provenance | Consent, auth |
| Workouts | Exercise library, plans, schedule, logs | Auth |
| Nutrition | Food source data, meal/water logs, targets | Auth |
| Dashboard | Read-only summary composition | Activity, workouts, nutrition, commerce summary interfaces |
| Notifications | Device registrations, preferences, delivery jobs | Domain events |

Domain modules should expose narrow service interfaces or events. Dashboard does not write another module's records. API DTOs are versioned at `/api/v1`; persistence models should not be returned directly. Asynchronous integration events need durable outbox delivery and idempotent receivers. Auth must be implemented before exposing protected routes.

## Security and operations gates

Add short-lived, verified sessions, server-side authorization and revocation, audit logging, request limits, private data encryption, retention and deletion policies, observability, backups, and deployment controls before production. A liveness response does not prove database readiness. A readiness endpoint should be added only once a real database integration is implemented and can be checked safely.
