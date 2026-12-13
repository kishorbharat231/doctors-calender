import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';

/// Doctors a signed-in user has saved, kept per mobile number.
///
/// Stored on the phone for now. With Firebase, the same list is kept in
/// Firestore under users/{uid}/saved so it follows the user to a new phone.
class SavedDoctors extends ChangeNotifier {
  final AuthService auth;
  List<String> _ids = [];
  String? _loadedFor;

  SavedDoctors(this.auth) {
    auth.addListener(_onAuthChanged);
  }

  List<String> get ids => List.unmodifiable(_ids);
  bool contains(String doctorId) => _ids.contains(doctorId);

  String _key(String phone) => 'saved_doctors_$phone';

  Future<void>? _loading;

  /// Loads the list for whoever is signed in. Calling it again for the
  /// same number returns the load already in progress.
  Future<void> _onAuthChanged() {
    final phone = auth.phone;
    if (phone == _loadedFor && _loading != null) return _loading!;
    _loadedFor = phone;
    if (phone == null) _ids = [];
    return _loading = _read(phone);
  }

  Future<void> _read(String? phone) async {
    var ids = <String>[];
    if (phone != null) {
      final prefs = await SharedPreferences.getInstance();
      ids = List.of(prefs.getStringList(_key(phone)) ?? const <String>[]);
    }
    if (auth.phone != phone) return; // signed in/out again meanwhile
    _ids = ids;
    notifyListeners();
  }

  Future<void> load() => _onAuthChanged();

  /// Saves or removes a doctor. Returns false when nobody is signed in.
  Future<bool> setSaved(String doctorId, bool save) async {
    final phone = auth.phone;
    if (phone == null) return false;
    await _onAuthChanged(); // finish loading this number's list first
    _ids.remove(doctorId);
    if (save) _ids.insert(0, doctorId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key(phone), _ids);
    notifyListeners();
    return true;
  }

  @override
  void dispose() {
    auth.removeListener(_onAuthChanged);
    super.dispose();
  }
}
