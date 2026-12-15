const assert = require('node:assert/strict');
const { test } = require('node:test');
const { validateEnvironment } = require('../dist/config/environment.js');
const { createApp } = require('../dist/bootstrap.js');
const { ProtoAuthGuard } = require('../dist/auth/auth.guard.js');
const { Reflector } = require('@nestjs/core');

test('configuration requires an explicit production database and safe origins', () => {
  assert.equal(validateEnvironment({}).PROTO_BACKEND_PORT, 3201);
  assert.throws(() => validateEnvironment({ NODE_ENV: 'production' }), /PROTO_DATABASE_URL/);
  assert.throws(() => validateEnvironment({ PROTO_DATABASE_URL: 'http://example.test/db' }), /PostgreSQL/);
  assert.throws(() => validateEnvironment({ PROTO_CORS_ORIGINS: '*' }), /explicit/);
  assert.throws(() => validateEnvironment({ PROTO_BACKEND_PORT: '0' }), /port/);
  const config = validateEnvironment({
    NODE_ENV: 'production',
    PROTO_DATABASE_URL: 'postgresql://example:example@localhost:5432/proto_test',
    PROTO_CORS_ORIGINS: 'https://app.example.test',
  });
  assert.deepEqual(config.PROTO_CORS_ORIGINS, ['https://app.example.test']);
});

test('authentication foundation fails closed for non-public routes', () => {
  const guard = new ProtoAuthGuard(new Reflector());
  const context = {
    getHandler: () => function protectedHandler() {},
    getClass: () => class ProtectedController {},
  };
  assert.throws(() => guard.canActivate(context), /not available yet/);
});

test('health endpoint and OpenAPI document run without a database', async () => {
  const app = await createApp();
  await app.listen(0, '127.0.0.1');
  const address = app.getHttpServer().address();
  const base = `http://127.0.0.1:${address.port}`;
  try {
    const health = await fetch(`${base}/api/v1/health`);
    assert.equal(health.status, 200);
    assert.deepEqual(await health.json(), { data: { service: 'proto-api', status: 'ok' } });
    const document = await fetch(`${base}/api/v1/docs-json`);
    assert.equal(document.status, 200);
    const openApi = await document.json();
    assert.ok(openApi.paths['/api/v1/health']);
    assert.equal(openApi.paths['/api/v1/orders'], undefined);
    const missing = await fetch(`${base}/api/v1/orders`);
    assert.equal(missing.status, 404);
    const error = await missing.json();
    assert.equal(error.error.statusCode, 404);
    assert.equal(typeof error.timestamp, 'string');
  } finally {
    await app.close();
  }
});
