import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models.dart';
import 'doctor_screen.dart';

class ResultsScreen extends StatefulWidget {
  final String initialQuery;
  final String? area;
  final String? specialty;
  final bool initialAvailableToday;

  const ResultsScreen({super.key, this.initialQuery = '', this.area, this.specialty, this.initialAvailableToday = false});

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  late final TextEditingController _controller = TextEditingController(text: widget.initialQuery);
  late bool _availableToday = widget.initialAvailableToday;
  Future<List<Doctor>>? _results;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _results ??= _search();
  }

  Future<List<Doctor>> _search() => AppScope.of(context).repository.search(
        query: _controller.text,
        area: widget.area,
        specialty: widget.specialty,
        availableToday: _availableToday,
      );

  void _refresh() => setState(() => _results = _search());

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = [widget.specialty, widget.area].whereType<String>().join(' · ');
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: widget.initialQuery.isEmpty && widget.specialty == null && widget.area == null && !widget.initialAvailableToday,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _refresh(),
          decoration: const InputDecoration(hintText: 'Search doctors', border: InputBorder.none),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(children: [
              FilterChip(
                label: const Text('Available today'),
                selected: _availableToday,
                onSelected: (v) {
                  _availableToday = v;
                  _refresh();
                },
              ),
              const SizedBox(width: 8),
              if (subtitle.isNotEmpty) Flexible(child: Text(subtitle, overflow: TextOverflow.ellipsis)),
            ]),
          ),
          Expanded(
            child: FutureBuilder<List<Doctor>>(
              future: _results,
              builder: (context, snap) {
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final doctors = snap.data!;
                if (doctors.isEmpty) return const Center(child: Text('No doctors found. Try another name or area.'));
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: doctors.length + 1,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    if (i == 0) {
                      return Text('${doctors.length} doctors found',
                          style: const TextStyle(color: Color(0xFF5B6670), fontSize: 13));
                    }
                    return _DoctorCard(doctor: doctors[i - 1]);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _DoctorCard extends StatelessWidget {
  final Doctor doctor;
  const _DoctorCard({required this.doctor});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final unlocked = scope.unlocks.isUnlocked(doctor.id);
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE3E7EB)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DoctorScreen(doctorId: doctor.id))),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(radius: 24, child: Text(doctor.initials)),
              const SizedBox(width: 12),
              Expanded(
                child: FutureBuilder(
                  future: scope.repository.clinicsFor(doctor.id),
                  builder: (context, snap) {
                    final clinics = snap.data ?? const <Clinic>[];
                    final areas = clinics.map((c) => c.area).toSet().join(', ');
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Flexible(child: Text(doctor.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15))),
                          if (doctor.registrationVerified) ...[
                            const SizedBox(width: 6),
                            const Icon(Icons.verified, size: 16, color: Color(0xFF0F766E)),
                          ],
                        ]),
                        const SizedBox(height: 4),
                        Text('${doctor.specialty} · ${doctor.qualifications}',
                            style: const TextStyle(color: Color(0xFF5B6670), fontSize: 13)),
                        const SizedBox(height: 2),
                        Text('${clinics.length} clinic${clinics.length == 1 ? '' : 's'} · $areas',
                            style: const TextStyle(fontSize: 13)),
                        if (unlocked)
                          const Padding(
                            padding: EdgeInsets.only(top: 4),
                            child: Text('Unlocked', style: TextStyle(color: Color(0xFF0F766E), fontWeight: FontWeight.w600, fontSize: 12)),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
