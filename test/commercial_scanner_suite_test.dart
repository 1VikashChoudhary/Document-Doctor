import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/features/document_scanner/domain/models/document_quad_corners.dart';
import 'package:image_to_pdf/features/document_scanner/domain/services/document_scanner_service.dart';
import 'package:image_to_pdf/features/document_scanner/domain/services/id_card_stitcher_service.dart';
import 'package:image_to_pdf/features/document_scanner/presentation/document_scanner_dialog.dart';
import 'package:image_to_pdf/features/document_scanner/presentation/document_scanner_screen.dart';
import 'package:image_to_pdf/features/document_scanner/presentation/smart_camera_scanner_screen.dart';
import 'package:image_to_pdf/features/settings/data/settings_controller.dart';
import 'package:image_to_pdf/main.dart';
import 'package:path/path.dart' as p;

bool _pointInQuad(double x, double y, List<math.Point<double>> q) {
  bool? sign;
  for (int i = 0; i < 4; i++) {
    final a = q[i];
    final b = q[(i + 1) & 3];
    final cross = (b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x);
    if (cross.abs() < 1e-6) continue;
    final pos = cross > 0;
    sign ??= pos;
    if (sign != pos) return false;
  }
  return true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late String shadowedDocPath;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('commercial_scanner_suite_');

    // Build a 600x800 realistic skewed document on a dark wooden desk with a
    // heavy diagonal phone shadow across the bottom-right half of the paper.
    const w = 600;
    const h = 800;
    final scene = img.Image(width: w, height: h);
    final quad = <math.Point<double>>[
      const math.Point(78.0, 92.0),
      const math.Point(524.0, 74.0),
      const math.Point(546.0, 716.0),
      const math.Point(60.0, 704.0),
    ];

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        // Diagonal illumination gradient simulating harsh overhead lamp + phone shadow:
        // top-left illumination ~ 1.0, bottom-right shadow ~ 0.48
        final t = ((x / w) * 0.55 + (y / h) * 0.45).clamp(0.0, 1.0);
        final illum = 1.0 - 0.52 * (1.0 / (1.0 + math.exp(-10.0 * (t - 0.52))));

        if (_pointInQuad(x.toDouble(), y.toDouble(), quad)) {
          // Warm off-white paper under shadow
          int r = (244 * illum).round().clamp(0, 255);
          int g = (241 * illum).round().clamp(0, 255);
          int b = (232 * illum).round().clamp(0, 255);

          // Simulated horizontal dark ink text lines inside paper
          final inTextMargin = x > 125 && x < 485 && y > 160 && y < 650;
          if (inTextMargin && (y % 34 < 5) && ((x * 13 + y * 7) % 19 != 0)) {
            r = (28 * illum).round().clamp(0, 255);
            g = (30 * illum).round().clamp(0, 255);
            b = (38 * illum).round().clamp(0, 255);
          }
          scene.setPixelRgb(x, y, r, g, b);
        } else {
          // Textured dark walnut desk background
          final grain = ((math.sin(y * 0.25 + x * 0.04) * 10)).round();
          final r = ((72 + grain) * (0.75 + 0.25 * illum)).round().clamp(0, 255);
          final g = ((54 + grain) * (0.75 + 0.25 * illum)).round().clamp(0, 255);
          final b = ((42 + grain) * (0.75 + 0.25 * illum)).round().clamp(0, 255);
          scene.setPixelRgb(x, y, r, g, b);
        }
      }
    }

    shadowedDocPath = p.join(tempDir.path, 'shadowed_skewed_doc.jpg');
    File(shadowedDocPath).writeAsBytesSync(img.encodeJpg(scene, quality: 94));
  });

  tearDownAll(() {
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  group('Commercial Auto-Detection & Illumination Shadow Removal', () {
    test(
      'autoDetectDocument snaps accurately to skewed paper edges despite heavy diagonal shadow',
      () async {
        final res = await DocumentScannerService.autoDetectDocument(
          shadowedDocPath,
        );

        expect(res.wasDetected, isTrue);
        expect(res.confidence, greaterThan(0.55));
        expect(res.imageWidth, equals(600));
        expect(res.imageHeight, equals(800));

        // Expected normalized corners:
        // TL(78/600=0.130, 92/800=0.115), TR(524/600=0.873, 74/800=0.0925)
        // BR(546/600=0.910, 716/800=0.895), BL(60/600=0.100, 704/800=0.880)
        expect((res.corners.topLeft - const Offset(0.130, 0.115)).distance,
            lessThan(0.03));
        expect((res.corners.topRight - const Offset(0.873, 0.0925)).distance,
            lessThan(0.03));
        expect((res.corners.bottomRight - const Offset(0.910, 0.895)).distance,
            lessThan(0.03));
        expect((res.corners.bottomLeft - const Offset(0.100, 0.880)).distance,
            lessThan(0.03));
      },
    );

    test(
      'Magic Color illumination-field division removes heavy shadow while keeping ink dark',
      () async {
        final det = await DocumentScannerService.autoDetectDocument(
          shadowedDocPath,
        );
        final outJpg = p.join(tempDir.path, 'whitened_magic.jpg');

        final scanRes = await DocumentScannerService.scanAndEnhanceDocument(
          DocumentScannerParams(
            inputPath: shadowedDocPath,
            outputPath: outJpg,
            topLeft: det.corners.topLeft,
            topRight: det.corners.topRight,
            bottomRight: det.corners.bottomRight,
            bottomLeft: det.corners.bottomLeft,
            filter: DocumentScanFilter.magicColor,
            exportAsPdf: false,
          ),
        );

        expect(scanRes.isSuccess, isTrue);
        final enhanced = img.decodeImage(File(outJpg).readAsBytesSync())!;

        // Measure top-left lit paper margin vs bottom-right previously shadowed paper margin
        double meanLum(int x0, int y0, int x1, int y1) {
          double sum = 0;
          int count = 0;
          for (int y = y0; y < y1; y++) {
            for (int x = x0; x < x1; x++) {
              final px = enhanced.getPixel(x, y);
              sum += 0.299 * px.r + 0.587 * px.g + 0.114 * px.b;
              count++;
            }
          }
          return sum / count;
        }

        final litPaperLum = meanLum(12, 12, 55, 55);
        final shadowedPaperLum = meanLum(
          enhanced.width - 55,
          enhanced.height - 55,
          enhanced.width - 12,
          enhanced.height - 12,
        );

        // Both lit and formerly 48%-shadowed paper margins must be bright clean white!
        expect(litPaperLum, greaterThan(238.0));
        expect(shadowedPaperLum, greaterThan(235.0));
        expect((litPaperLum - shadowedPaperLum).abs(), lessThan(12.0));

        // Verify dark ink pixels inside the page remain dark & legible
        double minInkLum = 255.0;
        for (int y = 60; y < enhanced.height - 60; y++) {
          for (int x = 80; x < enhanced.width - 80; x += 3) {
            final px = enhanced.getPixel(x, y);
            final lum = 0.299 * px.r + 0.587 * px.g + 0.114 * px.b;
            if (lum < minInkLum) minInkLum = lum;
          }
        }
        expect(minInkLum, lessThan(60.0));
      },
    );

    test(
      'renderLiveDeskewPreview handles 90-degree rotation + perspective flatten cleanly',
      () async {
        final det = await DocumentScannerService.autoDetectDocument(
          shadowedDocPath,
        );
        final rotatedCorners = det.corners.rotate90Clockwise();

        final previewBytes =
            await DocumentScannerService.renderLiveDeskewPreview(
          LivePreviewRenderParams(
            inputPath: shadowedDocPath,
            corners: rotatedCorners,
            filter: DocumentScanFilter.blackAndWhite,
            rotationDegrees: 90,
            maxDimension: 600,
          ),
        );

        expect(previewBytes, isNotNull);
        final previewImg = img.decodeImage(previewBytes!)!;
        // Original doc was portrait (~450x620); rotated 90 degrees should be landscape!
        expect(previewImg.width, greaterThan(previewImg.height));
      },
    );

    test(
      'Grayscale filter completely removes 48% diagonal shadow while preserving crisp dark ink',
      () async {
        final det = await DocumentScannerService.autoDetectDocument(
          shadowedDocPath,
        );
        final outJpg = p.join(tempDir.path, 'leveled_grayscale.jpg');

        final scanRes = await DocumentScannerService.scanAndEnhanceDocument(
          DocumentScannerParams(
            inputPath: shadowedDocPath,
            outputPath: outJpg,
            topLeft: det.corners.topLeft,
            topRight: det.corners.topRight,
            bottomRight: det.corners.bottomRight,
            bottomLeft: det.corners.bottomLeft,
            filter: DocumentScanFilter.grayscale,
            exportAsPdf: false,
          ),
        );

        expect(scanRes.isSuccess, isTrue);
        final enhanced = img.decodeImage(File(outJpg).readAsBytesSync())!;

        double meanLum(int x0, int y0, int x1, int y1) {
          double sum = 0;
          int count = 0;
          for (int y = y0; y < y1; y++) {
            for (int x = x0; x < x1; x++) {
              final px = enhanced.getPixel(x, y);
              sum += px.r.toDouble();
              count++;
            }
          }
          return sum / count;
        }

        final litPaperLum = meanLum(12, 12, 55, 55);
        final shadowedPaperLum = meanLum(
          enhanced.width - 55,
          enhanced.height - 55,
          enhanced.width - 12,
          enhanced.height - 12,
        );

        expect(litPaperLum, greaterThan(238.0));
        expect(shadowedPaperLum, greaterThan(235.0));
        expect((litPaperLum - shadowedPaperLum).abs(), lessThan(12.0));

        double minInkLum = 255.0;
        for (int y = 60; y < enhanced.height - 60; y++) {
          for (int x = 80; x < enhanced.width - 80; x += 3) {
            final lum = enhanced.getPixel(x, y).r.toDouble();
            if (lum < minInkLum) minInkLum = lum;
          }
        }
        expect(minInkLum, lessThan(55.0));
      },
    );

    test(
      'Color Pro filter levels shadows while preserving natural pastel ID/certificate tint',
      () async {
        const w = 420;
        const h = 280;
        final cardImg = img.Image(width: w, height: h);
        for (int y = 0; y < h; y++) {
          for (int x = 0; x < w; x++) {
            // Diagonal illumination drop from 1.0 down to 0.52
            final illum = 1.0 - 0.48 * ((x / w) * 0.6 + (y / h) * 0.4);
            // Pastel sky-blue ID security card surface
            int r = (196 * illum).round().clamp(0, 255);
            int g = (224 * illum).round().clamp(0, 255);
            int b = (248 * illum).round().clamp(0, 255);
            if (x > 50 && x < 360 && y > 70 && y < 210 && (y % 28 < 4)) {
              r = (24 * illum).round();
              g = (28 * illum).round();
              b = (40 * illum).round();
            }
            cardImg.setPixelRgb(x, y, r, g, b);
          }
        }

        final inPath = p.join(tempDir.path, 'pastel_id_card.png');
        final outPath = p.join(tempDir.path, 'pastel_id_color_pro.png');
        File(inPath).writeAsBytesSync(img.encodePng(cardImg));

        final res = await DocumentScannerService.scanAndEnhanceDocument(
          DocumentScannerParams(
            inputPath: inPath,
            outputPath: outPath,
            topLeft: Offset.zero,
            topRight: const Offset(1, 0),
            bottomRight: const Offset(1, 1),
            bottomLeft: const Offset(0, 1),
            filter: DocumentScanFilter.colorPro,
            exportAsPdf: false,
          ),
        );

        expect(res.isSuccess, isTrue);
        final out = img.decodeImage(File(outPath).readAsBytesSync())!;

        // Sample top-left lit pastel corner vs bottom-right shadowed pastel corner
        final tl = out.getPixel(20, 20);
        final br = out.getPixel(w - 20, h - 20);
        final tlLum = 0.299 * tl.r + 0.587 * tl.g + 0.114 * tl.b;
        final brLum = 0.299 * br.r + 0.587 * br.g + 0.114 * br.b;

        // Shadow is leveled evenly across the card
        expect((tlLum - brLum).abs(), lessThan(10.0));
        // Authentic pastel blue chroma (B > R) is preserved, NOT bleached to 255 white!
        expect(tl.b - tl.r, greaterThan(22));
        expect(br.b - br.r, greaterThan(22));
      },
    );

    test(
      'Magic Color tone curve is C1-continuous across paper transition with zero step banding',
      () async {
        const w = 320;
        const h = 120;
        final ramp = img.Image(width: w, height: h);
        for (int y = 0; y < h; y++) {
          for (int x = 0; x < w; x++) {
            // Top & bottom borders at 250 white anchor uniform bg=250 across the sheet;
            // center band sweeps smoothly from 165 to 250 across 320 columns.
            final v = (y < 24 || y >= h - 24)
                ? 250
                : (165.0 + 85.0 * (x / (w - 1))).round();
            ramp.setPixelRgb(x, y, v, v, v);
          }
        }
        final inPath = p.join(tempDir.path, 'smooth_ramp_in.png');
        final outPath = p.join(tempDir.path, 'smooth_ramp_magic.png');
        File(inPath).writeAsBytesSync(img.encodePng(ramp));

        final res = await DocumentScannerService.scanAndEnhanceDocument(
          DocumentScannerParams(
            inputPath: inPath,
            outputPath: outPath,
            topLeft: Offset.zero,
            topRight: const Offset(1, 0),
            bottomRight: const Offset(1, 1),
            bottomLeft: const Offset(0, 1),
            filter: DocumentScanFilter.magicColor,
            exportAsPdf: false,
          ),
        );
        expect(res.isSuccess, isTrue);
        final out = img.decodeImage(File(outPath).readAsBytesSync())!;

        double maxStep = 0.0;
        const midY = h ~/ 2;
        for (int x = 1; x < out.width; x++) {
          final prev = out.getPixel(x - 1, midY).r.toDouble();
          final curr = out.getPixel(x, midY).r.toDouble();
          final step = (curr - prev).abs();
          if (step > maxStep) {
            maxStep = step;
          }
        }
        expect(maxStep, lessThanOrEqualTo(3.5));
      },
    );
  });

  group('Commercial UI Alignment & Scanner Studio Widgets', () {
    testWidgets(
      '6-tab mobile bottom navigation aligns all icons & labels on identical baselines even at 340px width',
      (tester) async {
        tester.view.physicalSize = const Size(340, 780);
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

        final labels = [
          'Home',
          'Scanner',
          'To PDF',
          'Image Tools',
          'PDF Tools',
          'History',
        ];

        double? baselineCenterY;
        for (final label in labels) {
          final finder = find.text(label);
          expect(finder, findsWidgets, reason: 'Missing nav tab $label');
          // Bottom navigation bar renders below AppBar in the widget tree
          final rect = tester.getRect(finder.last);
          // Single-line text inside 14px FittedBox must never wrap to 2 lines
          expect(rect.height, lessThanOrEqualTo(20.0),
              reason: '$label wrapped onto multiple lines');
          baselineCenterY ??= rect.center.dy;
          expect(
            (rect.center.dy - baselineCenterY).abs(),
            lessThan(1.5),
            reason: '$label is vertically misaligned with sibling tabs',
          );
        }
      },
    );

    testWidgets(
      'DocumentScannerDialog renders precision quad studio, rotates, and switches to Enhanced preview',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () {
                      showDialog<void>(
                        context: context,
                        builder: (_) => DocumentScannerDialog(
                          imagePath: shadowedDocPath,
                          defaultOutputDirectory: tempDir.path,
                        ),
                      );
                    },
                    child: const Text('Open Dialog'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Dialog'));
        await tester.pump();
        await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 350)),
        );
        await tester.pump();

        expect(find.text('Document Scanner & Deskew'), findsOneWidget);
        expect(find.text('Edges'), findsOneWidget);
        expect(find.text('Enhanced'), findsOneWidget);
        expect(find.text('Apply & Save'), findsOneWidget);

        // Rotate 90°
        await tester.tap(find.byTooltip('Rotate 90°'));
        await tester.pump();

        // Switch format toggle to JPG
        await tester.tap(find.text('JPG'));
        await tester.pump();

        // Switch to Enhanced mode
        await tester.tap(find.text('Enhanced'));
        await tester.pump();
        await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 450)),
        );
        await tester.pump();

        final exc = tester.takeException();
        if (exc != null) {
          // ignore: avoid_print
          print('TAKEN EXCEPTION: $exc');
          if (exc is FlutterError) {
            // ignore: avoid_print
            print(exc.toStringDeep());
          }
        }
        expect(exc, isNull);
      },
    );

    testWidgets(
      'DocumentScannerScreen studio provides prominent New Scan button and action modal',
      (tester) async {
        bool didTap = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NewScanOptionTile(
                icon: Icons.camera_enhance_rounded,
                iconColor: const Color(0xFF10B981),
                title: 'Smart Camera Scan',
                subtitle: 'Live edge boundary lock',
                badge: 'AUTO',
                badgeColor: const Color(0xFF10B981),
                onTap: () => didTap = true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Smart Camera Scan'), findsOneWidget);
        expect(find.text('AUTO'), findsOneWidget);
        await tester.tap(find.text('Smart Camera Scan'));
        await tester.pump();
        expect(didTap, isTrue);
      },
    );

    testWidgets(
      'DocumentScannerScreen renders commercial hero card, quick presets, and studio cards cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(home: DocumentScannerScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Smart Document Scanner'), findsOneWidget);
        expect(find.text('Smart Camera Scan (Auto-Capture)'), findsOneWidget);
        expect(find.text('Browse Images / Pages'), findsOneWidget);
        expect(find.text('Quick Capture Modes'), findsOneWidget);
        expect(find.text('A4 Document'), findsOneWidget);
        expect(find.text('Receipt / Invoice'), findsOneWidget);
        expect(find.text('ID / Passport'), findsOneWidget);
        expect(find.text('Book / Notes'), findsOneWidget);
        final exc = tester.takeException();
        if (exc != null) {
          // ignore: avoid_print
          print('TAKEN EXCEPTION: $exc');
          if (exc is FlutterError) {
            // ignore: avoid_print
            print(exc.toStringDeep());
          }
        }
        expect(exc, isNull);
      },
    );

    testWidgets(
      'SmartCameraScannerScreen renders dedicated 3-zone uncropped HUD & dock without overflow on 340px width',
      (tester) async {
        expect(
          ScannerCapturePreset.idCard.defaultFilter,
          equals(DocumentScanFilter.colorPro),
        );

        tester.view.physicalSize = const Size(340, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          const MaterialApp(
            home: SmartCameraScannerScreen(
              initialPreset: ScannerCapturePreset.idCard,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 80));

        expect(find.text('AUTO-CAPTURE'), findsOneWidget);
        expect(find.text('1-PAGE'), findsOneWidget);
        expect(find.text('Document'), findsOneWidget);
        expect(find.text('Receipt'), findsOneWidget);
        expect(find.text('ID / Card'), findsOneWidget);
        expect(find.text('Book / Notes'), findsOneWidget);
        expect(find.text('Gallery'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Unmount cleanly so repeating smoothTicker & worker isolate dispose deterministically
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    test(
      'IdCardStitcherService stitches Front and Back ID cards onto 300-DPI A4 sheet with correct centering',
      () async {
        final frontImg = img.Image(width: 600, height: 378);
        img.fill(frontImg, color: img.ColorRgb8(220, 240, 255));
        img.fillRect(
          frontImg,
          x1: 30,
          y1: 40,
          x2: 150,
          y2: 200,
          color: img.ColorRgb8(100, 150, 200),
        );
        final frontPath = p.join(tempDir.path, 'test_id_front.jpg');
        await File(frontPath).writeAsBytes(img.encodeJpg(frontImg, quality: 90));

        final backImg = img.Image(width: 600, height: 378);
        img.fill(backImg, color: img.ColorRgb8(250, 245, 235));
        img.fillRect(
          backImg,
          x1: 50,
          y1: 220,
          x2: 550,
          y2: 320,
          color: img.ColorRgb8(40, 40, 40),
        );
        final backPath = p.join(tempDir.path, 'test_id_back.jpg');
        await File(backPath).writeAsBytes(img.encodeJpg(backImg, quality: 90));

        final outPath = p.join(tempDir.path, 'test_id_stitched_a4.jpg');
        final resultPath = await IdCardStitcherService.stitchIdCardsToA4(
          IdCardStitchParams(
            frontImagePath: frontPath,
            backImagePath: backPath,
            filter: DocumentScanFilter.colorPro,
            outputPath: outPath,
            addFoldGuide: true,
          ),
        );

        expect(File(resultPath).existsSync(), isTrue);
        final resultBytes = await File(resultPath).readAsBytes();
        final stitched = img.decodeJpg(resultBytes);
        expect(stitched, isNotNull);
        expect(stitched!.width, equals(IdCardStitcherService.a4Width));
        expect(stitched.height, equals(IdCardStitcherService.a4Height));

        // Top margin should be pure white A4 background
        final topPixel = stitched.getPixel(1240, 100);
        expect(topPixel.r, equals(255));
        expect(topPixel.g, equals(255));
        expect(topPixel.b, equals(255));

        // Front card area should have colored pixels
        final frontPixel = stitched.getPixel(1240, 1000);
        expect(frontPixel.r, isNot(equals(255)));
      },
    );

    test(
      'IdCardStitcherService generates fast in-memory preview with custom rotation and quad corners',
      () async {
        final frontPath = p.join(tempDir.path, 'test_id_front.jpg');
        final backPath = p.join(tempDir.path, 'test_id_back.jpg');

        final previewBytes = await IdCardStitcherService.generateA4PreviewBytes(
          IdCardStitchParams(
            frontImagePath: frontPath,
            backImagePath: backPath,
            frontCorners: const DocumentQuadCorners(
              topLeft: Offset(0.05, 0.05),
              topRight: Offset(0.95, 0.05),
              bottomRight: Offset(0.95, 0.95),
              bottomLeft: Offset(0.05, 0.95),
            ),
            backCorners: const DocumentQuadCorners(
              topLeft: Offset(0.1, 0.1),
              topRight: Offset(0.9, 0.1),
              bottomRight: Offset(0.9, 0.9),
              bottomLeft: Offset(0.1, 0.9),
            ),
            frontRotationDegrees: 0,
            backRotationDegrees: 0,
            frontFilter: DocumentScanFilter.colorPro,
            backFilter: DocumentScanFilter.magicColor,
            outputPath: '',
            addFoldGuide: true,
          ),
          maxDimension: 800,
        );

        expect(previewBytes, isNotEmpty);
        final previewImg = img.decodeJpg(previewBytes);
        expect(previewImg, isNotNull);
        expect(previewImg!.height, equals(800));
        expect(previewImg.width, lessThan(800)); // portrait A4 aspect ratio
      },
    );
  });
}
