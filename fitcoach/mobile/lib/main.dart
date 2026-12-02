import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/config.dart';

void main() {
  // Em versão de loja, a API precisa usar HTTPS.
  if (kReleaseMode && Uri.parse(apiBaseUrl).scheme != 'https') {
    throw StateError('Defina API_BASE_URL com um endereço https.');
  }
  runApp(
    // As repetições de rede são controladas pela sincronização.
    ProviderScope(retry: (retryCount, error) => null, child: const FitCoachApp()),
  );
}
