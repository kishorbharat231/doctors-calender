/// Calls to your server (Firebase Cloud Functions in functions/index.js).
/// The Razorpay key SECRET lives only on the server, never in the app.
abstract class BackendApi {
  /// Creates a Razorpay order for one doctor unlock.
  Future<RazorpayOrder> createUpiOrder({
    required String doctorId,
    required int amountPaise,
    String? externalTransactionToken,
  });

  /// Server checks the signature, grants the unlock, and reports the
  /// transaction to Google Play (alternative billing requirement).
  Future<bool> verifyUpiPayment({
    required String orderId,
    required String paymentId,
    required String signature,
  });
}

class RazorpayOrder {
  final String orderId;
  final String keyId; // public key id, safe to ship
  final int amountPaise;

  const RazorpayOrder({required this.orderId, required this.keyId, required this.amountPaise});
}

/// Example using Firebase callable functions:
///
/// ```dart
/// class FirebaseBackendApi implements BackendApi {
///   final _fn = FirebaseFunctions.instanceFor(region: 'asia-south1');
///
///   @override
///   Future<RazorpayOrder> createUpiOrder({required String doctorId, required int amountPaise, String? externalTransactionToken}) async {
///     final r = await _fn.httpsCallable('createUpiOrder').call({
///       'doctorId': doctorId,
///       'externalTransactionToken': externalTransactionToken,
///     });
///     final d = Map<String, dynamic>.from(r.data as Map);
///     return RazorpayOrder(orderId: d['orderId'], keyId: d['keyId'], amountPaise: d['amount']);
///   }
///
///   @override
///   Future<bool> verifyUpiPayment({required String orderId, required String paymentId, required String signature}) async {
///     final r = await _fn.httpsCallable('verifyUpiPayment').call({
///       'orderId': orderId, 'paymentId': paymentId, 'signature': signature,
///     });
///     return (r.data as Map)['unlocked'] == true;
///   }
/// }
/// ```
