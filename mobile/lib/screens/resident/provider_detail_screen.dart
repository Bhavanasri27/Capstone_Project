import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../widgets/common.dart';
import 'booking_screen.dart';

/// Full profile of a worker (service provider): experience, languages, hours, track record, free slots.
/// Pops with `true` when the resident booked this worker, so callers can close themselves too.
class ProviderDetailScreen extends StatelessWidget {
  const ProviderDetailScreen({
    super.key,
    required this.providerId,
    this.complaintId,
    this.initialDescription,
  });
  final int providerId;
  final int? complaintId;
  final String? initialDescription;

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('provider_details'))),
      body: AsyncBody<({ServiceProviderInfo info, List<Slot> slots})>(
        load: () async {
          final info = await api.providerDetail(providerId);
          final slots = info.available ? await api.providerSlots(providerId) : <Slot>[];
          return (info: info, slots: slots);
        },
        builder: (context, data, refresh) {
          final p = data.info;
          final ok = p.available;
          final green = const Color(0xFF059669);
          return Column(children: [
            Expanded(
              child: RefreshList(onRefresh: refresh, children: [
                AppCard(
                  child: Column(children: [
                    CategoryAvatar(p.category, size: 72),
                    const SizedBox(height: 12),
                    Text(p.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(context.tr('cat_${p.category}'), style: TextStyle(color: Colors.grey.shade700)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: (ok ? green : Colors.grey).withOpacity(0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        ok ? context.tr('available') : context.tr('unavailable'),
                        style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: ok ? green : Colors.grey.shade700),
                      ),
                    ),
                  ]),
                ),
                Row(children: [
                  Expanded(
                    child: _StatTile(
                      icon: Icons.workspace_premium_outlined,
                      value: p.experienceYears == null
                          ? '-'
                          : '${p.experienceYears} ${context.tr('years_exp')}',
                      label: context.tr('experience'),
                    ),
                  ),
                  Expanded(
                    child: _StatTile(
                      icon: Icons.task_alt,
                      value: '${p.completedJobs}',
                      label: context.tr('completed_jobs'),
                    ),
                  ),
                  Expanded(
                    child: _StatTile(
                      icon: Icons.pending_actions_outlined,
                      value: '${p.activeJobs}',
                      label: context.tr('active_jobs'),
                    ),
                  ),
                ]),
                AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(context.tr('about'),
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 4),
                    Text((p.description ?? '').isEmpty ? context.tr('not_provided') : p.description!),
                    const Divider(height: 24),
                    InfoRow(Icons.translate,
                        '${context.tr('languages_spoken')}: ${_or(context, p.languages)}'),
                    InfoRow(Icons.access_time,
                        '${context.tr('working_hours')}: ${_or(context, p.workingHours)}'),
                    if (p.memberSince != null)
                      InfoRow(Icons.event_outlined,
                          '${context.tr('member_since')}: ${fmtDate(p.memberSince!)}'),
                    InfoRow(Icons.call_outlined, p.phone),
                  ]),
                ),
                SectionTitle(context.tr('upcoming_slots')),
                if (data.slots.isEmpty)
                  EmptyView(icon: Icons.event_busy_outlined, text: context.tr('no_free_slots'))
                else
                  for (final s in data.slots.take(6))
                    AppCard(
                      child: Row(children: [
                        Icon(Icons.event_available, color: green),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Text(fmtSlot(s.start, s.end),
                                style: const TextStyle(fontWeight: FontWeight.w600))),
                      ]),
                    ),
              ]),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                      onPressed: () => callNumber(context, p.phone),
                      icon: const Icon(Icons.call, size: 18),
                      label: Text(context.tr('call')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                      onPressed: ok
                          ? () async {
                              final nav = Navigator.of(context);
                              final booked = await nav.push<bool>(MaterialPageRoute(
                                builder: (_) => BookingScreen(
                                  provider: p,
                                  complaintId: complaintId,
                                  initialDescription: initialDescription,
                                ),
                              ));
                              if (booked == true) {
                                nav.pop(true);
                              } else {
                                refresh();
                              }
                            }
                          : null,
                      child: Text(context.tr('book')),
                    ),
                  ),
                ]),
              ),
            ),
          ]);
        },
      ),
    );
  }

  static String _or(BuildContext c, String? v) =>
      (v == null || v.trim().isEmpty) ? c.tr('not_provided') : v;
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.icon, required this.value, required this.label});
  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => AppCard(
        child: Column(children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 6),
          Text(value,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 2),
          Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade700)),
        ]),
      );
}
