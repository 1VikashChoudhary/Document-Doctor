import 'package:image_to_pdf/features/settings/data/settings_controller.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/features/dashboard/presentation/dashboard_screen.dart';
import 'package:image_to_pdf/features/document_scanner/presentation/document_scanner_screen.dart';
import 'package:image_to_pdf/features/history/presentation/history_screen.dart';
import 'package:image_to_pdf/features/image_compressor/presentation/image_compressor_screen.dart';
import 'package:image_to_pdf/features/image_converter/presentation/image_converter_screen.dart';
import 'package:image_to_pdf/features/image_resizer/presentation/image_resizer_screen.dart';
import 'package:image_to_pdf/features/image_to_pdf/presentation/image_to_pdf_screen.dart';
import 'package:image_to_pdf/features/image_tools/presentation/image_tools_screen.dart';
import 'package:image_to_pdf/features/passport_photo/presentation/passport_photo_screen.dart';
import 'package:image_to_pdf/features/pdf_tools/presentation/pdf_tools_screen.dart';
import 'package:image_to_pdf/features/settings/presentation/settings_screen.dart';
import 'package:image_to_pdf/main.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDir;
  late String testImagePath;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('imagetopdf_mobile_test_');
    testImagePath = p.join(tempDir.path, 'mobile_sample.png');
    final image = img.Image(width: 100, height: 100);
    img.fill(image, color: img.ColorRgb8(0, 128, 255));
    File(testImagePath).writeAsBytesSync(img.encodePng(image));
  });

  tearDownAll(() {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  testWidgets(
    'ImageToPdfScreen renders cleanly on mobile screen width (390x844) without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: ImageToPdfScreen(initialFiles: [testImagePath]),
          ),
        ),
      );

      // Wait for image to load
      for (int i = 0; i < 30; i++) {
        await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 50));
        if (find.text('mobile_sample.png').evaluate().isNotEmpty) {
          break;
        }
      }

      expect(find.text('Image to PDF Converter'), findsOneWidget);
      expect(find.text('mobile_sample.png'), findsOneWidget);
      expect(find.text('PDF Configuration'), findsOneWidget);
      expect(find.text('Generate PDF (1 pages)'), findsOneWidget);
    },
  );

  testWidgets(
    'ImageConverterScreen renders cleanly on mobile screen width (390x844) without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: ImageConverterScreen())),
      );
      await tester.pumpAndSettle();

      expect(find.text('Image Format Converter'), findsOneWidget);
      expect(find.text('Target Format Settings'), findsOneWidget);
      expect(find.text('Convert 0 Images'), findsOneWidget);
    },
  );

  testWidgets(
    'ImageResizerScreen renders cleanly on mobile screen width (390x844) without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: ImageResizerScreen())),
      );
      await tester.pumpAndSettle();

      expect(find.text('Image Resizer & Scaler'), findsOneWidget);
      expect(find.text('Resize Settings'), findsOneWidget);
      expect(find.text('Resize 0 Images'), findsOneWidget);
    },
  );

  testWidgets(
    'ImageCompressorScreen renders cleanly on mobile screen width (390x844) without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: ImageCompressorScreen())),
      );
      await tester.pumpAndSettle();

      expect(find.text('Compression Strategy'), findsOneWidget);
      expect(find.text('Compress 0 Images'), findsOneWidget);
    },
  );

  testWidgets(
    'DashboardScreen renders cleanly on mobile screen dimensions (360x800) without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: DashboardScreen(
              onNavigate: (_, {subTab = 0}) {},
              onQuickImport: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Quick Feature Actions'), findsOneWidget);
      expect(find.text('Browse Files'), findsOneWidget);
      expect(find.text('Browse Folder'), findsOneWidget);
      expect(find.text('Storage & Output'), findsOneWidget);
    },
  );

  testWidgets(
    'DashboardScreen hero launch buttons are placed horizontally side-by-side on mobile',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      int navigatedIndex = -1;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: DashboardScreen(
              onNavigate: (index, {subTab = 0}) {
                navigatedIndex = index;
              },
              onQuickImport: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final scannerFinder = find.text('Doc Scanner');
      final pdfToolsFinder = find.text('PDF Tools');

      expect(scannerFinder, findsWidgets);
      expect(pdfToolsFinder, findsWidgets);

      // Verify the hero banner buttons are placed horizontally side-by-side
      final scannerHero = scannerFinder.first;
      final pdfToolsHero = pdfToolsFinder.first;

      final scannerTopLeft = tester.getTopLeft(scannerHero);
      final pdfToolsTopLeft = tester.getTopLeft(pdfToolsHero);

      // Same horizontal baseline (y coordinate within 2.0 tolerance)
      expect(scannerTopLeft.dy, closeTo(pdfToolsTopLeft.dy, 2.0));
      // Scanner is on the left, PDF Tools is on the right
      expect(scannerTopLeft.dx, lessThan(pdfToolsTopLeft.dx));

      // Test tapping Doc Scanner
      await tester.tap(scannerHero);
      await tester.pumpAndSettle();
      expect(navigatedIndex, 1);

      // Test tapping PDF Tools
      await tester.tap(pdfToolsHero);
      await tester.pumpAndSettle();
      expect(navigatedIndex, 4);
    },
  );

  testWidgets(
    'PdfToolsScreen renders cleanly on mobile screen dimensions (360x800) without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: PdfToolsScreen())),
      );
      await tester.pumpAndSettle();

      expect(find.text('PDF Tools Suite'), findsOneWidget);
      expect(find.text('Merge PDFs'), findsOneWidget);
      expect(find.text('Split PDF'), findsOneWidget);
    },
  );

  testWidgets(
    'HistoryScreen renders cleanly on mobile screen dimensions (360x800) without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: HistoryScreen())),
      );
      await tester.pumpAndSettle();

      expect(find.text('Processing History'), findsOneWidget);
      expect(find.text('No history records found'), findsOneWidget);
    },
  );

  testWidgets(
    'SettingsScreen renders cleanly on mobile screen dimensions (360x800) without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: SettingsScreen())),
      );
      await tester.pumpAndSettle();

      expect(find.text('Settings & Preferences'), findsOneWidget);
      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('Default Destination Directory'), findsOneWidget);
    },
  );

  testWidgets(
    'MainNavigationHost navigation transitions cleanly on mobile screen (390x844)',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsProvider.overrideWith(
              () => SettingsNotifier(
                const AppSettings(hasAcceptedDisclaimer: true),
              ),
            ),
          ],
          child: const MaterialApp(home: MainNavigationHost()),
        ),
      );
      await tester.pumpAndSettle();

      // Starts on Dashboard
      expect(find.text('Quick Feature Actions'), findsOneWidget);

      // Tap 'Scanner' in mobile bottom navigation bar
      await tester.tap(find.text('Scanner'));
      await tester.pumpAndSettle();
      expect(find.byType(DocumentScannerScreen), findsOneWidget);

      // Tap 'To PDF' in mobile bottom navigation bar
      await tester.tap(find.text('To PDF'));
      await tester.pumpAndSettle();
      expect(find.byType(ImageToPdfScreen), findsOneWidget);

      // Tap 'Image Tools' in mobile bottom navigation bar
      await tester.tap(find.text('Image Tools'));
      await tester.pumpAndSettle();
      expect(find.byType(ImageToolsScreen), findsOneWidget);

      // Tap 'Convert'
      await tester.tap(find.text('Convert'));
      await tester.pumpAndSettle();
      expect(find.byType(ImageConverterScreen), findsOneWidget);

      // Tap 'Resize'
      await tester.tap(find.text('Resize'));
      await tester.pumpAndSettle();
      expect(find.byType(ImageResizerScreen), findsOneWidget);

      // Tap 'Compress'
      await tester.tap(find.text('Compress'));
      await tester.pumpAndSettle();
      expect(find.byType(ImageCompressorScreen), findsOneWidget);

      // Tap 'PDF Tools'
      await tester.tap(find.text('PDF Tools'));
      await tester.pumpAndSettle();
      expect(find.byType(PdfToolsScreen), findsOneWidget);
    },
  );

  testWidgets(
    'PassportPhotoScreen renders cleanly on mobile screen dimensions (360x800) without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: PassportPhotoScreen())),
      );
      await tester.pumpAndSettle();

      expect(find.text('Passport & ID Photo Studio'), findsOneWidget);
      expect(find.text('Drag & Drop Portrait or Selfie Here'), findsOneWidget);
      expect(find.text('Browse Photo'), findsOneWidget);
      expect(find.text('Take Photo'), findsOneWidget);
    },
  );

  testWidgets(
    'DocumentScannerScreen renders cleanly on mobile screen dimensions (360x800 & 340x760) without overflow',
    (tester) async {
      for (final size in [const Size(360, 800), const Size(340, 760)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          const ProviderScope(child: MaterialApp(home: DocumentScannerScreen())),
        );
        await tester.pumpAndSettle();

        expect(find.text('Smart Document Scanner'), findsOneWidget);
        expect(find.text('Smart Camera Scan (Auto-Capture)'), findsOneWidget);
        expect(find.text('Browse Images / Pages'), findsOneWidget);
        expect(find.text('Smart Edge Detection'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
}
