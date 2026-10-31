import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/features/image_compressor/presentation/image_compressor_screen.dart';
import 'package:image_to_pdf/features/image_converter/presentation/image_converter_screen.dart';
import 'package:image_to_pdf/features/image_resizer/presentation/image_resizer_screen.dart';
import 'package:image_to_pdf/features/image_to_pdf/presentation/image_to_pdf_screen.dart';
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

      expect(find.text('Image Compressor'), findsOneWidget);
      expect(find.text('Compression Strategy'), findsOneWidget);
      expect(find.text('Compress 0 Images'), findsOneWidget);
    },
  );
}
