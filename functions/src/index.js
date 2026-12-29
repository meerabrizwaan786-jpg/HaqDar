// Connects the business logic to Firebase.
'use strict';
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { getAuth } = require('firebase-admin/auth');
const { getStorage } = require('firebase-admin/storage');
const { getMessaging } = require('firebase-admin/messaging');
const { onCall, onRequest, HttpsError } = require('firebase-functions/v2/https');
const { onSchedule } = require('firebase-functions/v2/scheduler');
const { setGlobalOptions } = require('firebase-functions/v2');
const { createCore, AppError } = require('./core');
const { imageHash } = require('./image');
const { createClaude } = require('./claude');
const { createSafepay, validSignature } = require('./safepay');

initializeApp();
const REGION = 'asia-south1';
setGlobalOptions({ region: REGION, maxInstances: 5, memory: '512MiB' });

const inEmulator = process.env.FUNCTIONS_EMULATOR === 'true';
let core;

/** Online payment is on only when both Safepay keys are in functions/.env. */
function safepayClient() {
  const { SAFEPAY_API_KEY: apiKey, SAFEPAY_SECRET_KEY: secretKey } = process.env;
  if (!apiKey || !secretKey) return null;
  const project = process.env.GCLOUD_PROJECT;
  const base = inEmulator ? `http://127.0.0.1:5001/${project}/${REGION}` : `https://${REGION}-${project}.cloudfunctions.net`;
  return createSafepay({ apiKey, secretKey, environment: process.env.SAFEPAY_ENV || 'sandbox', returnUrl: `${base}/paymentReturn` });
}
function getCore() {
  if (core) return core;
  const aiUrl = (process.env.AI_SERVICE_URL || '').replace(/\/$/, '');
  core = createCore({
    db: getFirestore(),
    files: {
      save: (path, bytes, contentType) => getStorage().bucket().file(path).save(bytes, { contentType, resumable: false }),
      read: async (path) => (await getStorage().bucket().file(path).download())[0],
    },
    push: inEmulator ? null : (tokens, title, body) => getMessaging().sendEachForMulticast({ tokens, notification: { title, body } }),
    disableUser: (uid, disabled) => getAuth().updateUser(uid, { disabled }),
    imageHash,
    safepay: safepayClient(),
    claude: process.env.ANTHROPIC_API_KEY ? createClaude({ apiKey: process.env.ANTHROPIC_API_KEY, model: process.env.CLAUDE_MODEL || undefined }) : null,
    requireVerifiedEmail: !inEmulator,
    // The AI service is optional. If it is missing or slow, the built-in rules are used.
    ai: aiUrl ? async (path, data) => {
      try {
        const r = await fetch(aiUrl + path, { method: 'POST', signal: AbortSignal.timeout(15000),
          headers: { 'content-type': 'application/json', 'x-api-key': process.env.AI_SERVICE_KEY || '' }, body: JSON.stringify(data) });
        return r.ok ? await r.json() : null;
      } catch (e) { console.error('AI service unavailable', e.message); return null; }
    } : null,
  });
  return core;
}

const ACTIONS = ['registerProfile', 'updateProfile', 'savePushToken', 'reviewOrganization', 'createCampaign', 'reviewCampaign', 'donate',
  'confirmTransfer', 'getPaymentOptions', 'checkPayment', 'resumePayment', 'saveBankAccount', 'reviewBankAccount', 'suggestCategory', 'submitExpense', 'reviewExpense', 'resolveAlert', 'askAssistant', 'saveBeneficiary', 'deleteBeneficiary',
  'submitStory', 'reviewStory', 'submitComplaint', 'resolveComplaint', 'generateReport', 'publishReport', 'setUserStatus', 'markNotificationsRead', 'getFile'];

// One function handles every action: it stays warm, deploys quickly and keeps costs low.
exports.api = onCall(async (request) => {
  const { action, data } = request.data || {};
  if (!ACTIONS.includes(action)) throw new HttpsError('invalid-argument', 'Unknown action.');
  const auth = request.auth ? { uid: request.auth.uid, email: request.auth.token.email || '', emailVerified: request.auth.token.email_verified === true } : null;
  try {
    return await getCore().api[action](auth, data && typeof data === 'object' ? data : {});
  } catch (e) {
    if (e instanceof AppError) throw new HttpsError(e.code, e.message);
    console.error(action, e);
    throw new HttpsError('internal', 'Something went wrong. Please try again.');
  }
});

exports.closeExpiredCampaigns = onSchedule({ schedule: 'every day 00:15', timeZone: 'Asia/Karachi' }, async () => { await getCore().jobs.closeExpired(); await getCore().jobs.closeUnpaid(); });
exports.monthlyReports = onSchedule({ schedule: '30 0 1 * *', timeZone: 'Asia/Karachi' }, async () => { await getCore().jobs.monthlyReports(); });

// Safepay calls this after a payment. Add its address in the Safepay dashboard (Developers > Endpoints).
exports.safepayWebhook = onRequest(async (req, res) => {
  if (req.method !== 'POST') { res.status(405).send('Method not allowed'); return; }
  if (!validSignature(req.rawBody, req.get('X-SFPY-SIGNATURE'), process.env.SAFEPAY_WEBHOOK_SECRET)) { res.status(401).send('Invalid signature'); return; }
  try {
    res.status(200).json({ result: await getCore().paymentEvent(JSON.parse(req.rawBody.toString('utf8'))) });
  } catch (e) {
    console.error('Webhook failed', e.message);
    res.status(500).send('Please try again'); // Safepay sends the event again
  }
});

// The donor lands here after the Safepay page. It only shows a message; it never confirms a payment.
exports.paymentReturn = onRequest((req, res) => {
  const done = req.query.result === 'done';
  res.set('Cache-Control', 'no-store').status(200).send(`<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>HaqDar</title>
<style>body{font-family:system-ui,sans-serif;background:#e8f4ec;color:#1d2928;margin:0;display:grid;place-items:center;min-height:100vh}main{background:#fff;border-radius:16px;padding:32px;margin:16px;max-width:360px;text-align:center}h1{color:#1f5a3d;font-size:22px}</style></head>
<body><main><h1>${done ? 'Thank you' : 'Payment cancelled'}</h1><p>${done ? 'Go back to the HaqDar app. It will confirm your payment there.' : 'No donation was recorded. You can go back to the app and try again.'}</p></main></body></html>`);
});
