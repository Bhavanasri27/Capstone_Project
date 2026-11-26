import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../l10n/strings.dart';
import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../widgets/common.dart';
import 'booking_screen.dart';
import 'provider_detail_screen.dart';

class ProvidersScreen extends StatefulWidget {
  const ProvidersScreen({super.key, this.category, this.complaintId, this.description});
  final String? category;
  final int? complaintId;
  final String? description;

  @override
  State<ProvidersScreen> createState() => _ProvidersScreenState();
}

class _ProvidersScreenState extends State<ProvidersScreen> {
  String? _category;

  @override
  void initState() {
    super.initState();
    _category = widget.category;
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('service_providers'))),
      body: Column(children: [
        SizedBox(
          height: 56,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(context.tr('all')),
                  selected: _category == null,
                  onSelected: (_) => setState(() => _category = null),
                ),
              ),
              for (final c in AppConfig.categories)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    avatar: Icon(categoryIcon(c), size: 16),
                    label: Text(context.tr('cat_$c')),
                    selected: _category == c,
                    onSelected: (_) => setState(() => _category = c),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: AsyncBody<List<ServiceProviderInfo>>(
            key: ValueKey(_category),
            load: () => api.providers(category: _category),
            builder: (context, list, refresh) {
              if (list.isEmpty) {
                return RefreshList(onRefresh: refresh, children: [
                  const SizedBox(height: 60),
                  EmptyView(icon: Icons.engineering_outlined, text: context.tr('no_providers')),
                ]);
              }
              return RefreshList(
                onRefresh: refresh,
                children: [
                  for (final p in list)
                    _ProviderCard(
                      provider: p,
                      onOpen: () async {
                        final booked = await Navigator.of(context).push<bool>(MaterialPageRoute(
                          builder: (_) => ProviderDetailScreen(
                            providerId: p.id,
                            complaintId: widget.complaintId,
                            initialDescription: widget.description,
                          ),
                        ));
                        if (!context.mounted) return;
                        if (booked == true) {
                          Navigator.of(context).pop(true);
                        } else {
                          refresh();
                        }
                      },
                      onBook: () async {
                        final booked = await Navigator.of(context).push<bool>(MaterialPageRoute(
                          builder: (_) => BookingScreen(
                            provider: p,
                            complaintId: widget.complaintId,
                            initialDescription: widget.description,
                          ),
                        ));
                        if (booked == true) {
                          if (!context.mounted) return;
                          Navigator.of(context).pop(true);
                        } else {
                          refresh();
                        }
                      },
                    ),
                ],
              );
            },
          ),
        ),
      ]),
    );
  }
}

class _ProviderCard extends StatelessWidget {
  const _ProviderCard({required this.provider, required this.onBook, required this.onOpen});
  final ServiceProviderInfo provider;
  final VoidCallback onBook;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = provider;
    final ok = p.available;
    return AppCard(
      onTap: onOpen,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CategoryAvatar(p.category),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              Text(context.tr('cat_${p.category}'), style: TextStyle(color: Colors.grey.shade700)),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: (ok ? const Color(0xFF059669) : Colors.grey).withOpacity(0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              ok ? context.tr('available') : context.tr('unavailable'),
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: ok ? const Color(0xFF059669) : Colors.grey.shade700),
            ),
          ),
        ]),
        if (p.description != null && p.description!.isNotEmpty) InfoRow(Icons.info_outline, p.description!),
        if (p.experienceYears != null)
          InfoRow(Icons.workspace_premium_outlined,
              '${context.tr('experience')}: ${p.experienceYears} ${context.tr('years_exp')}'),
        if (p.languages != null && p.languages!.isNotEmpty)
          InfoRow(Icons.translate, p.languages!),
        if (p.workingHours != null && p.workingHours!.isNotEmpty)
          InfoRow(Icons.access_time, p.workingHours!),
        if (p.completedJobs > 0)
          InfoRow(Icons.task_alt, '${context.tr('completed_jobs')}: ${p.completedJobs}'),
        InfoRow(Icons.call_outlined, p.phone),
        if (ok && p.nextSlot != null)
          InfoRow(Icons.schedule, '${context.tr('next_slot')}: ${fmtDateTime(p.nextSlot!)} (${p.freeSlots} ${context.tr('slots')})'),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => callNumber(context, p.phone),
              icon: const Icon(Icons.call, size: 18),
              label: Text(context.tr('call')),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: ok ? onBook : null,
              child: Text(context.tr('book')),
            ),
          ),
        ]),
      ]),
    );
  }
}
