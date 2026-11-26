import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../widgets/common.dart';
import 'providers_screen.dart';

class ComplaintFormScreen extends StatefulWidget {
  const ComplaintFormScreen({super.key, this.initialDescription, this.initialCategory});
  final String? initialDescription;
  final String? initialCategory;

  @override
  State<ComplaintFormScreen> createState() => _ComplaintFormScreenState();
}

class _ComplaintFormScreenState extends State<ComplaintFormScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _description;
  String? _category; // null = detect automatically
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final d = widget.initialDescription?.trim() ?? '';
    _description = TextEditingController(text: d);
    _title = TextEditingController(text: d.length > 60 ? '${d.substring(0, 57)}...' : d);
    _category = widget.initialCategory;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = context.read<ApiClient>();
    try {
      final r = await api.createComplaint(
        title: _title.text.trim(),
        description: _description.text.trim(),
        category: _category,
      );
      if (!mounted) return;
      await _showResult(r);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showResult(ComplaintCreated r) async {
    final c = r.complaint;
    final wantsBooking = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Row(children: [
          const Icon(Icons.check_circle, color: Color(0xFF059669)),
          const SizedBox(width: 8),
          Expanded(child: Text(ctx.tr('complaint_submitted'))),
        ]),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(ctx.tr('complaint_id'), style: TextStyle(color: Colors.grey.shade700)),
            SelectableText(c.code,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Row(children: [
              CategoryAvatar(c.category, size: 32),
              const SizedBox(width: 8),
              Text(ctx.tr('cat_${c.category}')),
              const Spacer(),
              StatusChip(c.status),
            ]),
            const SizedBox(height: 12),
            Text(r.message),
            if (r.ownerContact != null) ...[
              const SizedBox(height: 12),
              OwnerCard(apartment: r.ownerContact!),
            ],
          ]),
        ),
        actions: [
          if (r.providerAvailable)
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(ctx.tr('book_provider')),
            ),
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(ctx.tr('done'))),
        ],
      ),
    );
    if (!mounted) return;
    if (wantsBooking == true) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => ProvidersScreen(
          category: c.category,
          complaintId: c.id,
          description: _description.text.trim(),
        ),
      ));
    } else {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('new_complaint'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _form,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextFormField(
                controller: _title,
                maxLength: 120,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: context.tr('complaint_title')),
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (t.isEmpty) return context.trRead('err_required');
                  if (t.length < 3) return context.trRead('err_short');
                  return null;
                },
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _description,
                minLines: 4,
                maxLines: 8,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: context.tr('complaint_description'),
                  alignLabelWithHint: true,
                ),
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (t.isEmpty) return context.trRead('err_required');
                  if (t.length < 10) return context.trRead('err_describe_more');
                  return null;
                },
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                value: _category,
                decoration: InputDecoration(
                    labelText: context.tr('category'), prefixIcon: const Icon(Icons.category_outlined)),
                items: [
                  DropdownMenuItem<String?>(value: null, child: Text(context.tr('auto_detect'))),
                  for (final c in const ['plumbing', 'electrical', 'water_supply', 'appliance', 'general_repair'])
                    DropdownMenuItem<String?>(value: c, child: Text(context.tr('cat_$c'))),
                ],
                onChanged: (v) => setState(() => _category = v),
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: Colors.red.shade50, borderRadius: BorderRadius.circular(12)),
                  child: Text(_error!, style: TextStyle(color: Colors.red.shade800)),
                ),
              ],
              const SizedBox(height: 22),
              BusyButton(
                  label: context.tr('submit_complaint'),
                  icon: Icons.send,
                  busy: _busy,
                  onPressed: _submit),
            ]),
          ),
        ),
      ),
    );
  }
}
