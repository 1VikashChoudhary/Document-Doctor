import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/core/constants/app_constants.dart';
import 'package:image_to_pdf/core/localization/app_localizations.dart';
import 'package:image_to_pdf/core/models/app_image_file.dart';
import 'package:image_to_pdf/core/services/file_service.dart';
import 'package:image_to_pdf/core/theme/app_theme.dart';
import 'package:image_to_pdf/features/common/widgets/digital_signature_dialog.dart';
import 'package:image_to_pdf/features/common/widgets/image_preview_dialog.dart';
import 'package:image_to_pdf/features/dashboard/presentation/dashboard_screen.dart';
import 'package:image_to_pdf/features/document_scanner/presentation/document_scanner_dialog.dart';
import 'package:image_to_pdf/features/document_scanner/presentation/document_scanner_screen.dart';
import 'package:image_to_pdf/features/history/data/history_repository.dart';
import 'package:image_to_pdf/features/history/domain/models/history_entry.dart';
import 'package:image_to_pdf/features/history/presentation/history_screen.dart';
import 'package:image_to_pdf/features/image_resizer/domain/models/resizer_config.dart';
import 'package:image_to_pdf/features/image_tools/presentation/image_tools_screen.dart';
import 'package:image_to_pdf/features/image_to_pdf/presentation/image_to_pdf_screen.dart';
import 'package:image_to_pdf/features/pdf_tools/presentation/pdf_tools_screen.dart';
import 'package:image_to_pdf/features/settings/data/settings_controller.dart';
import 'package:image_to_pdf/features/settings/presentation/settings_screen.dart';
import 'package:path/path.dart' as p;

class _FakeHistoryNotifier extends HistoryNotifier {
  final List<HistoryEntry> initialEntries;

  _FakeHistoryNotifier(this.initialEntries);

  @override
  List<HistoryEntry> build() => List.from(initialEntries);
}

