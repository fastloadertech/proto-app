# API contracts

## Implemented in Milestone 1

`GET /api/v1/health` returns HTTP 200 and `{ "data": { "service": "proto-api", "status": "ok" }`. `/api/v1/docs` and `/api/v1/docs-json` expose only implemented routes. Error responses use the envelope in the README. The health endpoint is public; other application routes will require verified Proto authentication. No customer, order, or health endpoint is implemented yet.

## Proposed v1 resource map — no routes exist yet

| Module | Proposed resources | Rules to settle before implementation |
|---|---|---|
| Auth | `POST /auth/challenges`, `POST /auth/sessions`, `DELETE /auth/sessions/current` | Verified phone/email control, rate limits, token rotation/revocation, client transport |
| Users | `GET/PATCH /me`, `GET/PATCH /me/preferences`, `GET/PUT /me/consents`, `GET/PUT /me/goals` | Owner-only, explicit consent, audit, data export/deletion |
| Commerce | `GET /catalog/*`, `GET/PUT /cart`, `POST /orders`, `GET /orders`, `GET /orders/{id}` | Server quote, inventory, payment, idempotency, owner scope |
| Activity | `GET/POST /activities`, `GET/POST /steps/imports`, `GET /activity/summary` | Source IDs, time zones, deduplication, route privacy |
| Workouts | `GET /exercises`, `GET/POST /workout-plans`, `GET/POST /workout-sessions` | Versioned plans and offline client keys |
| Nutrition | `GET /foods`, `GET/POST /meals`, `GET/POST /water`, `GET/PUT /nutrition/targets` | Food provenance, portions and units, nutrient snapshots |
| Dashboard | `GET /dashboard/summary` | Read-only composition of domain summaries |

Future success responses should use `{ "data": ... }`; lists can add `page` metadata. Errors use `{ "error": { "code", "message", "statusCode" }, "path", "timestamp" }`. Validate DTOs with whitelist and forbidden unknown properties. Define optimistic versioning and idempotency semantics per write endpoint before implementation. Do not derive API behavior from the proposed Prisma schema alone.
