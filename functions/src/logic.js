// Pure business logic: no Firebase here, so every rule can be unit tested.
'use strict';

const CATEGORIES = ['Food & Grocery', 'Medical Assistance', 'Education', 'Orphan Support',
  'Emergency Relief', 'Clean Water', 'Other'];

const POINTS = { duplicate: 40, mismatch: 30, over_balance: 30, unusual: 20, pattern: 20, repeated_rejections: 15 };

const KEYWORDS = {
  'Food & Grocery': ['grocery', 'ration', 'food', 'flour', 'atta', 'rice', 'chawal', 'sugar', 'cooking oil', 'mart', 'kiryana', 'daal', 'bakery'],
  'Medical Assistance': ['medical', 'pharmacy', 'medicine', 'hospital', 'clinic', 'tablet', 'syrup', 'surgical', 'dawai', 'lab test'],
  'Education': ['book', 'stationery', 'school', 'uniform', 'notebook', 'pencil', 'tuition', 'kitab'],
  'Orphan Support': ['orphan', 'yateem', 'orphanage'],
  'Emergency Relief': ['tent', 'blanket', 'flood', 'rescue', 'relief', 'kambal'],
  'Clean Water': ['water', 'hand pump', 'filter', 'boring', 'tanker', 'pani'],
};

const money = (n) => 'Rs. ' + String(Math.round(n)).replace(/\B(?=(\d{3})+(?!\d))/g, ',');
const normalize = (s) => String(s || '').toLowerCase().replace(/[^a-z0-9]/g, '');
const available = (c) => (c.collected || 0) - (c.verifiedTotal || 0) - (c.pendingTotal || 0);
const monthKey = (ms) => new Date(ms + 5 * 3600 * 1000).toISOString().slice(0, 7); // Pakistan time, UTC+5

function suggestCategory(text) {
  const t = ' ' + String(text || '').toLowerCase() + ' ';
  let best = 'Other', score = 0;
  for (const [cat, words] of Object.entries(KEYWORDS)) {
    const n = words.filter((w) => t.includes(w)).length;
    if (n > score) { best = cat; score = n; }
  }
  return best;
}

/** Two photos count as the same when at most 12 of 256 bits differ. */
const SIMILAR_BITS = 12;

function hamming(a, b) {
  if (!a || !b || a.length !== b.length) return 256;
  let x = BigInt('0x' + a) ^ BigInt('0x' + b), n = 0;
  while (x) { n += Number(x & 1n); x >>= 1n; }
  return n;
}

/** True when an amount is far above earlier expenses of the same kind. */
function isUnusual(amount, history) {
  if (history.length < 5) return false;
  const mean = history.reduce((a, b) => a + b, 0) / history.length;
  const sd = Math.sqrt(history.reduce((a, b) => a + (b - mean) ** 2, 0) / history.length);
  const sorted = [...history].sort((a, b) => a - b);
  const median = sorted[Math.floor(sorted.length / 2)];
  return amount > mean + 3 * sd && amount > 2 * median;
}

/**
 * Returns the alerts for one submitted expense. Alerts are only warnings for the admin.
 * balanceBefore is the available balance before this expense was counted.
 */
function detectAlerts({ expense, receipt, campaign, otherReceipts, orgExpenses, balanceBefore, now, aiUnusual }) {
  const out = [];
  const add = (type, details) => out.push({ type, details, points: POINTS[type] });
  const others = otherReceipts.filter((r) => r.expenseId !== expense.expenseId);
  const usable = receipt.imageHash && !/^0+$/.test(receipt.imageHash) && !/^f+$/.test(receipt.imageHash);
  const same = others.find((r) => receipt.sha256 && r.sha256 === receipt.sha256);
  const invoice = others.find((r) => receipt.invoiceKey && r.invoiceKey === receipt.invoiceKey);
  // Receipts of one shop look alike, so a similar photo counts only when the amount is the same
  // and the two invoice numbers do not prove that they are different receipts.
  const sameDetails = (r) => r.amount === expense.amount && !(r.invoiceKey && receipt.invoiceKey && r.invoiceKey !== receipt.invoiceKey);
  const similar = usable && others.find((r) => sameDetails(r) && hamming(r.imageHash, receipt.imageHash) <= SIMILAR_BITS);
  if (same) add('duplicate', `The same receipt image was already used for expense ${same.expenseId}.`);
  else if (invoice) add('duplicate', `The same vendor and invoice number was already used for expense ${invoice.expenseId}.`);
  else if (similar) add('duplicate', `A very similar receipt image was used for expense ${similar.expenseId}.`);

  const total = receipt.ocr && receipt.ocr.total;
  if (total && total !== expense.amount) {
    add('mismatch', `The receipt shows ${money(total)} but ${money(expense.amount)} was entered.`);
  }
  if (expense.amount > balanceBefore) {
    add('over_balance', `The expense is ${money(expense.amount)} but only ${money(Math.max(0, balanceBefore))} was available.`);
  }
  const history = orgExpenses
    .filter((e) => e.expenseId !== expense.expenseId && e.category === expense.category && e.status !== 'rejected')
    .map((e) => e.amount);
  if (aiUnusual || isUnusual(expense.amount, history)) {
    add('unusual', `${money(expense.amount)} is far above this organization's usual ${expense.category} expenses.`);
  }
  const day = 24 * 3600 * 1000;
  const recent = orgExpenses.filter((e) => e.campaignId === campaign.campaignId && e.expenseId !== expense.expenseId && now - e.createdAt < day).length + 1;
  if (recent >= 5 && campaign.endDate - now < 3 * day) {
    add('pattern', `${recent} expenses were recorded within 24 hours, close to the campaign deadline.`);
  }
  return out;
}

