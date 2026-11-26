import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../shared/emergency_screen.dart';
import 'login_screen.dart';
import 'register_screen.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  late Future<Apartment> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<ApiClient>().getApartment();
  }

  void _retry() {
    setState(() {
      _future = context.read<ApiClient>().getApartment();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1D4ED8), Color(0xFF3B82F6), kBackground],
            stops: [0.0, 0.42, 0.42],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Align(alignment: Alignment.centerRight, child: LanguageToggle()),
                      const SizedBox(height: 12),
                      FutureBuilder<Apartment>(
                        future: _future,
                        builder: (context, snap) => _Header(snap: snap, onRetry: _retry),
                      ),
                      const SizedBox(height: 28),
                      FilledButton(
                        onPressed: () => Navigator.of(context)
                            .push(MaterialPageRoute(builder: (_) => const LoginScreen())),
                        child: Text(context.tr('login')),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => Navigator.of(context)
                            .push(MaterialPageRoute(builder: (_) => const RegisterScreen())),
                        child: Text(context.tr('register')),
                      ),
                      const SizedBox(height: 12),
                      TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: kDanger),
                        onPressed: () => Navigator.of(context)
                            .push(MaterialPageRoute(builder: (_) => const EmergencyScreen())),
                        icon: const Icon(Icons.emergency),
                        label: Text(context.tr('emergency_numbers')),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.snap, required this.onRetry});
  final AsyncSnapshot<Apartment> snap;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final Apartment? a = snap.data;
    final loading = snap.connectionState != ConnectionState.done;
    return Column(children: [
      Container(
        width: 96,
        height: 96,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.15), blurRadius: 18, offset: const Offset(0, 6))],
        ),
        child: const Icon(Icons.apartment, size: 52, color: kBrand),
      ),
      const SizedBox(height: 16),
      Text(
        a?.name ?? context.tr('app_name'),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Colors.white),
      ),
      const SizedBox(height: 4),
      Text(
        a?.tagline ?? context.tr('app_tagline'),
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white70, fontSize: 15),
      ),
      const SizedBox(height: 28),
      AppCard(
        padding: const EdgeInsets.all(16),
        child: loading
            ? const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
            : snap.hasError
                ? Column(children: [
                    Text(errorText(snap.error!), textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                    TextButton.icon(
                        onPressed: onRetry, icon: const Icon(Icons.refresh), label: Text(context.tr('retry'))),
                  ])
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(context.tr('owner_contact'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    InfoRow(Icons.person_outline, a!.ownerName),
                    InfoRow(Icons.call_outlined, a.ownerPhone),
                    if (a.ownerEmail != null && a.ownerEmail!.isNotEmpty)
                      InfoRow(Icons.email_outlined, a.ownerEmail!),
                    if (a.address != null && a.address!.isNotEmpty)
                      InfoRow(Icons.location_on_outlined, a.address!),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                      onPressed: () => callNumber(context, a.ownerPhone),
                      icon: const Icon(Icons.call),
                      label: Text(context.tr('call_owner')),
                    ),
                  ]),
      ),
    ]);
  }
}
