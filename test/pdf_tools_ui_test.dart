import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_pdf/features/pdf_tools/domain/models/pdf_tool_item.dart';
import 'package:image_to_pdf/features/pdf_tools/presentation/pdf_tools_screen.dart';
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
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  group('PDF Tools Suite Premium UI & Responsive Grid Tests', () {
    testWidgets('Renders 2-column aesthetic mobile layout on phone screen (390x844)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(createTestContainer(const PdfToolsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('PDF Tools Suite'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      // Category pills exist
      expect(find.text('All Tools'), findsOneWidget);
      expect(find.text('Organize & Pages'), findsWidgets);
      expect(find.text('Edit & Enhance'), findsWidgets);
      expect(find.text('Security & Optimize'), findsWidgets);

      // Verify popular tools are visible in viewport
      expect(find.text('Merge PDFs'), findsOneWidget);
      expect(find.text('Split PDF'), findsOneWidget);
    });

    testWidgets('Renders balanced 4-column desktop layout on widescreen (1440x900)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      await tester.pumpWidget(createTestContainer(const PdfToolsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('PDF Tools Suite'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      expect(
        find.text('Search ${PdfToolType.values.length} PDF utilities (e.g. merge, compress, protect, sign)...'),
        findsOneWidget,
      );

      // Verify tools across categories render
      expect(find.text('Merge PDFs'), findsOneWidget);
      expect(find.text('Split PDF'), findsOneWidget);
      expect(find.text('PDF to Image'), findsOneWidget);
      expect(find.text('OCR Searchable PDF'), findsOneWidget);
      expect(find.text('Organize & Reorder'), findsOneWidget);
      expect(find.text('Add Page Numbers'), findsOneWidget);
      expect(find.text('Compress PDF'), findsOneWidget);
      expect(find.text('Password Protect'), findsOneWidget);
    });

    testWidgets('Category pill filtering works smoothly', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      await tester.pumpWidget(createTestContainer(const PdfToolsScreen()));
      await tester.pumpAndSettle();

      // Tap 'Security & Optimize' filter pill
      final securityPill = find.widgetWithText(InkWell, 'Security & Optimize');
      expect(securityPill, findsOneWidget);
      await tester.tap(securityPill);
      await tester.pumpAndSettle();

      // Security tools must be visible
      expect(find.text('Compress PDF'), findsOneWidget);
      expect(find.text('Password Protect'), findsOneWidget);
      expect(find.text('Remove Password'), findsOneWidget);
      expect(find.text('PDF Metadata'), findsOneWidget);

      // Organize tools must be hidden
      expect(find.text('Merge PDFs'), findsNothing);
      expect(find.text('Split PDF'), findsNothing);
    });

    testWidgets('Real-time search filtering and clear search work correctly', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      await tester.pumpWidget(createTestContainer(const PdfToolsScreen()));
      await tester.pumpAndSettle();

      // Enter search query 'watermark'
      final searchField = find.byType(TextField);
      expect(searchField, findsOneWidget);
      await tester.enterText(searchField, 'watermark');
      await tester.pumpAndSettle();

      expect(find.text('Search Results (1)'), findsOneWidget);
      expect(find.text('Add Watermark'), findsOneWidget);
      expect(find.text('Merge PDFs'), findsNothing);

      // Enter query with 0 results
      await tester.enterText(searchField, 'nonexistentquery123');
      await tester.pumpAndSettle();

      expect(find.text('No PDF tools found matching "nonexistentquery123"'), findsOneWidget);
      expect(find.text('Clear Search'), findsOneWidget);

      // Tap Clear Search button
      await tester.tap(find.text('Clear Search'));
      await tester.pumpAndSettle();

      // All tools restored
      expect(find.text('Merge PDFs'), findsOneWidget);
      expect(find.text('Split PDF'), findsOneWidget);
    });

    testWidgets('Featured Target-Size Compressor Card is prominent at top of PDF Tools', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(createTestContainer(const PdfToolsScreen()));
      await tester.pumpAndSettle();

      // Top featured card exists and shows strict target limits
      expect(find.text('Compress PDF'), findsOneWidget);
      expect(find.text('Target Size'), findsOneWidget);
      expect(find.text('Strict Target Limit Optimizer'), findsOneWidget);
      expect(find.text('100 KB'), findsOneWidget);
      expect(find.text('500 KB'), findsOneWidget);
      expect(find.text('1 MB'), findsOneWidget);
      expect(find.text('2 MB'), findsOneWidget);
    });
  });
}