function riskScore(openAlerts) {
  const score = Math.min(100, openAlerts.reduce((s, a) => s + (a.points || 0), 0));
  return { score, level: score >= 60 ? 'High' : score >= 30 ? 'Medium' : 'Low' };
}

const URDU = /\b(mera|meri|mere|mein|main|kitna|kitne|kitni|kahan|kaha|hua|hui|hai|hain|ka|ki|ke|kya|paisa|paise|paisay|kharch|bacha|baqi|abhi)\b/i;

/** Chooses what the donor is asking about. */
function detectIntent(q) {
  const t = String(q || '').toLowerCase();
  const has = (...w) => w.some((x) => t.includes(x));
  if (has('other donor', 'another donor', 'someone else', 'dusre donor', 'doosre donor', 'kisi aur', 'donor list', 'who donated', 'kis ne donate', 'kisne donate')) return 'private';
  if (has('pending', 'review mein', 'in review')) return 'pending';
  if (has('verif', 'approve', 'tasdeeq')) return 'verified';
  if (has('my donation', 'i donate', 'i give', 'meri donation', 'mera donation', 'maine', 'main ne', 'did i')) return 'mine';
  if (has('balance', 'remaining', 'left', 'bacha', 'baqi', 'bache')) return 'balance';
  if (has('receipt', 'where', 'kahan', 'spent', 'spend', 'kharch', 'expense', 'used')) return 'spending';
  if (has('target', 'collected', 'raised', 'progress', 'jama', 'goal', 'percent', 'kitna hua')) return 'progress';
  if (has('deadline', 'end date', 'kab khatam', 'kab tak', 'when')) return 'deadline';
  if (has('campaign', 'donation', 'organization', 'summary', 'status', 'update')) return 'summary';
  return 'unknown';
}

