import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mobile number + OTP sign-in.
///
/// [DemoAuthService] is used until Firebase is set up: it sends no SMS and
/// accepts the code 123456. Production: FirebaseAuthService using
/// FirebaseAuth.instance.verifyPhoneNumber (see README).
abstract class AuthService extends ChangeNotifier {
  /// Signed-in mobile number in +91XXXXXXXXXX form, or null.
  String? get phone;
  bool get isSignedIn => phone != null;

  /// True when no real SMS is sent (demo mode).
  bool get isDemo;

  /// Loads a saved session on app start.
  Future<void> restore();

  /// Sends an OTP. Returns null on success, else an error message.
  Future<String?> sendOtp(String phone);

  /// Checks the OTP. Returns null on success, else an error message.
  Future<String?> verifyOtp(String code);

  Future<void> signOut();

  /// "98765 43210" / "+91 98765-43210" -> "+919876543210", or null if invalid.
  static String? normalizeIndianMobile(String input) {
    var digits = input.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 12 && digits.startsWith('91')) digits = digits.substring(2);
    if (digits.length == 11 && digits.startsWith('0')) digits = digits.substring(1);
    if (digits.length != 10 || !RegExp(r'^[6-9]').hasMatch(digits)) return null;
    return '+91$digits';
  }
}

class DemoAuthService extends AuthService {
  static const demoCode = '123456';
  static const _key = 'signed_in_phone';

  String? _phone;
  String? _pending;

  @override
  String? get phone => _phone;

  @override
  bool get isDemo => true;

  @override
  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    _phone = prefs.getString(_key);
    notifyListeners();
  }

  @override
  Future<String?> sendOtp(String input) async {
    final p = AuthService.normalizeIndianMobile(input);
    if (p == null) return 'Enter a valid 10-digit mobile number';
    await Future<void>.delayed(const Duration(milliseconds: 600));
    _pending = p;
    return null;
  }

  @override
  Future<String?> verifyOtp(String code) async {
    if (_pending == null) return 'Request an OTP first';
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (code.trim() != demoCode) return 'Wrong OTP. Try again.';
    _phone = _pending;
    _pending = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, _phone!);
    notifyListeners();
    return null;
  }

  @override
  Future<void> signOut() async {
    _phone = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
    notifyListeners();
  }
}
