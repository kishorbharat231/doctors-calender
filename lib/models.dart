/// Data model. Mirrors the Firestore collections in the spec:
/// doctors, clinics, schedules, unlocks.
library;

class Doctor {
  final String id;
  final String name;
  final String specialty;
  final String qualifications;
  final bool registrationVerified;

  /// Where this doctor's information was collected from.
  final String? sourceName;
  final String? sourceUrl;

  const Doctor({
    required this.id,
    required this.name,
    required this.specialty,
    required this.qualifications,
    this.registrationVerified = false,
    this.sourceName,
    this.sourceUrl,
  });

  factory Doctor.fromJson(Map<String, dynamic> j) => Doctor(
        id: j['id'] as String,
        name: j['name'] as String,
        specialty: (j['specialty'] as String?) ?? 'General',
        qualifications: (j['qualifications'] as String?) ?? '',
        sourceName: j['sourceName'] as String?,
        sourceUrl: j['sourceUrl'] as String?,
      );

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
  final double? lat;
  final double? lng;

  const Clinic({
    required this.id,
    required this.name,
    required this.area,
    required this.address,
    required this.phone,
    this.lat,
    this.lng,
  });

  factory Clinic.fromJson(Map<String, dynamic> j) => Clinic(
        id: j['id'] as String,
        name: j['name'] as String,
        area: (j['area'] as String?) ?? 'Pune',
        address: (j['address'] as String?) ?? '',
        phone: (j['phone'] as String?) ?? '',
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
      );

  /// Google Maps search link: coordinates when known, else name + address.
  Uri get mapsUri => Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(lat != null && lng != null ? '$lat,$lng' : '$name, $address, Pune')}');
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

  factory ScheduleSlot.fromJson(Map<String, dynamic> j) => ScheduleSlot(
        doctorId: j['doctorId'] as String,
        clinicId: j['clinicId'] as String,
        weekday: j['weekday'] as int,
        start: j['start'] as String,
        end: j['end'] as String,
        lastVerified: DateTime.parse(j['lastVerified'] as String),
      );
}

/// What the app is currently showing.
class DataInfo {
  final bool isSample;
  final DateTime? updatedAt;
  final int doctorCount;
  final List<String> sources;

  const DataInfo({required this.isSample, this.updatedAt, required this.doctorCount, this.sources = const []});
}

class Unlock {
  final String doctorId;
  final DateTime expiresAt;

  const Unlock({required this.doctorId, required this.expiresAt});

  bool get isActive => expiresAt.isAfter(DateTime.now());
  int get daysLeft => expiresAt.difference(DateTime.now()).inDays + 1;
}

const weekdayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// True when the source lists the day but no clock times.
bool isTimeUnknown(ScheduleSlot s) => s.start.isEmpty || s.end.isEmpty;

String formatTime(String hhmm) {
  if (hhmm.isEmpty) return '';
  final parts = hhmm.split(':');
  final h = int.parse(parts[0]);
  final m = parts[1];
  final suffix = h >= 12 ? 'pm' : 'am';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:$m $suffix';
}
