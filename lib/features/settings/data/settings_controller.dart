import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../../../core/services/file_service.dart';

class AppSettings {
  final ThemeMode themeMode;
  final String defaultOutputDirectory;
  final int defaultCompressionQuality;
  final bool autoOpenAfterProcessing;
  final bool hasAcceptedDisclaimer;
  final int successfulConversionsCount;
  final String languageCode;
  final String defaultPassportPaperSize;
  final bool isOledBlack;
  final int accentColorValue;

  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.defaultOutputDirectory = '',
    this.defaultCompressionQuality = 80,
    this.autoOpenAfterProcessing = true,
    this.hasAcceptedDisclaimer = false,
    this.successfulConversionsCount = 0,
    this.languageCode = 'system',
    this.defaultPassportPaperSize = 'photo_4r',
    this.isOledBlack = false,
    this.accentColorValue = 0xFF2563EB,
  });

  AppSettings copyWith({
    ThemeMode? themeMode,
    String? defaultOutputDirectory,
    int? defaultCompressionQuality,
    bool? autoOpenAfterProcessing,
    bool? hasAcceptedDisclaimer,
    int? successfulConversionsCount,
    String? languageCode,
    String? defaultPassportPaperSize,
    bool? isOledBlack,
    int? accentColorValue,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      defaultOutputDirectory:
          defaultOutputDirectory ?? this.defaultOutputDirectory,
      defaultCompressionQuality:
          defaultCompressionQuality ?? this.defaultCompressionQuality,
      autoOpenAfterProcessing:
          autoOpenAfterProcessing ?? this.autoOpenAfterProcessing,
      hasAcceptedDisclaimer:
          hasAcceptedDisclaimer ?? this.hasAcceptedDisclaimer,
      successfulConversionsCount:
          successfulConversionsCount ?? this.successfulConversionsCount,
      languageCode: languageCode ?? this.languageCode,
      defaultPassportPaperSize:
          defaultPassportPaperSize ?? this.defaultPassportPaperSize,
      isOledBlack: isOledBlack ?? this.isOledBlack,
      accentColorValue: accentColorValue ?? this.accentColorValue,
    );
  }

  Map<String, dynamic> toJson() => {
    'themeMode': themeMode.name,
    'defaultOutputDirectory': defaultOutputDirectory,
    'defaultCompressionQuality': defaultCompressionQuality,
    'autoOpenAfterProcessing': autoOpenAfterProcessing,
    'hasAcceptedDisclaimer': hasAcceptedDisclaimer,
    'successfulConversionsCount': successfulConversionsCount,
    'languageCode': languageCode,
    'defaultPassportPaperSize': defaultPassportPaperSize,
    'isOledBlack': isOledBlack,
    'accentColorValue': accentColorValue,
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final themeStr = json['themeMode'] as String?;
    final theme = ThemeMode.values.firstWhere(
      (e) => e.name == themeStr,
      orElse: () => ThemeMode.system,
    );

    return AppSettings(
      themeMode: theme,
      defaultOutputDirectory: json['defaultOutputDirectory'] as String? ?? '',
      defaultCompressionQuality:
          json['defaultCompressionQuality'] as int? ?? 80,
      autoOpenAfterProcessing: json['autoOpenAfterProcessing'] as bool? ?? true,
      hasAcceptedDisclaimer: json['hasAcceptedDisclaimer'] as bool? ?? false,
      successfulConversionsCount:
          json['successfulConversionsCount'] as int? ?? 0,
      languageCode: json['languageCode'] as String? ?? 'system',
      defaultPassportPaperSize:
          json['defaultPassportPaperSize'] as String? ?? 'photo_4r',
      isOledBlack: json['isOledBlack'] as bool? ?? false,
      accentColorValue: json['accentColorValue'] as int? ?? 0xFF2563EB,
    );
  }
}

