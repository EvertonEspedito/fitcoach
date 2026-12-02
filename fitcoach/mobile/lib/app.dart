import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'providers.dart';
import 'router.dart';

class FitCoachApp extends ConsumerStatefulWidget {
  const FitCoachApp({super.key});

  @override
  ConsumerState<FitCoachApp> createState() => _FitCoachAppState();
}

class _FitCoachAppState extends ConsumerState<FitCoachApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.read(syncProvider.notifier).syncNow(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Mantém o sincronizador ativo enquanto o app estiver aberto.
    ref.listen(syncProvider, (previous, next) {});
    return MaterialApp.router(
      title: 'FitCoach',
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
