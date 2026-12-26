import 'package:material_ui/material_ui.dart';

/// Controlador de aparência (Modo Claro / Escuro / Sistema) do TrazAi.
class ThemeService extends ValueNotifier<ThemeMode> {
  ThemeService({ThemeMode initial = ThemeMode.light}) : super(initial);

  ThemeMode get current => value;
  bool get isDark => value == ThemeMode.dark;
  String get code => modeCode;

  String get modeCode {
    switch (value) {
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
      case ThemeMode.light:
        return 'light';
    }
  }

  void setMode(ThemeMode mode) {
    if (value != mode) {
      value = mode;
    }
  }

  void setModeFromCode(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'dark':
        setMode(ThemeMode.dark);
        break;
      case 'system':
        setMode(ThemeMode.system);
        break;
      default:
        setMode(ThemeMode.light);
        break;
    }
  }
}