class SettingsRepository {
  static Future<File> _getSettingsFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File(p.join(dir.path, 'documentdoctor_settings.json'));
  }

  static Future<File> _getLegacySettingsFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File(p.join(dir.path, 'imagetopdf_settings.json'));
  }

  static Future<AppSettings> loadSettings() async {
    try {
      final file = await _getSettingsFile();
      if (file.existsSync()) {
        final content = await file.readAsString();
        final Map<String, dynamic> data = jsonDecode(content);
        return AppSettings.fromJson(data);
      }
      final legacy = await _getLegacySettingsFile();
      if (legacy.existsSync()) {
        final content = await legacy.readAsString();
        final Map<String, dynamic> data = jsonDecode(content);
        return AppSettings.fromJson(data);
      }
    } catch (_) {}
    return const AppSettings();
  }

  static Future<void> saveSettings(AppSettings settings) async {
    try {
      final file = await _getSettingsFile();
      final content = jsonEncode(settings.toJson());
      await file.writeAsString(content, flush: true);
    } catch (_) {}
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);

class SettingsNotifier extends Notifier<AppSettings> {
  final AppSettings? _initialSettings;

  SettingsNotifier([this._initialSettings]);

  @override
  AppSettings build() {
    final initial = _initialSettings;
    if (initial != null) {
      if (initial.defaultOutputDirectory.trim().isEmpty) {
        _loadDefaultDirectory();
      }
      return initial;
    }
    _loadFromDisk();
    return const AppSettings();
  }

  Future<void> _loadDefaultDirectory() async {
    try {
      final dir = await FileService.getDefaultOutputDirectory();
      state = state.copyWith(defaultOutputDirectory: dir);
      await SettingsRepository.saveSettings(state);
    } catch (_) {}
  }

  Future<void> _loadFromDisk() async {
    final loaded = await SettingsRepository.loadSettings();
    String dir = loaded.defaultOutputDirectory;
    if (dir.isEmpty) {
      dir = await FileService.getDefaultOutputDirectory();
    }
    state = loaded.copyWith(defaultOutputDirectory: dir);
  }

  void setThemeMode(ThemeMode mode) {
    state = state.copyWith(themeMode: mode);
    SettingsRepository.saveSettings(state);
  }

  void setOutputDirectory(String dir) {
    state = state.copyWith(defaultOutputDirectory: dir);
    SettingsRepository.saveSettings(state);
  }

  Future<void> resetOutputDirectory() async {
    final defaultDir = await FileService.getDefaultOutputDirectory();
    state = state.copyWith(defaultOutputDirectory: defaultDir);
    await SettingsRepository.saveSettings(state);
  }

  void setDefaultQuality(int q) {
    state = state.copyWith(defaultCompressionQuality: q);
    SettingsRepository.saveSettings(state);
  }

  void setAutoOpen(bool val) {
    state = state.copyWith(autoOpenAfterProcessing: val);
    SettingsRepository.saveSettings(state);
  }

  void setDisclaimerAccepted(bool accepted) {
    state = state.copyWith(hasAcceptedDisclaimer: accepted);
    SettingsRepository.saveSettings(state);
  }

  void setLanguageCode(String code) {
    state = state.copyWith(languageCode: code);
    SettingsRepository.saveSettings(state);
  }

  void setDefaultPassportPaperSize(String id) {
    state = state.copyWith(defaultPassportPaperSize: id);
    SettingsRepository.saveSettings(state);
  }

  void toggleOledBlack(bool enabled) {
    state = state.copyWith(isOledBlack: enabled);
    SettingsRepository.saveSettings(state);
  }

  void setAccentColor(int colorValue) {
    state = state.copyWith(accentColorValue: colorValue);
    SettingsRepository.saveSettings(state);
  }

  Future<int> incrementConversionCount() async {
    final next = state.successfulConversionsCount + 1;
    state = state.copyWith(successfulConversionsCount: next);
    await SettingsRepository.saveSettings(state);
    return next;
  }
}
