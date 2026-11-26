import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../state/auth_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../resident/providers_screen.dart';

class ComplaintDetailScreen extends StatelessWidget {
  const ComplaintDetailScreen({super.key, required this.complaintId});
  final int complaintId;

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('complaint_details'))),
      body: AsyncBody<Complaint>(
        load: () => api.complaint(complaintId),
        builder: (context, c, refresh) => _Body(complaint: c, onChanged: refresh),
      ),
    );
  }
}

class _Body extends StatefulWidget {
  const _Body({required this.complaint, required this.onChanged});
  final Complaint complaint;
  final Future<void> Function() onChanged;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  bool _busy = false;
  int? _providerId;

  Future<void> _update({String? status, int? providerId, String? notes}) async {
    setState(() => _busy = true);
    final api = context.read<ApiClient>();
    try {
      await api.updateComplaint(widget.complaint.id,
          status: status, assignedProviderId: providerId, resolutionNotes: notes);
      await widget.onChanged();
      if (mounted) showSnack(context, context.trRead('updated'));
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resolveWithNotes() async {
    final ctrl = TextEditingController();
    final notes = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('mark_resolved')),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          maxLength: 500,
          decoration: InputDecoration(labelText: ctx.tr('resolution_notes')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(ctx.tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: Text(ctx.tr('save')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (notes != null) {
      await _update(status: 'resolved', notes: notes.isEmpty ? null : notes);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.complaint;
    final role = context.watch<AuthState>().user!.role;

    return RefreshList(
      onRefresh: widget.onChanged,
      children: [
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CategoryAvatar(c.category),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SelectableText(c.code, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  Text(context.tr('cat_${c.category}'), style: TextStyle(color: Colors.grey.shade700)),
                ]),
              ),
              StatusChip(c.status),
            ]),
            const Divider(height: 24),
            Text(c.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(c.description, style: const TextStyle(height: 1.4)),
            const SizedBox(height: 8),
            InfoRow(Icons.person_outline,
                '${c.residentName}${c.residentFlat != null ? ' - ${context.tr('flat')} ${c.residentFlat}' : ''}'),
            InfoRow(Icons.schedule, '${context.tr('submitted')}: ${fmtDateTime(c.createdAt)}'),
            InfoRow(Icons.flag_outlined, '${context.tr('priority')}: ${context.tr('priority_${c.priority}')}'),
          ]),
        ),
        if (c.assignedProviderName != null)
          AppCard(
            child: Row(children: [
              const Icon(Icons.engineering, color: kBrand),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.tr('assigned_to'), style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
                  Text(c.assignedProviderName!, style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
              ),
              if (c.assignedProviderPhone != null)
                IconButton.filledTonal(
                    onPressed: () => callNumber(context, c.assignedProviderPhone!),
                    icon: const Icon(Icons.call)),
            ]),
          ),
        if (c.resolutionNotes != null && c.resolutionNotes!.isNotEmpty)
          AppCard(
            color: const Color(0xFFECFDF5),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('resolution'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(c.resolutionNotes!),
              if (c.resolvedAt != null) InfoRow(Icons.check_circle_outline, fmtDateTime(c.resolvedAt!)),
            ]),
          ),

        // ----- actions by role -----
        if (role == 'resident') ..._residentActions(c),
        if (role == 'provider') ..._providerActions(c),
        if (role == 'admin') ..._adminActions(c),

        SectionTitle(context.tr('progress')),
        for (var i = c.events.length - 1; i >= 0; i--) _TimelineTile(event: c.events[i], isLast: i == 0),
      ],
    );
  }

  List<Widget> _residentActions(Complaint c) {
    if (c.status == 'resolved') {
      return [
        BusyButton(
            label: context.tr('confirm_close'),
            icon: Icons.verified,
            busy: _busy,
            onPressed: () => _update(status: 'closed')),
        const SizedBox(height: 8),
        OutlinedButton(
            onPressed: _busy ? null : () => _update(status: 'in_progress'),
            child: Text(context.tr('reopen'))),
      ];
    }
    if (c.status == 'open' || c.status == 'assigned') {
      return [
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => ProvidersScreen(
                  category: c.category, complaintId: c.id, description: c.description))),
          icon: const Icon(Icons.engineering),
          label: Text(context.tr('book_provider')),
        ),
      ];
    }
    return [];
  }

  List<Widget> _providerActions(Complaint c) {
    if (c.status == 'assigned') {
      return [
        BusyButton(
            label: context.tr('start_work'),
            icon: Icons.play_arrow,
            busy: _busy,
            onPressed: () => _update(status: 'in_progress'))
      ];
    }
    if (c.status == 'in_progress') {
      return [
        BusyButton(
            label: context.tr('mark_resolved'),
            icon: Icons.check_circle,
            busy: _busy,
            color: const Color(0xFF059669),
            onPressed: _resolveWithNotes)
      ];
    }
    return [];
  }

  List<Widget> _adminActions(Complaint c) {
    final api = context.read<ApiClient>();
    final widgets = <Widget>[];
    if (c.status != 'closed') {
      widgets.add(SectionTitle(context.tr('assign_provider')));
      widgets.add(FutureBuilder<List<ServiceProviderInfo>>(
        future: api.providers(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return snap.hasError
                ? Text(errorText(snap.error!))
                : const Padding(padding: EdgeInsets.all(8), child: LinearProgressIndicator());
          }
          // Matching category first
          final list = [...snap.data!]
            ..sort((a, b) {
              final am = a.category == c.category ? 0 : 1;
              final bm = b.category == c.category ? 0 : 1;
              return am != bm ? am - bm : a.name.compareTo(b.name);
            });
          return Column(children: [
            DropdownButtonFormField<int>(
              value: _providerId,
              isExpanded: true,
              decoration: InputDecoration(labelText: context.tr('choose_provider')),
              items: [
                for (final p in list)
                  DropdownMenuItem(
                      value: p.id,
                      child: Text('${p.name} - ${context.tr('cat_${p.category}')}',
                          overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _providerId = v),
            ),
            const SizedBox(height: 10),
            BusyButton(
              label: context.tr('assign'),
              icon: Icons.person_add_alt,
              busy: _busy,
              onPressed: _providerId == null ? null : () => _update(providerId: _providerId),
            ),
          ]);
        },
      ));
    }
    final next = <String, String>{
      'open': 'in_progress',
      'assigned': 'in_progress',
      'in_progress': 'resolved',
      'resolved': 'closed',
    }[c.status];
    if (next != null) {
      widgets.add(const SizedBox(height: 12));
      widgets.add(OutlinedButton(
        onPressed: _busy
            ? null
            : () => next == 'resolved' ? _resolveWithNotes() : _update(status: next),
        child: Text('${context.tr('move_to')}: ${context.tr('status_$next')}'),
      ));
    }
    return widgets;
  }
}

class _TimelineTile extends StatelessWidget {
  const _TimelineTile({required this.event, required this.isLast});
  final ComplaintEvent event;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final color = statusColor(event.status);
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 28,
          child: Column(children: [
            const SizedBox(height: 4),
            Container(width: 14, height: 14, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            if (!isLast) Expanded(child: Container(width: 2, color: Colors.grey.shade300)),
          ]),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('status_${event.status}'),
                  style: TextStyle(fontWeight: FontWeight.w700, color: color)),
              if (event.note != null && event.note!.isNotEmpty) Text(event.note!),
              Text(fmtDateTime(event.createdAt),
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            ]),
          ),
        ),
      ]),
    );
  }
}
