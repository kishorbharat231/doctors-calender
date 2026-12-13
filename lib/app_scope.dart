import 'package:flutter/widgets.dart';

import 'data/repository.dart';
import 'services/unlock_service.dart';

/// Gives every screen access to the repository and unlock state,
/// and rebuilds dependants when an unlock changes.
class AppScope extends InheritedNotifier<UnlockService> {
  final DoctorRepository repository;

  const AppScope({
    super.key,
    required this.repository,
    required UnlockService unlocks,
    required super.child,
  }) : super(notifier: unlocks);

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope not found');
    return scope!;
  }

  UnlockService get unlocks => notifier!;
}
