import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:image_to_pdf/features/pdf_tools/domain/models/pdf_target_compression_config.dart';
import 'package:image_to_pdf/features/pdf_tools/domain/services/pdf_target_compressor_service.dart';
import 'package:image_to_pdf/features/pdf_tools/presentation/widgets/pdf_target_compress_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late String testPdfPath;

  setUpAll(() async {
    tempDir = Directory.systemTemp.createTempSync('pdf_target_test_');

    // Create a realistic sample PDF with 2 pages containing high-res image content
    final doc = pw.Document();
    for (int p = 1; p <= 2; p++) {
      final sampleImg = img.Image(width: 800, height: 1100);
      img.fill(sampleImg, color: img.ColorRgb8(240, 240, 240));
      for (int y = 50; y < 1000; y += 40) {
        img.drawLine(
          sampleImg,
          x1: 50,
          y1: y,
          x2: 750,
          y2: y,
          color: img.ColorRgb8(30, 40, 60),
        );
      }
      final jpgBytes = Uint8List.fromList(img.encodeJpg(sampleImg, quality: 95));
      final memImg = pw.MemoryImage(jpgBytes);

      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (ctx) => pw.Center(child: pw.Image(memImg)),
        ),
      );
    }

    final rawBytes = await doc.save();
    testPdfPath = '${tempDir.path}/test_scan_document.pdf';
    File(testPdfPath).writeAsBytesSync(rawBytes, flush: true);
  });

  tearDownAll(() {
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  group('Indian Government Portal Presets & Models', () {
    test('Official Indian Gov Portal presets include all major ceilings', () {
      final presets = GovPortalPreset.officialPresets;
      expect(presets.length, greaterThanOrEqualTo(7));

      final sizes = presets.map((p) => p.targetSizeKb).toList();
      expect(sizes.contains(100), isTrue); // UPSC/SSC ID
      expect(sizes.contains(200), isTrue); // UPSC/SSC Cert
      expect(sizes.contains(300), isTrue); // Passport Seva
      expect(sizes.contains(500), isTrue); // EPFO UAN
      expect(sizes.contains(1024), isTrue); // ITR / GST
      expect(sizes.contains(2048), isTrue); // Courts
      expect(sizes.contains(5120), isTrue); // GeM Tenders

      for (final p in presets) {
        expect(p.tag.isNotEmpty, isTrue);
        expect(p.description.isNotEmpty, isTrue);
      }
    });

    test('PdfTargetCompressParams correctly computes byte budget', () {
      const params = PdfTargetCompressParams(
        inputPath: 'test.pdf',
        outputPath: 'out.pdf',
        targetSizeKb: 200,
      );
      expect(params.targetSizeBytes, equals(200 * 1024));
    });
  });

  group('PdfTargetCompressorService Core Execution Tests', () {
    test('Tier 1: Instant Lossless Pass triggers when input is already below target', () async {
      final originalSize = File(testPdfPath).lengthSync();
      final generousTargetKb = (originalSize ~/ 1024) + 500;
      final outPath = '${tempDir.path}/out_lossless.pdf';

      final result = await PdfTargetCompressorService.compressToTargetSize(
        PdfTargetCompressParams(
          inputPath: testPdfPath,
          outputPath: outPath,
          targetSizeKb: generousTargetKb,
        ),
      );

      expect(result.isSuccess, isTrue);
      expect(result.wasLossless, isTrue);
      expect(result.targetAchieved, isTrue);
      expect(File(outPath).existsSync(), isTrue);
      expect(File(outPath).lengthSync(), lessThanOrEqualTo(generousTargetKb * 1024));
    });

    test('Non-existent file returns clean failure without throwing unhandled exception', () async {
      final result = await PdfTargetCompressorService.compressToTargetSize(
        const PdfTargetCompressParams(
          inputPath: 'non_existent_file.pdf',
          outputPath: 'invalid_out.pdf',
          targetSizeKb: 200,
        ),
      );

      expect(result.isSuccess, isFalse);
      expect(result.errorMessage, contains('does not exist'));
    });
  });

  group('PdfTargetCompressDialog UI Tests', () {
    testWidgets('PdfTargetCompressDialog renders presets without overflow on compact 340x800 screen',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(340, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: PdfTargetCompressDialog(
                inputPath: testPdfPath,
                outputPath: '${tempDir.path}/out_dialog_test.pdf',
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify header and preset chips are rendered
      expect(find.text('Target-Size PDF Compressor'), findsOneWidget);
      expect(find.text('100 KB'), findsOneWidget);
      expect(find.text('200 KB'), findsOneWidget);
      expect(find.text('500 KB'), findsOneWidget);
      expect(find.text('1 MB'), findsOneWidget);
      expect(find.text('Custom'), findsOneWidget);

      // Verify quality strategy radios are rendered
      expect(find.text('Smart Auto (Recommended)'), findsOneWidget);
    });

    testWidgets('Tapping Custom chip reveals numeric input and KB/MB switch',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: PdfTargetCompressDialog(
                inputPath: testPdfPath,
                outputPath: '${tempDir.path}/out_dialog_test2.pdf',
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Ensure Custom chip is scrolled into view and tap it
      await tester.ensureVisible(find.text('Custom'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();

      // Verify text field appears
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('KB'), findsOneWidget);
      expect(find.text('MB'), findsOneWidget);
    });
  });
}
