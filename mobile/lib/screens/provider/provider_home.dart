import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../shared/bookings_tab.dart';
import '../shared/complaints_tab.dart';

class ProviderHome extends StatefulWidget {
  const ProviderHome({super.key});

  @override
  State<ProviderHome> createState() => _ProviderHomeState();
}

class _ProviderHomeState extends State<ProviderHome> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final titles = [context.tr('nav_requests'), context.tr('nav_jobs'), context.tr('nav_schedule')];
    final pages = <Widget>[const BookingsTab(), const ComplaintsTab(), const _ScheduleTab()];
    return Scaffold(
      appBar: AppBar(title: Text(titles[_index]), actions: homeActions()),
      body: KeyedSubtree(key: ValueKey(_index), child: pages[_index]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.inbox_outlined),
              selectedIcon: const Icon(Icons.inbox),
              label: context.tr('nav_requests')),
          NavigationDestination(
              icon: const Icon(Icons.assignment_outlined),
              selectedIcon: const Icon(Icons.assignment),
              label: context.tr('nav_jobs')),
          NavigationDestination(
              icon: const Icon(Icons.calendar_month_outlined),
              selectedIcon: const Icon(Icons.calendar_month),
              label: context.tr('nav_schedule')),
        ],
      ),
    );
  }
}

class _ScheduleTab extends StatefulWidget {
  const _ScheduleTab();

  @override
  State<_ScheduleTab> createState() => _ScheduleTabState();
}

class _ScheduleTabState extends State<_ScheduleTab> {
  int _reload = 0;
  bool _busy = false;

  Future<void> _toggle(bool v) async {
    setState(() => _busy = true);
    try {
      await context.read<ApiClient>().setAvailability(v);
      if (mounted) setState(() => _reload++);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(Slot s) async {
    try {
      await context.read<ApiClient>().deleteSlot(s.id);
      if (mounted) setState(() => _reload++);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  Future<void> _editProfile(ServiceProviderInfo p) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _EditProfileSheet(provider: p),
    );
    if (saved == true && mounted) {
      setState(() => _reload++);
      showSnack(context, context.trRead('profile_saved'));
    }
  }

  Future<void> _addSlot() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _AddSlotSheet(),
    );
    if (added == true && mounted) {
      setState(() => _reload++);
      showSnack(context, context.trRead('slot_added'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addSlot,
        icon: const Icon(Icons.add),
        label: Text(context.tr('add_slot')),
      ),
      body: AsyncBody<ProviderMe>(
        key: ValueKey(_reload),
        load: api.providerMe,
        builder: (context, me, refresh) {
          final p = me.provider;
          return RefreshList(onRefresh: refresh, children: [
            AppCard(
              child: Row(children: [
                CategoryAvatar(p.category),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(context.tr('accepting_requests'),
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    Text(
                      p.isAvailable ? context.tr('accepting_on') : context.tr('accepting_off'),
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                  ]),
                ),
                Switch(value: p.isAvailable, onChanged: _busy ? null : _toggle),
              ]),
            ),
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(context.tr('my_profile'),
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  ),
                  TextButton.icon(
                    onPressed: () => _editProfile(p),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: Text(context.tr('edit_profile')),
                  ),
                ]),
                InfoRow(Icons.info_outline,
                    (p.description ?? '').isEmpty ? context.tr('not_provided') : p.description!),
                InfoRow(Icons.workspace_premium_outlined,
                    '${context.tr('experience')}: ${p.experienceYears == null ? context.tr('not_provided') : '${p.experienceYears} ${context.tr('years_exp')}'}'),
                InfoRow(Icons.translate,
                    '${context.tr('languages_spoken')}: ${(p.languages ?? '').isEmpty ? context.tr('not_provided') : p.languages!}'),
                InfoRow(Icons.access_time,
                    '${context.tr('working_hours')}: ${(p.workingHours ?? '').isEmpty ? context.tr('not_provided') : p.workingHours!}'),
                InfoRow(Icons.task_alt, '${context.tr('completed_jobs')}: ${p.completedJobs}'),
              ]),
            ),
            if (p.isAvailable && p.freeSlots == 0)
              AppCard(
                color: const Color(0xFFFFF7ED),
                child: Text(context.tr('add_slots_hint')),
              ),
            SectionTitle(context.tr('my_slots')),
            if (me.slots.isEmpty)
              EmptyView(icon: Icons.event_available_outlined, text: context.tr('no_slots_added'))
            else
              for (final s in me.slots)
                AppCard(
                  child: Row(children: [
                    Icon(s.isBooked ? Icons.event_busy : Icons.event_available,
                        color: s.isBooked ? Colors.orange.shade700 : const Color(0xFF059669)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(fmtSlot(s.start, s.end), style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(s.isBooked ? context.tr('slot_booked') : context.tr('slot_free'),
                            style: TextStyle(
                                fontSize: 12,
                                color: s.isBooked ? Colors.orange.shade800 : const Color(0xFF059669))),
                      ]),
                    ),
                    if (!s.isBooked)
                      IconButton(
                        tooltip: context.tr('delete'),
                        onPressed: () => _delete(s),
                        icon: const Icon(Icons.delete_outline, color: kDanger),
                      ),
                  ]),
                ),
          ]);
        },
      ),
    );
  }
}

