class FacultyApiConfig {
  /// Points to the SAME shared backend as WP1 Student App.
  /// Override with `--dart-define=API_BASE_URL=http://<host>:3000/api/v1`.
  static String baseUrl = const String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://192.168.0.14:3000/api/v1',
  );
}
