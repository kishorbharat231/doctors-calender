import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models.dart';
import 'doctor_screen.dart';
import 'login_screen.dart';
import 'my_doctors_screen.dart';
import 'results_screen.dart';

const _ink = Color(0xFF14202B);
const _muted = Color(0xFF5B6670);
const _line = Color(0xFFE3E7EB);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _tab == 0 ? const _SearchTab() : const MyDoctorsScreen(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.bookmark_outline), selectedIcon: Icon(Icons.bookmark), label: 'My doctors'),
        ],
      ),
    );
  }
}

/// Everything the home screen shows, loaded once.
class _HomeData {
  final DataInfo info;
  final List<String> areas;
  final List<MapEntry<String, int>> specialties; // most doctors first
  final List<Doctor> inToday;
  final List<String> hospitals;

  _HomeData(this.info, this.areas, this.specialties, this.inToday, this.hospitals);
}

class _SearchTab extends StatefulWidget {
  const _SearchTab();

  @override
  State<_SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<_SearchTab> {
  Future<_HomeData>? _data;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _data ??= _load();
  }

  Future<_HomeData> _load() async {
    final repo = AppScope.of(context).repository;
    final info = await repo.dataInfo();
    final areas = await repo.areas();
    final all = await repo.search();
    final counts = <String, int>{};
    for (final d in all) {
      counts[d.specialty] = (counts[d.specialty] ?? 0) + 1;
    }
    final specialties = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final today = await repo.search(availableToday: true);
    final hospitals = all.map((d) => d.sourceName).whereType<String>().toSet().toList()..sort();
    return _HomeData(info, areas, specialties, today.take(12).toList(), hospitals);
  }

  void _open({String query = '', String? area, String? specialty, bool today = false}) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ResultsScreen(initialQuery: query, area: area, specialty: specialty, initialAvailableToday: today),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final top = MediaQuery.of(context).padding.top;
    return FutureBuilder<_HomeData>(
      future: _data,
      builder: (context, snap) {
        final data = snap.data;
        return CustomScrollView(
          slivers: [
            // ---------------------------------------------------- header
            SliverToBoxAdapter(
              child: Container(
                padding: EdgeInsets.fromLTRB(20, top + 16, 20, 24),
                decoration: BoxDecoration(
                  color: primary,
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                        child: Icon(Icons.calendar_month, color: primary, size: 22),
                      ),
                      const SizedBox(width: 10),
                      const Text('Doctors Calendar',
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withAlpha(38),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.location_on_outlined, color: Colors.white, size: 16),
                          SizedBox(width: 4),
                          Text('Pune', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                        ]),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: AppScope.of(context).auth.isSignedIn ? 'Signed in' : 'Sign in',
                        icon: Icon(
                          AppScope.of(context).auth.isSignedIn ? Icons.account_circle : Icons.account_circle_outlined,
                          color: Colors.white,
                        ),
                        onPressed: () {
                          final auth = AppScope.of(context).auth;
                          if (auth.isSignedIn) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Signed in as ${auth.phone}. Manage it in My doctors.')),
                            );
                          } else {
                            showLoginSheet(context);
                          }
                        },
                      ),
                    ]),
                    const SizedBox(height: 22),
                    const Text('Find when your doctor\nis in the OPD',
                        style: TextStyle(color: Colors.white, fontSize: 26, height: 1.2, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text('Timings from hospital websites, in one place',
                        style: TextStyle(color: Colors.white.withAlpha(220), fontSize: 14)),
                    const SizedBox(height: 18),
                    Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      elevation: 2,
                      shadowColor: Colors.black26,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _open(),
                        child: const SizedBox(
                          height: 54,
                          child: Row(children: [
                            SizedBox(width: 14),
                            Icon(Icons.search, color: _muted),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text('Search doctor, specialty or hospital',
                                  style: TextStyle(color: _muted, fontSize: 15), overflow: TextOverflow.ellipsis),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (data == null)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())),
              )
            else ...[
              // ------------------------------------------------ trust strip
              SliverToBoxAdapter(child: _TrustStrip(info: data.info, hospitals: data.hospitals)),

              // ------------------------------------------------ quick actions
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Row(children: [
                    Expanded(
                      child: _QuickAction(
                        icon: Icons.today,
                        title: 'In OPD today',
                        subtitle: '${data.inToday.length >= 12 ? '12+' : data.inToday.length} doctors',
                        onTap: () => _open(today: true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickAction(
                        icon: Icons.local_hospital_outlined,
                        title: 'By hospital',
                        subtitle: data.hospitals.isEmpty ? 'All hospitals' : data.hospitals.first,
                        onTap: () => _open(query: data.hospitals.isEmpty ? '' : data.hospitals.first),
                      ),
                    ),
                  ]),
                ),
              ),

              // ------------------------------------------------ specialties
              _SectionTitle(
                title: 'Specialties',
                action: data.specialties.length > 8 ? 'See all' : null,
                onAction: () => _showAllSpecialties(data.specialties),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverGrid.count(
                  crossAxisCount: 4,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.78,
                  children: [
                    for (final s in data.specialties.take(8))
                      _SpecialtyTile(name: s.key, count: s.value, onTap: () => _open(specialty: s.key)),
                  ],
                ),
              ),

              // ------------------------------------------------ in OPD today
              if (data.inToday.isNotEmpty) ...[
                _SectionTitle(title: 'In OPD today', action: 'See all', onAction: () => _open(today: true)),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 150,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      scrollDirection: Axis.horizontal,
                      itemCount: data.inToday.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (context, i) => _DoctorChipCard(doctor: data.inToday[i]),
                    ),
                  ),
                ),
              ],

