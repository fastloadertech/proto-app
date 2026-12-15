const test = require('node:test');
const assert = require('node:assert/strict');
const {validateImage, parseVisionItems} = require('../dist/nutrition/recognition.service');
const {validateEnvironment} = require('../dist/config/environment');
const {RecognitionController} = require('../dist/nutrition/recognition.controller');

test('development AI stays disabled by default and cannot run in production', () => {
  assert.equal(validateEnvironment({NODE_ENV: 'development'}).PROTO_AI_DEV_ENABLED, false);
  assert.throws(() => validateEnvironment({NODE_ENV: 'production',
    PROTO_DATABASE_URL: 'postgresql://u:p@localhost/db', PROTO_CORS_ORIGINS: 'https://example.com',
    PROTO_AI_DEV_ENABLED: 'true'}));
});

test('photo payload rejects type mismatch and oversized input', () => {
  assert.throws(() => validateImage('not base64', 'image/jpeg'));
  assert.throws(() => validateImage(Buffer.alloc(2 * 1024 * 1024 + 1).toString('base64'), 'image/jpeg'));
  assert.throws(() => validateImage(Buffer.from([0xff, 0xd8, 0xff, 0]).toString('base64'), 'image/png'));
  assert.equal(validateImage(Buffer.from([0xff, 0xd8, 0xff, 0]).toString('base64'), 'image/jpeg').mime,
    'image/jpeg');
});

test('AI candidates preserve uncertainty and reject malformed quantities', () => {
  const items = parseVisionItems({items: [{name: 'Idli', ingredients: [], grams: null,
    confidence: null}]});
  assert.equal(items[0].grams, null);
  assert.throws(() => parseVisionItems({items: [{name: 'Idli', ingredients: [],
    grams: -50, confidence: 0.9}]}));
  assert.throws(() => parseVisionItems({items: Array(9).fill({name: 'Food',
    ingredients: [], grams: null, confidence: null})}));
});

test('development endpoint enforces loopback, token and five-request hourly limit', async () => {
  const token = '0123456789abcdef0123456789abcdef';
  const config = {get(name) { return name === 'PROTO_AI_DEV_ENABLED' ? true : token; }};
  const service = {recognize: async () => []};
  const controller = new RecognitionController(config, service);
  const image = Buffer.from([0xff, 0xd8, 0xff, 0]).toString('base64');
  const body = {imageBase64: image, mimeType: 'image/jpeg'};
  const request = (ip, supplied) => ({socket: {remoteAddress: ip},
    header: () => supplied});
  await assert.rejects(controller.recognize(request('192.0.2.1', token), body));
  await assert.rejects(controller.recognize(request('127.0.0.1', 'wrong'), body));
  for (let i = 0; i < 5; i++) {
    assert.deepEqual(await controller.recognize(request('127.0.0.1', token), body),
      {data: {items: []}});
  }
  await assert.rejects(controller.recognize(request('127.0.0.1', token), body),
    (error) => error.getStatus() === 429);
});