Widget _wrapWithStudioApp(
  Widget child, {
  List<HistoryEntry>? historyEntries,
  AppSettings settings = const AppSettings(
    hasAcceptedDisclaimer: true,
    themeMode: ThemeMode.dark,
    isOledBlack: true,
  ),
}) {
  final accent = Color(settings.accentColorValue);
  return ProviderScope(
    overrides: [
      settingsProvider.overrideWith(() => SettingsNotifier(settings)),
      if (historyEntries != null)
        historyListProvider.overrideWith(
          () => _FakeHistoryNotifier(historyEntries),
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
      theme: AppTheme.getLightTheme(accentColor: accent),
      darkTheme: AppTheme.getDarkTheme(
        isOled: settings.isOledBlack,
        accentColor: accent,
      ),
      themeMode: settings.themeMode,
      home: child,
    ),
  );
}

void main() {
  late Directory tempDir;
  late String sampleImgPath;
  late Uint8List samplePngBytes;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('premium_studio_suite_test_');
    sampleImgPath = p.join(tempDir.path, 'sample_doc.png');
    final canvas = img.Image(width: 240, height: 180);
    img.fill(canvas, color: img.ColorRgb8(245, 247, 250));
    img.fillRect(
      canvas,
      x1: 30,
      y1: 30,
      x2: 210,
      y2: 150,
      color: img.ColorRgb8(30, 64, 175),
    );
    samplePngBytes = Uint8List.fromList(img.encodePng(canvas));
    File(sampleImgPath).writeAsBytesSync(samplePngBytes);
  });

  tearDownAll(() {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  group('Obsidian Studio Premium UI & Regression Bugfix Suite', () {
    testWidgets(
      'HistoryScreen supports Scan & Passport category chips and live search filtering',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final entries = [
          HistoryEntry(
            id: 'h1',
            operationType: 'Smart Document Scanner',
            inputFiles: [sampleImgPath],
            outputFile: p.join(tempDir.path, 'scan_invoice_2026.pdf'),
            inputTotalBytes: 420000,
            outputBytes: 180000,
            timestamp: DateTime.now(),
            duration: const Duration(milliseconds: 145),
            isSuccess: true,
            notes: '3 pages • Magic Color',
          ),
          HistoryEntry(
            id: 'h2',
            operationType: 'Passport Photo',
            inputFiles: [sampleImgPath],
            outputFile: p.join(tempDir.path, 'passport_4r_sheet.jpg'),
            inputTotalBytes: 500000,
            outputBytes: 310000,
            timestamp: DateTime.now(),
            duration: const Duration(milliseconds: 210),
            isSuccess: true,
            notes: 'US Passport 2x2 • 300 DPI',
          ),
          HistoryEntry(
            id: 'h3',
            operationType: 'Image Compressor',
            inputFiles: [sampleImgPath],
            outputFile: p.join(tempDir.path, 'compressed_banner.jpg'),
            inputTotalBytes: 800000,
            outputBytes: 195000,
            timestamp: DateTime.now(),
            duration: const Duration(milliseconds: 95),
            isSuccess: true,
          ),
        ];

        await tester.pumpWidget(
          _wrapWithStudioApp(const HistoryScreen(), historyEntries: entries),
        );
        await tester.pumpAndSettle();

        // All 3 items visible initially
        expect(find.text('scan_invoice_2026.pdf'), findsOneWidget);
        expect(find.text('passport_4r_sheet.jpg'), findsOneWidget);
        expect(find.text('compressed_banner.jpg'), findsOneWidget);

        // Filter by 'Scan'
        await tester.tap(find.widgetWithText(ChoiceChip, 'Scan'));
        await tester.pumpAndSettle();
        expect(find.text('scan_invoice_2026.pdf'), findsOneWidget);
        expect(find.text('passport_4r_sheet.jpg'), findsNothing);
        expect(find.text('compressed_banner.jpg'), findsNothing);

        // Filter by 'Passport'
        await tester.tap(find.widgetWithText(ChoiceChip, 'Passport'));
        await tester.pumpAndSettle();
        expect(find.text('passport_4r_sheet.jpg'), findsOneWidget);
        expect(find.text('scan_invoice_2026.pdf'), findsNothing);

        // Return to 'All' and search by filename/notes
        await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Magic Color');
        await tester.pumpAndSettle();
        expect(find.text('scan_invoice_2026.pdf'), findsOneWidget);
        expect(find.text('passport_4r_sheet.jpg'), findsNothing);
      },
    );

    testWidgets(
      'ImagePreviewDialog rotates live inside dialog and fits narrow 340px mobile width',
      (tester) async {
        tester.view.physicalSize = const Size(340, 760);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        int rightRotations = 0;
        final appFile = AppImageFile(
          id: 'img1',
          path: sampleImgPath,
          name: 'sample_doc.png',
          format: 'PNG',
          sizeBytes: samplePngBytes.length,
          width: 240,
          height: 180,
          thumbnailBytes: samplePngBytes,
        );

        await tester.pumpWidget(
          _wrapWithStudioApp(
            Scaffold(
              body: ImagePreviewDialog(
                imageFile: appFile,
                onRotateLeft: () {},
                onRotateRight: () => rightRotations++,
                onDelete: () {},
              ),
            ),
          ),
        );
        await tester.pump();

        RotatedBox rotatedBox = tester.widget<RotatedBox>(
          find.byType(RotatedBox),
        );
        expect(rotatedBox.quarterTurns, 0);

        await tester.tap(find.text('Rotate Right (90°)'));
        await tester.pump();

        expect(rightRotations, 1);
        rotatedBox = tester.widget<RotatedBox>(find.byType(RotatedBox));
        expect(rotatedBox.quarterTurns, 1);
      },
    );

    testWidgets(
      'DocumentScannerDialog honors lockExportFormat=true and initialExportAsPdf=false for ImageToPdf import',
      (tester) async {
        tester.view.physicalSize = const Size(1100, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          _wrapWithStudioApp(
            Scaffold(
              body: DocumentScannerDialog(
                imagePath: sampleImgPath,
                defaultOutputDirectory: tempDir.path,
                initialExportAsPdf: false,
                lockExportFormat: true,
                confirmLabel: 'Import Page',
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Import Page'), findsOneWidget);
        expect(find.text('PDF Document'), findsNothing);
      },
    );

    testWidgets(
      'DigitalSignatureDialog renders cleanly at 340px mobile width and captures strokes',
      (tester) async {
        tester.view.physicalSize = const Size(340, 760);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          _wrapWithStudioApp(const Scaffold(body: DigitalSignatureDialog())),
        );
        await tester.pumpAndSettle();

        final gestureDetector = find.descendant(
          of: find.byType(DigitalSignatureDialog),
          matching: find.byType(GestureDetector),
        );
        expect(gestureDetector, findsWidgets);

        await tester.drag(gestureDetector.first, const Offset(60, 25));
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'ResizerConfig calculateDimensions reflects live custom dimensions and percentage presets accurately',
      () {
        const customCfg = ResizerConfig(
          mode: ResizeMode.exactDimensions,
          targetWidth: 1080,
          targetHeight: 1080,
          lockAspectRatio: false,
        );
        final customDims = customCfg.calculateDimensions(4000, 3000);
        expect((customDims.width, customDims.height), (1080, 1080));

        const pctCfg = ResizerConfig(
          mode: ResizeMode.percentage,
          percentage: 25,
        );
        final pctDims = pctCfg.calculateDimensions(2000, 1000);
        expect((pctDims.width, pctDims.height), (500, 250));
      },
    );

    testWidgets(
      'All upgraded Obsidian Studio screens render without overflow in OLED Dark theme at ultra-compact 340x800',
      (tester) async {
        tester.view.physicalSize = const Size(340, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final screens = <Widget>[
          DashboardScreen(
            onNavigate: (tabIndex, {int subTab = 0}) {},
            onQuickImport: (_) {},
          ),
          const DocumentScannerScreen(),
          const ImageToPdfScreen(),
          const ImageToolsScreen(),
          const PdfToolsScreen(),
          const HistoryScreen(),
          const SettingsScreen(),
        ];

        for (final screen in screens) {
          await tester.pumpWidget(_wrapWithStudioApp(screen));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      },
    );

    test(
      'Document Doctor brand constants, localizations, and output folder labels are consistent',
      () {
        expect(AppConstants.appName, 'Document Doctor');
        for (final locale in AppLocalizations.supportedLocales) {
          final l10n = AppLocalizations(locale);
          expect(l10n.appName, 'Document Doctor');
        }
        expect(
          FileService.getFriendlyDirectoryLabel(
            '/storage/emulated/0/Download/DocumentDoctor',
          ),
          'Downloads / DocumentDoctor',
        );
        expect(
          FileService.getFriendlyDirectoryLabel(
            r'C:\Users\demo\Downloads\DocumentDoctor_Output',
          ),
          'Downloads / DocumentDoctor',
        );
      },
    );
  });
}
