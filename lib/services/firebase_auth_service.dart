import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';

import 'auth_service.dart';

/// Real mobile number + SMS OTP sign-in through Firebase Authentication.
/// Firebase keeps the user signed in across app restarts.
class FirebaseAuthService extends AuthService {
  final FirebaseAuth _auth;
  String? _verificationId;
  int? _resendToken;
  String? _pendingPhone;

  FirebaseAuthService([FirebaseAuth? auth]) : _auth = auth ?? FirebaseAuth.instance {
    _auth.authStateChanges().listen((_) => notifyListeners());
  }

  @override
  String? get phone => _auth.currentUser?.phoneNumber;

  @override
  bool get isDemo => false;

  @override
  Future<void> restore() async {
    // Firebase restores the session itself; wait for the first state.
    await _auth.authStateChanges().first;
    notifyListeners();
  }

  @override
  Future<String?> sendOtp(String input) async {
    final p = AuthService.normalizeIndianMobile(input);
    if (p == null) return 'Enter a valid 10-digit mobile number';
    final done = Completer<String?>();
    final resend = p == _pendingPhone ? _resendToken : null;
    _pendingPhone = p;
    await _auth.verifyPhoneNumber(
      phoneNumber: p,
      forceResendingToken: resend,
      timeout: const Duration(seconds: 60),
      // Android can read the SMS and sign in by itself.
      verificationCompleted: (credential) async {
        try {
          await _auth.signInWithCredential(credential);
        } catch (_) {}
        if (!done.isCompleted) done.complete(null);
      },
      verificationFailed: (e) {
        if (!done.isCompleted) done.complete(_message(e));
      },
      codeSent: (verificationId, resendToken) {
        _verificationId = verificationId;
        _resendToken = resendToken;
        if (!done.isCompleted) done.complete(null);
      },
      codeAutoRetrievalTimeout: (verificationId) => _verificationId = verificationId,
    );
    return done.future;
  }

  @override
  Future<String?> verifyOtp(String code) async {
    if (isSignedIn) return null; // signed in automatically from the SMS
    final id = _verificationId;
    if (id == null) return 'Request an OTP first';
    try {
      await _auth.signInWithCredential(PhoneAuthProvider.credential(verificationId: id, smsCode: code.trim()));
      return null;
    } on FirebaseAuthException catch (e) {
      return _message(e);
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  String _message(FirebaseAuthException e) => switch (e.code) {
        'invalid-verification-code' => 'Wrong OTP. Try again.',
        'session-expired' || 'code-expired' => 'OTP expired. Tap Resend OTP.',
        'too-many-requests' => 'Too many attempts. Try again later.',
        'invalid-phone-number' => 'That mobile number is not valid.',
        'quota-exceeded' => 'SMS limit reached for today. Try again tomorrow.',
        'billing-not-enabled' => 'SMS sign-in is not enabled yet (Firebase billing).',
        _ => e.message ?? 'Could not sign in (${e.code}).',
      };
}