/** Answers from records only. Every amount below comes from the database. */
function answerQuestion({ question, campaign, expenses, myDonations, intent }) {
  const ur = URDU.test(question);
  const c = campaign;
  const ok = myDonations.filter((d) => d.paymentStatus === 'successful');
  const mine = ok.reduce((s, d) => s + d.amount, 0);
  const verified = expenses.filter((e) => e.status === 'verified');
  const pending = expenses.filter((e) => e.status === 'pending' || e.status === 'correction');
  const rec = (list) => list.map((e) => ({ type: 'expense', id: e.expenseId, label: `${e.description || e.category}: ${money(e.amount)}` })).slice(0, 5);
  const camp = [{ type: 'campaign', id: c.campaignId, label: c.title }];
  const pct = c.target ? Math.min(100, Math.floor((c.collected / c.target) * 100)) : 0;
  const r = (en, u, records) => ({ answer: ur ? u : en, records });
  switch (intent || detectIntent(question)) {
    case 'private':
      return r('I can only share your own donations and public campaign records, not details about other donors.',
        'Main sirf aap ki apni donations aur campaign ke public records bata sakta hoon, doosre donors ki details nahi.', []);
    case 'verified':
      return r(`In ${c.title}, expenses of ${money(c.verifiedTotal)} are verified. Another ${money(c.pendingTotal)} is still pending.`,
        `${c.title} mein ${money(c.verifiedTotal)} ka expense verify ho chuka hai. ${money(c.pendingTotal)} abhi pending hai.`, rec(verified).concat(camp));
    case 'pending':
      return r(`In ${c.title}, expenses of ${money(c.pendingTotal)} are pending admin review.`,
        `${c.title} mein ${money(c.pendingTotal)} ke expenses abhi admin review mein pending hain.`, rec(pending).concat(camp));
    case 'mine':
      return r(ok.length ? `You have donated ${money(mine)} to ${c.title} in ${ok.length} donation(s).` : `You have no successful donation to ${c.title} yet.`,
        ok.length ? `Aap ne ${c.title} mein ${ok.length} donation(s) se ${money(mine)} diye hain.` : `${c.title} mein abhi aap ki koi successful donation nahi hai.`,
        ok.slice(0, 5).map((d) => ({ type: 'donation', id: d.donationId, label: `Donation: ${money(d.amount)}` })));
    case 'balance':
      return r(`The available balance of ${c.title} is ${money(available(c))}, after verified and pending expenses.`,
        `${c.title} ka available balance ${money(available(c))} hai. Is mein se verified aur pending expenses minus ho chuke hain.`, camp);
    case 'spending': {
      if (!expenses.length) return r(`No expense has been recorded for ${c.title} yet.`, `${c.title} mein abhi koi expense record nahi hua.`, camp);
      const by = {};
      for (const e of verified.concat(pending)) by[e.category] = (by[e.category] || 0) + e.amount;
      const list = Object.entries(by).sort((a, b) => b[1] - a[1]).map(([k, v]) => `${k}: ${money(v)}`).join(', ');
      return r(`Recorded spending in ${c.title}: ${list}. Of this, ${money(c.verifiedTotal)} is verified and ${money(c.pendingTotal)} is pending.`,
        `${c.title} mein recorded kharch: ${list}. Is mein se ${money(c.verifiedTotal)} verified aur ${money(c.pendingTotal)} pending hai.`, rec(verified.concat(pending)));
    }
    case 'progress':
      return r(`${c.title} has collected ${money(c.collected)} of its ${money(c.target)} target (${pct}%).`,
        `${c.title} mein ${money(c.target)} ke target mein se ${money(c.collected)} jama hue hain (${pct}%).`, camp);
    case 'deadline': {
      const d = new Date(c.endDate + 5 * 3600 * 1000).toISOString().slice(0, 10);
      return r(`${c.title} ends on ${d}.`, `${c.title} ki aakhri tareekh ${d} hai.`, camp);
    }
    case 'summary':
      return r(`${c.title}: collected ${money(c.collected)} of ${money(c.target)}, verified expenses ${money(c.verifiedTotal)}, pending ${money(c.pendingTotal)}, available balance ${money(available(c))}.`,
        `${c.title}: ${money(c.target)} mein se ${money(c.collected)} jama hue. Verified expenses ${money(c.verifiedTotal)}, pending ${money(c.pendingTotal)}, available balance ${money(available(c))}.`, camp);
    default:
      return r('I could not find a record that answers this. You can ask about donations, expenses, balance, progress or the deadline.',
        'Is sawal ka jawab mujhe records mein nahi mila. Aap donations, expenses, balance, progress ya deadline ke baare mein pooch sakte hain.', []);
  }
}

function numbersIn(s) { return (String(s).match(/\d[\d,]*(\.\d+)?/g) || []).map((x) => x.replace(/,/g, '').replace(/\.$/, '')); }

/** A model rewrite is accepted only when it contains exactly the same numbers. */
function sameNumbers(original, rewritten) {
  const a = numbersIn(original).sort(), b = numbersIn(rewritten).sort();
  return a.length === b.length && a.every((x, i) => x === b[i]);
}

function buildReport({ month, donations, expenses }) {
  const d = donations.filter((x) => x.paymentStatus === 'successful' && monthKey(x.createdAt) === month);
  const e = expenses.filter((x) => x.status !== 'rejected' && monthKey(x.createdAt) === month);
  const sum = (l) => l.reduce((s, x) => s + x.amount, 0);
  const verified = sum(e.filter((x) => x.status === 'verified'));
  const total = sum(e);
  const byCategory = {};
  for (const x of e) byCategory[x.category] = (byCategory[x.category] || 0) + x.amount;
  const totals = { donations: sum(d), donationCount: d.length, expenses: total, verified, pending: total - verified, byCategory };
  const name = new Date(month + '-15T00:00:00Z').toLocaleString('en-US', { month: 'long', year: 'numeric', timeZone: 'UTC' });
  const summary = `In ${name}, ${money(totals.donations)} was received in ${d.length} donation(s). Expenses of ${money(total)} were recorded: ${money(verified)} is verified and ${money(totals.pending)} is pending.`;
  return { totals, summary };
}

module.exports = { CATEGORIES, POINTS, money, normalize, available, monthKey, suggestCategory, SIMILAR_BITS, hamming, isUnusual,
  detectAlerts, riskScore, detectIntent, answerQuestion, sameNumbers, buildReport };
