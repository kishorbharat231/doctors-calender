import 'package:flutter/material.dart';

import '../app_scope.dart';
import 'my_unlocks_screen.dart';
import 'results_screen.dart';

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
      body: _tab == 0 ? const _SearchTab() : const MyUnlocksScreen(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.search), label: 'Search'),
          NavigationDestination(icon: Icon(Icons.lock_open), label: 'My unlocks'),
        ],
      ),
    );
  }
}

class _SearchTab extends StatefulWidget {
  const _SearchTab();

  @override
  State<_SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<_SearchTab> {
  final _controller = TextEditingController();
  String? _area;
  late Future<(List<String>, List<String>)> _filters;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final repo = AppScope.of(context).repository;
    _filters = Future.wait([repo.areas(), repo.specialties()]).then((r) => (r[0], r[1]));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _openResults({String query = '', String? specialty}) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ResultsScreen(initialQuery: query, area: _area, specialty: specialty),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            color: theme.colorScheme.primary,
            padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 20, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Text('Doctors Calendar',
                      style: theme.textTheme.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
                  const Spacer(),
                  const Chip(label: Text('Pune')),
                ]),
                const SizedBox(height: 12),
                Text('When is your doctor in the clinic?',
                    style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w600)),
                const SizedBox(height: 16),
                TextField(
                  controller: _controller,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (q) => _openResults(query: q),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.white,
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Doctor name, specialty or clinic',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
              ],
            ),
          ),
          const _DataStatus(),
          FutureBuilder(
            future: _filters,
            builder: (context, snap) {
              if (!snap.hasData) {
                return const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
              }
              final (areas, specialties) = snap.data!;
              return Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _SectionLabel('Area'),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      ChoiceChip(label: const Text('All Pune'), selected: _area == null, onSelected: (_) => setState(() => _area = null)),
                      for (final a in areas)
                        ChoiceChip(label: Text(a), selected: _area == a, onSelected: (_) => setState(() => _area = a)),
                    ]),
                    const SizedBox(height: 24),
                    const _SectionLabel('Specialty'),
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 3.2,
                      children: [
                        for (final s in specialties)
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () => _openResults(specialty: s),
                            child: Text(s),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text.toUpperCase(),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(color: const Color(0xFF5B6670), letterSpacing: 0.6)),
      );
}

class _DataStatus extends StatelessWidget {
  const _DataStatus();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: AppScope.of(context).repository.dataInfo(),
      builder: (context, snap) {
        final info = snap.data;
        if (info == null) return const SizedBox.shrink();
        final text = info.isSample
            ? 'Showing sample doctors. Live hospital data is not available yet.'
            : '${info.doctorCount} doctors from ${info.sources.isEmpty ? 'hospital websites' : info.sources.join(', ')}'
                '${info.updatedAt == null ? '' : ' \u00b7 updated ${info.updatedAt!.day}/${info.updatedAt!.month}/${info.updatedAt!.year}'}';
        return Container(
          width: double.infinity,
          color: info.isSample ? const Color(0xFFFFF4E5) : const Color(0xFFE6F2F1),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: Text(text, style: const TextStyle(fontSize: 12.5)),
        );
      },
    );
  }
}
