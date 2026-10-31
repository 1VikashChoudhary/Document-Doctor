import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/features/common/widgets/drop_target_zone.dart';
import 'package:image_to_pdf/features/image_to_pdf/presentation/image_to_pdf_screen.dart';
import 'package:image_to_pdf/features/settings/data/settings_controller.dart';
import 'package:image_to_pdf/main.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDir;
  late String testImagePath;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('imagetopdf_widget_test_');
    testImagePath = p.join(tempDir.path, 'test_image_1.png');
    final image = img.Image(width: 100, height: 100);
    img.fill(image, color: img.ColorRgb8(255, 0, 0));
    File(testImagePath).writeAsBytesSync(img.encodePng(image));
  });

  tearDownAll(() {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  testWidgets(
    'Home screen renders Browse Files and Browse Folder buttons cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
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
          child: const ImageToPdfApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Browse Files'), findsOneWidget);
      expect(find.text('Browse Folder'), findsOneWidget);
    },
  );

  testWidgets('DropTargetZone renders buttons properly', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DropTargetZone(onFilesDropped: (_) {})),
      ),
    );
    await tester.pump();

    expect(find.text('Browse Files'), findsOneWidget);
    expect(find.text('Browse Folder'), findsOneWidget);
  });

  testWidgets(
    'ImageToPdfScreen handles didUpdateWidget when initialFiles are pushed',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      bool consumed = false;

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: ImageToPdfScreen(initialFiles: null)),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verify initially empty state
      expect(find.text('Drag & Drop Images to Start'), findsOneWidget);

      // Push initialFiles via didUpdateWidget
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: ImageToPdfScreen(
              initialFiles: [testImagePath],
              onInitialFilesConsumed: () {
                consumed = true;
              },
            ),
          ),
        ),
      );

      // Allow async image loading
      for (int i = 0; i < 30; i++) {
        await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 50));
        if (find.text('test_image_1.png').evaluate().isNotEmpty) break;
      }

      expect(consumed, isTrue);
      expect(find.text('test_image_1.png'), findsOneWidget);
    },
  );
}
