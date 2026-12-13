import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_scope.dart';
import '../services/auth_service.dart';

/// Opens the sign-in sheet. Returns true if the user is signed in after it.
Future<bool> showLoginSheet(BuildContext context, {String? reason}) async {
  final scope = AppScope.of(context);
  if (scope.auth.isSignedIn) return true;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
      child: LoginSheet(reason: reason),
    ),
  );
  return scope.auth.isSignedIn;
}

class LoginSheet extends StatefulWidget {
  final String? reason;
  const LoginSheet({super.key, this.reason});

  @override
  State<LoginSheet> createState() => _LoginSheetState();
}

class _LoginSheetState extends State<LoginSheet> {
  final _phone = TextEditingController();
  final _otp = TextEditingController();
  bool _otpSent = false;
  bool _busy = false;
  String? _error;
  int _resendIn = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _otp.dispose();
    super.dispose();
  }

  AuthService get _auth => AppScope.of(context).auth;

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await _auth.sendOtp(_phone.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
      if (err == null) {
        _otpSent = true;
        _startResendTimer();
      }
    });
  }

  void _startResendTimer() {
    _timer?.cancel();
    _resendIn = 30;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendIn--);
      if (_resendIn <= 0) t.cancel();
    });
  }

  Future<void> _verify() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await _auth.verifyOtp(_otp.text);
    if (!mounted) return;
    if (err == null) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Signed in')));
      return;
    }
    setState(() {
      _busy = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final demo = _auth.isDemo;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: primary.withAlpha(26), borderRadius: BorderRadius.circular(14)),
              child: Icon(Icons.phone_iphone, color: primary, size: 28),
            ),
            const SizedBox(height: 14),
            Text(_otpSent ? 'Enter the OTP' : 'Sign in with your mobile',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(
              _otpSent
                  ? 'We sent a 6-digit code to ${AuthService.normalizeIndianMobile(_phone.text) ?? _phone.text}.'
                  : (widget.reason ?? 'Save your doctors and see their timings again next time.'),
              style: const TextStyle(color: Color(0xFF5B6670), height: 1.35),
            ),
            const SizedBox(height: 20),
            if (!_otpSent)
              TextField(
                controller: _phone,
                autofocus: true,
                keyboardType: TextInputType.phone,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                decoration: InputDecoration(
                  labelText: 'Mobile number',
                  prefixText: '+91  ',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onSubmitted: (_) => _busy ? null : _send(),
              )
            else
              TextField(
                controller: _otp,
                autofocus: true,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 24, letterSpacing: 10, fontWeight: FontWeight.w600),
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                decoration: InputDecoration(
                  hintText: '••••••',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onChanged: (v) {
                  if (v.length == 6 && !_busy) _verify();
                },
              ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            if (demo && _otpSent) ...[
              const SizedBox(height: 10),
              const Text('Test mode: no SMS is sent. Use code 123456.',
                  style: TextStyle(fontSize: 12.5, color: Color(0xFFB45309))),
            ],
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: _busy ? null : (_otpSent ? _verify : _send),
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(_otpSent ? 'Verify and sign in' : 'Send OTP'),
            ),
            if (_otpSent)
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                            _otpSent = false;
                            _otp.clear();
                            _error = null;
                          }),
                  child: const Text('Change number'),
                ),
                TextButton(
                  onPressed: _busy || _resendIn > 0 ? null : _send,
                  child: Text(_resendIn > 0 ? 'Resend in ${_resendIn}s' : 'Resend OTP'),
                ),
              ]),
          ],
        ),
      ),
    );
  }
}
