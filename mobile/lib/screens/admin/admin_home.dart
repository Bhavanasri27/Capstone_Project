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

class AdminHome extends StatefulWidget {
  const AdminHome({super.key});

  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final titles = [
      context.tr('nav_overview'),
      context.tr('nav_complaints'),
      context.tr('nav_bookings'),
      context.tr('nav_people'),
    ];
    final pages = <Widget>[
      _OverviewTab(onNavigate: (i) => setState(() => _index = i)),
      const ComplaintsTab(),
      const BookingsTab(),
      const _PeopleTab(),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(titles[_index]), actions: homeActions()),
      body: KeyedSubtree(key: ValueKey(_index), child: pages[_index]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.dashboard_outlined),
              selectedIcon: const Icon(Icons.dashboard),
              label: context.tr('nav_overview')),
          NavigationDestination(
              icon: const Icon(Icons.report_problem_outlined),
              selectedIcon: const Icon(Icons.report_problem),
              label: context.tr('nav_complaints')),
          NavigationDestination(
              icon: const Icon(Icons.event_outlined),
              selectedIcon: const Icon(Icons.event),
              label: context.tr('nav_bookings')),
          NavigationDestination(
              icon: const Icon(Icons.people_outline),
              selectedIcon: const Icon(Icons.people),
              label: context.tr('nav_people')),
        ],
      ),
    );
  }
}

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({required this.onNavigate});
  final void Function(int) onNavigate;

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    return AsyncBody<AdminStats>(
      load: api.adminStats,
      builder: (context, s, refresh) {
        int c(String k) => s.complaintsByStatus[k] ?? 0;
        int b(String k) => s.bookingsByStatus[k] ?? 0;
        return RefreshList(onRefresh: refresh, children: [
          if (s.unassigned > 0)
            AppCard(
              color: const Color(0xFFFFF7ED),
              onTap: () => onNavigate(1),
              child: Row(children: [
                const Icon(Icons.warning_amber_rounded, color: Color(0xFFD97706)),
                const SizedBox(width: 10),
                Expanded(
                    child: Text('${s.unassigned} ${context.tr('unassigned_complaints')}',
                        style: const TextStyle(fontWeight: FontWeight.w700))),
                const Icon(Icons.chevron_right),
              ]),
            ),
          Row(children: [
            Expanded(child: _Stat(Icons.home, s.residents, context.tr('residents'))),
            const SizedBox(width: 12),
            Expanded(child: _Stat(Icons.engineering, s.providers, context.tr('providers'))),
          ]),
          const SizedBox(height: 12),
          SectionTitle('${context.tr('nav_complaints')} (${s.complaintsTotal})'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in const ['open', 'assigned', 'in_progress', 'resolved', 'closed'])
              _Pill(context.tr('status_$k'), c(k), statusColor(k)),
          ]),
          const SizedBox(height: 12),
          SectionTitle('${context.tr('nav_bookings')} (${s.bookingsTotal})'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in const ['pending', 'confirmed', 'in_progress', 'completed', 'rejected', 'cancelled'])
              _Pill(context.tr('status_$k'), b(k), statusColor(k)),
          ]),
        ]);
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.icon, this.value, this.label);
  final IconData icon;
  final int value;
  final String label;
  @override
  Widget build(BuildContext context) => AppCard(
        margin0: true,
        child: Row(children: [
          Icon(icon, color: kBrand, size: 30),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$value', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            Text(label, style: TextStyle(color: Colors.grey.shade700)),
          ]),
        ]),
      );
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, this.count, this.color);
  final String label;
  final int count;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('$count', style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 16)),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: color)),
        ]),
      );
}

class _PeopleTab extends StatefulWidget {
  const _PeopleTab();

  @override
  State<_PeopleTab> createState() => _PeopleTabState();
}

class _PeopleTabState extends State<_PeopleTab> {
  String _role = 'resident';
  int _reload = 0;

  Future<void> _toggle(AppUser u, bool active) async {
    try {
      await context.read<ApiClient>().setUserActive(u.id, active);
      if (mounted) setState(() => _reload++);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    final me = context.watch<AuthState>().user!;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'resident', label: Text(context.tr('residents'))),
            ButtonSegment(value: 'provider', label: Text(context.tr('providers'))),
          ],
          selected: {_role},
          onSelectionChanged: (v) => setState(() => _role = v.first),
        ),
      ),
      Expanded(
        child: AsyncBody<List<AppUser>>(
          key: ValueKey('$_role-$_reload'),
          load: () => api.adminUsers(_role),
          builder: (context, users, refresh) {
            if (users.isEmpty) {
              return RefreshList(onRefresh: refresh, children: [
                const SizedBox(height: 60),
                EmptyView(icon: Icons.people_outline, text: context.tr('no_users')),
              ]);
            }
            return RefreshList(onRefresh: refresh, children: [
              for (final u in users)
                AppCard(
                  child: Row(children: [
                    CircleAvatar(
                      backgroundColor: kBrand.withOpacity(0.1),
                      child: u.role == 'provider' && u.category != null
                          ? Icon(categoryIcon(u.category!), color: kBrand)
                          : Text(u.name.isNotEmpty ? u.name[0].toUpperCase() : '?'),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(u.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                          u.role == 'provider' && u.category != null
                              ? context.tr('cat_${u.category}')
                              : '${context.tr('flat')} ${u.flatNumber ?? '-'}',
                          style: TextStyle(color: Colors.grey.shade700),
                        ),
                        Text(u.phone, style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
                      ]),
                    ),
                    IconButton(
                        onPressed: () => callNumber(context, u.phone), icon: const Icon(Icons.call)),
                    Switch(
                      value: u.isActive,
                      onChanged: u.id == me.id ? null : (v) => _toggle(u, v),
                    ),
                  ]),
                ),
            ]);
          },
        ),
      ),
    ]);
  }
}
