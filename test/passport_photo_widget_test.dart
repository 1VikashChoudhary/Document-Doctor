import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/core/localization/app_localizations.dart';
import 'package:image_to_pdf/features/image_tools/presentation/image_tools_screen.dart';
import 'package:image_to_pdf/features/passport_photo/presentation/passport_photo_screen.dart';
import 'package:image_to_pdf/features/settings/data/settings_controller.dart';
import 'package:path/path.dart' as p;

Widget createTestApp({int initialTabIndex = 3}) {
  return ProviderScope(
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: ImageToolsScreen(initialTabIndex: initialTabIndex),
    ),
  );
}

void main() {
  group('Passport & ID Photo Studio Integration Tests', () {
    testWidgets('ImageToolsScreen displays 4 tabs including Passport Photo', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      await tester.pumpWidget(createTestApp(initialTabIndex: 3));
      await tester.pumpAndSettle();

      // Verify all 4 tabs exist
      expect(find.text('Image Converter'), findsOneWidget);
      expect(find.text('Image Resizer'), findsOneWidget);
      expect(find.text('Image Compressor'), findsOneWidget);
      expect(find.text('Passport Photo'), findsOneWidget);

      // Verify PassportPhotoScreen is visible when tab 3 is selected
      expect(find.byType(PassportPhotoScreen), findsOneWidget);
      expect(find.text('Passport & ID Photo Studio'), findsOneWidget);
      expect(find.text('Drag & Drop Portrait or Selfie Here'), findsOneWidget);
      expect(find.text('Browse Photo'), findsOneWidget);
      expect(find.text('Take Photo'), findsOneWidget);
    });

    testWidgets('Renders studio standards features overview on empty state', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      await tester.pumpWidget(createTestApp(initialTabIndex: 3));
      await tester.pumpAndSettle();

      expect(find.text('Built-in Studio Standards'), findsOneWidget);
      expect(find.text('100% Offline & Private'), findsOneWidget);
      expect(find.text('ICAO Biometric Guides'), findsOneWidget);
      expect(find.text('True 300 & 600 DPI'), findsOneWidget);
      expect(find.text('4R, 5R & A4 Print Sheets'), findsOneWidget);
    });

    testWidgets('Switches between Crop View and Sheet Grid live with loaded image', (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('passport_test_');
      final testImagePath = p.join(tempDir.path, 'passport_sample.png');
      final image = img.Image(width: 300, height: 400);
      img.fill(image, color: img.ColorRgb8(200, 50, 50));
      File(testImagePath).writeAsBytesSync(img.encodePng(image));

      addTearDown(() {
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      });

      await tester.binding.setSurfaceSize(const Size(1200, 900));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsProvider.overrideWith(
              () => SettingsNotifier(
                const AppSettings(
                  hasAcceptedDisclaimer: true,
                  defaultOutputDirectory: '/mock/path',
                ),
              ),
            ),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: PassportPhotoScreen(initialImagePath: testImagePath),
          ),
        ),
      );

      // Wait for image to load
      for (int i = 0; i < 30; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 50));
        if (find.text('Crop View').evaluate().isNotEmpty) {
          break;
        }
      }

      expect(find.text('Crop View'), findsOneWidget);
      expect(find.text('Sheet Grid'), findsOneWidget);

      // Tap Sheet Grid tab
      await tester.tap(find.text('Sheet Grid'));
      await tester.pumpAndSettle();

      // Verify Sheet Grid live preview is active
      expect(find.text('Print Sheet Layout Preview'), findsOneWidget);
      expect(
        find.textContaining('Live 1:1 Print Sheet: All photos automatically mirror your framing'),
        findsOneWidget,
      );
    });
  });
}
