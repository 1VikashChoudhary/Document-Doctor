import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/file_service.dart';

class AppSettings {
  final ThemeMode themeMode;
  final String defaultOutputDirectory;
  final int defaultCompressionQuality;
  final bool autoOpenAfterProcessing;

  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.defaultOutputDirectory = '',
    this.defaultCompressionQuality = 80,
    this.autoOpenAfterProcessing = true,
  });

  AppSettings copyWith({
    ThemeMode? themeMode,
    String? defaultOutputDirectory,
    int? defaultCompressionQuality,
    bool? autoOpenAfterProcessing,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      defaultOutputDirectory: defaultOutputDirectory ?? this.defaultOutputDirectory,
      defaultCompressionQuality: defaultCompressionQuality ?? this.defaultCompressionQuality,
      autoOpenAfterProcessing: autoOpenAfterProcessing ?? this.autoOpenAfterProcessing,
    );
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    _initDefaults();
    return const AppSettings();
  }

  Future<void> _initDefaults() async {
    final dir = await FileService.getDefaultOutputDirectory();
    state = state.copyWith(defaultOutputDirectory: dir);
  }

  void setThemeMode(ThemeMode mode) {
    state = state.copyWith(themeMode: mode);
  }

  void setOutputDirectory(String dir) {
    state = state.copyWith(defaultOutputDirectory: dir);
  }

  void setDefaultQuality(int q) {
    state = state.copyWith(defaultCompressionQuality: q);
  }

  void setAutoOpen(bool val) {
    state = state.copyWith(autoOpenAfterProcessing: val);
  }
}
