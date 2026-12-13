import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_scope.dart';
import '../models.dart';
import '../services/payments/payment_gateway.dart';
import '../services/unlock_service.dart';
import 'login_screen.dart';

class DoctorScreen extends StatelessWidget {
  final String doctorId;
  const DoctorScreen({super.key, required this.doctorId});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final unlocked = scope.unlocks.isUnlocked(doctorId);
    final saved = scope.saved.contains(doctorId);
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (unlocked)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Chip(label: Text('Unlocked · ${scope.unlocks.unlockFor(doctorId)!.daysLeft} days')),
            ),
          IconButton(
            tooltip: saved ? 'Remove from My doctors' : 'Save to My doctors',
            icon: Icon(saved ? Icons.bookmark : Icons.bookmark_outline),
            onPressed: () async {
              final ok = await showLoginSheet(context, reason: 'Sign in to save this doctor and find their timings quickly next time.');
              if (!ok || !context.mounted) return;
              await scope.saved.setSaved(doctorId, !saved);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(scope.saved.contains(doctorId) ? 'Saved to My doctors' : 'Removed from My doctors'),
              ));
            },
          ),
        ],
      ),
      body: FutureBuilder<Doctor?>(
        future: scope.repository.doctor(doctorId),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final doctor = snap.data;
          if (doctor == null) return const Center(child: Text('Doctor not found'));
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _Header(doctor: doctor),
              const SizedBox(height: 20),
              unlocked ? _UnlockedSchedule(doctorId: doctorId) : _LockedClinics(doctor: doctor),
              const SizedBox(height: 16),
              const Text(
                'Timings come from the clinic and can change. Call before you go. In an emergency dial 108.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Color(0xFF5B6670)),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final Doctor doctor;
  const _Header({required this.doctor});

  @override
  Widget build(BuildContext context) => Row(children: [
        CircleAvatar(radius: 32, child: Text(doctor.initials, style: const TextStyle(fontSize: 22))),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(doctor.name, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
            Text('${doctor.specialty} · ${doctor.qualifications}', style: const TextStyle(color: Color(0xFF5B6670))),
            if (doctor.registrationVerified)
              const Text('Registration verified',
                  style: TextStyle(color: Color(0xFF0F766E), fontWeight: FontWeight.w600, fontSize: 12)),
            if (doctor.sourceName != null)
              InkWell(
                onTap: doctor.sourceUrl == null
                    ? null
                    : () => launchUrl(Uri.parse(doctor.sourceUrl!), mode: LaunchMode.externalApplication),
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Source: ${doctor.sourceName}',
                      style: const TextStyle(fontSize: 12, decoration: TextDecoration.underline)),
                ),
              ),
          ]),
        ),
      ]);
}

/// Free view: clinic names, areas and weekdays. Timings hidden.
class _LockedClinics extends StatelessWidget {
  final Doctor doctor;
  const _LockedClinics({required this.doctor});

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).repository;
    return FutureBuilder<List<Clinic>>(
      future: repo.clinicsFor(doctor.id),
      builder: (context, snap) {
        final clinics = snap.data ?? const <Clinic>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final c in clinics)
              Card(
                elevation: 0,
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${c.name}, ${c.area}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    FutureBuilder<Set<int>>(
                      future: repo.weekdaysAt(doctor.id, c.id),
                      builder: (context, s) {
                        final days = (s.data ?? <int>{}).toList()..sort();
                        return Text(days.map((d) => weekdayNames[d - 1]).join(' · '),
                            style: const TextStyle(color: Color(0xFF5B6670)));
                      },
                    ),
                    const SizedBox(height: 6),
                    const Row(children: [
                      Icon(Icons.lock, size: 14, color: Color(0xFF5B6670)),
                      SizedBox(width: 6),
                      Text('Timings and phone locked', style: TextStyle(fontSize: 12, color: Color(0xFF5B6670))),
                    ]),
                  ]),
                ),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              icon: const Icon(Icons.lock_open),
              label: const Text('Unlock schedule for ${UnlockService.priceLabel}'),
              onPressed: () => showUnlockSheet(context, doctor),
            ),
          ],
        );
      },
    );
  }
}

Future<void> showUnlockSheet(BuildContext context, Doctor doctor) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => SingleChildScrollView(child: _UnlockSheet(doctor: doctor)),
  );
}

class _UnlockSheet extends StatefulWidget {
  final Doctor doctor;
  const _UnlockSheet({required this.doctor});

  @override
  State<_UnlockSheet> createState() => _UnlockSheetState();
}

class _UnlockSheetState extends State<_UnlockSheet> {
  bool _busy = false;
  PaymentMethod? _method;

