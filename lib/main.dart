import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'app_scope.dart';
import 'data/remote_repository.dart';
import 'data/repository.dart';
import 'screens/home_screen.dart';
import 'services/payments/payment_gateway.dart';
import 'services/payments/simulated_gateway.dart';
import 'services/auth_service.dart';
import 'services/firebase_auth_service.dart';
import 'services/saved_doctors.dart';
import 'services/unlock_service.dart';

/// Doctor data collected nightly from hospital websites.
final doctorDataUrl =
    Uri.parse('https://raw.githubusercontent.com/kishorbharat231/doctors-calender/main/data/doctors.json');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Test mode (code 123456, no SMS) while the app is installed from APK
  // files. Set to true once the app is installed from Google Play, where
  // Firebase's phone check works without the browser step.
  const useRealSms = false;
  AuthService auth = DemoAuthService();
  if (useRealSms) {
    try {
      await Firebase.initializeApp();
      auth = FirebaseAuthService();
    } catch (_) {}
  }
  await auth.restore();
  final saved = SavedDoctors(auth);
  await saved.load();
  // Demo wiring: both payment methods are simulated.
  // Production (see README):
  //   PaymentMethod.upi: RazorpayUpiGateway(FirebaseBackendApi()),
  //   PaymentMethod.googlePlay: a Play Billing gateway (in_app_purchase).
  runApp(DoctorsCalendarApp(
    repository: RemoteDoctorRepository(url: doctorDataUrl, fallback: SampleDoctorRepository()),
    unlocks: UnlockService(gateways: {
      PaymentMethod.upi: SimulatedGateway(PaymentMethod.upi),
      PaymentMethod.googlePlay: SimulatedGateway(PaymentMethod.googlePlay),
    }),
    auth: auth,
    saved: saved,
  ));
}

const brandTeal = Color(0xFF0F766E);

class DoctorsCalendarApp extends StatelessWidget {
  final DoctorRepository repository;
  final UnlockService unlocks;
  final AuthService auth;
  final SavedDoctors saved;

  const DoctorsCalendarApp({
    super.key,
    required this.repository,
    required this.unlocks,
    required this.auth,
    required this.saved,
  });

  @override
  Widget build(BuildContext context) {
    return AppScope(
      repository: repository,
      unlocks: unlocks,
      auth: auth,
      saved: saved,
      child: MaterialApp(
        title: 'Doctors Calendar',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: brandTeal, primary: brandTeal),
          scaffoldBackgroundColor: const Color(0xFFF7F8FA),
          useMaterial3: true,
        ),
        home: const HomeScreen(),
      ),
    );
  }
}
