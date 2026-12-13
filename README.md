# Pune Doctors Calendar (Android starter)

Flutter starter for the app in the spec: search Pune doctors by name, specialty or area; see clinics and OPD days free; pay per lookup (₹19, 30 days) to unlock exact timings, clinic phone and directions.

Runs fully on **sample data** (fake names and phone numbers). Payment is **simulated** for both methods: **UPI** (direct, via Razorpay) and **Google Play**.

## Payments: UPI + Google Play

The unlock sheet offers UPI first and Google Play second. For users in India, Google Play allows an alternative billing system **alongside** Play Billing, so Play Billing must stay available.

| Piece | File |
| --- | --- |
| Method choice + pay button | `lib/screens/doctor_screen.dart` (`_UnlockSheet`, `_MethodTile`) |
| Gateway interface | `lib/services/payments/payment_gateway.dart` |
| Real UPI gateway (Razorpay checkout, UPI only) | `lib/services/payments/razorpay_upi_gateway.dart` |
| Server calls the app makes | `lib/services/payments/backend_api.dart` |
| Demo gateway (used now) | `lib/services/payments/simulated_gateway.dart` |
| Server: create order, verify signature, webhook, grant unlock | `functions/index.js` |

UPI flow: app asks server for an order (server fixes ₹19) → Razorpay checkout opens UPI apps → app sends payment id + signature → server checks HMAC-SHA256(`order_id|payment_id`) with the key secret → server writes `unlocks/{uid}_{doctorId}`. The webhook grants the unlock too, in case the app closes mid-payment.

### To switch UPI from demo to live

1. Razorpay account (KYC done), test keys first. Store keys as Firebase secrets (see top of `functions/index.js`); deploy functions.
2. Add `cloud_functions`, implement `FirebaseBackendApi` (sample in `backend_api.dart`).
3. In `main.dart`, replace the UPI `SimulatedGateway` with `RazorpayUpiGateway(FirebaseBackendApi())`.
4. Remove the `_grant(doctorId)` call in `UnlockService.buyUnlock` and listen to the user's `unlocks` documents instead.
5. In Razorpay Dashboard, add the `razorpayWebhook` URL for `payment.captured`.
6. Confirm in Razorpay's docs that the checkout `method` option still limits checkout to UPI; adjust if their options changed.

### Google Play rules for the UPI option (must do before release)

1. Enrol the app in Google Play's **alternative billing (user choice) program for India** in Play Console and accept its terms.
2. Use Play's user-choice flow (`in_app_purchase_android` platform addition, `BillingChoiceMode` user choice). When the user picks UPI there, Play gives an `externalTransactionToken`; pass it to `RazorpayUpiGateway.pay(...)`, which sends it to the server.
3. Server reports every UPI transaction to Google within 24 hours (Play Developer API, external transactions) — the TODO in `functions/index.js`. Google charges its service fee on these too.
4. The in-app price must match on both methods.

Without enrolment, ship Play Billing only and keep UPI off.

## Run it

1. Install Flutter (stable) and Android Studio: https://docs.flutter.dev/get-started/install
2. In this folder, generate the Android project files (keeps the existing `lib/`):

   ```
   flutter create --platforms=android --org in.punedoctors .
   flutter pub get
   flutter run
   ```
3. Tests: `flutter test`

Note: this code was hand-checked but not compiled in the environment it was written in. Run `flutter analyze` first and fix anything it flags.

## What's here

| Path | Purpose |
| --- | --- |
| `lib/models.dart` | Doctor, Clinic, ScheduleSlot, Unlock |
| `lib/data/sample_data.dart` | Placeholder data. Replace with consented clinic data |
| `lib/data/repository.dart` | `DoctorRepository` interface + sample implementation |
| `lib/services/unlock_service.dart` | Unlock state; payment is faked here |
| `lib/screens/` | Home/search, results, doctor profile + unlock sheet, my unlocks |
| `firestore.rules` | Security rules: schedules readable only with an active unlock |

## Next steps to production

1. **Firebase**: `flutterfire configure`; add `firebase_core`, `firebase_auth` (phone OTP), `cloud_firestore`.
2. **FirestoreDoctorRepository**: implement `DoctorRepository` against the `doctors`, `clinics`, `schedules` collections and pass it in `main.dart`.
3. **Payments**: add `in_app_purchase`; create a consumable product `unlock_doctor_19` in Play Console. On purchase, send the token + doctorId to a Cloud Function `verifyPurchase` that checks it with the Google Play Developer API, writes `unlocks/{uid}_{doctorId}` with `expiresAt`, then consumes the purchase. Never grant access on the phone alone.
4. **Android 11+ links**: if you add `canLaunchUrl` checks, declare `tel` and `https` intents under `<queries>` in `AndroidManifest.xml`.
5. **Clinic update form**: small web page (Firebase Hosting) where clinic staff edit timings; sets `lastVerified`.
6. **Play Store**: privacy policy, Data safety form, medical disclaimer in the listing.
