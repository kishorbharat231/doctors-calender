import '../models.dart';
import 'sample_data.dart';

/// All data access goes through this interface, so the data source
/// (sample, collected JSON, Firestore) can change without touching screens.
abstract class DoctorRepository {
  Future<DataInfo> dataInfo();
  Future<List<String>> areas();
  Future<List<String>> specialties();
  Future<List<Doctor>> search({String query = '', String? area, String? specialty, bool availableToday = false});
  Future<Doctor?> doctor(String id);

  /// Free information: clinic names, areas and weekdays (no timings).
  Future<List<Clinic>> clinicsFor(String doctorId);
  Future<Set<int>> weekdaysAt(String doctorId, String clinicId);

  /// Paid information.
  Future<List<ScheduleSlot>> schedule(String doctorId);
  Future<Clinic?> clinic(String id);
}

/// Repository over in-memory lists. Used for sample data and for the
/// collected data file once it has been downloaded.
class DataSetRepository implements DoctorRepository {
  final List<Doctor> doctors;
  final List<Clinic> clinics;
  final List<ScheduleSlot> schedules;
  final DataInfo info;

  DataSetRepository({required this.doctors, required this.clinics, required this.schedules, required this.info});

  @override
  Future<DataInfo> dataInfo() async => info;

  @override
  Future<List<String>> areas() async => (clinics.map((c) => c.area).toSet().toList()..sort());

  @override
  Future<List<String>> specialties() async => (doctors.map((d) => d.specialty).toSet().toList()..sort());

  @override
  Future<List<Doctor>> search({String query = '', String? area, String? specialty, bool availableToday = false}) async {
    final q = query.trim().toLowerCase();
    final today = DateTime.now().weekday;
    final results = doctors.where((d) {
      final clinicIds = _clinicIdsFor(d.id);
      final clinicNames = clinicIds.map((id) => _clinicById(id)?.name.toLowerCase() ?? '');
      final matchesQuery = q.isEmpty ||
          d.name.toLowerCase().contains(q) ||
          d.specialty.toLowerCase().contains(q) ||
          clinicNames.any((n) => n.contains(q));
      final matchesArea = area == null || clinicIds.any((id) => _clinicById(id)?.area == area);
      final matchesSpecialty = specialty == null || d.specialty == specialty;
      final matchesToday = !availableToday || schedules.any((s) => s.doctorId == d.id && s.weekday == today);
      return matchesQuery && matchesArea && matchesSpecialty && matchesToday;
    }).toList();
    results.sort((a, b) => a.name.compareTo(b.name));
    return results;
  }

  @override
  Future<Doctor?> doctor(String id) async {
    for (final d in doctors) {
      if (d.id == id) return d;
    }
    return null;
  }

  @override
  Future<List<Clinic>> clinicsFor(String doctorId) async =>
      _clinicIdsFor(doctorId).map(_clinicById).whereType<Clinic>().toList();

  @override
  Future<Set<int>> weekdaysAt(String doctorId, String clinicId) async =>
      schedules.where((s) => s.doctorId == doctorId && s.clinicId == clinicId).map((s) => s.weekday).toSet();

  @override
  Future<List<ScheduleSlot>> schedule(String doctorId) async =>
      schedules.where((s) => s.doctorId == doctorId).toList();

  @override
  Future<Clinic?> clinic(String id) async => _clinicById(id);

  List<String> _clinicIdsFor(String doctorId) =>
      schedules.where((s) => s.doctorId == doctorId).map((s) => s.clinicId).toSet().toList();

  Clinic? _clinicById(String id) {
    for (final c in clinics) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Parses the collected data file (data/doctors.json).
  static DataSetRepository? fromJson(Map<String, dynamic> j) {
    final doctors = (j['doctors'] as List? ?? []).map((e) => Doctor.fromJson(Map<String, dynamic>.from(e))).toList();
    if (doctors.isEmpty) return null;
    final clinics = (j['clinics'] as List? ?? []).map((e) => Clinic.fromJson(Map<String, dynamic>.from(e))).toList();
    final schedules =
        (j['schedules'] as List? ?? []).map((e) => ScheduleSlot.fromJson(Map<String, dynamic>.from(e))).toList();
    final generated = j['generatedAt'] as String?;
    return DataSetRepository(
      doctors: doctors,
      clinics: clinics,
      schedules: schedules,
      info: DataInfo(
        isSample: false,
        updatedAt: generated == null ? null : DateTime.tryParse(generated),
        doctorCount: doctors.length,
        sources: (j['sources'] as List? ?? []).map((e) => '$e').toList(),
      ),
    );
  }
}

class SampleDoctorRepository extends DataSetRepository {
  SampleDoctorRepository()
      : super(
          doctors: sampleDoctors,
          clinics: sampleClinics,
          schedules: sampleSchedules,
          info: DataInfo(isSample: true, doctorCount: sampleDoctors.length),
        );
}
