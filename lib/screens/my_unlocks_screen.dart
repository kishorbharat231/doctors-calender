import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models.dart';
import 'doctor_screen.dart';

class MyUnlocksScreen extends StatelessWidget {
  const MyUnlocksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final unlocks = scope.unlocks.activeUnlocks;
    return Scaffold(
      appBar: AppBar(title: const Text('My unlocks')),
      body: unlocks.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text('Doctors you unlock appear here for 30 days.', textAlign: TextAlign.center),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: unlocks.length,
              itemBuilder: (context, i) {
                final u = unlocks[i];
                return FutureBuilder<Doctor?>(
                  future: scope.repository.doctor(u.doctorId),
                  builder: (context, snap) {
                    final d = snap.data;
                    if (d == null) return const SizedBox.shrink();
                    return Card(
                      elevation: 0,
                      color: Colors.white,
                      child: ListTile(
                        leading: CircleAvatar(child: Text(d.initials)),
                        title: Text(d.name),
                        subtitle: Text('${d.specialty} · ${u.daysLeft} days left'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => DoctorScreen(doctorId: d.id)),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}