class _AddSlotSheet extends StatefulWidget {
  const _AddSlotSheet();

  @override
  State<_AddSlotSheet> createState() => _AddSlotSheetState();
}

class _AddSlotSheetState extends State<_AddSlotSheet> {
  DateTime _date = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _start = const TimeOfDay(hour: 10, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 12, minute: 0);
  bool _busy = false;
  String? _error;

  DateTime _combine(TimeOfDay t) => DateTime(_date.year, _date.month, _date.day, t.hour, t.minute);

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(now) ? now : _date,
      firstDate: now,
      lastDate: now.add(const Duration(days: 90)),
    );
    if (d != null) setState(() => _date = d);
  }

  Future<void> _pickTime(bool start) async {
    final t = await showTimePicker(context: context, initialTime: start ? _start : _end);
    if (t != null) setState(() => start ? _start = t : _end = t);
  }

  Future<void> _save() async {
    final s = _combine(_start);
    final e = _combine(_end);
    if (!e.isAfter(s)) {
      setState(() => _error = context.trRead('err_end_after'));
      return;
    }
    if (!s.isAfter(DateTime.now())) {
      setState(() => _error = context.trRead('err_future'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = context.read<ApiClient>();
    final nav = Navigator.of(context);
    try {
      await api.addSlot(s, e);
      nav.pop(true);
    } catch (ex) {
      if (mounted) setState(() => _error = errorText(ex));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.tr('add_slot'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: _pickDate,
          icon: const Icon(Icons.calendar_today),
          label: Text(fmtDate(_date)),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _pickTime(true),
              icon: const Icon(Icons.schedule),
              label: Text('${context.tr('from')} ${_start.format(context)}'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _pickTime(false),
              icon: const Icon(Icons.schedule),
              label: Text('${context.tr('to')} ${_end.format(context)}'),
            ),
          ),
        ]),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(12)),
            child: Text(_error!, style: TextStyle(color: Colors.red.shade800)),
          ),
        ],
        const SizedBox(height: 16),
        BusyButton(label: context.tr('save'), busy: _busy, onPressed: _save),
      ]),
    );
  }
}

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet({required this.provider});
  final ServiceProviderInfo provider;

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  final _form = GlobalKey<FormState>();
  late final _about = TextEditingController(text: widget.provider.description ?? '');
  late final _years =
      TextEditingController(text: widget.provider.experienceYears?.toString() ?? '');
  late final _languages = TextEditingController(text: widget.provider.languages ?? '');
  late final _hours = TextEditingController(text: widget.provider.workingHours ?? '');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_about, _years, _languages, _hours]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = context.read<ApiClient>();
    final nav = Navigator.of(context);
    try {
      await api.updateProviderProfile({
        'description': _about.text.trim(),
        'experience_years': _years.text.trim().isEmpty ? null : int.parse(_years.text.trim()),
        'languages': _languages.text.trim(),
        'working_hours': _hours.text.trim(),
      });
      nav.pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(context.tr('edit_profile'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            TextFormField(
              controller: _about,
              maxLines: 3,
              maxLength: 500,
              decoration: InputDecoration(labelText: context.tr('provider_about')),
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: _years,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                  labelText: context.tr('experience_years'),
                  prefixIcon: const Icon(Icons.workspace_premium_outlined)),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return null;
                final n = int.tryParse(v.trim());
                return (n == null || n < 0 || n > 60) ? context.trRead('err_experience') : null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _languages,
              maxLength: 100,
              decoration: InputDecoration(
                  labelText: context.tr('languages_spoken'),
                  hintText: context.tr('languages_hint'),
                  prefixIcon: const Icon(Icons.translate)),
            ),
            TextFormField(
              controller: _hours,
              maxLength: 100,
              decoration: InputDecoration(
                  labelText: context.tr('working_hours'),
                  hintText: context.tr('working_hours_hint'),
                  prefixIcon: const Icon(Icons.access_time)),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration:
                    BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(12)),
                child: Text(_error!, style: TextStyle(color: Colors.red.shade800)),
              ),
            ],
            const SizedBox(height: 16),
            BusyButton(label: context.tr('save'), busy: _busy, onPressed: _save),
          ]),
        ),
      ),
    );
  }
}
