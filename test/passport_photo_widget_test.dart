import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_pdf/core/localization/app_localizations.dart';
import 'package:image_to_pdf/features/image_tools/presentation/image_tools_screen.dart';
import 'package:image_to_pdf/features/passport_photo/presentation/passport_photo_screen.dart';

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
  });
}
