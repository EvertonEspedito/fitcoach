/// Configuração definida na compilação. Nenhum segredo fica no aplicativo.
library;

/// Padrão: o computador visto de dentro do emulador Android.
/// Altere com --dart-define=API_BASE_URL=https://exemplo.com/api/v1/
const String _rawBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://10.0.2.2:8000/api/v1/',
);

String get apiBaseUrl => _rawBaseUrl.endsWith('/') ? _rawBaseUrl : '$_rawBaseUrl/';
