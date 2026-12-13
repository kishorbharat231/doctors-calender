import 'dart:async';

import 'package:razorpay_flutter/razorpay_flutter.dart';

import 'backend_api.dart';
import 'payment_gateway.dart';

/// Direct UPI payment through Razorpay Standard Checkout, restricted to
/// the UPI method. Flow:
///   1. Server creates an order (amount fixed server-side).
///   2. App opens checkout; user approves in their UPI app.
///   3. App sends payment id + signature to server; server verifies
///      HMAC-SHA256(order_id|payment_id, key_secret) and grants unlock.
class RazorpayUpiGateway implements PaymentGateway {
  final BackendApi backend;
  final Razorpay _razorpay = Razorpay();
  Completer<PaymentResult>? _pending;
  String? _orderId;

  RazorpayUpiGateway(this.backend) {
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _onSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _onError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _onExternalWallet);
  }

  @override
  PaymentMethod get method => PaymentMethod.upi;

  @override
  Future<PaymentResult> pay({
    required String userId,
    required String doctorId,
    required int amountPaise,
    String? externalTransactionToken,
  }) async {
    if (_pending != null) return const PaymentResult.failure('A payment is already in progress');
    final order = await backend.createUpiOrder(
      doctorId: doctorId,
      amountPaise: amountPaise,
      externalTransactionToken: externalTransactionToken,
    );
    _orderId = order.orderId;
    _pending = Completer<PaymentResult>();
    _razorpay.open({
      'key': order.keyId,
      'order_id': order.orderId,
      'amount': order.amountPaise,
      'currency': 'INR',
      'name': 'Doctors Calendar',
      'description': 'Unlock doctor schedule (30 days)',
      // Show only UPI in checkout.
      'method': {'upi': true, 'card': false, 'netbanking': false, 'wallet': false, 'emi': false, 'paylater': false},
    });
    return _pending!.future;
  }

  Future<void> _onSuccess(PaymentSuccessResponse r) async {
    final completer = _pending;
    _pending = null;
    if (completer == null) return;
    try {
      final ok = await backend.verifyUpiPayment(
        // Use the order id we created, not the one echoed back.
        orderId: _orderId!,
        paymentId: r.paymentId ?? '',
        signature: r.signature ?? '',
      );
      completer.complete(ok
          ? PaymentResult.success(reference: r.paymentId)
          : const PaymentResult.failure('Payment could not be verified. If money was debited it will be refunded.'));
    } catch (_) {
      completer.complete(const PaymentResult.failure(
          'Could not confirm payment. If money was debited, your unlock will appear shortly.'));
    }
  }

  void _onError(PaymentFailureResponse r) {
    final completer = _pending;
    _pending = null;
    completer?.complete(PaymentResult.failure(r.message ?? 'UPI payment cancelled'));
  }

  void _onExternalWallet(ExternalWalletResponse r) {
    // Wallets are disabled above; treat as cancelled.
    final completer = _pending;
    _pending = null;
    completer?.complete(const PaymentResult.failure('Please pay using UPI'));
  }

  @override
  void dispose() => _razorpay.clear();
}
