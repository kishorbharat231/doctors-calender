/// How the user pays for an unlock.
enum PaymentMethod {
  /// Google Play Billing (cards, UPI via Play, Play balance).
  googlePlay,

  /// Direct UPI through Razorpay (GPay, PhonePe, Paytm, BHIM ...).
  /// Allowed for users in India only via Google Play's alternative
  /// (user choice) billing program, offered ALONGSIDE Google Play.
  upi,
}

extension PaymentMethodLabel on PaymentMethod {
  String get title => switch (this) {
        PaymentMethod.upi => 'UPI',
        PaymentMethod.googlePlay => 'Google Play',
      };

  String get subtitle => switch (this) {
        PaymentMethod.upi => 'GPay, PhonePe, Paytm or any UPI app',
        PaymentMethod.googlePlay => 'Card, Play balance or UPI via Google',
      };
}

class PaymentResult {
  final bool success;
  final String? message;

  /// Gateway reference (Razorpay payment id or Play purchase token).
  final String? reference;

  const PaymentResult.success({this.reference}) : success = true, message = null;
  const PaymentResult.failure(this.message) : success = false, reference = null;
}

/// One payment route. Implementations must NOT grant the unlock
/// themselves: the server grants it after verifying the payment.
abstract class PaymentGateway {
  PaymentMethod get method;

  Future<PaymentResult> pay({
    required String userId,
    required String doctorId,
    required int amountPaise,
    String? externalTransactionToken,
  });

  void dispose() {}
}
