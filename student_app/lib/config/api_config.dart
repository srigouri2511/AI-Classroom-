class ApiConfig {
  /// Override at build/run time with:
  /// `--dart-define=API_BASE_URL=http://<host>:3000/api/v1`
  static String baseUrl = const String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://192.168.0.14:3000/api/v1',
  );
}
