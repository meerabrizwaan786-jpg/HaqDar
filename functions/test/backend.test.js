'use strict';
const { test, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const sharp = require('sharp');
const { createCore } = require('../src/core');
const { imageHash } = require('../src/image');
const L = require('../src/logic');
const { Fake } = require('./fake');

const DAY = 24 * 3600 * 1000;
let claude = null;
let t, db, api, jobs, paymentEvent, pay, disk, adminA, donor, donor2, org, ai;
const A = (uid) => ({ uid, email: uid + '@example.com', emailVerified: true });
const denied = (p, code) => assert.rejects(p, (e) => { assert.equal(e.code, code, e.message); return true; });

async function receiptImage(seed) {
  const bars = Array.from({ length: 12 }, (_, i) => `<rect x="${(seed * 37 + i * 53) % 260}" y="${i * 30}" width="${40 + ((seed * 29 + i * 71) % 120)}" height="18"/>`).join('');
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="300" height="360"><rect width="300" height="360" fill="white"/>${bars}</svg>`;
  return (await sharp(Buffer.from(svg)).jpeg().toBuffer()).toString('base64');
}
const img = async (n) => ({ base64: await receiptImage(n) });

async function setup() {
  t = Date.UTC(2026, 11, 10); db = new Fake(); disk = new Map(); ai = null;
  pay = { paid: new Set(), created: [], down: false };
  const up = () => { if (pay.down) throw new Error('offline'); };
  const safepay = { sandbox: true, createPayment: async (x) => { up(); pay.created.push(x); return 'track_' + pay.created.length; },
    checkoutUrl: async ({ tracker }) => { up(); return 'https://sandbox.api.getsafepay.com/embedded/?tracker=' + tracker; }, isPaid: async ({ tracker }) => { up(); return pay.paid.has(tracker); } };
  claude = null;
  const core = createCore({ db, safepay, claude: (x) => (claude ? claude(x) : null), files: { save: async (p, b) => { disk.set(p, b); }, read: async (p) => disk.get(p) }, imageHash, now: () => t,
    ai: (p, d) => (ai ? ai(p, d) : null) });
  api = core.api; jobs = core.jobs; paymentEvent = core.paymentEvent;
  [adminA, donor, donor2, org] = ['admin', 'donor', 'donor2', 'org'].map(A);
  await db.collection('users').doc('admin').set({ uid: 'admin', fullName: 'Admin', role: 'admin', status: 'active' });
  await api.registerProfile(donor, { role: 'donor', fullName: 'Ayesha' });
  await api.registerProfile(donor2, { role: 'donor', fullName: 'Bilal' });
  await api.registerProfile(org, { role: 'organization', fullName: 'Rep', certificate: await img(99),
    organization: { name: 'Hope Foundation', registrationNo: 'R-1', phone: '0300-1234567', address: 'Lahore', representative: 'Rep', description: 'Helps families' } });
}
const orgId = () => db.get('users', 'org').orgId;
const campaignInput = async (x = {}) => ({ title: 'Food for Families', category: 'Food & Grocery', description: 'Groceries', purpose: 'Monthly groceries', target: 100000,
  startDate: t, endDate: t + 30 * DAY, estimatedBeneficiaries: 50, document: await img(98), ...x });
async function live() {
  await api.reviewOrganization(adminA, { orgId: orgId(), decision: 'approve' });
  const { campaignId } = await api.createCampaign(org, await campaignInput());
  await api.reviewCampaign(adminA, { campaignId, decision: 'approve' });
  return campaignId;
}
let reqNo = 0;
const give = (who, campaignId, amount, x = {}) => api.donate(who, { campaignId, amount, method: 'demo', requestId: 'request-' + (++reqNo), ...x });
const spend = async (campaignId, amount, n, x = {}) => api.submitExpense(org, { campaignId, amount, category: 'Food & Grocery', date: t, vendor: 'ABC Store', description: 'Grocery packages',
  receipt: await img(n), invoiceNo: 'INV-' + n, ocr: { total: amount, vendor: 'ABC Store' }, ...x });
const C = (id) => db.get('campaigns', id);

beforeEach(setup);

test('unapproved organization cannot create a campaign', async () => { await denied(api.createCampaign(org, await campaignInput()), 'failed-precondition'); });

test('nobody can register as admin, and a second registration changes nothing', async () => {
  await denied(api.registerProfile(A('x'), { role: 'admin', fullName: 'X' }), 'invalid-argument');
  for (const fullName of ['', 'Al', 'Sara123', '@@@@', '12345']) await denied(api.registerProfile(A('x'), { role: 'donor', fullName }), 'invalid-argument');
  for (const phone of ['123', 'abc', '0300-12', '+1 2025550123']) await denied(api.registerProfile(A('x'), { role: 'donor', fullName: 'Sara Ali', phone }), 'invalid-argument');
  for (const [i, good] of [['Sara Ali', '0300 1234567'], ["M. D'Souza", '+92 300 1234567'], ['حق دار', ''], ['Noor-ul-Ain', '042-35761234']].entries()) await api.registerProfile(A('ok' + i), { role: 'donor', fullName: good[0], phone: good[1] });
  await api.registerProfile(donor, { role: 'organization', fullName: 'Hack' });
  assert.equal(db.get('users', 'donor').role, 'donor');
});

test('full cycle: donate, spend, verify, and the balance is right', async () => {
  const id = await live();
  await give(donor, id, 65000);
  const a = await spend(id, 25000, 1), b = await spend(id, 5000, 2);
  assert.equal(a.alerts, 0); assert.equal(b.alerts, 0);
  await api.reviewExpense(adminA, { expenseId: a.expenseId, decision: 'approve' });
  assert.deepEqual([C(id).collected, C(id).verifiedTotal, C(id).pendingTotal, L.available(C(id))], [65000, 25000, 5000, 35000]);
  assert.deepEqual(db.get('monthly_stats', '2026-12'), { month: '2026-12', donations: 65000, verifiedExpenses: 25000 });
  assert.ok(db.all('notifications').some((n) => n.userId === 'donor' && n.title === 'Expense verified'));
  await denied(api.reviewExpense(adminA, { expenseId: a.expenseId, decision: 'reject', reason: 'x' }), 'failed-precondition');
});

test('failed payment changes no totals; a retried request donates once', async () => {
  const id = await live();
  assert.equal((await give(donor, id, 500, { method: 'demo_fail' })).paymentStatus, 'failed');
  assert.equal(C(id).collected, 0);
  await give(donor, id, 500, { requestId: 'same-request' }); await give(donor, id, 500, { requestId: 'same-request' });
  assert.equal(C(id).collected, 500);
  for (const amount of [0, -5, 1.5, '100', NaN]) await denied(give(donor, id, amount), 'invalid-argument');
});

const IBAN = 'PK44DEMO0000000000001234', IBAN2 = 'PK45DEMO0000000000005678';
async function bank() {
  await api.saveBankAccount(org, { bankName: 'Demo Bank', accountTitle: 'Hope', iban: IBAN });
  await api.reviewBankAccount(adminA, { orgId: orgId(), decision: 'approve', iban: IBAN });
}

test('bank account: typing mistakes are caught and donors see it only after approval', async () => {
  const id = await live();
  for (const iban of ['123', IBAN.replace('1234', '1243'), 'GB' + IBAN.slice(2)]) await denied(api.saveBankAccount(org, { bankName: 'B', accountTitle: 'H', iban }), 'invalid-argument');
  await api.saveBankAccount(org, { bankName: 'B', accountTitle: 'H', iban: IBAN.replace(/(.{4})/g, '$1 ') });
  assert.equal(db.all('bank_accounts').length, 0);
  await denied(give(donor, id, 100, { method: 'bank_transfer', reference: 'T1' }), 'failed-precondition');
  await denied(api.reviewBankAccount(org, { orgId: orgId(), decision: 'approve', iban: IBAN }), 'permission-denied');
  await api.reviewBankAccount(adminA, { orgId: orgId(), decision: 'approve', iban: IBAN });
  await api.saveBankAccount(org, { bankName: 'B', accountTitle: 'H', iban: IBAN2 });
  assert.equal(db.get('bank_accounts', orgId()).iban, IBAN); // the old account stays until the new one is approved
  await denied(api.reviewBankAccount(adminA, { orgId: orgId(), decision: 'approve', iban: IBAN }), 'failed-precondition');
});

test('bank transfer: organization confirms, admin decides when it was not found', async () => {
  const id = await live(); await bank();
  await denied(give(donor, id, 700, { method: 'bank_transfer' }), 'invalid-argument');
  const one = await give(donor, id, 700, { method: 'bank_transfer', reference: 'TID123' });
  assert.equal(C(id).collected, 0); assert.equal(db.get('donations', one.donationId).transferRef, 'TID123');
  await denied(api.confirmTransfer(donor, { donationId: one.donationId, received: true }), 'permission-denied');
  await api.confirmTransfer(org, { donationId: one.donationId, received: true });
  assert.equal(C(id).collected, 700);
  await denied(api.confirmTransfer(adminA, { donationId: one.donationId, received: true }), 'failed-precondition');
  const two = await give(donor, id, 300, { method: 'bank_transfer', reference: 'TID9' });
  await api.confirmTransfer(org, { donationId: two.donationId, received: false });
  assert.equal(db.get('donations', two.donationId).paymentStatus, 'pending');
  await api.confirmTransfer(adminA, { donationId: two.donationId, received: false });
  assert.equal(db.get('donations', two.donationId).paymentStatus, 'failed'); assert.equal(C(id).collected, 700);
});

test('online payment counts once, and only when Safepay says it is paid', async () => {
  const id = await live();
  const r = await give(donor, id, 1500, { method: 'safepay', requestId: 'online-0001' });
  assert.equal(r.paymentStatus, 'processing'); assert.match(r.checkoutUrl, /track_1$/);
  assert.deepEqual(pay.created, [{ rupees: 1500, orderId: r.donationId }]);
  const again = await give(donor, id, 1500, { method: 'safepay', requestId: 'online-0001' });
  assert.equal(again.donationId, r.donationId); assert.equal(pay.created.length, 1);
  assert.equal((await api.checkPayment(donor, r)).paymentStatus, 'processing');
  await paymentEvent({ type: 'payment.succeeded', data: { tracker: 'track_1' } }); // a claim without a real payment
  assert.equal(C(id).collected, 0);
  await denied(api.checkPayment(donor2, r), 'permission-denied');
  pay.paid.add('track_1');
  await Promise.all([api.checkPayment(donor, r), paymentEvent({ type: 'payment.succeeded', data: { tracker: 'track_1' } })]);
  await paymentEvent({ type: 'payment.succeeded', data: { tracker: 'track_1' } });
  assert.equal(C(id).collected, 1500); assert.equal(C(id).donationCount, 1);
  assert.equal(db.all('notifications').filter((n) => n.title === 'Your donation was successful').length, 1);
  await denied(api.resumePayment(donor, r), 'failed-precondition');
  assert.equal(await paymentEvent({ type: 'payment.succeeded', data: { tracker: 'track_other' } }), 'ignored');
});

test('unfinished online payments expire; a late payment is still counted', async () => {
  const id = await live();
  const r = await give(donor, id, 900, { method: 'safepay' });
  assert.match((await api.resumePayment(donor, r)).checkoutUrl, /track_1/);
  assert.equal(await jobs.closeUnpaid(), 0);
  t += 25 * 3600 * 1000; pay.down = true; assert.equal(await jobs.closeUnpaid(), 0); // never fail it while Safepay is unreachable
  await denied(api.checkPayment(donor, r), 'unavailable');
  pay.down = false; assert.equal(await jobs.closeUnpaid(), 1);
  pay.paid.add('track_1');
  await paymentEvent({ type: 'payment.succeeded', data: { tracker: 'track_1' } });
  assert.equal(C(id).collected, 900);
});

test('mismatch, duplicate image, duplicate invoice and over-balance are flagged', async () => {
  const id = await live(); await give(donor, id, 100000);
  await spend(id, 25000, 1, { ocr: { total: 20000 } });
  await spend(id, 1000, 1, { invoiceNo: 'OTHER' });
  await spend(id, 1000, 3, { invoiceNo: 'inv-1' });
  await spend(id, 90000, 4);
  assert.deepEqual(db.all('ai_alerts').map((a) => a.type), ['mismatch', 'duplicate', 'duplicate', 'over_balance']);
  const r = db.get('risk_scores', 'campaign_' + id);
  assert.deepEqual([r.score, r.level], [100, 'High']);
  for (const a of db.all('ai_alerts')) await api.resolveAlert(adminA, { alertId: a.alertId, resolution: 'Checked' });
  assert.equal(db.get('risk_scores', 'campaign_' + id).level, 'Low');
});

test('similar photos: a copy is flagged, another receipt of the same shop is not', async () => {
  const id = await live(); await give(donor, id, 100000);
  const photo = Buffer.from(await receiptImage(1), 'base64');
  const copy = { base64: (await sharp(photo).resize(240).jpeg({ quality: 60 }).toBuffer()).toString('base64') };
  await spend(id, 5000, 1);
  await spend(id, 7000, 1, { receipt: copy, invoiceNo: 'INV-77' });
  assert.equal(db.all('ai_alerts').length, 0);
  await spend(id, 5000, 1, { receipt: copy, invoiceNo: '' });
  assert.deepEqual(db.all('ai_alerts').map((a) => a.type), ['duplicate']);
});

test('a resized copy of a receipt is still recognized; different receipts are not', async () => {
  const one = Buffer.from(await receiptImage(1), 'base64');
  const copy = await sharp(one).resize(220).jpeg({ quality: 55 }).toBuffer();
  assert.ok(L.hamming(await imageHash(one), await imageHash(copy)) <= L.SIMILAR_BITS);
  for (let i = 2; i < 12; i++) assert.ok(L.hamming(await imageHash(one), await imageHash(Buffer.from(await receiptImage(i), 'base64'))) > L.SIMILAR_BITS);
});

test('reject and correction need a reason; totals follow each decision', async () => {
  const id = await live(); await give(donor, id, 50000);
  const { expenseId } = await spend(id, 10000, 1);
  await denied(api.reviewExpense(adminA, { expenseId, decision: 'reject' }), 'invalid-argument');
  await api.reviewExpense(adminA, { expenseId, decision: 'correction', reason: 'Amount is wrong' });
  assert.equal(C(id).pendingTotal, 10000);
  await spend(id, 8000, 2, { expenseId });
  assert.equal(C(id).pendingTotal, 8000);
  await api.reviewExpense(adminA, { expenseId, decision: 'reject', reason: 'Not readable' });
  assert.equal(C(id).pendingTotal, 0); assert.equal(db.get('expenses', expenseId).visible, false);
  await spend(id, 8000, 3, { expenseId });
  assert.equal(C(id).pendingTotal, 8000); assert.equal(db.get('expenses', expenseId).status, 'pending');
  await denied(spend(id, 8000, 4, { expenseId }), 'failed-precondition');
});

test('unusual amount and repeated rejections raise alerts', async () => {
  const id = await live(); await give(donor, id, 1000000);
  for (let i = 1; i <= 5; i++) await spend(id, 5000 + i * 100, i);
  await spend(id, 60000, 6);
  assert.deepEqual(db.all('ai_alerts').map((a) => a.type), ['unusual']);
  for (const e of db.all('expenses').slice(0, 3)) await api.reviewExpense(adminA, { expenseId: e.expenseId, decision: 'reject', reason: 'Bad' });
  assert.ok(db.all('ai_alerts').some((a) => a.type === 'repeated_rejections'));
});

test('roles are enforced', async () => {
  const id = await live(); await give(donor, id, 5000);
  const { expenseId } = await spend(id, 1000, 1);
  await denied(api.reviewExpense(org, { expenseId, decision: 'approve' }), 'permission-denied');
  await denied(api.reviewExpense(donor, { expenseId, decision: 'approve' }), 'permission-denied');
  await denied(give(org, id, 100), 'permission-denied');
  await denied(api.submitExpense(donor, {}), 'permission-denied');
  await denied(api.donate(null, {}), 'unauthenticated');
  await denied(api.donate({ ...donor, emailVerified: false }, {}), 'failed-precondition');
  await denied(api.setUserStatus(adminA, { uid: 'admin', status: 'suspended' }), 'failed-precondition');
  await api.setUserStatus(adminA, { uid: 'donor', status: 'suspended' });
  await denied(give(donor, id, 100), 'permission-denied');
});

test('receipt image: hidden until verified, certificate never public', async () => {
  const id = await live(); await give(donor, id, 5000);
  const { expenseId } = await spend(id, 1000, 1);
  const fileId = db.get('expenses', expenseId).receiptFileId;
  await denied(api.getFile(donor, { fileId }), 'permission-denied');
  await denied(api.getFile(null, { fileId }), 'permission-denied');
  assert.equal((await api.getFile(org, { fileId })).base64, await receiptImage(1));
  await api.reviewExpense(adminA, { expenseId, decision: 'approve' });
  assert.equal((await api.getFile(donor, { fileId })).mime, 'image/jpeg');
  await denied(api.getFile(null, { fileId }), 'permission-denied');
  const cert = db.all('files').find((f) => f.kind === 'certificate').fileId;
  await denied(api.getFile(donor, { fileId: cert }), 'permission-denied');
  await api.getFile(adminA, { fileId: cert });
});

test('only real images are accepted', async () => {
  const id = await live();
  await denied(spend(id, 100, 1, { receipt: { base64: Buffer.from('<script>').toString('base64') } }), 'invalid-argument');
  await denied(spend(id, 100, 1, { receipt: null }), 'invalid-argument');
});

test('suspending an organization hides its campaigns and blocks donations', async () => {
  const id = await live();
  await denied(api.reviewOrganization(adminA, { orgId: orgId(), decision: 'suspend' }), 'invalid-argument');
  await api.reviewOrganization(adminA, { orgId: orgId(), decision: 'suspend', reason: 'Review' });
  assert.equal(C(id).visible, false);
  await denied(give(donor, id, 100), 'failed-precondition');
  await api.reviewOrganization(adminA, { orgId: orgId(), decision: 'approve' });
  assert.equal(C(id).visible, true);
});

test('donor privacy: hidden name, payment details separate', async () => {
  const id = await live();
  await api.updateProfile(donor, { fullName: 'Ayesha', showNameToOrg: false });
  const { donationId } = await give(donor, id, 100);
  const d = db.get('donations', donationId);
  assert.equal(d.donorName, 'Anonymous donor');
  assert.equal(d.reference, undefined); assert.equal(d.method, undefined);
});

test('assistant answers from records, in the language asked, and protects other donors', async () => {
  const id = await live(); await give(donor, id, 65000);
  const a = await spend(id, 25000, 1); await spend(id, 5000, 2);
  await api.reviewExpense(adminA, { expenseId: a.expenseId, decision: 'approve' });
  const ask = (q, who = donor) => api.askAssistant(who, { campaignId: id, question: q });
  let r = await ask('Meri supported campaign mein kitna expense verify hua?');
  assert.equal(r.answer, 'Food for Families mein Rs. 25,000 ka expense verify ho chuka hai. Rs. 5,000 abhi pending hai.');
  assert.equal(r.records[0].id, a.expenseId);
  assert.match((await ask('What is the available balance?')).answer, /Rs\. 35,000/);
  assert.match((await ask('How much did I donate?')).answer, /Rs\. 65,000/);
  assert.match((await ask('How much did I donate?', donor2)).answer, /no successful donation/);
  assert.match((await ask('Where was the money spent?')).answer, /Food & Grocery: Rs\. 30,000/);
  assert.match((await ask('How much did the other donor give?')).answer, /only share your own/);
  assert.match((await ask('Who won the cricket match?')).answer, /could not find a record/);
  ai = () => ({ text: 'Rs. 99,999 is verified!' }); // a wrong model answer must be ignored
  assert.match((await ask('How much is verified?')).answer, /Rs\. 25,000 are verified/);
  ai = () => ({ text: 'Good news: Rs. 25,000 is verified and Rs. 5,000 is pending.' });
  assert.match((await ask('How much is verified?')).answer, /Good news/);
});

test('Claude answers are used with our own record links; otherwise the rules answer', async () => {
  const id = await live(); await give(donor, id, 65000); await spend(id, 5000, 1);
  claude = async (x) => { assert.equal(x.campaign.campaignId, id); return { answer: 'Abhi Rs. 5,000 pending hai.', topic: 'pending' }; };
  const ask = () => api.askAssistant(donor, { campaignId: id, question: 'kuch paisay ruke hue hain kya' });
  const r = await ask();
  assert.equal(r.source, 'claude'); assert.equal(r.answer, 'Abhi Rs. 5,000 pending hai.'); assert.equal(r.records[0].type, 'expense');
  claude = async () => null;
  assert.equal((await ask()).source, 'rules');
});

test('public donation records hold no donor details', async () => {
  const id = await live(); const { donationId } = await give(donor, id, 500); await give(donor, id, 300, { method: 'demo_fail' });
  const all = db.all('donation_records');
  assert.equal(all.length, 1); assert.deepEqual(Object.keys(all[0]).sort(), ['amount', 'campaignId', 'campaignTitle', 'createdAt', 'orgName', 'recordId']);
  assert.ok(!JSON.stringify(all).includes(donationId)); assert.equal(C(id).lastDonationAt, t);
});

test('impact story: consent is needed and only approved stories are public', async () => {
  const id = await live(); await give(donor, id, 500);
  const s = { campaignId: id, title: 'T', whoHelped: 'W', purchased: 'P', howUsed: 'H', beforeText: 'B', afterText: 'A', afterImage: await img(5) };
  await denied(api.submitStory(org, s), 'invalid-argument');
  await denied(api.submitStory(donor, { ...s, consent: true }), 'permission-denied');
  const { storyId } = await api.submitStory(org, { ...s, consent: true });
  const fileId = db.get('impact_stories', storyId).afterFileId;
  assert.equal(db.get('impact_stories', storyId).visible, false);
  await denied(api.getFile(null, { fileId }), 'permission-denied');
  await denied(api.reviewStory(org, { storyId, decision: 'approve' }), 'permission-denied');
  await api.reviewStory(adminA, { storyId, decision: 'approve' });
  await api.getFile(null, { fileId });
  assert.ok(db.all('notifications').some((x) => x.userId === 'donor' && x.title === 'New impact story'));
  await api.reviewStory(adminA, { storyId, decision: 'reject', reason: 'Person asked to remove it' });
  await denied(api.getFile(null, { fileId }), 'permission-denied');
});

test('monthly report totals; only an admin publishes', async () => {
  const id = await live(); await give(donor, id, 200000);
  const a = await spend(id, 100000, 1); await spend(id, 20000, 2);
  await api.reviewExpense(adminA, { expenseId: a.expenseId, decision: 'approve' });
  const { reportId } = await api.generateReport(org, { month: '2026-12' });
  const r = db.get('reports', reportId);
  assert.equal(r.summary, 'In December 2026, Rs. 200,000 was received in 1 donation(s). Expenses of Rs. 120,000 were recorded: Rs. 100,000 is verified and Rs. 20,000 is pending.');
  assert.equal(r.visible, false);
  await denied(api.publishReport(org, { reportId }), 'permission-denied');
  await api.publishReport(adminA, { reportId });
  assert.equal(db.get('reports', reportId).visible, true);
  t = Date.UTC(2027, 0, 1, 0, 0); assert.equal(await jobs.monthlyReports(), 1);
});

test('expired campaigns close by themselves', async () => {
  const id = await live(); t += 31 * DAY;
  assert.equal(await jobs.closeExpired(), 1); assert.equal(C(id).status, 'closed');
  await denied(give(donor, id, 100), 'failed-precondition');
});

test('campaign review, complaints, beneficiaries and notifications', async () => {
  await api.reviewOrganization(adminA, { orgId: orgId(), decision: 'approve' });
  const { campaignId } = await api.createCampaign(org, await campaignInput());
  await denied(api.donate(donor, { campaignId, amount: 1, method: 'demo', requestId: 'abcdefgh' }), 'failed-precondition');
  await api.reviewCampaign(adminA, { campaignId, decision: 'reject', reason: 'Add details' });
  await api.createCampaign(org, await campaignInput({ campaignId, document: null }));
  await api.reviewCampaign(adminA, { campaignId, decision: 'approve' });
  await denied(api.createCampaign(org, await campaignInput({ campaignId })), 'failed-precondition');
  const b = await api.saveBeneficiary(org, { campaignId, internalRef: 'Family 1', category: 'Food & Grocery', supportDate: t, details: 'Ration' });
  await api.deleteBeneficiary(org, b); assert.equal(db.all('beneficiaries').length, 0);
  const { complaintId } = await api.submitComplaint(donor, { type: 'Complaint', campaignId, message: 'No update' });
  await api.resolveComplaint(adminA, { complaintId, resolution: 'Contacted' });
  assert.ok(db.all('notifications').some((n) => n.userId === 'donor' && !n.isRead));
  await api.markNotificationsRead(donor);
  assert.ok(db.all('notifications').filter((n) => n.userId === 'donor').every((n) => n.isRead));
  assert.ok(db.all('audit_logs').length > 5);
});

test('75% and target notifications are sent once', async () => {
  const id = await live();
  await give(donor, id, 70000); await give(donor, id, 10000); await give(donor, id, 25000);
  const titles = db.all('notifications').filter((n) => n.userId === 'donor').map((n) => n.title);
  assert.equal(titles.filter((x) => x === '75% of target reached').length, 1);
  assert.equal(titles.filter((x) => x === 'Target reached').length, 1);
});
