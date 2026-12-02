import 'package:material_ui/material_ui.dart';

/// Identidade "Pulso": fundo escuro com destaque verde-limão.
ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final accent = dark ? const Color(0xFFC6F432) : const Color(0xFF3F6B00);
  final data = dark ? const Color(0xFF4FD8C4) : const Color(0xFF00695C);
  final background = dark ? const Color(0xFF101418) : const Color(0xFFF7F9F4);
  final foreground = dark ? const Color(0xFFF2F5F3) : const Color(0xFF161B1F);

  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF6B9E00),
    brightness: brightness,
  ).copyWith(
    primary: accent,
    onPrimary: dark ? const Color(0xFF161B1F) : Colors.white,
    secondary: data,
    onSecondary: dark ? const Color(0xFF161B1F) : Colors.white,
    surface: background,
    onSurface: foreground,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
    ),
  );
}
