import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

class BookingScreen extends StatefulWidget {
  const BookingScreen({super.key, required this.provider, this.complaintId, this.initialDescription});
  final ServiceProviderInfo provider;
  final int? complaintId;
  final String? initialDescription;

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _description;
  late Future<List<Slot>> _slots;
  int? _slotId;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _description = TextEditingController(text: widget.initialDescription ?? '');
    _loadSlots();
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  void _loadSlots() {
    _slots = context.read<ApiClient>().providerSlots(widget.provider.id);
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_slotId == null) {
      setState(() => _error = context.trRead('choose_slot'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = context.read<ApiClient>();
    final nav = Navigator.of(context);
    try {
      await api.createBooking(
        providerId: widget.provider.id,
        slotId: _slotId!,
        description: _description.text.trim(),
        complaintId: widget.complaintId,
      );
      if (!mounted) return;
      showSnack(context, context.trRead('booking_sent'));
      nav.pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        if (e.statusCode == 409) {
          // Slot was taken (or provider went offline) - reload the list.
          _slotId = null;
          _loadSlots();
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.provider;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('book_service'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _form,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AppCard(
                child: Row(children: [
                  CategoryAvatar(p.category),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                      Text(context.tr('cat_${p.category}')),
                    ]),
                  ),
                  IconButton(
                      onPressed: () => callNumber(context, p.phone), icon: const Icon(Icons.call)),
                ]),
              ),
              SectionTitle(context.tr('choose_time')),
              FutureBuilder<List<Slot>>(
                future: _slots,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Padding(padding: EdgeInsets.all(24), child: LoadingView());
                  }
                  if (snap.hasError) {
                    return ErrorView(
                        message: errorText(snap.error!), onRetry: () => setState(_loadSlots));
                  }
                  final slots = snap.data!;
                  if (slots.isEmpty) {
                    return AppCard(
                      color: const Color(0xFFFFF7ED),
                      child: Text(context.tr('no_slots')),
                    );
                  }
                  return Column(children: [
                    for (final s in slots)
                      AppCard(
                        margin0: false,
                        onTap: () => setState(() => _slotId = s.id),
                        color: _slotId == s.id ? kBrand.withOpacity(0.08) : Colors.white,
                        child: Row(children: [
                          Icon(
                            _slotId == s.id ? Icons.radio_button_checked : Icons.radio_button_off,
                            color: _slotId == s.id ? kBrand : Colors.grey,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(fmtSlot(s.start, s.end),
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                          ),
                        ]),
                      ),
                  ]);
                },
              ),
              const SizedBox(height: 4),
              TextFormField(
                controller: _description,
                minLines: 3,
                maxLines: 6,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: context.tr('describe_problem'),
                  alignLabelWithHint: true,
                ),
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (t.isEmpty) return context.trRead('err_required');
                  if (t.length < 5) return context.trRead('err_short');
                  return null;
                },
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: Colors.red.shade50, borderRadius: BorderRadius.circular(12)),
                  child: Text(_error!, style: TextStyle(color: Colors.red.shade800)),
                ),
              ],
              const SizedBox(height: 16),
              BusyButton(
                  label: context.tr('request_appointment'),
                  icon: Icons.event_available,
                  busy: _busy,
                  onPressed: _submit),
            ]),
          ),
        ),
      ),
    );
  }
}
