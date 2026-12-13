import 'package:flutter/material.dart';

import 'app_scope.dart';
import 'data/remote_repository.dart';
import 'data/repository.dart';
import 'screens/home_screen.dart';
import 'services/payments/payment_gateway.dart';
import 'services/payments/simulated_gateway.dart';
import 'services/unlock_service.dart';

/// Doctor data collected nightly from hospital websites.
final doctorDataUrl =
    Uri.parse('https://raw.githubusercontent.com/kishorbharat231/doctors-calender/main/data/doctors.json');

void main() {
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
  ));
}

const brandTeal = Color(0xFF0F766E);

class DoctorsCalendarApp extends StatelessWidget {
  final DoctorRepository repository;
  final UnlockService unlocks;

  const DoctorsCalendarApp({super.key, required this.repository, required this.unlocks});

  @override
  Widget build(BuildContext context) {
    return AppScope(
      repository: repository,
      unlocks: unlocks,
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
