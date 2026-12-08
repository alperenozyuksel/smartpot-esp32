import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Overridden in main() with the loaded instance.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider not overridden'),
);

class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.languageCode,
    this.autoWatering = true,
    this.autoWaterThreshold = 10,
    this.notificationsEnabled = true,
  });

  final ThemeMode themeMode;

  /// 'tr', 'en' or null for the system language.
  final String? languageCode;
  final bool autoWatering;

  /// Soil moisture percent below which the pot waters by itself.
  final double autoWaterThreshold;
  final bool notificationsEnabled;

  Locale? get locale => languageCode == null ? null : Locale(languageCode!);

  AppSettings copyWith({
    ThemeMode? themeMode,
    String? Function()? languageCode,
    bool? autoWatering,
    double? autoWaterThreshold,
    bool? notificationsEnabled,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      languageCode: languageCode != null ? languageCode() : this.languageCode,
      autoWatering: autoWatering ?? this.autoWatering,
      autoWaterThreshold: autoWaterThreshold ?? this.autoWaterThreshold,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    );
  }
}

class SettingsNotifier extends Notifier<AppSettings> {
  static const _kTheme = 'settings.themeMode';
  static const _kLanguage = 'settings.language';
  static const _kAuto = 'settings.autoWatering';
  static const _kThreshold = 'settings.autoWaterThreshold';
  static const _kNotifications = 'settings.notifications';

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  AppSettings build() {
    final p = ref.watch(sharedPreferencesProvider);
    const defaults = AppSettings();
    final themeIndex = p.getInt(_kTheme);
    return AppSettings(
      themeMode: themeIndex != null && themeIndex < ThemeMode.values.length
          ? ThemeMode.values[themeIndex]
          : defaults.themeMode,
      languageCode: p.getString(_kLanguage),
      autoWatering: p.getBool(_kAuto) ?? defaults.autoWatering,
      autoWaterThreshold:
          p.getDouble(_kThreshold) ?? defaults.autoWaterThreshold,
      notificationsEnabled:
          p.getBool(_kNotifications) ?? defaults.notificationsEnabled,
    );
  }

  void setThemeMode(ThemeMode mode) {
    state = state.copyWith(themeMode: mode);
    _prefs.setInt(_kTheme, mode.index);
  }

  void setLanguage(String? code) {
    state = state.copyWith(languageCode: () => code);
    code == null
        ? _prefs.remove(_kLanguage)
        : _prefs.setString(_kLanguage, code);
  }

  void setAutoWatering(bool enabled) {
    state = state.copyWith(autoWatering: enabled);
    _prefs.setBool(_kAuto, enabled);
  }

  void setAutoWaterThreshold(double value) {
    state = state.copyWith(autoWaterThreshold: value);
    _prefs.setDouble(_kThreshold, value);
  }

  void setNotificationsEnabled(bool enabled) {
    state = state.copyWith(notificationsEnabled: enabled);
    _prefs.setBool(_kNotifications, enabled);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);
