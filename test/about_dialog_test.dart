import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_pdf/features/common/widgets/about_app_dialog.dart';

void main() {
  testWidgets('AboutAppDialog renders 2x2 Bento Grid without overflow on compact mobile (340x800)',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(340, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: AboutAppDialog(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify all 4 feature tiles are present
    expect(find.text('100% Offline'), findsOneWidget);
    expect(find.text('On-Device AI'), findsOneWidget);
    expect(find.text('Exact KB / MB'), findsOneWidget);
    expect(find.text('Batch Studio'), findsOneWidget);
  });
}
