// Firebase Cloud Functions (Node 20) for UPI payments via Razorpay.
// Setup:
//   cd functions && npm install firebase-functions firebase-admin razorpay
//   firebase functions:secrets:set RAZORPAY_KEY_ID
//   firebase functions:secrets:set RAZORPAY_KEY_SECRET
//   firebase functions:secrets:set RAZORPAY_WEBHOOK_SECRET
//   firebase deploy --only functions
//
// The key SECRET never goes into the app.

const { onCall, onRequest, HttpsError } = require('firebase-functions/v2/https');
const { defineSecret } = require('firebase-functions/params');
const admin = require('firebase-admin');
const crypto = require('crypto');
const Razorpay = require('razorpay');

admin.initializeApp();
const db = admin.firestore();

const KEY_ID = defineSecret('RAZORPAY_KEY_ID');
const KEY_SECRET = defineSecret('RAZORPAY_KEY_SECRET');
const WEBHOOK_SECRET = defineSecret('RAZORPAY_WEBHOOK_SECRET');

const PRICE_PAISE = 1900; // ₹19, fixed on the server
const UNLOCK_DAYS = 30;
const opts = { region: 'asia-south1', secrets: [KEY_ID, KEY_SECRET] };

// 1. Create an order. Amount is set here, never trusted from the app.
exports.createUpiOrder = onCall(opts, async (req) => {
  if (!req.auth) throw new HttpsError('unauthenticated', 'Sign in first');
  const { doctorId, externalTransactionToken } = req.data || {};
  if (typeof doctorId !== 'string' || !doctorId) throw new HttpsError('invalid-argument', 'doctorId required');

  const rzp = new Razorpay({ key_id: KEY_ID.value(), key_secret: KEY_SECRET.value() });
  const order = await rzp.orders.create({
    amount: PRICE_PAISE,
    currency: 'INR',
    receipt: `u_${Date.now()}`,
    notes: { uid: req.auth.uid, doctorId },
  });

  await db.collection('payments').doc(order.id).set({
    uid: req.auth.uid,
    doctorId,
    amount: PRICE_PAISE,
    method: 'upi',
    status: 'created',
    externalTransactionToken: externalTransactionToken || null,
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
  });

  return { orderId: order.id, keyId: KEY_ID.value(), amount: PRICE_PAISE };
});

// 2. Verify the checkout signature and grant the unlock.
exports.verifyUpiPayment = onCall(opts, async (req) => {
  if (!req.auth) throw new HttpsError('unauthenticated', 'Sign in first');
  const { orderId, paymentId, signature } = req.data || {};
  const payRef = db.collection('payments').doc(String(orderId));
  const pay = await payRef.get();
  if (!pay.exists || pay.data().uid !== req.auth.uid) throw new HttpsError('not-found', 'Unknown order');

  const expected = crypto
    .createHmac('sha256', KEY_SECRET.value())
    .update(`${orderId}|${paymentId}`)
    .digest('hex');
  const valid = typeof signature === 'string' && signature.length === expected.length &&
    crypto.timingSafeEqual(Buffer.from(expected), Buffer.from(signature));
  if (!valid) {
    await payRef.update({ status: 'signature_failed', paymentId });
    return { unlocked: false };
  }

  await grantUnlock(pay.data().uid, pay.data().doctorId, orderId, paymentId);
  return { unlocked: true };
});

// 3. Webhook backup: grants the unlock even if the app closed before step 2.
//    Razorpay Dashboard > Webhooks: event "payment.captured", this URL.
exports.razorpayWebhook = onRequest({ region: 'asia-south1', secrets: [WEBHOOK_SECRET] }, async (req, res) => {
  const sig = req.get('x-razorpay-signature') || '';
  const expected = crypto.createHmac('sha256', WEBHOOK_SECRET.value()).update(req.rawBody).digest('hex');
  if (sig.length !== expected.length || !crypto.timingSafeEqual(Buffer.from(sig), Buffer.from(expected))) {
    res.status(400).send('bad signature');
    return;
  }
  if (req.body.event === 'payment.captured') {
    const p = req.body.payload.payment.entity;
    const pay = await db.collection('payments').doc(p.order_id).get();
    if (pay.exists && pay.data().status !== 'paid') {
      await grantUnlock(pay.data().uid, pay.data().doctorId, p.order_id, p.id);
    }
  }
  res.status(200).send('ok');
});

async function grantUnlock(uid, doctorId, orderId, paymentId) {
  const expiresAt = admin.firestore.Timestamp.fromMillis(Date.now() + UNLOCK_DAYS * 24 * 3600 * 1000);
  const batch = db.batch();
  batch.set(db.collection('unlocks').doc(`${uid}_${doctorId}`), {
    userId: uid, doctorId, expiresAt, source: 'upi', orderId, paymentId,
  });
  batch.update(db.collection('payments').doc(orderId), {
    status: 'paid', paymentId, paidAt: admin.firestore.FieldValue.serverTimestamp(),
  });
  await batch.commit();

  // TODO (required before going live with alternative billing):
  // report this transaction to Google Play within 24 hours using the
  // Play Developer API externaltransactions endpoint and the
  // externalTransactionToken saved on the payment doc. Google then
  // invoices its service fee. See README.
}
