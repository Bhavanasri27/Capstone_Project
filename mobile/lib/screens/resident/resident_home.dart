import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../state/auth_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../shared/bookings_tab.dart';
import '../shared/complaints_tab.dart';
import '../shared/emergency_screen.dart';
import 'chat_tab.dart';
import 'complaint_form_screen.dart';
import 'providers_screen.dart';

class ResidentHome extends StatefulWidget {
  const ResidentHome({super.key});

  @override
  State<ResidentHome> createState() => _ResidentHomeState();
}

class _ResidentHomeState extends State<ResidentHome> {
  int _index = 0;

  void _go(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final titles = [
      context.tr('nav_home'),
      context.tr('nav_assistant'),
      context.tr('nav_complaints'),
      context.tr('nav_bookings'),
    ];
    final pages = <Widget>[
      _DashboardTab(onNavigate: _go),
      const ChatTab(),
      const ComplaintsTab(),
      const BookingsTab(),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(titles[_index]), actions: homeActions()),
      // A new key per tab so lists reload each time the tab is opened.
      body: KeyedSubtree(key: ValueKey(_index), child: pages[_index]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _go,
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home),
              label: context.tr('nav_home')),
          NavigationDestination(
              icon: const Icon(Icons.smart_toy_outlined),
              selectedIcon: const Icon(Icons.smart_toy),
              label: context.tr('nav_assistant')),
          NavigationDestination(
              icon: const Icon(Icons.report_problem_outlined),
              selectedIcon: const Icon(Icons.report_problem),
              label: context.tr('nav_complaints')),
          NavigationDestination(
              icon: const Icon(Icons.event_outlined),
              selectedIcon: const Icon(Icons.event),
              label: context.tr('nav_bookings')),
        ],
      ),
    );
  }
}

class _Summary {
  _Summary(this.complaints, this.bookings);
  final List<Complaint> complaints;
  final List<Booking> bookings;
}

class _DashboardTab extends StatelessWidget {
  const _DashboardTab({required this.onNavigate});
  final void Function(int) onNavigate;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().user!;
    final api = context.read<ApiClient>();
    return AsyncBody<_Summary>(
      load: () async {
        final r = await Future.wait<Object>([api.complaints(), api.bookings()]);
        return _Summary(r[0] as List<Complaint>, r[1] as List<Booking>);
      },
      builder: (context, data, refresh) {
        final activeComplaints = data.complaints.where((c) => c.isActive).length;
        final upcoming = data.bookings
            .where((b) => b.status == 'pending' || b.status == 'confirmed' || b.status == 'in_progress')
            .length;
        return RefreshList(
          onRefresh: refresh,
          children: [
            Text('${context.tr('hello')}, ${user.name.split(' ').first}!',
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            if (user.flatNumber != null)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 12),
                child: Text('${context.tr('flat')} ${user.flatNumber}',
                    style: TextStyle(color: Colors.grey.shade700)),
              ),
            // Emergency banner
            AppCard(
              color: const Color(0xFFFEF2F2),
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const EmergencyScreen())),
              child: Row(children: [
                const CircleAvatar(
                    backgroundColor: kDanger, child: Icon(Icons.emergency, color: Colors.white)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(context.tr('emergency'),
                        style: const TextStyle(fontWeight: FontWeight.w800, color: kDanger)),
                    Text(context.tr('emergency_banner_text'),
                        style: TextStyle(color: Colors.grey.shade800)),
                  ]),
                ),
                const Icon(Icons.chevron_right),
              ]),
            ),
            Row(children: [
              Expanded(
                  child: _StatTile(
                      value: activeComplaints,
                      label: context.tr('active_complaints'),
                      color: const Color(0xFFD97706))),
              const SizedBox(width: 12),
              Expanded(
                  child: _StatTile(
                      value: upcoming,
                      label: context.tr('upcoming_bookings'),
                      color: kBrand)),
            ]),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.25,
              children: [
                _Tile(Icons.smart_toy, context.tr('tile_assistant'), () => onNavigate(1)),
                _Tile(Icons.add_task, context.tr('tile_new_complaint'), () async {
                  await Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const ComplaintFormScreen()));
                  refresh();
                }),
                _Tile(Icons.engineering, context.tr('tile_providers'), () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const ProvidersScreen()))),
                _Tile(Icons.event_available, context.tr('tile_bookings'), () => onNavigate(3)),
                _Tile(Icons.history, context.tr('tile_history'), () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => Scaffold(
                              appBar: AppBar(title: Text(context.tr('complaint_history'))),
                              body: const ComplaintsTab(initialFilter: 'history'),
                            )))),
                _Tile(Icons.local_phone, context.tr('tile_emergency'), () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const EmergencyScreen()))),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.value, required this.label, required this.color});
  final int value;
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => AppCard(
        margin0: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$value', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: color)),
          Text(label, style: TextStyle(color: Colors.grey.shade700)),
        ]),
      );
}

class _Tile extends StatelessWidget {
  const _Tile(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => AppCard(
        margin0: true,
        onTap: onTap,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 34, color: kBrand),
          const SizedBox(height: 8),
          Text(label, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
      );
}
