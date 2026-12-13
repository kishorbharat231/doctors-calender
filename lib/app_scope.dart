import 'package:flutter/widgets.dart';

import 'data/repository.dart';
import 'services/auth_service.dart';
import 'services/saved_doctors.dart';
import 'services/unlock_service.dart';

/// Gives every screen access to data and app state, and rebuilds
/// dependants when sign-in, saved doctors or unlocks change.
class AppScope extends InheritedNotifier<Listenable> {
  final DoctorRepository repository;
  final UnlockService unlocks;
  final AuthService auth;
  final SavedDoctors saved;

  AppScope({
    super.key,
    required this.repository,
    required this.unlocks,
    required this.auth,
    required this.saved,
    required super.child,
  }) : super(notifier: Listenable.merge([unlocks, auth, saved]));

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope not found');
    return scope!;
  }
}
