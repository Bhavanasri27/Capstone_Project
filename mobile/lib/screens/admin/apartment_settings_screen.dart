import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../widgets/common.dart';

/// Admin: edit the apartment name/owner details shown on the welcome screen.
class ApartmentSettingsScreen extends StatelessWidget {
  const ApartmentSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('apartment_settings'))),
      body: AsyncBody<Apartment>(
        load: api.getApartment,
        builder: (context, a, refresh) => _Form(apartment: a),
      ),
    );
  }
}

class _Form extends StatefulWidget {
  const _Form({required this.apartment});
  final Apartment apartment;

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(text: widget.apartment.name);
  late final TextEditingController _tagline = TextEditingController(text: widget.apartment.tagline ?? '');
  late final TextEditingController _address = TextEditingController(text: widget.apartment.address ?? '');
  late final TextEditingController _owner = TextEditingController(text: widget.apartment.ownerName);
  late final TextEditingController _phone = TextEditingController(text: widget.apartment.ownerPhone);
  late final TextEditingController _email = TextEditingController(text: widget.apartment.ownerEmail ?? '');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _tagline, _address, _owner, _phone, _email]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? v) =>
      (v == null || v.trim().length < 2) ? context.trRead('err_required') : null;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = context.read<ApiClient>();
    try {
      await api.updateApartment({
        'name': _name.text.trim(),
        'tagline': _tagline.text.trim().isEmpty ? null : _tagline.text.trim(),
        'address': _address.text.trim().isEmpty ? null : _address.text.trim(),
        'owner_name': _owner.text.trim(),
        'owner_phone': _phone.text.trim(),
        'owner_email': _email.text.trim().isEmpty ? null : _email.text.trim(),
      });
      if (mounted) showSnack(context, context.trRead('saved'));
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextFormField(
              controller: _name,
              decoration: InputDecoration(labelText: context.tr('apartment_name')),
              validator: _required),
          const SizedBox(height: 14),
          TextFormField(
              controller: _tagline, decoration: InputDecoration(labelText: context.tr('tagline'))),
          const SizedBox(height: 14),
          TextFormField(
              controller: _address,
              maxLines: 2,
              decoration: InputDecoration(labelText: context.tr('address'))),
          const SizedBox(height: 14),
          TextFormField(
              controller: _owner,
              decoration: InputDecoration(labelText: context.tr('owner_name')),
              validator: _required),
          const SizedBox(height: 14),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: context.tr('owner_phone')),
            validator: (v) =>
                (v == null || v.trim().length < 5) ? context.trRead('err_phone') : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(labelText: context.tr('owner_email')),
            validator: (v) {
              final t = (v ?? '').trim();
              if (t.isEmpty) return null;
              return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)
                  ? null
                  : context.trRead('err_email');
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(12)),
              child: Text(_error!, style: TextStyle(color: Colors.red.shade800)),
            ),
          ],
          const SizedBox(height: 20),
          BusyButton(label: context.tr('save'), busy: _busy, onPressed: _save),
        ]),
      ),
    );
  }
}