              // ------------------------------------------------ areas
              if (data.areas.isNotEmpty) ...[
                const _SectionTitle(title: 'Browse by area'),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final a in data.areas)
                        ActionChip(
                          avatar: const Icon(Icons.location_on_outlined, size: 16),
                          label: Text(a),
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: _line),
                          onPressed: () => _open(area: a),
                        ),
                    ]),
                  ),
                ),
              ],

              // ------------------------------------------------ footer
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, 28, 20, 24),
                  child: Text(
                    'Timings are taken from each hospital\'s website and may change. '
                    'Call the hospital before you go. In an emergency dial 108.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: _muted, height: 1.4),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  void _showAllSpecialties(List<MapEntry<String, int>> all) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        builder: (context, controller) => ListView(
          controller: controller,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('All specialties', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            for (final s in all)
              ListTile(
                leading: Icon(specialtyIcon(s.key), color: Theme.of(context).colorScheme.primary),
                title: Text(s.key),
                trailing: Text('${s.value}', style: const TextStyle(color: _muted)),
                onTap: () {
                  Navigator.of(sheet).pop();
                  _open(specialty: s.key);
                },
              ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ pieces

IconData specialtyIcon(String name) {
  final n = name.toLowerCase();
  if (n.contains('cardi') || n.contains('heart')) return Icons.favorite_outline;
  if (n.contains('ortho') || n.contains('joint') || n.contains('spine')) return Icons.accessibility_new;
  if (n.contains('gyn') || n.contains('obstet')) return Icons.pregnant_woman;
  if (n.contains('pediat') || n.contains('paediat') || n.contains('child') || n.contains('neonat')) return Icons.child_care;
  if (n.contains('derma') || n.contains('skin')) return Icons.face_retouching_natural;
  if (n.contains('ophthal') || n.contains('eye')) return Icons.visibility_outlined;
  if (n.contains('neuro') || n.contains('psych')) return Icons.psychology_outlined;
  if (n == 'ent' || n.contains('ear, nose') || n.contains('otolaryn')) return Icons.hearing;
  if (n.contains('dent')) return Icons.mood;
  if (n.contains('onco') || n.contains('cancer')) return Icons.healing;
  if (n.contains('gastro') || n.contains('liver') || n.contains('hepat')) return Icons.restaurant_outlined;
  if (n.contains('uro') || n.contains('nephro') || n.contains('kidney')) return Icons.water_drop_outlined;
  if (n.contains('pulmo') || n.contains('chest') || n.contains('respir')) return Icons.air;
  if (n.contains('surg')) return Icons.content_cut;
  return Icons.medical_services_outlined;
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;

  const _SectionTitle({required this.title, this.action, this.onAction});

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 12, 10),
        child: Row(children: [
          Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: _ink)),
          const Spacer(),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ]),
      ),
    );
  }
}

class _TrustStrip extends StatelessWidget {
  final DataInfo info;
  final List<String> hospitals;

  const _TrustStrip({required this.info, required this.hospitals});

  @override
  Widget build(BuildContext context) {
    final sample = info.isSample;
    final updated = info.updatedAt?.toLocal();
    final when = updated == null
        ? ''
        : (DateTime.now().difference(updated).inHours < 24
            ? 'Updated today'
            : 'Updated ${updated.day}/${updated.month}/${updated.year}');
    final text = sample
        ? 'Showing sample doctors. Live hospital data is not available right now.'
        : '${info.doctorCount} doctors · ${hospitals.isEmpty ? 'hospital websites' : hospitals.join(', ')}'
            '${when.isEmpty ? '' : ' · $when'}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: sample ? const Color(0xFFFFF4E5) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: sample ? const Color(0xFFF5C98B) : _line),
        ),
        child: Row(children: [
          Icon(sample ? Icons.info_outline : Icons.verified,
              size: 20, color: sample ? const Color(0xFFB45309) : Theme.of(context).colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13, color: _ink))),
        ]),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _QuickAction({required this.icon, required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _line),
          ),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: primary.withAlpha(26), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: primary),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: _ink)),
                const SizedBox(height: 2),
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: _muted)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _SpecialtyTile extends StatelessWidget {
  final String name;
  final int count;
  final VoidCallback onTap;

  const _SpecialtyTile({required this.name, required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Column(children: [
        Container(
          width: 58,
          height: 58,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _line),
          ),
          child: Icon(specialtyIcon(name), color: primary, size: 28),
        ),
        const SizedBox(height: 6),
        Text(name,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5, height: 1.2, color: _ink)),
      ]),
    );
  }
}

class _DoctorChipCard extends StatelessWidget {
  final Doctor doctor;
  const _DoctorChipCard({required this.doctor});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: 150,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => DoctorScreen(doctorId: doctor.id)),
          ),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: _line)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: primary.withAlpha(26),
                child: Text(doctor.initials,
                    style: TextStyle(color: primary, fontWeight: FontWeight.w700, fontSize: 14)),
              ),
              const SizedBox(height: 8),
              Text(doctor.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: _ink, height: 1.2)),
              const SizedBox(height: 2),
              Text(doctor.specialty,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: _muted)),
              const Spacer(),
              Row(children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(color: Color(0xFF16A34A), shape: BoxShape.circle),
                ),
                const SizedBox(width: 5),
                const Text('OPD today', style: TextStyle(fontSize: 11, color: Color(0xFF15803D))),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
