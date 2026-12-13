import 'payment_gateway.dart';

/// Demo gateway so the app runs without Razorpay keys, Firebase or
/// Play Console. Always succeeds after a short delay.
class SimulatedGateway implements PaymentGateway {
  @override
  final PaymentMethod method;

  SimulatedGateway(this.method);

  @override
  Future<PaymentResult> pay({
    required String userId,
    required String doctorId,
    required int amountPaise,
    String? externalTransactionToken,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 800));
    return PaymentResult.success(reference: 'demo_${method.name}_$doctorId');
  }

  @override
  void dispose() {}
}
