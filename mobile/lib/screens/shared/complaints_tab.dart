import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../state/auth_state.dart';
import '../../widgets/common.dart';
import '../resident/complaint_form_screen.dart';
import 'complaint_detail_screen.dart';

/// Complaint list used by residents (own complaints), providers (assigned jobs)
/// and the admin (all complaints). [initialFilter]: all | active | history.
class ComplaintsTab extends StatefulWidget {
  const ComplaintsTab({super.key, this.initialFilter = 'all'});
  final String initialFilter;

  @override
  State<ComplaintsTab> createState() => _ComplaintsTabState();
}

class _ComplaintsTabState extends State<ComplaintsTab> {
  late String _filter;
  int _reload = 0;

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter;
  }

  bool _match(Complaint c) {
    switch (_filter) {
      case 'active':
        return c.isActive;
      case 'history':
        return !c.isActive;
      default:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    final role = context.watch<AuthState>().user!.role;
    final isResident = role == 'resident';

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: isResident
          ? FloatingActionButton.extended(
              onPressed: () async {
                final created = await Navigator.of(context)
                    .push<bool>(MaterialPageRoute(builder: (_) => const ComplaintFormScreen()));
                if (created == true && mounted) setState(() => _reload++);
              },
              icon: const Icon(Icons.add),
              label: Text(context.tr('new_complaint')),
            )
          : null,
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(children: [
            for (final f in const ['all', 'active', 'history'])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(context.tr('filter_$f')),
                  selected: _filter == f,
                  onSelected: (_) => setState(() => _filter = f),
                ),
              ),
          ]),
        ),
        Expanded(
          child: AsyncBody<List<Complaint>>(
            key: ValueKey(_reload),
            load: api.complaints,
            builder: (context, all, refresh) {
              final list = all.where(_match).toList();
              if (list.isEmpty) {
                return RefreshList(onRefresh: refresh, children: [
                  const SizedBox(height: 60),
                  EmptyView(
                      icon: Icons.assignment_turned_in_outlined,
                      text: context.tr('no_complaints')),
                ]);
              }
              return RefreshList(
                onRefresh: refresh,
                children: [
                  for (final c in list)
                    _ComplaintCard(
                      complaint: c,
                      showResident: !isResident,
                      onTap: () async {
                        await Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => ComplaintDetailScreen(complaintId: c.id)));
                        refresh();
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

class _ComplaintCard extends StatelessWidget {
  const _ComplaintCard({required this.complaint, required this.showResident, required this.onTap});
  final Complaint complaint;
  final bool showResident;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = complaint;
    return AppCard(
      onTap: onTap,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CategoryAvatar(c.category),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(c.code,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade700, fontWeight: FontWeight.w600)),
              ),
              StatusChip(c.status),
            ]),
            const SizedBox(height: 4),
            Text(c.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            if (showResident)
              InfoRow(Icons.person_outline,
                  '${c.residentName}${c.residentFlat != null ? ' - ${c.residentFlat}' : ''}'),
            InfoRow(Icons.schedule, fmtDateTime(c.createdAt)),
            if (c.priority == 'emergency' || c.priority == 'high')
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${context.tr('priority')}: ${context.tr('priority_${c.priority}')}',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: c.priority == 'emergency' ? Colors.red.shade700 : Colors.orange.shade800),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}
