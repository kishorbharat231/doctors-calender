/// Data model. Mirrors the Firestore collections in the spec:
/// doctors, clinics, schedules, unlocks.
library;

class Doctor {
  final String id;
  final String name;
  final String specialty;
  final String qualifications;
  final bool registrationVerified;

  const Doctor({
    required this.id,
    required this.name,
    required this.specialty,
    required this.qualifications,
    this.registrationVerified = false,
  });

  String get initials {
    final parts = name.replaceFirst('Dr. ', '').split(' ');
    return parts.where((p) => p.isNotEmpty).take(2).map((p) => p[0]).join();
  }
}

class Clinic {
  final String id;
  final String name;
  final String area;
  final String address;
  final String phone;
  final double lat;
  final double lng;

  const Clinic({
    required this.id,
    required this.name,
    required this.area,
    required this.address,
    required this.phone,
    required this.lat,
    required this.lng,
  });
}

/// One OPD session: a doctor at a clinic on a weekday.
/// [weekday] follows DateTime: 1 = Monday ... 7 = Sunday.
class ScheduleSlot {
  final String doctorId;
  final String clinicId;
  final int weekday;
  final String start; // "10:00"
  final String end; // "13:00"
  final DateTime lastVerified;

  const ScheduleSlot({
    required this.doctorId,
    required this.clinicId,
    required this.weekday,
    required this.start,
    required this.end,
    required this.lastVerified,
  });

  bool get isStale => DateTime.now().difference(lastVerified).inDays > 30;
}

class Unlock {
  final String doctorId;
  final DateTime expiresAt;

  const Unlock({required this.doctorId, required this.expiresAt});

  bool get isActive => expiresAt.isAfter(DateTime.now());
  int get daysLeft => expiresAt.difference(DateTime.now()).inDays + 1;
}

const weekdayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String formatTime(String hhmm) {
  final parts = hhmm.split(':');
  final h = int.parse(parts[0]);
  final m = parts[1];
  final suffix = h >= 12 ? 'pm' : 'am';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:$m $suffix';
}
