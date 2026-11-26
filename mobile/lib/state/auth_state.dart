import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/models.dart';
import '../services/api_client.dart';
import 'settings_state.dart';

class AuthState extends ChangeNotifier {
  AuthState(this.api, this.settings) {
    api.onUnauthorized = () {
      if (user != null) logout();
    };
  }

  final ApiClient api;
  final SettingsState settings;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  AppUser? user;
  bool ready = false;

  /// Set by the app so that logging out also clears any screens pushed above the home screen.
  VoidCallback? onLoggedOut;

  Future<void> init() async {
    try {
      final saved = await _storage.read(key: 'token');
      if (saved != null && saved.isNotEmpty) {
        api.token = saved;
        user = await api.me();
        await settings.setLanguage(user!.language);
      }
    } on ApiException catch (e) {
      api.token = null;
      user = null;
      if (e.statusCode == 401 || e.statusCode == 403) {
        await _storage.delete(key: 'token');
      }
    } catch (_) {
      api.token = null;
      user = null;
    }
    ready = true;
    notifyListeners();
  }

  Future<void> _startSession(String token, AppUser u) async {
    api.token = token;
    user = u;
    try {
      await _storage.write(key: 'token', value: token);
    } catch (_) {}
    await settings.setLanguage(u.language);
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    final r = await api.login(email.trim(), password);
    await _startSession(r.token, r.user);
  }

  Future<void> register(Map<String, dynamic> body) async {
    final r = await api.register(body);
    await _startSession(r.token, r.user);
  }

  Future<void> logout() async {
    api.token = null;
    user = null;
    try {
      await _storage.delete(key: 'token');
    } catch (_) {}
    notifyListeners();
    onLoggedOut?.call();
  }

  Future<void> changeLanguage(String lang) async {
    await settings.setLanguage(lang);
    if (user != null) {
      try {
        await api.updateMe({'language': lang});
      } catch (_) {
        // Preference is still saved on the device.
      }
    }
  }
}
