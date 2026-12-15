# Proto backend — Milestone 1 foundation

Milestone 4 adds a disabled-by-default, development-only nutrition photograph recognition route. It requires loopback access, a runtime development token, per-process request limits, a private OpenAI vision key and USDA FoodData Central key. See [Flutter nutrition setup](../flutter_app/docs/nutrition-mvp.md). It does not create a nutrition database or change commerce routing.

This is Proto's independent NestJS service. It imports no Loader code and has no active database connection or migrations. `prisma/schema.prisma` is a design proposal. Process health and OpenAPI documentation are available by default; the nutrition recognition route requires explicit development configuration. Provider credentials are read only on the backend.

## Local setup

1. Use Node.js 22 or newer. Run `npm install` in this directory.
2. Copy `.env.example` to `.env` and replace sample values with local settings. Do not use Loader's URL or credentials. A database is **not** needed to run the health endpoint. `PROTO_DATABASE_URL` is required for Prisma schema validation and for future data modules; create a dedicated Proto PostgreSQL database only when the database implementation milestone is approved.
3. Run `npm run build`, then `npm start`, or `npm run start:dev` for local development. Default port: `3201`.
4. Check `GET http://localhost:3201/api/v1/health` and the OpenAPI UI at `http://localhost:3201/api/v1/docs`.
5. Run `npm test` for infrastructure unit/HTTP checks. Run `npm run prisma:validate` after setting a **Proto-specific** `PROTO_DATABASE_URL`. Validation reads the schema; it does not apply migrations.

The `.env` file is ignored. No `DATABASE_URL` setting is consumed. Never point `PROTO_DATABASE_URL` at Loader's database. Set `PROTO_CORS_ORIGINS` to explicit web origins. Production requires a valid database URL and HTTPS CORS origins; there is no production auth or data functionality yet.

## Implemented API

| Endpoint | Meaning |
|---|---|
| `GET /api/v1/health` | Process liveness only; returns `{ "data": { "service": "proto-api", "status": "ok" } }` |
| `GET /api/v1/docs` | OpenAPI UI |
| `GET /api/v1/docs-json` | OpenAPI document |

Errors use `{ "error": { "code", "message", "statusCode" }, "path", "timestamp" }`. Unexpected server errors are sanitized. Request validation is globally configured. A global auth guard allows only routes marked public and denies other routes until Proto authentication is implemented. Roles are declared but not granted. Swagger documents only implemented routes.

## Design documents

- [Architecture](docs/architecture.md)
- [Database design](docs/database-design.md)
- [Future API contracts](docs/api-contracts.md)
- [Tracking feasibility](docs/tracking-feasibility.md)
- [Commerce and Loader boundary](docs/commerce-loader-boundary.md)
- [Flutter integration](docs/flutter-integration.md)
