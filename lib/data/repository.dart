import '../models.dart';
import 'sample_data.dart';

/// All data access goes through this interface, so the sample data
/// can be swapped for Firestore without touching the screens.
abstract class DoctorRepository {
  Future<List<String>> areas();
  Future<List<String>> specialties();
  Future<List<Doctor>> search({String query = '', String? area, String? specialty, bool availableToday = false});
  Future<Doctor?> doctor(String id);

  /// Free information: clinic names, areas and weekdays (no timings).
  Future<List<Clinic>> clinicsFor(String doctorId);
  Future<Set<int>> weekdaysAt(String doctorId, String clinicId);

  /// Paid information. In production this is protected by Firestore
  /// security rules and only returns data for an active unlock.
  Future<List<ScheduleSlot>> schedule(String doctorId);
  Future<Clinic?> clinic(String id);
}

class SampleDoctorRepository implements DoctorRepository {
  @override
  Future<List<String>> areas() async =>
      (sampleClinics.map((c) => c.area).toSet().toList()..sort());

  @override
  Future<List<String>> specialties() async =>
      (sampleDoctors.map((d) => d.specialty).toSet().toList()..sort());

  @override
  Future<List<Doctor>> search({String query = '', String? area, String? specialty, bool availableToday = false}) async {
    final q = query.trim().toLowerCase();
    final today = DateTime.now().weekday;
    return sampleDoctors.where((d) {
      final clinics = _clinicIdsFor(d.id);
      final clinicNames = clinics.map((id) => _clinicById(id)!.name.toLowerCase());
      final matchesQuery = q.isEmpty ||
          d.name.toLowerCase().contains(q) ||
          d.specialty.toLowerCase().contains(q) ||
          clinicNames.any((n) => n.contains(q));
      final matchesArea = area == null || clinics.any((id) => _clinicById(id)!.area == area);
      final matchesSpecialty = specialty == null || d.specialty == specialty;
      final matchesToday = !availableToday ||
          sampleSchedules.any((s) => s.doctorId == d.id && s.weekday == today);
      return matchesQuery && matchesArea && matchesSpecialty && matchesToday;
    }).toList();
  }

  @override
  Future<Doctor?> doctor(String id) async {
    for (final d in sampleDoctors) {
      if (d.id == id) return d;
    }
    return null;
  }

  @override
  Future<List<Clinic>> clinicsFor(String doctorId) async =>
      _clinicIdsFor(doctorId).map((id) => _clinicById(id)!).toList();

  @override
  Future<Set<int>> weekdaysAt(String doctorId, String clinicId) async => sampleSchedules
      .where((s) => s.doctorId == doctorId && s.clinicId == clinicId)
      .map((s) => s.weekday)
      .toSet();

  @override
  Future<List<ScheduleSlot>> schedule(String doctorId) async =>
      sampleSchedules.where((s) => s.doctorId == doctorId).toList();

  @override
  Future<Clinic?> clinic(String id) async => _clinicById(id);

  List<String> _clinicIdsFor(String doctorId) => sampleSchedules
      .where((s) => s.doctorId == doctorId)
      .map((s) => s.clinicId)
      .toSet()
      .toList();

  Clinic? _clinicById(String id) {
    for (final c in sampleClinics) {
      if (c.id == id) return c;
    }
    return null;
  }
}
