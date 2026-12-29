'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { createSafepay, validSignature } = require('../src/safepay');

function client(replies, log = []) {
  return createSafepay({ apiKey: 'sec_x', secretKey: 'secret', returnUrl: 'https://example.com/back',
    request: async (url, o) => { log.push({ url, ...o }); const r = replies.shift(); return { ok: r.status === 200, status: r.status, json: async () => r.body }; } });
}

test('session and checkout link follow the Safepay protocol', async () => {
  const log = [];
  const s = client([{ status: 200, body: { data: { tracker: { token: 'track_1' } } } }, { status: 200, body: { data: 'tbt_1' } }], log);
  assert.equal(await s.createPayment({ rupees: 1500, orderId: 'DON-1' }), 'track_1');
  const body = JSON.parse(log[0].body);
  assert.equal(log[0].url, 'https://sandbox.api.getsafepay.com/order/payments/v3/');
  assert.equal(body.amount, 150000); assert.equal(body.currency, 'PKR'); assert.equal(body.metadata.order_id, 'DON-1');
  assert.equal(log[0].headers['X-SFPY-MERCHANT-SECRET'], 'secret');
  const u = new URL(await s.checkoutUrl({ tracker: 'track_1', orderId: 'DON-1' }));
  assert.equal(u.origin + u.pathname, 'https://sandbox.api.getsafepay.com/embedded/');
  assert.equal(u.searchParams.get('tbt'), 'tbt_1'); assert.equal(u.searchParams.get('environment'), 'sandbox');
  assert.ok(!u.href.includes('secret'));
});

test('only a finished payment of the right amount is accepted', async () => {
  const reply = (state, amount) => ({ status: 200, body: { data: { tracker: { state, purchase_totals: { quote_amount: { amount, currency: 'PKR' } } } } } });
  const s = client([reply('TRACKER_STARTED', 100000), reply('TRACKER_ENDED', 100000), reply('TRACKER_ENDED', 100), { status: 500, body: null }]);
  const ask = () => s.isPaid({ tracker: 'track_1', rupees: 1000 });
  assert.equal(await ask(), false); assert.equal(await ask(), true);
  await assert.rejects(ask()); await assert.rejects(ask());
});

test('webhook signature', () => {
  const raw = Buffer.from('{"type":"payment.succeeded"}');
  const sig = crypto.createHmac('sha512', 'shared').update(raw).digest('hex');
  assert.ok(validSignature(raw, sig, 'shared'));
  assert.ok(!validSignature(Buffer.from('{"type":"x"}'), sig, 'shared'));
  assert.ok(!validSignature(raw, 'abc', 'shared')); assert.ok(!validSignature(raw, undefined, 'shared')); assert.ok(!validSignature(raw, sig, ''));
});
