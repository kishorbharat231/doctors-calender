import 'package:flutter/foundation.dart';

import '../models.dart';
import 'payments/payment_gateway.dart';

/// Tracks which doctors the user has unlocked and runs payments.
///
/// Two payment routes, both offered to users in India:
///   - Google Play Billing (required to be available).
///   - Direct UPI via Razorpay, under Google Play's alternative
///     (user choice) billing program for India.
///
/// In this starter both gateways are simulated and unlocks are kept in
/// memory. In production the SERVER writes unlocks/{uid}_{doctorId}
/// after verifying the payment, and the app listens to that collection.
class UnlockService extends ChangeNotifier {
  static const unlockDays = 30;
  static const pricePaise = 1900;
  static const priceLabel = '₹19';

  final Map<PaymentMethod, PaymentGateway> gateways;
  final String userId;

  UnlockService({required this.gateways, this.userId = 'demo-user'});

  final Map<String, Unlock> _unlocks = {};
  int freeUnlocksLeft = 1;

  /// Methods to offer, UPI first (cheapest for most Indian users).
  List<PaymentMethod> get availableMethods =>
      [PaymentMethod.upi, PaymentMethod.googlePlay].where(gateways.containsKey).toList();

  bool isUnlocked(String doctorId) => _unlocks[doctorId]?.isActive ?? false;
  Unlock? unlockFor(String doctorId) => _unlocks[doctorId];

  List<Unlock> get activeUnlocks =>
      _unlocks.values.where((u) => u.isActive).toList()
        ..sort((a, b) => a.expiresAt.compareTo(b.expiresAt));

  Future<PaymentResult> buyUnlock(String doctorId, PaymentMethod method) async {
    final gateway = gateways[method];
    if (gateway == null) return const PaymentResult.failure('Payment method not available');
    final result = await gateway.pay(userId: userId, doctorId: doctorId, amountPaise: pricePaise);
    if (result.success) {
      // Production: remove this line and rely on the server-written
      // unlock document arriving via a Firestore listener.
      _grant(doctorId);
    }
    return result;
  }

  bool useFreeUnlock(String doctorId) {
    if (freeUnlocksLeft <= 0) return false;
    freeUnlocksLeft--;
    _grant(doctorId);
    return true;
  }

  void _grant(String doctorId) {
    _unlocks[doctorId] = Unlock(
      doctorId: doctorId,
      expiresAt: DateTime.now().add(const Duration(days: unlockDays)),
    );
    notifyListeners();
  }

  @override
  void dispose() {
    for (final g in gateways.values) {
      g.dispose();
    }
    super.dispose();
  }
}
