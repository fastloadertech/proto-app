# Proto commerce ↔ Loader delivery boundary

## Existing behavior

The canonical Flutter app's optional live auth, catalog, orders, and delivery status use the existing backend in `D:\loader-app\backend`. That backend currently stores customer orders and Loader delivery jobs in one PostgreSQL database and creates both in one transaction. Its order creation can immediately expose a delivery job with a placeholder pickup location and zero delivery fee. Milestone 1 does not alter or redirect those flows and does not access Loader's production database.

## Proposed ownership

- **Proto backend/database:** customer identity and profile, catalog, inventory, quotes, orders, payments, customer-facing delivery projection, and health data.
- **Loader backend/database:** driver identity, dispatch, assignment, operational delivery state and route information. Loader must not own Proto's order of record.
- **Boundary:** authenticated, versioned API or durable event delivery. Include an opaque Proto order ID, correlation ID, schema version, and idempotency key; never share database credentials or cross-database foreign keys.

## Future sequence

1. Proto validates customer, serviceability, stock, address, price, fee, and payment or cash-on-delivery policy. It stores the order plus a dispatch outbox event transactionally. Pending orders are not silently sent to drivers.
2. A worker sends a signed/authenticated dispatch command to Loader with a stable idempotency key. Loader creates at most one delivery job per Proto order and returns its own job ID. Proto stores this as an external mapping/projection.
3. Loader sends authenticated, sequenced status events to Proto. Proto verifies signature, order mapping, valid transition and event ID, then updates its customer projection idempotently. The customer app reads Proto's order and projection.
4. Retries use exponential backoff and a dead-letter/operations queue. Lost responses are resolved by querying Loader with the correlation key, not by issuing a new unkeyed job. Duplicate/out-of-order callbacks are ignored or reconciled by sequence.
5. Cancellation and refund paths explicitly reconcile reserved stock, payment state and Loader cancellation. A periodic reconciliation compares Proto order projections with Loader job states and alerts on divergence.

This is a design, not an implemented dispatch workflow. Existing commerce migration needs a separate data inventory, dual-read or cutover plan, rollback strategy, and staging verification. No Loader files or infrastructure change in Milestone 1.
