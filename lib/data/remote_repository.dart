import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models.dart';
import 'repository.dart';

/// Reads the doctor list collected from hospital websites
/// (data/doctors.json, refreshed nightly by GitHub Actions).
/// Falls back to [fallback] if the file can't be loaded or is empty.
class RemoteDoctorRepository implements DoctorRepository {
  final Uri url;
  final DoctorRepository fallback;
  late final Future<DoctorRepository> _ready = _load();

  RemoteDoctorRepository({required this.url, required this.fallback});

  Future<DoctorRepository> _load() async {
    try {
      final res = await http.get(url).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final data = DataSetRepository.fromJson(jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
        if (data != null) return data;
      }
    } catch (_) {
      // Offline or bad file: fall through to sample data.
    }
    return fallback;
  }

  @override
  Future<DataInfo> dataInfo() async => (await _ready).dataInfo();
  @override
  Future<List<String>> areas() async => (await _ready).areas();
  @override
  Future<List<String>> specialties() async => (await _ready).specialties();
  @override
  Future<List<Doctor>> search({String query = '', String? area, String? specialty, bool availableToday = false}) async =>
      (await _ready).search(query: query, area: area, specialty: specialty, availableToday: availableToday);
  @override
  Future<Doctor?> doctor(String id) async => (await _ready).doctor(id);
  @override
  Future<List<Clinic>> clinicsFor(String doctorId) async => (await _ready).clinicsFor(doctorId);
  @override
  Future<Set<int>> weekdaysAt(String doctorId, String clinicId) async => (await _ready).weekdaysAt(doctorId, clinicId);
  @override
  Future<List<ScheduleSlot>> schedule(String doctorId) async => (await _ready).schedule(doctorId);
  @override
  Future<Clinic?> clinic(String id) async => (await _ready).clinic(id);
}
