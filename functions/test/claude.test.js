'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createClaude, buildFacts } = require('../src/claude');
const { withKey } = require('../scripts/set-key');

const data = { question: 'Kitna verify hua?', campaign: { title: 'Food', orgName: 'Hope', category: 'Food & Grocery', purpose: 'p', status: 'active', endDate: Date.UTC(2027, 0, 30), target: 100000, collected: 65000, verifiedTotal: 25000, pendingTotal: 5000 },
  expenses: [{ description: 'Grocery packages', category: 'Food & Grocery', vendor: 'ABC', amount: 25000, date: Date.UTC(2026, 11, 10), status: 'verified', createdAt: 1, orgId: 'secret-org' }],
  myDonations: [{ amount: 1000, paymentStatus: 'successful', donorName: 'Ayesha', donorUid: 'uid-1' }, { amount: 9, paymentStatus: 'failed' }] };
const reply = (answer, topic = 'verified', stop = 'end_turn') => ({ ok: true, json: async () => ({ stop_reason: stop, content: [{ type: 'thinking', thinking: '' }, { type: 'text', text: JSON.stringify({ answer, topic }) }] }) });
const quiet = async (fn) => { const e = console.error; console.error = () => {}; try { return await fn(); } finally { console.error = e; } };

test('sends only campaign figures, never personal details', async () => {
  let sent;
  const ask = createClaude({ apiKey: 'k', request: async (url, o) => { sent = { url, ...o }; return reply('Rs. 25,000 verify ho chuka hai, Rs. 5,000 pending hai.'); } });
  assert.deepEqual(await ask(data), { answer: 'Rs. 25,000 verify ho chuka hai, Rs. 5,000 pending hai.', topic: 'verified' });
  assert.equal(sent.headers['x-api-key'], 'k'); assert.equal(JSON.parse(sent.body).model, 'claude-haiku-5-5');
  for (const x of ['Ayesha', 'uid-1', 'secret-org']) assert.ok(!sent.body.includes(x));
  assert.equal(buildFacts(data).this_donor_total, 'Rs. 1,000'); assert.equal(buildFacts(data).available_balance, 'Rs. 35,000');
});

test('wrong numbers, errors and cut answers are rejected', () => quiet(async () => {
  const one = (r) => createClaude({ apiKey: 'k', request: async () => { if (r instanceof Error) throw r; return r; } })(data);
  assert.equal(await one(reply('Rs. 26,000 is verified.')), null);
  assert.equal(await one(reply('ok', 'hack')), null);
  assert.equal(await one(reply('ok', 'verified', 'max_tokens')), null);
  assert.equal(await one({ ok: false, status: 401, json: async () => ({ error: { message: 'bad key' } }) }), null);
  assert.equal(await one(new Error('offline')), null);
}));

test('saving a key keeps the other settings', () => {
  assert.equal(withKey('SAFEPAY_ENV=sandbox\r\nANTHROPIC_API_KEY=old\r\n', 'new'), 'SAFEPAY_ENV=sandbox\nANTHROPIC_API_KEY=new\n');
});
