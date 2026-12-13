import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models.dart';
import 'doctor_screen.dart';
import 'login_screen.dart';

const _muted = Color(0xFF5B6670);
const _line = Color(0xFFE3E7EB);

/// Saved doctors for the signed-in mobile number, with their weekly timings.
class MyDoctorsScreen extends StatelessWidget {
  const MyDoctorsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final auth = scope.auth;
    return Scaffold(
      appBar: AppBar(
        title: const Text('My doctors'),
        actions: [
          if (auth.isSignedIn)
            PopupMenuButton<String>(
              icon: const Icon(Icons.account_circle_outlined),
              itemBuilder: (_) => [
                PopupMenuItem(enabled: false, child: Text(auth.phone!)),
                const PopupMenuItem(value: 'out', child: Text('Sign out')),
              ],
              onSelected: (v) {
                if (v == 'out') auth.signOut();
              },
            ),
        ],
      ),
      body: !auth.isSignedIn
          ? const _SignInPrompt()
          : scope.saved.ids.isEmpty
              ? const _Empty()
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: scope.saved.ids.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) => _SavedDoctorCard(doctorId: scope.saved.ids[i]),
                ),
    );
  }
}

class _SignInPrompt extends StatelessWidget {
  const _SignInPrompt();

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: primary.withAlpha(26), borderRadius: BorderRadius.circular(20)),
            child: Icon(Icons.bookmark_outline, color: primary, size: 36),
          ),
          const SizedBox(height: 18),
          const Text('Keep your doctors in one place',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          const Text(
            'Sign in with your mobile number. Save the doctors you visit and see their OPD timings here every time.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted, height: 1.4),
          ),
          const SizedBox(height: 22),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(220, 50)),
            icon: const Icon(Icons.phone_iphone),
            label: const Text('Sign in with mobile'),
            onPressed: () => showLoginSheet(context),
          ),
        ]),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'No saved doctors yet.\nOpen a doctor and tap the bookmark icon at the top to save them here.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted, height: 1.5),
          ),
        ),
      );
}

class _SavedDoctorCard extends StatefulWidget {
  final String doctorId;
  const _SavedDoctorCard({required this.doctorId});

  @override
  State<_SavedDoctorCard> createState() => _SavedDoctorCardState();
}

class _SavedDoctorCardState extends State<_SavedDoctorCard> {
  Future<(Doctor?, List<ScheduleSlot>, Map<String, Clinic>)>? _data;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _data ??= _load();
  }

  Future<(Doctor?, List<ScheduleSlot>, Map<String, Clinic>)> _load() async {
    final repo = AppScope.of(context).repository;
    final doctor = await repo.doctor(widget.doctorId);
    final slots = await repo.schedule(widget.doctorId);
    final clinics = <String, Clinic>{};
    for (final id in slots.map((s) => s.clinicId).toSet()) {
      final c = await repo.clinic(id);
      if (c != null) clinics[id] = c;
    }
    return (doctor, slots, clinics);
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final primary = Theme.of(context).colorScheme.primary;
    return FutureBuilder(
      future: _data,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const SizedBox(height: 90, child: Center(child: CircularProgressIndicator()));
        }
        final (doctor, slots, clinics) = snap.data!;
        if (doctor == null) {
          return Card(
            elevation: 0,
            child: ListTile(
              title: const Text('Doctor no longer listed'),
              subtitle: const Text('The hospital website no longer shows this doctor.'),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () => scope.saved.setSaved(widget.doctorId, false),
              ),
            ),
          );
        }
        final showTimes = scope.unlocks.isUnlocked(doctor.id);
        final today = DateTime.now().weekday;
        final inToday = slots.any((s) => s.weekday == today);
        return Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => DoctorScreen(doctorId: doctor.id)),
            ),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: _line)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: primary.withAlpha(26),
                    child: Text(doctor.initials, style: TextStyle(color: primary, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(doctor.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      Text(doctor.specialty, style: const TextStyle(color: _muted, fontSize: 13)),
                    ]),
                  ),
                  if (inToday)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(20)),
                      child: const Text('OPD today', style: TextStyle(fontSize: 11.5, color: Color(0xFF15803D))),
                    ),
                ]),
                const SizedBox(height: 10),
                for (final line in _weekLines(slots, clinics, showTimes))
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(line, style: const TextStyle(fontSize: 13)),
                  ),
                if (!showTimes && slots.any((s) => !isTimeUnknown(s)))
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text('Open to unlock exact times',
                        style: TextStyle(fontSize: 12, color: Color(0xFFB45309))),
                  ),
              ]),
            ),
          ),
        );
      },
    );
  }

  /// "Ruby Hall Clinic, Sassoon Road: Mon, Thu · 9:00 am – 11:00 am"
  List<String> _weekLines(List<ScheduleSlot> slots, Map<String, Clinic> clinics, bool showTimes) {
    final groups = <String, List<int>>{};
    for (final s in slots) {
      final time = !showTimes || isTimeUnknown(s) ? '' : ' · ${formatTime(s.start)} – ${formatTime(s.end)}';
      final key = '${clinics[s.clinicId]?.name ?? 'Clinic'}|$time';
      groups.putIfAbsent(key, () => []).add(s.weekday);
    }
    return [
      for (final e in groups.entries)
        () {
          final parts = e.key.split('|');
          final days = (e.value.toSet().toList()..sort()).map((d) => weekdayNames[d - 1]).join(', ');
          return '${parts[0]}: $days${parts[1]}';
        }(),
    ];
  }
}
