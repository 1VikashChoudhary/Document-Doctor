import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_pdf/main.dart';

void main() {
  testWidgets('Image to PDF Pro app smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: ImageToPdfApp(),
      ),
    );

    // Verify app renders cleanly with Home Dashboard
    expect(find.text('Image to PDF Pro'), findsOneWidget);
    expect(find.text('Quick Feature Actions'), findsOneWidget);
  });
}
