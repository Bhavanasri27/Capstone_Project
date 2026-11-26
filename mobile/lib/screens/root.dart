import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/auth_state.dart';
import '../theme.dart';
import 'admin/admin_home.dart';
import 'auth/welcome_screen.dart';
import 'provider/provider_home.dart';
import 'resident/resident_home.dart';

/// Chooses what to show: splash -> welcome (logged out) -> role-specific home.
class RootScreen extends StatelessWidget {
  const RootScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    if (!auth.ready) return const _Splash();
    final user = auth.user;
    if (user == null) return const WelcomeScreen();

    final Widget home;
    switch (user.role) {
      case 'admin':
        home = const AdminHome();
        break;
      case 'provider':
        home = const ProviderHome();
        break;
      default:
        home = const ResidentHome();
    }
    // New key per user so no state leaks between accounts on the same device.
    return KeyedSubtree(key: ValueKey(user.id), child: home);
  }
}

class _Splash extends StatelessWidget {
  const _Splash();
  @override
  Widget build(BuildContext context) => const Scaffold(
        backgroundColor: kBrand,
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.apartment, size: 72, color: Colors.white),
            SizedBox(height: 20),
            CircularProgressIndicator(color: Colors.white),
          ]),
        ),
      );
}
