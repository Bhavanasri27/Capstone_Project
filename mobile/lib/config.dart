class AppConfig {
  /// Backend base URL. Override at build/run time without editing code:
  ///   flutter run --dart-define=API_BASE_URL=http://192.168.1.10:8000
  ///
  /// Defaults to 10.0.2.2, which is how the Android emulator reaches the host computer's localhost.
  /// No API keys live in the app: the LLM key stays on the server.
  static const String apiBaseUrl =
      String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:8000');

  static const List<String> categories = [
    'plumbing',
    'electrical',
    'water_supply',
    'appliance',
    'general_repair',
  ];
}
