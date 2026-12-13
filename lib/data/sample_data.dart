// SAMPLE DATA ONLY. Names, clinics, phones and timings are placeholders,
// not real Pune doctors. Replace with consented data from clinics.
import '../models.dart';

final _now = DateTime.now();
DateTime _daysAgo(int d) => _now.subtract(Duration(days: d));

const sampleDoctors = <Doctor>[
  Doctor(id: 'd1', name: 'Dr. Asha Sample', specialty: 'Pediatrician', qualifications: 'MD Pediatrics', registrationVerified: true),
  Doctor(id: 'd2', name: 'Dr. Bharat Sample', specialty: 'Pediatrician', qualifications: 'DCH', registrationVerified: true),
  Doctor(id: 'd3', name: 'Dr. Chitra Sample', specialty: 'Gynecologist', qualifications: 'MS OBGY', registrationVerified: true),
  Doctor(id: 'd4', name: 'Dr. Deepak Sample', specialty: 'Orthopedic', qualifications: 'MS Ortho'),
  Doctor(id: 'd5', name: 'Dr. Esha Sample', specialty: 'Dermatologist', qualifications: 'MD DVL', registrationVerified: true),
  Doctor(id: 'd6', name: 'Dr. Farhan Sample', specialty: 'Cardiologist', qualifications: 'DM Cardiology'),
];

const sampleClinics = <Clinic>[
  Clinic(id: 'c1', name: 'Sample Child Clinic', area: 'Kothrud', address: 'Clinic address, Kothrud, Pune', phone: '+910000000001', lat: 18.5074, lng: 73.8077),
  Clinic(id: 'c2', name: 'Sample Hospital', area: 'Karve Nagar', address: 'Hospital address, Karve Nagar, Pune', phone: '+910000000002', lat: 18.4900, lng: 73.8200),
  Clinic(id: 'c3', name: 'Sample Care Clinic', area: 'Baner', address: 'Clinic address, Baner, Pune', phone: '+910000000003', lat: 18.5590, lng: 73.7868),
  Clinic(id: 'c4', name: 'Sample Health Centre', area: 'Aundh', address: 'Clinic address, Aundh, Pune', phone: '+910000000004', lat: 18.5580, lng: 73.8075),
  Clinic(id: 'c5', name: 'Sample Multispeciality', area: 'Wakad', address: 'Hospital address, Wakad, Pune', phone: '+910000000005', lat: 18.5990, lng: 73.7600),
];

final sampleSchedules = <ScheduleSlot>[
  // d1: Kothrud mornings Mon/Wed/Fri, Karve Nagar evenings Tue/Thu, Sat noon
  for (final wd in [1, 3, 5]) ScheduleSlot(doctorId: 'd1', clinicId: 'c1', weekday: wd, start: '10:00', end: '13:00', lastVerified: _daysAgo(4)),
  for (final wd in [2, 4]) ScheduleSlot(doctorId: 'd1', clinicId: 'c2', weekday: wd, start: '17:00', end: '20:00', lastVerified: _daysAgo(2)),
  ScheduleSlot(doctorId: 'd1', clinicId: 'c2', weekday: 6, start: '11:00', end: '14:00', lastVerified: _daysAgo(2)),
  // d2
  for (final wd in [1, 2, 3, 4, 5, 6]) ScheduleSlot(doctorId: 'd2', clinicId: 'c3', weekday: wd, start: '18:00', end: '21:00', lastVerified: _daysAgo(11)),
  for (final wd in [2, 5]) ScheduleSlot(doctorId: 'd2', clinicId: 'c4', weekday: wd, start: '09:30', end: '12:00', lastVerified: _daysAgo(11)),
  // d3
  for (final wd in [1, 3, 6]) ScheduleSlot(doctorId: 'd3', clinicId: 'c5', weekday: wd, start: '10:00', end: '14:00', lastVerified: _daysAgo(6)),
  // d4 (stale on purpose, to show the warning)
  for (final wd in [2, 4]) ScheduleSlot(doctorId: 'd4', clinicId: 'c1', weekday: wd, start: '16:00', end: '19:00', lastVerified: _daysAgo(45)),
  // d5
  for (final wd in [1, 4]) ScheduleSlot(doctorId: 'd5', clinicId: 'c3', weekday: wd, start: '11:00', end: '13:30', lastVerified: _daysAgo(3)),
  // d6
  ScheduleSlot(doctorId: 'd6', clinicId: 'c2', weekday: 3, start: '09:00', end: '12:00', lastVerified: _daysAgo(8)),
];
