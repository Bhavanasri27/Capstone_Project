import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/root.dart';
import 'services/api_client.dart';
import 'state/auth_state.dart';
import 'state/settings_state.dart';
import 'theme.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settings = SettingsState();
  await settings.load();
  final api = ApiClient();
  final auth = AuthState(api, settings);
  // After logout (or an expired session) drop every screen pushed above the root screen.
  auth.onLoggedOut = () => navigatorKey.currentState?.popUntil((r) => r.isFirst);

  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider<SettingsState>.value(value: settings),
      ChangeNotifierProvider<AuthState>.value(value: auth),
      Provider<ApiClient>.value(value: api),
    ],
    child: const SmartApartmentApp(),
  ));
}

class SmartApartmentApp extends StatefulWidget {
  const SmartApartmentApp({super.key});

  @override
  State<SmartApartmentApp> createState() => _SmartApartmentAppState();
}

class _SmartApartmentAppState extends State<SmartApartmentApp> {
  @override
  void initState() {
    super.initState();
    context.read<AuthState>().init();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Smart Apartment',
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        theme: buildTheme(),
        home: const RootScreen(),
      );
}
