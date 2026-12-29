// Safepay Express Checkout (https://docs.getsafepay.com). Keys stay on the server, never in the app.
'use strict';
const crypto = require('node:crypto');

const HOSTS = {
  sandbox: { api: 'https://sandbox.api.getsafepay.com', checkout: 'https://sandbox.api.getsafepay.com' },
  production: { api: 'https://api.getsafepay.com', checkout: 'https://getsafepay.com' },
};

function createSafepay({ apiKey, secretKey, environment = 'sandbox', returnUrl, request = fetch }) {
  const host = HOSTS[environment];
  if (!host) throw new Error('SAFEPAY_ENV must be "sandbox" or "production".');

  async function call(method, path, body) {
    const r = await request(host.api + path, { method, signal: AbortSignal.timeout(20000),
      headers: { 'content-type': 'application/json', accept: 'application/json', 'X-SFPY-MERCHANT-SECRET': secretKey },
      body: body ? JSON.stringify(body) : undefined });
    const json = await r.json().catch(() => null);
    if (!r.ok || !json || json.data === undefined) {
      const errors = (json && json.status && json.status.errors) || [];
      throw new Error(`Safepay HTTP ${r.status} ${errors.join('; ')}`);
    }
    return json.data;
  }

  return {
    sandbox: environment !== 'production',
    /** Creates a payment for whole rupees. Safepay counts in paisa. */
    async createPayment({ rupees, orderId }) {
      const data = await call('POST', '/order/payments/v3/', { merchant_api_key: apiKey, intent: 'CYBERSOURCE', mode: 'payment', entry_mode: 'raw',
        currency: 'PKR', amount: rupees * 100, metadata: { source: 'hosted', order_id: orderId }, include_fees: false });
      if (!data.tracker || !data.tracker.token) throw new Error('Safepay did not return a tracker.');
      return data.tracker.token;
    },
    /** The page where the donor enters card details. The link works for about one hour. */
    async checkoutUrl({ tracker, orderId }) {
      const tbt = await call('POST', '/client/passport/v1/token');
      if (typeof tbt !== 'string' || !tbt) throw new Error('Safepay did not return a token.');
      const q = new URLSearchParams({ tbt, tracker, environment, source: 'hosted', order_id: orderId,
        redirect_url: `${returnUrl}?result=done`, cancel_url: `${returnUrl}?result=cancelled` });
      return `${host.checkout}/embedded/?${q}`;
    },
    /** Asks Safepay directly. Nothing from the browser or the app is trusted. */
    async isPaid({ tracker, rupees }) {
      const data = await call('GET', `/reporter/api/v1/payments/${encodeURIComponent(tracker)}`);
      const t = data.tracker || {};
      if (t.state !== 'TRACKER_ENDED') return false;
      const quote = t.purchase_totals && t.purchase_totals.quote_amount;
      if (quote && (Number(quote.amount) !== rupees * 100 || quote.currency !== 'PKR')) throw new Error(`Safepay amount does not match for ${tracker}.`);
      return true;
    },
  };
}

/** Safepay signs the raw body with HMAC-SHA512. */
function validSignature(rawBody, signature, secret) {
  if (!secret || typeof signature !== 'string') return false;
  const given = Buffer.from(signature.trim().toLowerCase());
  const matches = (body) => {
    const expected = Buffer.from(crypto.createHmac('sha512', secret).update(body).digest('hex'));
    return given.length === expected.length && crypto.timingSafeEqual(given, expected);
  };
  if (matches(rawBody)) return true;
  try { return matches(JSON.stringify(JSON.parse(rawBody.toString('utf8')))); } catch { return false; }
}

module.exports = { createSafepay, validSignature };
