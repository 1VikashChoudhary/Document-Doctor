import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_pdf/core/localization/app_localizations.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_to_pdf/features/common/widgets/drop_target_zone.dart';
import 'package:image_to_pdf/features/image_compressor/presentation/image_compressor_screen.dart';
import 'package:image_to_pdf/features/image_converter/presentation/image_converter_screen.dart';
import 'package:image_to_pdf/features/image_resizer/presentation/image_resizer_screen.dart';
import 'package:image_to_pdf/features/image_to_pdf/presentation/image_to_pdf_screen.dart';
import 'package:image_to_pdf/features/passport_photo/presentation/passport_photo_screen.dart';
import 'package:image_to_pdf/features/settings/data/settings_controller.dart';

Widget createTestContainer(Widget child) {
  return ProviderScope(
    overrides: [
      settingsProvider.overrideWith(
        () => SettingsNotifier(
          const AppSettings(hasAcceptedDisclaimer: true),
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
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  group('Zero Duplicate Buttons Tests Across All Screens', () {
    testWidgets('ImageToPdfScreen has no duplicate buttons on empty state', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      await tester.pumpWidget(createTestContainer(const ImageToPdfScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(DropTargetZone), findsOneWidget);
      // Header Add Images button must not be present when image list is empty
      expect(find.text('Add Images'), findsNothing);
      // Camera button is present only once (inside DropTargetZone)
      expect(find.text('Camera'), findsOneWidget);
    });

    testWidgets('ImageConverterScreen has no duplicate buttons on empty state', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      await tester.pumpWidget(createTestContainer(const ImageConverterScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(DropTargetZone), findsOneWidget);
      expect(find.text('Add Images'), findsNothing);
      expect(find.text('Camera'), findsOneWidget);
    });

    testWidgets('ImageResizerScreen has no duplicate buttons on empty state', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      await tester.pumpWidget(createTestContainer(const ImageResizerScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(DropTargetZone), findsOneWidget);
      expect(find.text('Add Images'), findsNothing);
      expect(find.text('Camera'), findsOneWidget);
    });

    testWidgets('ImageCompressorScreen has no duplicate buttons on empty state', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      await tester.pumpWidget(createTestContainer(const ImageCompressorScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(DropTargetZone), findsOneWidget);
      expect(find.text('Add Images'), findsNothing);
      expect(find.text('Camera'), findsOneWidget);
    });

    testWidgets('PassportPhotoScreen has no duplicate buttons on empty state', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      await tester.pumpWidget(createTestContainer(const PassportPhotoScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(DropTargetZone), findsOneWidget);
      // Take Photo and Browse Photo are present exactly once (inside DropTargetZone)
      expect(find.text('Take Photo'), findsOneWidget);
      expect(find.text('Browse Photo'), findsOneWidget);
      // Folder browsing is not shown for single passport photo mode
      expect(find.text('Browse Folder'), findsNothing);
    });
  });
}
