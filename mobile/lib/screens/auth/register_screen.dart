import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../state/auth_state.dart';
import '../../state/settings_state.dart';
import '../../widgets/common.dart';
import 'login_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _flat = TextEditingController();
  final _description = TextEditingController();
  final _experience = TextEditingController();
  final _languages = TextEditingController();
  final _hours = TextEditingController();
  String _role = 'resident';
  String? _category;
  bool _busy = false;
  bool _hide = true;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _password, _flat, _description, _experience, _languages, _hours]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = context.read<AuthState>();
    final lang = context.read<SettingsState>().lang;
    final nav = Navigator.of(context);
    try {
      await auth.register({
        'name': _name.text.trim(),
        'email': _email.text.trim(),
        'phone': _phone.text.trim().replaceAll(' ', ''),
        'password': _password.text,
        'role': _role,
        'language': lang,
        if (_role == 'resident') 'flat_number': _flat.text.trim(),
        if (_role == 'provider') 'category': _category,
        if (_role == 'provider' && _description.text.trim().isNotEmpty)
          'description': _description.text.trim(),
        if (_role == 'provider' && _experience.text.trim().isNotEmpty)
          'experience_years': int.parse(_experience.text.trim()),
        if (_role == 'provider' && _languages.text.trim().isNotEmpty)
          'languages': _languages.text.trim(),
        if (_role == 'provider' && _hours.text.trim().isNotEmpty)
          'working_hours': _hours.text.trim(),
      });
      nav.popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? context.trRead('err_required') : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('register'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _form,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(
                      value: 'resident',
                      icon: const Icon(Icons.home_outlined),
                      label: Text(context.tr('role_resident'))),
                  ButtonSegment(
                      value: 'provider',
                      icon: const Icon(Icons.build_outlined),
                      label: Text(context.tr('role_provider'))),
                ],
                selected: {_role},
                onSelectionChanged: (v) => setState(() => _role = v.first),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                    labelText: context.tr('full_name'), prefixIcon: const Icon(Icons.person_outline)),
                validator: (v) {
                  if (_required(v) != null) return _required(v);
                  if (v!.trim().length < 2) return context.trRead('err_name');
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                    labelText: context.tr('email'), prefixIcon: const Icon(Icons.email_outlined)),
                validator: (v) {
                  if (_required(v) != null) return _required(v);
                  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v!.trim())) {
                    return context.trRead('err_email');
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                    labelText: context.tr('phone'), prefixIcon: const Icon(Icons.call_outlined)),
                validator: (v) {
                  if (_required(v) != null) return _required(v);
                  if (!RegExp(r'^\+?[0-9]{7,15}$').hasMatch(v!.trim().replaceAll(' ', ''))) {
                    return context.trRead('err_phone');
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _password,
                obscureText: _hide,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: context.tr('password'),
                  helperText: context.tr('password_hint'),
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(_hide ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _hide = !_hide),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.isEmpty) return context.trRead('err_required');
                  if (v.length < 8) return context.trRead('err_password');
                  return null;
                },
              ),
              const SizedBox(height: 14),
              if (_role == 'resident')
                TextFormField(
                  controller: _flat,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                      labelText: context.tr('flat_number'),
                      prefixIcon: const Icon(Icons.door_front_door_outlined)),
                  validator: _required,
                )
              else ...[
                DropdownButtonFormField<String>(
                  value: _category,
                  decoration: InputDecoration(
                      labelText: context.tr('service_category'),
                      prefixIcon: const Icon(Icons.handyman_outlined)),
                  items: categoryItems(context),
                  onChanged: (v) => setState(() => _category = v),
                  validator: (v) => v == null ? context.trRead('err_required') : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _description,
                  maxLines: 2,
                  maxLength: 500,
                  decoration: InputDecoration(labelText: context.tr('provider_about')),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _experience,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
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
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                      labelText: context.tr('languages_spoken'),
                      hintText: context.tr('languages_hint'),
                      prefixIcon: const Icon(Icons.translate)),
                ),
                TextFormField(
                  controller: _hours,
                  maxLength: 100,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                      labelText: context.tr('working_hours'),
                      hintText: context.tr('working_hours_hint'),
                      prefixIcon: const Icon(Icons.access_time)),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: Colors.red.shade50, borderRadius: BorderRadius.circular(12)),
                  child: Text(_error!, style: TextStyle(color: Colors.red.shade800)),
                ),
              ],
              const SizedBox(height: 20),
              BusyButton(label: context.tr('create_account'), busy: _busy, onPressed: _submit),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => Navigator.of(context)
                    .pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen())),
                child: Text(context.tr('have_account')),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
