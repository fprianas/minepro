/// Runtime API configuration for the MinePro Flutter client.
class ApiConfig {
  /// Override with `--dart-define=API_BASE_URL=https://api.example.com/api/v1`.
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://api.minepro.cloud/api/v1',
  );
}
