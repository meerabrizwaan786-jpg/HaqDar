// All actions that change data. The app can never write to Firestore directly; it calls these.
'use strict';
const crypto = require('node:crypto');
const L = require('./logic');

class AppError extends Error {
  constructor(code, message) { super(message); this.code = code; }
}
const fail = (code, msg) => { throw new AppError(code, msg); };
const bad = (msg) => fail('invalid-argument', msg);

// ---------- input checks ----------
function text(v, name, { max = 200, min = 1, optional = false } = {}) {
  const s = typeof v === 'string' ? v.trim() : '';
  if (!s && optional) return '';
  if (s.length < min) bad(`${name} is required.`);
  if (s.length > max) bad(`${name} is too long.`);
  return s;
}
function personName(v, name) {
  const s = text(v, name, { max: 80 });
  if (!/^[\p{L}\p{M} .'’-]+$/u.test(s) || (s.match(/\p{L}/gu) || []).length < 3) bad(`${name} must have at least 3 letters and no numbers or symbols.`);
  return s;
}
function phone(v, name, optional = false) {
  const s = text(v, name, { max: 20, optional });
  if (s && !/^(\+92|0092|0)[0-9]{9,10}$/.test(s.replace(/[\s()-]/g, ''))) bad(`${name} is not a valid number. Example: 0300 1234567.`);
  return s;
}
function rupees(v, name, max = 100000000) {
  if (!Number.isInteger(v) || v <= 0 || v > max) bad(`${name} must be a whole amount greater than zero.`);
  return v;
}
function time(v, name) {
  if (!Number.isFinite(v) || v <= 0) bad(`${name} is not a valid date.`);
  return Math.round(v);
}
function id(v, name = 'Record') {
  if (typeof v !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(v)) bad(`${name} ID is not valid.`);
  return v;
}
/** Pakistani IBAN with its international check digits. Catches typing mistakes. */
function iban(v) {
  const s = String(v || '').replace(/[\s-]/g, '').toUpperCase();
  if (!/^PK\d{2}[A-Z]{4}[A-Z0-9]{16}$/.test(s)) bad('Enter a 24-character IBAN that starts with PK.');
  const digits = (s.slice(4) + s.slice(0, 4)).replace(/[A-Z]/g, (c) => String(c.charCodeAt(0) - 55));
  if (BigInt(digits) % 97n !== 1n) bad('This IBAN is not correct. Please check every digit.');
  return s;
}
function oneOf(v, list, name) { if (!list.includes(v)) bad(`${name} is not valid.`); return v; }

function createCore({ db, files, push, ai, claude, safepay, disableUser, imageHash, now = () => Date.now(), requireVerifiedEmail = true }) {
  const col = (n) => db.collection(n);
  const load = async (c, i, label = 'Record') => {
    const s = await col(c).doc(id(i, label)).get();
    if (!s.exists) fail('not-found', `${label} was not found.`);
    return s.data();
  };
  const list = async (c, ...w) => {
    let q = col(c);
    for (const [f, o, v] of w) q = q.where(f, o, v);
    return (await q.get()).docs.map((d) => d.data());
  };
  const newId = (prefix) => `${prefix}-${crypto.randomBytes(6).toString('hex').toUpperCase()}`;

  // ---------- who is calling ----------
  async function user(auth) {
    if (!auth || !auth.uid) fail('unauthenticated', 'Please log in first.');
    const s = await col('users').doc(auth.uid).get();
    if (!s.exists) fail('failed-precondition', 'Your profile is not complete.');
    const u = s.data();
    if (u.status !== 'active') fail('permission-denied', 'Your account is suspended.');
    return u;
  }
  async function role(auth, r) {
    const u = await user(auth);
    if (u.role !== r) fail('permission-denied', 'You are not allowed to do this.');
    if (requireVerifiedEmail && r !== 'admin' && !auth.emailVerified) fail('failed-precondition', 'Please verify your email first.');
    return u;
  }
  async function orgUser(auth) {
    const u = await role(auth, 'organization');
    const org = await load('organizations', u.orgId, 'Organization');
    if (org.status !== 'approved') fail('failed-precondition', 'Your organization must be approved first.');
    return { u, org };
  }

  // ---------- helpers ----------
  const audit = (actor, action, targetType, targetId, extra = {}) => {
    const logId = newId('LOG');
    return col('audit_logs').doc(logId).set({ logId, actorUid: actor.uid, actorName: actor.fullName, actorRole: actor.role,
      action, targetType, targetId, oldValue: extra.oldValue || '', newValue: extra.newValue || '', reason: extra.reason || '', createdAt: now() });
  };
  async function notify(uids, title, body, type, relatedId = '') {
    const unique = [...new Set(uids)].filter(Boolean);
    await Promise.all(unique.map((userId) => {
      const notificationId = newId('NTF');
      return col('notifications').doc(notificationId).set({ notificationId, userId, title, body, type, relatedId, isRead: false, createdAt: now() });
    }));
    if (push && unique.length) {
      try {
        const tokens = [];
        for (const u of unique) {
          const s = await col('push_tokens').doc(u).get();
          if (s.exists) tokens.push(...(s.data().tokens || []));
        }
        if (tokens.length) await push(tokens, title, body);
      } catch (e) { console.error('Push failed', e.message); } // a push problem must never undo the action
    }
  }
  const admins = async () => (await list('users', ['role', '==', 'admin'])).map((u) => u.uid);
  const donorsOf = async (campaignId) => (await list('donations', ['campaignId', '==', campaignId], ['paymentStatus', '==', 'successful'])).map((d) => d.donorUid);

  async function saveFile(input, meta, { required = true, label = 'File' } = {}) {
    if (!input || !input.base64) { if (required) bad(`${label} is required.`); return null; }
    if (typeof input.base64 !== 'string' || input.base64.length > 8000000) bad(`${label} must be smaller than 5 MB.`);
    const bytes = Buffer.from(input.base64, 'base64');
    const hex = bytes.subarray(0, 4).toString('hex');
    const mime = hex.startsWith('ffd8ff') ? 'image/jpeg' : hex === '89504e47' ? 'image/png'
      : bytes.subarray(0, 4).toString() === 'RIFF' && bytes.subarray(8, 12).toString() === 'WEBP' ? 'image/webp' : null;
    if (!mime) bad(`${label} must be a JPG, PNG or WEBP image.`);
    const fileId = newId('FILE');
    const path = `${meta.kind}/${meta.orgId || 'general'}/${fileId}`;
    await files.save(path, bytes, mime);
    await col('files').doc(fileId).set({ fileId, path, mime, ...meta, createdAt: now() });
    return { fileId, bytes };
  }

  async function refreshRisk(targetType, targetId, name) {
    const field = targetType === 'campaign' ? 'campaignId' : 'orgId';
    const open = await list('ai_alerts', [field, '==', targetId], ['status', '==', 'open']);
    const r = L.riskScore(open);
    await col('risk_scores').doc(`${targetType}_${targetId}`).set({ targetType, targetId, name, ...r, openAlerts: open.length,
      reasons: open.map((a) => `${a.details} (+${a.points})`), updatedAt: now() });
  }
  async function addAlerts(alerts, { org, campaign, expenseId }) {
    for (const a of alerts) {
      const alertId = newId('ALT');
      await col('ai_alerts').doc(alertId).set({ alertId, ...a, orgId: org.orgId, orgName: org.name, campaignId: campaign.campaignId,
        campaignTitle: campaign.title, expenseId: expenseId || '', status: 'open', resolution: '', createdAt: now() });
    }
    await refreshRisk('campaign', campaign.campaignId, campaign.title);
    await refreshRisk('organization', org.orgId, org.name);
  }
  /** Adds to the public monthly totals inside a transaction. Reads must happen before writes. */
  const monthRef = (ms) => col('monthly_stats').doc(L.monthKey(ms));
  const bump = (tx, ref, snap, ms, field, amount) => {
    const old = snap.exists ? snap.data() : { month: L.monthKey(ms), donations: 0, verifiedExpenses: 0 };
    tx.set(ref, { ...old, [field]: (old[field] || 0) + amount });
  };

  // ======================================================================
  const api = {};

  api.registerProfile = async (auth, d) => {
    if (!auth || !auth.uid) fail('unauthenticated', 'Please log in first.');
    const ref = col('users').doc(auth.uid);
    if ((await ref.get()).exists) return { ok: true };
    const r = oneOf(d.role, ['donor', 'organization'], 'Account type'); // admin can never be self-assigned
    const profile = { uid: auth.uid, fullName: personName(d.fullName, 'Full name'), email: auth.email || '',
      phone: phone(d.phone, 'Phone', true), role: r, status: 'active', orgId: '', showNameToOrg: true, createdAt: now() };
    if (r === 'organization') {
      const orgId = newId('ORG');
      const o = d.organization || {};
      const name = text(o.name, 'Organization name', { max: 100 });
      const priv = { orgId, ownerUid: auth.uid, registrationNo: text(o.registrationNo, 'Registration number', { max: 60 }),
        email: auth.email || '', phone: phone(o.phone, 'Organization phone'), address: text(o.address, 'Address', { max: 300 }),
        representative: personName(o.representative, 'Authorized representative') };
      const description = text(o.description, 'Description', { max: 1000 });
      const cert = await saveFile(d.certificate, { kind: 'certificate', orgId }, { label: 'Registration certificate' });
      const logo = await saveFile(d.logo, { kind: 'logo', orgId }, { required: false, label: 'Logo' });
      await col('organizations').doc(orgId).set({ orgId, ownerUid: auth.uid, name, description, logoFileId: logo ? logo.fileId : '',
        status: 'pending', verified: false, rejectionReason: '', createdAt: now() });
      await col('organizations_private').doc(orgId).set({ ...priv, certificateFileId: cert.fileId });
      profile.orgId = orgId;
      await notify(await admins(), 'New organization request', `${name} is waiting for verification.`, 'organization', orgId);
    }
    await ref.set(profile);
    await audit(profile, 'Registered', 'user', auth.uid);
    return { ok: true };
  };

  api.updateProfile = async (auth, d) => {
    const u = await user(auth);
    await col('users').doc(u.uid).update({ fullName: personName(d.fullName, 'Full name'),
      phone: phone(d.phone, 'Phone', true), showNameToOrg: d.showNameToOrg !== false });
    return { ok: true };
  };

  api.savePushToken = async (auth, d) => {
    const u = await user(auth);
    const token = text(d.token, 'Token', { max: 4096 });
    const ref = col('push_tokens').doc(u.uid);
    const s = await ref.get();
    const tokens = [token, ...(s.exists ? s.data().tokens.filter((t) => t !== token) : [])].slice(0, 5);
    await ref.set({ uid: u.uid, tokens });
    return { ok: true };
  };

  api.reviewOrganization = async (auth, d) => {
    const admin = await role(auth, 'admin');
    const org = await load('organizations', d.orgId, 'Organization');
    const decision = oneOf(d.decision, ['approve', 'reject', 'suspend'], 'Decision');
    const reason = text(d.reason, 'Reason', { max: 500, optional: decision === 'approve' });
    const status = { approve: 'approved', reject: 'rejected', suspend: 'suspended' }[decision];
    await col('organizations').doc(org.orgId).update({ status, verified: status === 'approved', rejectionReason: reason });
    for (const c of await list('campaigns', ['orgId', '==', org.orgId])) {
      const visible = status === 'approved' && ['active', 'closed', 'completed'].includes(c.status);
      if (c.visible !== visible) await setCampaignVisible(c.campaignId, visible);
    }
    await audit(admin, `Organization ${status}`, 'organization', org.orgId, { oldValue: org.status, newValue: status, reason });
    await notify([org.ownerUid], `Organization ${status}`, reason || 'You can now create campaigns.', 'organization', org.orgId);
    return { ok: true };
  };
  async function setCampaignVisible(campaignId, visible) {
    await col('campaigns').doc(campaignId).update({ visible });
    for (const e of await list('expenses', ['campaignId', '==', campaignId])) {
      await col('expenses').doc(e.expenseId).update({ visible: visible && e.status !== 'rejected' });
    }
  }

  api.createCampaign = async (auth, d) => {
    const { u, org } = await orgUser(auth);
    const startDate = time(d.startDate, 'Start date'), endDate = time(d.endDate, 'End date');
    if (endDate <= startDate) bad('End date must be after the start date.');
    if (endDate <= now()) bad('End date must be in the future.');
    const fields = { title: text(d.title, 'Title', { max: 100 }), category: oneOf(d.category, L.CATEGORIES, 'Category'),
      description: text(d.description, 'Description', { max: 2000 }), purpose: text(d.purpose, 'Purpose', { max: 300 }),
      target: rupees(d.target, 'Target'), startDate, endDate,
      estimatedBeneficiaries: rupees(d.estimatedBeneficiaries, 'Estimated beneficiaries', 10000000) };
    let old = null;
    if (d.campaignId) {
      old = await load('campaigns', d.campaignId, 'Campaign');
      if (old.orgId !== org.orgId) fail('permission-denied', 'This is not your campaign.');
      if (old.status !== 'rejected') fail('failed-precondition', 'Only a rejected campaign can be submitted again.');
    }
    const campaignId = old ? old.campaignId : newId('CMP');
    const image = await saveFile(d.image, { kind: 'campaign_image', orgId: org.orgId, campaignId }, { required: false, label: 'Campaign image' });
    const doc = await saveFile(d.document, { kind: 'campaign_document', orgId: org.orgId, campaignId }, { required: !old, label: 'Supporting document' });
    await col('campaigns').doc(campaignId).set({ campaignId, orgId: org.orgId, orgName: org.name, ...fields,
      imageFileId: image ? image.fileId : (old ? old.imageFileId : ''), documentFileId: doc ? doc.fileId : old.documentFileId,
      status: 'pending', visible: false, rejectionReason: '', collected: 0, verifiedTotal: 0, pendingTotal: 0, donationCount: 0, lastDonationAt: 0, createdAt: now() });
    await audit(u, old ? 'Campaign resubmitted' : 'Campaign created', 'campaign', campaignId, { newValue: fields.title });
    await notify(await admins(), 'Campaign waiting for approval', `${org.name}: ${fields.title}`, 'campaign', campaignId);
    return { campaignId };
  };

  api.reviewCampaign = async (auth, d) => {
    const admin = await role(auth, 'admin');
    const c = await load('campaigns', d.campaignId, 'Campaign');
    const decision = oneOf(d.decision, ['approve', 'reject', 'hide', 'show', 'close'], 'Decision');
    const from = { approve: ['pending'], reject: ['pending'], hide: ['active', 'closed', 'completed'], show: ['hidden'], close: ['active'] }[decision];
    if (!from.includes(c.status)) fail('failed-precondition', `A ${c.status} campaign cannot be changed this way.`);
    const reason = text(d.reason, 'Reason', { max: 500, optional: !['reject', 'hide'].includes(decision) });
    const org = await load('organizations', c.orgId, 'Organization');
    if (decision === 'approve' && org.status !== 'approved') fail('failed-precondition', 'The organization is not approved.');
    const status = { approve: 'active', reject: 'rejected', hide: 'hidden', show: c.endDate > now() ? 'active' : 'closed', close: 'closed' }[decision];
    await col('campaigns').doc(c.campaignId).update({ status, rejectionReason: reason });
    await setCampaignVisible(c.campaignId, org.status === 'approved' && ['active', 'closed', 'completed'].includes(status));
    await audit(admin, `Campaign ${status}`, 'campaign', c.campaignId, { oldValue: c.status, newValue: status, reason });
    await notify([org.ownerUid], `Campaign ${status}`, reason ? `${c.title}: ${reason}` : c.title, 'campaign', c.campaignId);
    return { status };
  };

  // ---------- donations ----------
  /** Counts a donation in the campaign totals. Returns the totals before and after. */
  async function countDonation(donation, write, from = ['pending']) {
    const cRef = col('campaigns').doc(donation.campaignId);
    const dRef = col('donations').doc(donation.donationId);
    const at = now();
    const mRef = monthRef(at);
    return db.runTransaction(async (tx) => {
      const [cs, ds, ms] = [await tx.get(cRef), await tx.get(dRef), await tx.get(mRef)];
      if (ds.exists && !from.includes(ds.data().paymentStatus)) return { repeat: true, donation: ds.data() };
      const c = cs.data();
      const after = c.collected + donation.amount;
      tx.update(cRef, { collected: after, donationCount: (c.donationCount || 0) + 1, lastDonationAt: at });
      // Public proof of the donation, without anything about the donor.
      const recordId = 'REC-' + crypto.createHash('sha256').update('record:' + donation.donationId).digest('hex').slice(0, 10).toUpperCase();
      tx.set(col('donation_records').doc(recordId), { recordId, amount: donation.amount, campaignId: c.campaignId, campaignTitle: c.title, orgName: c.orgName, createdAt: at });
      bump(tx, mRef, ms, at, 'donations', donation.amount);
      write(tx, dRef);
      return { before: c.collected, after, campaign: c };
    });
  }
  /** Marks a donation as failed, but never one that was confirmed in the same moment. */
  async function markFailed(donationId, from) {
    const ref = col('donations').doc(donationId);
    return db.runTransaction(async (tx) => {
      if ((await tx.get(ref)).data().paymentStatus !== from) return false;
      tx.update(ref, { paymentStatus: 'failed' });
      return true;
    });
  }
  async function donationNotices(r, donation) {
    const c = r.campaign;
    await notify([donation.donorUid], 'Your donation was successful', `${L.money(donation.amount)} to ${c.title}. ID: ${donation.donationId}`, 'donation', donation.donationId);
    const org = await load('organizations', c.orgId, 'Organization');
    await notify([org.ownerUid], 'New donation received', `${L.money(donation.amount)} for ${c.title}`, 'donation', donation.donationId);
    if (r.before < c.target && r.after >= c.target) {
      await notify(await donorsOf(c.campaignId), 'Target reached', `${c.title} has reached 100% of its target.`, 'campaign', c.campaignId);
    } else if (r.before < c.target * 0.75 && r.after >= c.target * 0.75) {
      await notify(await donorsOf(c.campaignId), '75% of target reached', `${c.title} has reached 75% of its target.`, 'campaign', c.campaignId);
    }
  }

  api.donate = async (auth, d) => {
    const u = await role(auth, 'donor');
    const amount = rupees(d.amount, 'Donation amount', 10000000);
    const method = oneOf(d.method, ['demo', 'demo_fail', 'bank_transfer', 'safepay'], 'Payment method');
    const options = paymentOptions();
    if (method.startsWith('demo') && !options.demo) fail('failed-precondition', 'Demo payments are turned off.');
    if (method === 'safepay' && !options.safepay) fail('failed-precondition', 'Online payment is not set up yet. Please choose another method.');
    const bankRef = text(d.reference, 'Bank transfer reference', { max: 60, optional: method !== 'bank_transfer' });
    const request = text(d.requestId, 'Request', { max: 64, min: 8 });
    // The same request always gives the same ID, so a retry can never donate twice.
    const donationId = 'DON-' + crypto.createHash('sha256').update(u.uid + ':' + request).digest('hex').slice(0, 12).toUpperCase();
    const existing = await col('donations').doc(donationId).get();
    if (existing.exists) {
      const old = existing.data();
      if (old.paymentStatus === 'processing') return { donationId, paymentStatus: 'processing', checkoutUrl: await openCheckout(donationId) };
      return { donationId, paymentStatus: old.paymentStatus };
    }
    const c = await load('campaigns', d.campaignId, 'Campaign');
    if (c.status !== 'active' || !c.visible || c.endDate < now()) fail('failed-precondition', 'This campaign is not accepting donations.');
    if (method === 'bank_transfer' && !(await col('bank_accounts').doc(c.orgId).get()).exists) fail('failed-precondition', 'This organization has no verified bank account yet.');
    const paymentStatus = { demo: 'successful', demo_fail: 'failed', bank_transfer: 'pending', safepay: 'processing' }[method];
    let tracker = '';
    if (method === 'safepay') tracker = await gateway(() => safepay.createPayment({ rupees: amount, orderId: donationId }));
    const donation = { donationId, donorUid: u.uid, donorName: u.showNameToOrg ? u.fullName : 'Anonymous donor', campaignId: c.campaignId,
      campaignTitle: c.title, orgId: c.orgId, orgName: c.orgName, amount, type: 'one_time', paymentStatus, createdAt: now() };
    if (method === 'bank_transfer') donation.transferRef = bankRef; // the organization needs it to find the transfer
    // Payment details live in their own record so that organizations never see them.
    await col('payments').doc(donationId).set({ donationId, donorUid: u.uid, payerName: u.fullName, method,
      reference: method === 'bank_transfer' ? bankRef : tracker || 'DEMO-' + donationId.slice(4), test: method.startsWith('demo') || (method === 'safepay' && safepay.sandbox), amount, createdAt: now() });
    if (paymentStatus === 'processing') {
      await col('donations').doc(donationId).set(donation);
      return { donationId, paymentStatus, checkoutUrl: await openCheckout(donationId) };
    }
    if (paymentStatus !== 'successful') {
      await col('donations').doc(donationId).set(donation);
      await notify([u.uid], paymentStatus === 'failed' ? 'Payment failed' : 'Bank transfer submitted',
        paymentStatus === 'failed' ? 'Your donation was not recorded as successful. Please try again.' : 'Your donation will be counted after the transfer is confirmed.', 'donation', donationId);
      if (paymentStatus === 'pending') await notify([(await load('organizations', c.orgId, 'Organization')).ownerUid], 'Bank transfer to confirm', `${L.money(amount)} for ${c.title}. Reference: ${bankRef}`, 'donation', donationId);
      return { donationId, paymentStatus };
    }
    const r = await countDonation(donation, (tx, ref) => tx.set(ref, donation));
    if (!r.repeat) { await audit(u, 'Donation received', 'donation', donationId, { newValue: L.money(amount) }); await donationNotices(r, donation); }
    return { donationId, paymentStatus };
  };

  // ---------- online payment ----------
  function paymentOptions() {
    return { safepay: !!safepay, sandbox: !safepay || safepay.sandbox, demo: !safepay || safepay.sandbox };
  }
  api.getPaymentOptions = async () => paymentOptions();

  async function gateway(run) {
    if (!safepay) fail('failed-precondition', 'Online payment is not set up yet.');
    try { return await run(); } catch (e) {
      if (e instanceof AppError) throw e;
      console.error('Safepay:', e.message);
      return fail('unavailable', 'The payment service could not be reached. No money was taken by this app. Please try again.');
    }
  }
  async function openCheckout(donationId) {
    const p = await load('payments', donationId, 'Payment');
    return gateway(() => safepay.checkoutUrl({ tracker: p.reference, orderId: donationId }));
  }

  /** Counts an online donation only after Safepay itself says that it was paid. Safe to call many times. */
  async function settleOnline(donationId) {
    const don = await load('donations', donationId, 'Donation');
    if (don.paymentStatus === 'successful') return 'successful';
    const p = await load('payments', donationId, 'Payment');
    if (p.method !== 'safepay') return don.paymentStatus;
    if (!(await gateway(() => safepay.isPaid({ tracker: p.reference, rupees: don.amount })))) return don.paymentStatus;
    // A late payment can still arrive after the attempt was marked as failed, so that state is accepted too.
    const r = await countDonation(don, (tx, ref) => tx.update(ref, { paymentStatus: 'successful' }), ['processing', 'failed']);
    if (!r.repeat) {
      await audit({ uid: don.donorUid, fullName: p.payerName, role: 'donor' }, 'Online payment received', 'donation', donationId, { newValue: L.money(don.amount) });
      await donationNotices(r, don);
    }
    return 'successful';
  }
  async function myOnlineDonation(auth, d) {
    const u = await role(auth, 'donor');
    const don = await load('donations', d.donationId, 'Donation');
    if (don.donorUid !== u.uid) fail('permission-denied', 'This is not your donation.');
    return don;
  }
  api.checkPayment = async (auth, d) => ({ paymentStatus: await settleOnline((await myOnlineDonation(auth, d)).donationId) });
  api.resumePayment = async (auth, d) => {
    const don = await myOnlineDonation(auth, d);
    if (don.paymentStatus !== 'processing') fail('failed-precondition', 'This payment is already finished.');
    // Never open the checkout again for a payment that already went through.
    if ((await settleOnline(don.donationId)) === 'successful') return { paymentStatus: 'successful', checkoutUrl: '' };
    return { paymentStatus: 'processing', checkoutUrl: await openCheckout(don.donationId) };
  };
  /** Called by the webhook after its signature was checked. */
  async function paymentEvent(event) {
    const data = (event && event.data) || {};
    if (event.type !== 'payment.succeeded' || typeof data.tracker !== 'string') return 'ignored';
    const found = await list('payments', ['reference', '==', data.tracker], ['method', '==', 'safepay']);
    return found.length ? settleOnline(found[0].donationId) : 'ignored';
  }

  // ---------- bank accounts and transfers ----------
  api.saveBankAccount = async (auth, d) => {
    const { u, org } = await orgUser(auth);
    const request = { orgId: org.orgId, orgName: org.name, bankName: text(d.bankName, 'Bank name', { max: 80 }),
      accountTitle: text(d.accountTitle, 'Account title', { max: 100 }), iban: iban(d.iban), status: 'pending', reason: '', createdAt: now() };
    await col('bank_requests').doc(org.orgId).set(request);
    await audit(u, 'Bank account submitted', 'bank_account', org.orgId, { newValue: 'ends with ' + request.iban.slice(-4) });
    await notify(await admins(), 'Bank account to verify', org.name, 'bank_account', org.orgId);
    return { ok: true };
  };
  api.reviewBankAccount = async (auth, d) => {
    const admin = await role(auth, 'admin');
    const r = await load('bank_requests', d.orgId, 'Bank account');
    if (r.status !== 'pending') fail('failed-precondition', 'This bank account was already reviewed.');
    const decision = oneOf(d.decision, ['approve', 'reject'], 'Decision');
    // The admin approves exactly what was on the screen, even if the organization changed it meanwhile.
    if (d.iban !== r.iban) fail('failed-precondition', 'The account was changed. Please open it again.');
    const reason = text(d.reason, 'Reason', { max: 500, optional: decision === 'approve' });
    const org = await load('organizations', r.orgId, 'Organization');
    if (decision === 'approve') {
      await col('bank_accounts').doc(r.orgId).set({ orgId: r.orgId, bankName: r.bankName, accountTitle: r.accountTitle, iban: r.iban, updatedAt: now() });
    }
    const status = decision === 'approve' ? 'approved' : 'rejected';
    await col('bank_requests').doc(r.orgId).update({ status, reason });
    await audit(admin, `Bank account ${status}`, 'bank_account', r.orgId, { newValue: 'ends with ' + r.iban.slice(-4), reason });
    await notify([org.ownerUid], `Bank account ${status}`, reason || 'Donors can now send bank transfers to this account.', 'bank_account', r.orgId);
    return { ok: true };
  };

  /** The organization checks its own account. If it says "not found", the admin decides. */
  api.confirmTransfer = async (auth, d) => {
    const u = await user(auth);
    const don = await load('donations', d.donationId, 'Donation');
    if (u.role === 'organization') {
      const { org } = await orgUser(auth);
      if (don.orgId !== org.orgId) fail('permission-denied', 'This is not your donation.');
    } else if (u.role !== 'admin') fail('permission-denied', 'You are not allowed to do this.');
    if (don.paymentStatus !== 'pending') fail('failed-precondition', 'This transfer was already reviewed.');
    const ref = col('donations').doc(don.donationId);
    let action;
    if (d.received === true) {
      const r = await countDonation(don, (tx, dr) => tx.update(dr, { paymentStatus: 'successful' }));
      if (!r.repeat) await donationNotices(r, don);
      action = 'Transfer confirmed';
    } else if (u.role === 'organization') {
      if (don.orgAnswer === 'not_found') fail('failed-precondition', 'The admin is already checking this transfer.');
      await ref.update({ orgAnswer: 'not_found' });
      await notify(await admins(), 'Bank transfer needs a decision', `${don.orgName} could not find ${L.money(don.amount)} (${don.transferRef}).`, 'donation', don.donationId);
      action = 'Transfer reported as not found';
    } else {
      if (!(await markFailed(don.donationId, 'pending'))) fail('failed-precondition', 'This transfer was already reviewed.');
      await notify([don.donorUid], 'Bank transfer not found', 'Your transfer could not be confirmed. Please check the reference number or send a complaint from your profile.', 'donation', don.donationId);
      action = 'Transfer not found';
    }
    await audit(u, action, 'donation', don.donationId, { newValue: L.money(don.amount) });
    return { ok: true };
  };

  // ---------- expenses ----------
  api.suggestCategory = async (auth, d) => {
    await user(auth);
    const t = text(d.text, 'Text', { max: 4000 });
    const r = ai ? await ai('/categorize', { text: t }) : null;
    return { category: r && L.CATEGORIES.includes(r.category) ? r.category : L.suggestCategory(t) };
  };

  api.submitExpense = async (auth, d) => {
    const { u, org } = await orgUser(auth);
    const c = await load('campaigns', d.campaignId, 'Campaign');
    if (c.orgId !== org.orgId) fail('permission-denied', 'This is not your campaign.');
    if (!['active', 'closed', 'completed'].includes(c.status)) fail('failed-precondition', 'Expenses can be added only to an approved campaign.');
    const fields = { category: oneOf(d.category, L.CATEGORIES, 'Category'), amount: rupees(d.amount, 'Expense amount'), date: time(d.date, 'Expense date'),
      vendor: text(d.vendor, 'Vendor', { max: 100 }), description: text(d.description, 'Description', { max: 500 }) };
    if (fields.date > now() + 24 * 3600 * 1000) bad('Expense date cannot be in the future.');
    const invoiceNo = text(d.invoiceNo, 'Invoice number', { max: 60, optional: true });
    const o = d.ocr || {};
    const ocr = { vendor: text(o.vendor, 'OCR vendor', { max: 100, optional: true }), date: text(o.date, 'OCR date', { max: 30, optional: true }),
      invoiceNo: text(o.invoiceNo, 'OCR invoice', { max: 60, optional: true }), total: Number.isInteger(o.total) && o.total > 0 ? o.total : 0 };
    let old = null;
    if (d.expenseId) {
      old = await load('expenses', d.expenseId, 'Expense');
      if (old.orgId !== org.orgId || old.campaignId !== c.campaignId) fail('permission-denied', 'This is not your expense.');
      if (!['rejected', 'correction'].includes(old.status)) fail('failed-precondition', 'This expense cannot be changed now.');
    }
    const expenseId = old ? old.expenseId : newId('EXP');
    const receiptId = newId('RCP');
    const file = await saveFile(d.receipt, { kind: 'receipt', orgId: org.orgId, campaignId: c.campaignId, expenseId }, { label: 'Receipt photo' });
    const vendorKey = L.normalize(fields.vendor), invKey = L.normalize(invoiceNo || ocr.invoiceNo);
    const receipt = { receiptId, expenseId, orgId: org.orgId, campaignId: c.campaignId, fileId: file.fileId, amount: fields.amount, invoiceNo: invoiceNo || ocr.invoiceNo, ocr,
      invoiceKey: vendorKey && invKey ? `${vendorKey}_${invKey}` : '', sha256: crypto.createHash('sha256').update(file.bytes).digest('hex'),
      imageHash: imageHash ? await imageHash(file.bytes).catch(() => '') : '', createdAt: now() };
    const expense = { expenseId, campaignId: c.campaignId, campaignTitle: c.title, orgId: org.orgId, orgName: org.name, ...fields, invoiceNo: receipt.invoiceNo,
      receiptId, receiptFileId: file.fileId, status: 'pending', visible: c.visible, reason: '', reviewedBy: '', reviewedAt: 0,
      createdAt: old ? old.createdAt : now(), updatedAt: now() };

    const cRef = col('campaigns').doc(c.campaignId), eRef = col('expenses').doc(expenseId);
    const balanceBefore = await db.runTransaction(async (tx) => {
      const cs = (await tx.get(cRef)).data();
      const es = await tx.get(eRef);
      const prev = es.exists ? es.data() : null;
      if (prev && !['rejected', 'correction'].includes(prev.status)) fail('failed-precondition', 'This expense was already submitted.');
      const counted = prev && prev.status === 'correction' ? prev.amount : 0; // a rejected expense is no longer counted
      tx.update(cRef, { pendingTotal: cs.pendingTotal - counted + expense.amount });
      tx.set(eRef, expense);
      tx.set(col('receipts').doc(receiptId), receipt);
      return L.available(cs) + counted;
    });

    if (old) {
      for (const a of await list('ai_alerts', ['expenseId', '==', expenseId], ['status', '==', 'open'])) {
        await col('ai_alerts').doc(a.alertId).update({ status: 'resolved', resolution: 'Replaced by a new submission.', resolvedBy: 'System' });
      }
    }
    const orgExpenses = await list('expenses', ['orgId', '==', org.orgId]);
    const found = new Map();
    for (const r of await list('receipts', ['orgId', '==', org.orgId])) found.set(r.receiptId, r);
    for (const r of await list('receipts', ['sha256', '==', receipt.sha256])) found.set(r.receiptId, r);
    if (receipt.invoiceKey) for (const r of await list('receipts', ['invoiceKey', '==', receipt.invoiceKey])) found.set(r.receiptId, r);
    const history = orgExpenses.filter((e) => e.expenseId !== expenseId && e.category === expense.category && e.status !== 'rejected').map((e) => e.amount);
    const r = ai && history.length >= 10 ? await ai('/anomaly', { amount: expense.amount, history }) : null;
    const alerts = L.detectAlerts({ expense, receipt, campaign: c, otherReceipts: [...found.values()], orgExpenses, balanceBefore, now: now(), aiUnusual: !!(r && r.unusual) });
    await addAlerts(alerts, { org, campaign: c, expenseId });

    await audit(u, old ? 'Expense resubmitted' : 'Expense added', 'expense', expenseId,
      { oldValue: old ? L.money(old.amount) : '', newValue: L.money(expense.amount) });
    await notify(await admins(), alerts.length ? 'Receipt to review (with alerts)' : 'Receipt to review', `${org.name}: ${L.money(expense.amount)} for ${c.title}`, 'receipt', expenseId);
    if (c.visible) await notify(await donorsOf(c.campaignId), 'New expense recorded', `${L.money(expense.amount)} for ${expense.category} in ${c.title}. The receipt is uploaded and waiting for review.`, 'expense', expenseId);
    return { expenseId, alerts: alerts.length };
  };

  api.reviewExpense = async (auth, d) => {
    const admin = await role(auth, 'admin');
    const decision = oneOf(d.decision, ['approve', 'reject', 'correction'], 'Decision');
    const reason = text(d.reason, 'Reason', { max: 500, optional: decision === 'approve' });
    const status = { approve: 'verified', reject: 'rejected', correction: 'correction' }[decision];
    const first = await load('expenses', d.expenseId, 'Expense');
    const eRef = col('expenses').doc(first.expenseId), cRef = col('campaigns').doc(first.campaignId);
    const at = now(), mRef = monthRef(at);
    const e = await db.runTransaction(async (tx) => {
      const es = (await tx.get(eRef)).data();
      const cs = (await tx.get(cRef)).data();
      const ms = await tx.get(mRef);
      if (es.status !== 'pending') fail('failed-precondition', 'This expense was already reviewed.');
      tx.update(eRef, { status, reason, reviewedBy: admin.uid, reviewedAt: at, updatedAt: at, visible: cs.visible && status !== 'rejected' });
      if (status === 'verified') {
        tx.update(cRef, { pendingTotal: cs.pendingTotal - es.amount, verifiedTotal: cs.verifiedTotal + es.amount });
        bump(tx, mRef, ms, at, 'verifiedExpenses', es.amount);
      } else if (status === 'rejected') {
        tx.update(cRef, { pendingTotal: cs.pendingTotal - es.amount });
      }
      return es;
    });
    const org = await load('organizations', e.orgId, 'Organization');
    const c = await load('campaigns', e.campaignId, 'Campaign');
    await audit(admin, { verified: 'Receipt approved', rejected: 'Receipt rejected', correction: 'Correction requested' }[status], 'expense', e.expenseId, { oldValue: 'pending', newValue: status, reason });
    await notify([org.ownerUid], { verified: 'Receipt approved', rejected: 'Receipt rejected', correction: 'Correction needed' }[status],
      `${L.money(e.amount)} for ${e.campaignTitle}${reason ? ': ' + reason : ''}`, 'expense', e.expenseId);
    if (status === 'verified' && c.visible) {
      await notify(await donorsOf(c.campaignId), 'Expense verified', `The receipt of ${L.money(e.amount)} in ${c.title} has been verified.`, 'expense', e.expenseId);
    }
    if (status === 'rejected') {
      const total = (await list('expenses', ['orgId', '==', org.orgId], ['status', '==', 'rejected'])).length;
      const open = await list('ai_alerts', ['orgId', '==', org.orgId], ['type', '==', 'repeated_rejections'], ['status', '==', 'open']);
      if (total >= 3 && !open.length) {
        await addAlerts([{ type: 'repeated_rejections', details: `${total} receipts of this organization are currently rejected.`, points: L.POINTS.repeated_rejections }], { org, campaign: c });
      }
    }
    return { status };
  };

  api.resolveAlert = async (auth, d) => {
    const admin = await role(auth, 'admin');
    const a = await load('ai_alerts', d.alertId, 'Alert');
    if (a.status !== 'open') fail('failed-precondition', 'This alert is already resolved.');
    const resolution = text(d.resolution, 'Resolution note', { max: 500 });
    await col('ai_alerts').doc(a.alertId).update({ status: 'resolved', resolution, resolvedBy: admin.fullName });
    await refreshRisk('campaign', a.campaignId, a.campaignTitle);
    await refreshRisk('organization', a.orgId, a.orgName);
    await audit(admin, 'Alert resolved', 'alert', a.alertId, { reason: resolution });
    return { ok: true };
  };

  // ---------- assistant ----------
  api.askAssistant = async (auth, d) => {
    const u = await role(auth, 'donor');
    const question = text(d.question, 'Question', { max: 300 });
    const day = new Date(now()).toISOString().slice(0, 10);
    if ((await list('assistant_logs', ['donorUid', '==', u.uid], ['day', '==', day])).length >= 50) fail('resource-exhausted', 'You have reached today\'s question limit.');
    const campaign = await load('campaigns', d.campaignId, 'Campaign');
    const myDonations = await list('donations', ['donorUid', '==', u.uid], ['campaignId', '==', campaign.campaignId]);
    if (!campaign.visible) fail('permission-denied', 'This campaign is not available.');
    const expenses = await list('expenses', ['campaignId', '==', campaign.campaignId], ['visible', '==', true]);
    const r = L.answerQuestion({ question, campaign, expenses, myDonations });
    r.source = 'rules';
    const smart = claude ? await claude({ question, campaign, expenses, myDonations }) : null;
    if (smart) {
      // The links to the records always come from our own code, not from the model.
      const records = L.answerQuestion({ question, campaign, expenses, myDonations, intent: smart.topic }).records;
      Object.assign(r, { answer: smart.answer, records, source: 'claude' });
    } else if (ai && r.records.length) {
      const p = await ai('/phrase', { question, facts: r.answer });
      if (p && p.text && p.text.length < 600 && L.sameNumbers(r.answer, p.text)) r.answer = p.text;
    }
    const logId = newId('ASK');
    await col('assistant_logs').doc(logId).set({ logId, donorUid: u.uid, campaignId: campaign.campaignId, question, answer: r.answer, source: r.source, day, createdAt: now() });
    return r;
  };

  // ---------- beneficiaries, complaints, reports ----------
  api.saveBeneficiary = async (auth, d) => {
    const { u, org } = await orgUser(auth);
    const c = await load('campaigns', d.campaignId, 'Campaign');
    if (c.orgId !== org.orgId) fail('permission-denied', 'This is not your campaign.');
    if (d.beneficiaryId) {
      const old = await load('beneficiaries', d.beneficiaryId, 'Beneficiary');
      if (old.orgId !== org.orgId) fail('permission-denied', 'This is not your record.');
    }
    const beneficiaryId = d.beneficiaryId || newId('BEN');
    await col('beneficiaries').doc(beneficiaryId).set({ beneficiaryId, orgId: org.orgId, campaignId: c.campaignId, campaignTitle: c.title,
      internalRef: text(d.internalRef, 'Name or reference', { max: 80 }), category: oneOf(d.category, L.CATEGORIES, 'Category'),
      supportDate: time(d.supportDate, 'Support date'), details: text(d.details, 'Details', { max: 500 }),
      status: oneOf(d.status || 'Recorded', ['Recorded', 'Verified by organization'], 'Status'), createdAt: now() });
    await audit(u, 'Beneficiary saved', 'beneficiary', beneficiaryId);
    return { beneficiaryId };
  };
  api.deleteBeneficiary = async (auth, d) => {
    const { u, org } = await orgUser(auth);
    const b = await load('beneficiaries', d.beneficiaryId, 'Beneficiary');
    if (b.orgId !== org.orgId) fail('permission-denied', 'This is not your record.');
    await col('beneficiaries').doc(b.beneficiaryId).delete();
    await audit(u, 'Beneficiary deleted', 'beneficiary', b.beneficiaryId);
    return { ok: true };
  };

  api.submitComplaint = async (auth, d) => {
    const u = await role(auth, 'donor');
    const c = d.campaignId ? await load('campaigns', d.campaignId, 'Campaign') : null;
    const complaintId = newId('CPL');
    await col('complaints').doc(complaintId).set({ complaintId, donorUid: u.uid, donorName: u.fullName, type: oneOf(d.type, ['Feedback', 'Complaint'], 'Type'),
      campaignId: c ? c.campaignId : '', campaignTitle: c ? c.title : 'General', orgId: c ? c.orgId : '',
      message: text(d.message, 'Message', { max: 1000 }), status: 'open', resolution: '', createdAt: now() });
    await notify(await admins(), `New ${d.type.toLowerCase()}`, c ? c.title : 'General', 'complaint', complaintId);
    return { complaintId };
  };
  api.resolveComplaint = async (auth, d) => {
    const admin = await role(auth, 'admin');
    const c = await load('complaints', d.complaintId, 'Complaint');
    const resolution = text(d.resolution, 'Reply', { max: 1000 });
    await col('complaints').doc(c.complaintId).update({ status: 'resolved', resolution });
    await audit(admin, 'Complaint resolved', 'complaint', c.complaintId, { reason: resolution });
    await notify([c.donorUid], `Your ${c.type.toLowerCase()} has a reply`, resolution, 'complaint', c.complaintId);
    return { ok: true };
  };

  // ---------- impact stories ----------
  api.submitStory = async (auth, d) => {
    const { u, org } = await orgUser(auth);
    const c = await load('campaigns', d.campaignId, 'Campaign');
    if (c.orgId !== org.orgId) fail('permission-denied', 'This is not your campaign.');
    if (!['active', 'closed', 'completed'].includes(c.status)) fail('failed-precondition', 'Stories can be added only to an approved campaign.');
    if (d.consent !== true) bad('Please confirm that the people in the photos have agreed.');
    const storyId = newId('STR');
    const fields = { title: text(d.title, 'Title', { max: 100 }), whoHelped: text(d.whoHelped, 'Who received help', { max: 500 }),
      purchased: text(d.purchased, 'What was purchased', { max: 500 }), howUsed: text(d.howUsed, 'How the donations were used', { max: 1000 }),
      beforeText: text(d.beforeText, 'Before', { max: 500 }), afterText: text(d.afterText, 'After', { max: 500 }) };
    const meta = { kind: 'story_image', orgId: org.orgId, storyId };
    const before = await saveFile(d.beforeImage, meta, { required: false, label: 'Before photo' });
    const after = await saveFile(d.afterImage, meta, { required: false, label: 'After photo' });
    await col('impact_stories').doc(storyId).set({ storyId, orgId: org.orgId, orgName: org.name, campaignId: c.campaignId, campaignTitle: c.title, category: c.category,
      ...fields, beforeFileId: before ? before.fileId : '', afterFileId: after ? after.fileId : '', status: 'pending', visible: false, reason: '', createdAt: now() });
    await audit(u, 'Impact story submitted', 'story', storyId, { newValue: fields.title });
    await notify(await admins(), 'Impact story to review', `${org.name}: ${fields.title}`, 'story', storyId);
    return { storyId };
  };
  api.reviewStory = async (auth, d) => {
    const admin = await role(auth, 'admin');
    const s = await load('impact_stories', d.storyId, 'Story');
    const decision = oneOf(d.decision, ['approve', 'reject'], 'Decision');
    if (decision === 'approve' && s.status !== 'pending') fail('failed-precondition', 'This story was already reviewed.');
    if (s.status === 'rejected') fail('failed-precondition', 'This story was already reviewed.');
    const reason = text(d.reason, 'Reason', { max: 500, optional: decision === 'approve' });
    const status = decision === 'approve' ? 'approved' : 'rejected';
    await col('impact_stories').doc(s.storyId).update({ status, visible: status === 'approved', reason });
    await audit(admin, `Impact story ${status}`, 'story', s.storyId, { oldValue: s.status, newValue: status, reason });
    const org = await load('organizations', s.orgId, 'Organization');
    await notify([org.ownerUid], `Impact story ${status}`, reason ? `${s.title}: ${reason}` : s.title, 'story', s.storyId);
    if (status === 'approved') await notify(await donorsOf(s.campaignId), 'New impact story', `${s.campaignTitle}: ${s.title}`, 'story', s.storyId);
    return { status };
  };

  async function makeReport(orgId, campaignId, month) {
    const org = await load('organizations', orgId, 'Organization');
    const c = campaignId ? await load('campaigns', campaignId, 'Campaign') : null;
    if (c && c.orgId !== orgId) fail('permission-denied', 'This is not your campaign.');
    const w = c ? ['campaignId', '==', c.campaignId] : ['orgId', '==', orgId];
    const { totals, summary } = L.buildReport({ month, donations: await list('donations', w), expenses: await list('expenses', w) });
    let finalText = summary;
    if (ai) {
      const p = await ai('/phrase', { question: 'Write a short monthly summary for donors.', facts: summary });
      if (p && p.text && p.text.length < 800 && L.sameNumbers(summary, p.text)) finalText = p.text;
    }
    const reportId = `RPT-${orgId}-${campaignId || 'all'}-${month}`;
    await col('reports').doc(reportId).set({ reportId, orgId, orgName: org.name, campaignId: c ? c.campaignId : '', campaignTitle: c ? c.title : 'All campaigns',
      month, totals, summary: finalText, status: 'draft', visible: false, createdAt: now() });
    return reportId;
  }
  api.generateReport = async (auth, d) => {
    const u = await user(auth);
    const month = text(d.month, 'Month', { max: 7 });
    if (!/^20\d\d-(0[1-9]|1[0-2])$/.test(month)) bad('Month is not valid.');
    let orgId;
    if (u.role === 'organization') orgId = (await orgUser(auth)).org.orgId;
    else if (u.role === 'admin') orgId = id(d.orgId, 'Organization');
    else fail('permission-denied', 'You are not allowed to do this.');
    const reportId = await makeReport(orgId, d.campaignId || '', month);
    await audit(u, 'Report generated', 'report', reportId);
    if (u.role !== 'admin') await notify(await admins(), 'Report waiting for review', `${month}`, 'report', reportId);
    return { reportId };
  };
  api.publishReport = async (auth, d) => {
    const admin = await role(auth, 'admin');
    const r = await load('reports', d.reportId, 'Report');
    await col('reports').doc(r.reportId).update({ status: 'published', visible: true, publishedBy: admin.fullName });
    await audit(admin, 'Report published', 'report', r.reportId);
    const w = r.campaignId ? ['campaignId', '==', r.campaignId] : ['orgId', '==', r.orgId];
    const donors = (await list('donations', w, ['paymentStatus', '==', 'successful'])).map((x) => x.donorUid);
    await notify(donors, 'Monthly report available', `${r.orgName}, ${r.month}`, 'report', r.reportId);
    return { ok: true };
  };

  // ---------- other ----------
  api.setUserStatus = async (auth, d) => {
    const admin = await role(auth, 'admin');
    const u = await load('users', d.uid, 'User');
    if (u.role === 'admin') fail('failed-precondition', 'An admin account cannot be changed here.');
    const status = oneOf(d.status, ['active', 'suspended'], 'Status');
    await col('users').doc(u.uid).update({ status });
    if (disableUser) await disableUser(u.uid, status === 'suspended');
    await audit(admin, `Account ${status}`, 'user', u.uid, { oldValue: u.status, newValue: status });
    return { ok: true };
  };
  api.markNotificationsRead = async (auth) => {
    const u = await user(auth);
    for (const n of await list('notifications', ['userId', '==', u.uid], ['isRead', '==', false])) {
      await col('notifications').doc(n.notificationId).update({ isRead: true });
    }
    return { ok: true };
  };

  /** Sends an image only to people who may see it. */
  api.getFile = async (auth, d) => {
    const f = await load('files', d.fileId, 'File');
    let allowed = f.kind === 'logo';
    if (f.kind === 'campaign_image') allowed = (await load('campaigns', f.campaignId, 'Campaign')).visible;
    if (f.kind === 'story_image') allowed = (await load('impact_stories', f.storyId, 'Story')).visible;
    if (!allowed && auth && auth.uid) {
      const u = await user(auth);
      allowed = u.role === 'admin' || (u.role === 'organization' && u.orgId === f.orgId);
      if (!allowed && f.kind === 'receipt') {
        const e = await load('expenses', f.expenseId, 'Expense');
        allowed = e.status === 'verified' && e.visible && e.receiptFileId === f.fileId;
      }
    }
    if (!allowed) fail('permission-denied', 'You are not allowed to see this file.');
    return { base64: (await files.read(f.path)).toString('base64'), mime: f.mime };
  };

  // ---------- scheduled work ----------
  const jobs = {
    async closeExpired() {
      let n = 0;
      for (const c of await list('campaigns', ['status', '==', 'active'])) {
        if (c.endDate >= now()) continue;
        const status = c.collected >= c.target ? 'completed' : 'closed';
        await col('campaigns').doc(c.campaignId).update({ status });
        if (c.visible) await notify(await donorsOf(c.campaignId), status === 'completed' ? 'Campaign completed' : 'Campaign closed', c.title, 'campaign', c.campaignId);
        n++;
      }
      return n;
    },
    /** Online payments that were never finished. Each one is checked once more before it is marked as failed. */
    async closeUnpaid() {
      let n = 0;
      for (const don of await list('donations', ['paymentStatus', '==', 'processing'])) {
        if (now() - don.createdAt < 24 * 3600 * 1000) continue;
        try { if ((await settleOnline(don.donationId)) === 'successful') continue; } catch { continue; }
        if (await markFailed(don.donationId, 'processing')) n++;
      }
      return n;
    },
    async monthlyReports() {
      const month = L.monthKey(now() - 2 * 24 * 3600 * 1000);
      const orgs = await list('organizations', ['status', '==', 'approved']);
      for (const o of orgs) await makeReport(o.orgId, '', month);
      if (orgs.length) await notify(await admins(), 'Monthly reports ready', `${orgs.length} draft report(s) for ${month}.`, 'report');
      return orgs.length;
    },
  };
  return { api, jobs, paymentEvent };
}

module.exports = { createCore, AppError };
