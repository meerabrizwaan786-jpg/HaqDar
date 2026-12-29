// Fills the LOCAL EMULATOR with demo accounts and records. It never touches a real project.
'use strict';
process.env.FIRESTORE_EMULATOR_HOST ||= '127.0.0.1:8080';
process.env.FIREBASE_AUTH_EMULATOR_HOST ||= '127.0.0.1:9099';
process.env.FIREBASE_STORAGE_EMULATOR_HOST ||= '127.0.0.1:9199';
const projectId = 'demo-transparent-welfare';
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { getAuth } = require('firebase-admin/auth');
const { getStorage } = require('firebase-admin/storage');
const sharp = require('sharp');
const { createCore } = require('../src/core');
const { imageHash } = require('../src/image');

initializeApp({ projectId, storageBucket: `${projectId}.appspot.com` });
const db = getFirestore(), bucket = getStorage().bucket(), DAY = 24 * 3600 * 1000;
const { api } = createCore({ db, imageHash, requireVerifiedEmail: false,
  files: { save: (p, b, contentType) => bucket.file(p).save(b, { contentType, resumable: false }), read: async (p) => (await bucket.file(p).download())[0] } });

const esc = (s) => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;');
async function picture(lines, color = '#ffffff') {
  const t = lines.map((l, i) => `<text x="30" y="${60 + i * 44}" font-size="26" font-family="sans-serif" fill="#1d2928">${esc(l)}</text>`).join('');
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="600" height="${110 + lines.length * 44}"><rect width="100%" height="100%" fill="${color}"/>${t}</svg>`;
  return { base64: (await sharp(Buffer.from(svg)).jpeg().toBuffer()).toString('base64') };
}
async function account(email, name) {
  const u = await getAuth().createUser({ email, password: 'Demo@123', displayName: name, emailVerified: true });
  return { uid: u.uid, email, emailVerified: true };
}

(async () => {
  const admin = await account('admin@demo.com', 'Admin');
  await db.collection('users').doc(admin.uid).set({ uid: admin.uid, fullName: 'Admin', email: admin.email, phone: '', role: 'admin', status: 'active', orgId: '', showNameToOrg: true, createdAt: Date.now() });
  const donor = await account('donor@demo.com', 'Ayesha Khan');
  await api.registerProfile(donor, { role: 'donor', fullName: 'Ayesha Khan' });
  const org = await account('org@demo.com', 'Hope Representative');
  await api.registerProfile(org, { role: 'organization', fullName: 'Hope Representative', certificate: await picture(['SAMPLE CERTIFICATE', 'Hope Foundation', 'Demo data only']),
    organization: { name: 'Hope Foundation', registrationNo: 'DEMO-001', phone: '0300-0000000', address: 'Lahore', representative: 'Hope Representative', description: 'A fictional organization that supports families with food, education and medical help.' } });
  const orgId = (await db.collection('users').doc(org.uid).get()).data().orgId;
  await api.reviewOrganization(admin, { orgId, decision: 'approve' });
  // A made-up account: there is no bank with the code DEMO.
  await api.saveBankAccount(org, { bankName: 'Demo Bank (not real)', accountTitle: 'Hope Foundation', iban: 'PK44DEMO0000000000001234' });
  await api.reviewBankAccount(admin, { orgId, decision: 'approve', iban: 'PK44DEMO0000000000001234' });
  const add = async (title, category, target, n, purpose) => {
    const { campaignId } = await api.createCampaign(org, { title, category, target, purpose, estimatedBeneficiaries: n, description: `${purpose} All expenses are recorded with receipts.`,
      startDate: Date.now() - DAY, endDate: Date.now() + 45 * DAY, document: await picture(['SAMPLE CAMPAIGN DOCUMENT', title]) });
    await api.reviewCampaign(admin, { campaignId, decision: 'approve' });
    return campaignId;
  };
  const food = await add('Food for Families', 'Food & Grocery', 100000, 50, 'Monthly grocery packages for 50 families.');
  const school = await add('School Supplies', 'Education', 200000, 100, 'Books, bags and stationery for 100 students.');
  const medical = await add('Medicine for Patients', 'Medical Assistance', 150000, 40, 'Medicines and lab tests for 40 patients who cannot afford them.');
  const water = await add('Clean Water Pump', 'Clean Water', 180000, 300, 'One hand pump for a village of 300 people.');
  const relief = await add('Winter Relief Kits', 'Emergency Relief', 120000, 80, 'Tents and warm blankets for 80 people.');
  const orphan = await add('A Happy Home', 'Orphan Support', 90000, 25, 'Clothes, meals and toys for 25 orphan children.');
  const second = await account('donor2@demo.com', 'Bilal Ahmed');
  await api.registerProfile(second, { role: 'donor', fullName: 'Bilal Ahmed' });
  let n = 0;
  for (const [who, campaignId, amount] of [[second, food, 40000], [second, water, 45000], [second, medical, 60000], [donor, medical, 3000], [second, medical, 30000], [second, orphan, 22000],
    [donor, relief, 4000], [second, relief, 26000], [donor, school, 8000], [second, school, 72000], [second, water, 9000], [second, food, 20000], [donor, food, 5000]]) {
    await api.donate(who, { campaignId, amount, method: 'demo', requestId: `seed-donation-${++n}` });
  }
  const spend = async (amount, shown, vendor, inv, description, campaignId = food, category = 'Food & Grocery') => api.submitExpense(org, { campaignId, amount, category, date: Date.now(), vendor, description, invoiceNo: inv,
    ocr: { vendor, total: shown, invoiceNo: inv }, receipt: await picture([vendor, `Invoice No: ${inv}`, description, `Total: Rs. ${shown}`, 'SAMPLE RECEIPT']) });
  const a = await spend(25000, 25000, 'ABC Store', 'INV-1025', 'Grocery packages');
  await api.reviewExpense(admin, { expenseId: a.expenseId, decision: 'approve' });
  for (const x of [[30000, 30000, 'City Book Depot', 'BK-310', 'School bags and notebooks', school, 'Education'], [42000, 42000, 'Care Pharmacy', 'PH-77', 'Medicines for patients', medical, 'Medical Assistance'],
    [12000, 12000, 'Warm House', 'WH-12', 'Blankets for families', relief, 'Emergency Relief']]) {
    await api.reviewExpense(admin, { expenseId: (await spend(...x)).expenseId, decision: 'approve' });
  }
  const story = async (d) => api.reviewStory(admin, { storyId: (await api.submitStory(org, { ...d, consent: true })).storyId, decision: 'approve' });
  await story({ campaignId: food, title: 'A full kitchen for the month', whoHelped: 'Families registered with Hope Foundation in Lahore.', purchased: 'Flour, rice, cooking oil, lentils and sugar.',
    howUsed: 'The groceries were bought in bulk, packed by volunteers and delivered to each home.', beforeText: 'Families were skipping meals near the end of the month.', afterText: 'Each family received groceries for the whole month.' });
  await story({ campaignId: school, title: 'Ready for the first day of school', whoHelped: 'Students from low-income families.', purchased: 'School bags, notebooks and stationery.',
    howUsed: 'Each student received one complete school kit.', beforeText: 'Many students came to class without books or a bag.', afterText: 'Students now have their own books and bags.' });
  await spend(5000, 4000, 'City Transport', 'CT-88', 'Delivery of packages');
  console.log('\nDemo data is ready. Password for all accounts: Demo@123\n  donor@demo.com\n  donor2@demo.com\n  org@demo.com\n  admin@demo.com');
})().catch((e) => { console.error('Seeding failed:', e.message, '\nIs the emulator running? If the data already exists, restart the emulator.'); process.exit(1); });
