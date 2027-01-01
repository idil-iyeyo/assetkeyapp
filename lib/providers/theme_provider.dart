// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #9.
import 'package:material_ui/material_ui.dart';

import 'package:assetkeyapp/services/local_cache_store.dart';

/// Device-local theme preference controller defaulting to [ThemeMode.system]
/// so the app follows OS Light/Dark settings unless manually overridden.
class ThemeProvider extends ChangeNotifier {
  ThemeProvider({required LocalCacheStore localCacheStore})
    : _localCacheStore = localCacheStore,
      _themeMode = localCacheStore.readThemeMode();

  final LocalCacheStore _localCacheStore;
  ThemeMode _themeMode;

  ThemeMode get themeMode => _themeMode;

  String get themeModeLabel => switch (_themeMode) {
    ThemeMode.system => 'System',
    ThemeMode.light => 'Light',
    ThemeMode.dark => 'Dark',
  };

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    await _localCacheStore.saveThemeMode(mode);
  }

  /// Cycles through `System -> Light -> Dark -> System` for quick pre-auth toggles.
  Future<ThemeMode> cycleThemeMode() async {
    final next = switch (_themeMode) {
      ThemeMode.system => ThemeMode.light,
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
    };
    await setThemeMode(next);
    return next;
  }
}
