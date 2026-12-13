import 'package:flutter_test/flutter_test.dart';

import 'package:doctors_calendar/data/repository.dart';
import 'package:doctors_calendar/models.dart';
import 'package:doctors_calendar/main.dart';
import 'package:doctors_calendar/services/payments/payment_gateway.dart';
import 'package:doctors_calendar/services/payments/simulated_gateway.dart';
import 'package:doctors_calendar/services/unlock_service.dart';

UnlockService _service() => UnlockService(gateways: {
      PaymentMethod.upi: SimulatedGateway(PaymentMethod.upi),
      PaymentMethod.googlePlay: SimulatedGateway(PaymentMethod.googlePlay),
    });

void main() {
  testWidgets('Home screen shows search and specialties', (tester) async {
    await tester.pumpWidget(DoctorsCalendarApp(
      repository: SampleDoctorRepository(),
      unlocks: _service(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Find when your doctor\nis in the OPD'), findsOneWidget);
    expect(find.text('Specialties'), findsOneWidget);
  });

  test('Free unlock grants 30 days and is used once', () {
    final s = _service();
    expect(s.useFreeUnlock('d1'), isTrue);
    expect(s.isUnlocked('d1'), isTrue);
    expect(s.unlockFor('d1')!.daysLeft, UnlockService.unlockDays);
    expect(s.useFreeUnlock('d2'), isFalse);
  });

  test('UPI is offered first, alongside Google Play', () {
    expect(_service().availableMethods, [PaymentMethod.upi, PaymentMethod.googlePlay]);
  });

  test('Paying by UPI unlocks the doctor', () async {
    final s = _service();
    final r = await s.buyUnlock('d2', PaymentMethod.upi);
    expect(r.success, isTrue);
    expect(s.isUnlocked('d2'), isTrue);
  });

  test('Search filters by area', () async {
    final repo = SampleDoctorRepository();
    final wakad = await repo.search(area: 'Wakad');
    expect(wakad.map((d) => d.id), ['d3']);
  });

  test('Collected data file is parsed; empty file means sample fallback', () async {
    expect(DataSetRepository.fromJson({'doctors': []}), isNull);
    final repo = DataSetRepository.fromJson({
      'generatedAt': '2026-12-14T00:30:00Z',
      'sources': ['Example Hospital'],
      'doctors': [
        {'id': 'x1', 'name': 'Dr. Test Person', 'specialty': 'ENT', 'sourceName': 'Example Hospital', 'sourceUrl': 'https://example.org/dr'}
      ],
      'clinics': [
        {'id': 'h1', 'name': 'Example Hospital', 'area': 'Baner'}
      ],
      'schedules': [
        {'doctorId': 'x1', 'clinicId': 'h1', 'weekday': 1, 'start': '10:00', 'end': '13:00', 'lastVerified': '2026-12-14T00:30:00Z'}
      ],
    })!;
    final info = await repo.dataInfo();
    expect(info.isSample, isFalse);
    expect(info.doctorCount, 1);
    expect((await repo.search(area: 'Baner')).single.sourceName, 'Example Hospital');
    expect((await repo.clinic('h1'))!.mapsUri.toString(), contains('Example%20Hospital'));
    expect(formatTime('13:00'), '1:00 pm');
  });
}