  Future<void> _buy() async {
    final unlocks = AppScope.of(context).unlocks;
    final method = _method ?? unlocks.availableMethods.first;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final result = await unlocks.buyUnlock(widget.doctor.id, method);
    if (!mounted) return;
    if (result.success) {
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text('Unlocked. Paid via ${method.title}.')));
    } else {
      setState(() => _busy = false);
      messenger.showSnackBar(SnackBar(content: Text(result.message ?? 'Payment did not go through')));
    }
  }

  void _useFree() {
    AppScope.of(context).unlocks.useFreeUnlock(widget.doctor.id);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final unlocks = AppScope.of(context).unlocks;
    final free = unlocks.freeUnlocksLeft;
    final methods = unlocks.availableMethods;
    final selected = _method ?? (methods.isEmpty ? null : methods.first);
    const benefits = [
      'Exact OPD timings at all clinics',
      'Clinic phone numbers and directions',
      'Alerts if the doctor is on leave',
      'Valid for ${UnlockService.unlockDays} days',
    ];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text("Unlock ${widget.doctor.name}'s schedule",
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            for (final b in benefits)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  const Icon(Icons.check, size: 18, color: Color(0xFF0F766E)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(b)),
                ]),
              ),
            const SizedBox(height: 16),
            Text('Pay with', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            for (final m in methods)
              _MethodTile(
                method: m,
                selected: m == selected,
                onTap: _busy ? null : () => setState(() => _method = m),
              ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: _busy || selected == null ? null : _buy,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text('Pay ${UnlockService.priceLabel} with ${selected?.title ?? ''}'),
            ),
            if (free > 0) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                onPressed: _busy ? null : _useFree,
                child: Text('Use free unlock ($free left)'),
              ),
            ],
            const SizedBox(height: 8),
            const Text('One-time payment. No subscription.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _MethodTile extends StatelessWidget {
  final PaymentMethod method;
  final bool selected;
  final VoidCallback? onTap;

  const _MethodTile({required this.method, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: selected ? primary.withAlpha(20) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: selected ? primary : const Color(0xFFD5DAE0), width: selected ? 2 : 1),
        ),
        child: ListTile(
          onTap: onTap,
          leading: Icon(method == PaymentMethod.upi ? Icons.qr_code_2 : Icons.shop, color: primary),
          title: Text(method.title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(method.subtitle),
          trailing: Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off, color: selected ? primary : null),
        ),
      ),
    );
  }
}

/// Paid view: day picker for the next 7 days, sessions per clinic.
class _UnlockedSchedule extends StatefulWidget {
  final String doctorId;
  const _UnlockedSchedule({required this.doctorId});

  @override
  State<_UnlockedSchedule> createState() => _UnlockedScheduleState();
}

class _UnlockedScheduleState extends State<_UnlockedSchedule> {
  int _offset = 0; // days from today
  Future<(List<ScheduleSlot>, Map<String, Clinic>)>? _data;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _data ??= _load();
  }

  Future<(List<ScheduleSlot>, Map<String, Clinic>)> _load() async {
    final repo = AppScope.of(context).repository;
    final slots = await repo.schedule(widget.doctorId);
    final clinics = <String, Clinic>{};
    for (final id in slots.map((s) => s.clinicId).toSet()) {
      final c = await repo.clinic(id);
      if (c != null) clinics[id] = c;
    }
    return (slots, clinics);
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final days = List.generate(7, (i) => today.add(Duration(days: i)));
    final selected = days[_offset];
    return FutureBuilder(
      future: _data,
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final (slots, clinics) = snap.data!;
        final daySlots = slots.where((s) => s.weekday == selected.weekday).toList()
          ..sort((a, b) => a.start.compareTo(b.start));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: _DayButton(
                      date: days[i],
                      selected: i == _offset,
                      hasOpd: slots.any((s) => s.weekday == days[i].weekday),
                      onTap: () => setState(() => _offset = i),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 16),
            if (daySlots.isEmpty)
              const Card(
                elevation: 0,
                child: Padding(padding: EdgeInsets.all(20), child: Center(child: Text('No OPD on this day'))),
              ),
            for (final s in daySlots) _SlotCard(slot: s, clinic: clinics[s.clinicId]!),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.flag_outlined),
              label: const Text('Report wrong timing'),
              onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Thanks. We will check with the clinic.')),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DayButton extends StatelessWidget {
  final DateTime date;
  final bool selected;
  final bool hasOpd;
  final VoidCallback onTap;

  const _DayButton({required this.date, required this.selected, required this.hasOpd, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final fg = selected ? Colors.white : (hasOpd ? Colors.black87 : Colors.black38);
    return Material(
      color: selected ? primary : Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(
          height: 56,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(weekdayNames[date.weekday - 1], style: TextStyle(fontSize: 11, color: fg)),
            Text('${date.day}', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: fg)),
          ]),
        ),
      ),
    );
  }
}

class _SlotCard extends StatelessWidget {
  final ScheduleSlot slot;
  final Clinic clinic;
  const _SlotCard({required this.slot, required this.clinic});

  @override
  Widget build(BuildContext context) {
    final verifiedDays = DateTime.now().difference(slot.lastVerified).inDays;
    return Card(
      elevation: 0,
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('${clinic.name}, ${clinic.area}', style: const TextStyle(fontWeight: FontWeight.w600))),
            Text(isTimeUnknown(slot) ? 'Time not published' : '${formatTime(slot.start)} – ${formatTime(slot.end)}',
                style: TextStyle(fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary)),
          ]),
          const SizedBox(height: 4),
          Text(clinic.address, style: const TextStyle(fontSize: 13, color: Color(0xFF5B6670))),
          if (isTimeUnknown(slot))
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text('The hospital lists this day but not the time. Call to confirm.',
                  style: TextStyle(fontSize: 12, color: Color(0xFFB45309))),
            ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                icon: const Icon(Icons.call),
                label: const Text('Call clinic'),
                onPressed: clinic.phone.isEmpty ? null : () => launchUrl(Uri(scheme: 'tel', path: clinic.phone)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.directions),
                label: const Text('Directions'),
                onPressed: () => launchUrl(clinic.mapsUri, mode: LaunchMode.externalApplication),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Text(
            slot.isStale
                ? 'Not verified for $verifiedDays days. Please confirm with the clinic.'
                : (verifiedDays == 0 ? 'Checked today on the hospital website' : 'Checked $verifiedDays day${verifiedDays == 1 ? '' : 's'} ago'),
            style: TextStyle(fontSize: 12, color: slot.isStale ? const Color(0xFFB45309) : const Color(0xFF5B6670)),
          ),
        ]),
      ),
    );
  }
}
