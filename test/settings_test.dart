import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_pdf/features/settings/data/settings_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final tempDir = Directory('test_temp_settings');

  setUpAll(() {
    if (!tempDir.existsSync()) {
      tempDir.createSync(recursive: true);
    }

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (MethodCall methodCall) async => tempDir.path,
        );
  });

  tearDownAll(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('AppSettings JSON serialization preserves ThemeMode and settings', () {
    const settingsDark = AppSettings(
      themeMode: ThemeMode.dark,
      defaultOutputDirectory: '/custom/path',
      defaultCompressionQuality: 90,
      autoOpenAfterProcessing: false,
      hasAcceptedDisclaimer: true,
    );

    final json = settingsDark.toJson();
    expect(json['themeMode'], 'dark');
    expect(json['defaultOutputDirectory'], '/custom/path');
    expect(json['defaultCompressionQuality'], 90);
    expect(json['autoOpenAfterProcessing'], false);

    final restored = AppSettings.fromJson(json);
    expect(restored.themeMode, ThemeMode.dark);
    expect(restored.defaultOutputDirectory, '/custom/path');
    expect(restored.defaultCompressionQuality, 90);
    expect(restored.autoOpenAfterProcessing, false);
    expect(restored.hasAcceptedDisclaimer, true);
    expect(restored.hasAcceptedDisclaimer, true);

    const settingsLight = AppSettings(themeMode: ThemeMode.light);
    expect(
      AppSettings.fromJson(settingsLight.toJson()).themeMode,
      ThemeMode.light,
    );

    const settingsSystem = AppSettings(themeMode: ThemeMode.system);
    expect(
      AppSettings.fromJson(settingsSystem.toJson()).themeMode,
      ThemeMode.system,
    );
  });

  test(
    'SettingsRepository persists and reloads themeMode across simulated restart',
    () async {
      const toSave = AppSettings(
        themeMode: ThemeMode.dark,
        defaultOutputDirectory: '/saved/dir',
        autoOpenAfterProcessing: true,
      );

      await SettingsRepository.saveSettings(toSave);

      // Simulate app restart by loading from disk
      final loaded = await SettingsRepository.loadSettings();
      expect(loaded.themeMode, ThemeMode.dark);
      expect(loaded.defaultOutputDirectory, '/saved/dir');
      expect(loaded.autoOpenAfterProcessing, true);

      // Change to Light mode and verify
      await SettingsRepository.saveSettings(
        loaded.copyWith(themeMode: ThemeMode.light),
      );
      final loadedLight = await SettingsRepository.loadSettings();
      expect(loadedLight.themeMode, ThemeMode.light);
    },
  );

  test('AppSettings preserves OLED Pure Black and Accent Color palette', () {
    const settings = AppSettings(
      isOledBlack: true,
      accentColorValue: 0xFF10B981, // Emerald Green
    );

    final json = settings.toJson();
    expect(json['isOledBlack'], true);
    expect(json['accentColorValue'], 0xFF10B981);

    final restored = AppSettings.fromJson(json);
    expect(restored.isOledBlack, true);
    expect(restored.accentColorValue, 0xFF10B981);
  });
}
