import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_pdf/features/common/widgets/about_app_dialog.dart';
import 'package:image_to_pdf/features/common/widgets/legal_disclaimer_dialog.dart';
import 'package:image_to_pdf/features/settings/data/settings_controller.dart';
import 'package:image_to_pdf/main.dart';

void main() {
  testWidgets(
    'LegalDisclaimerDialog mandatory flow requires acceptance to proceed',
    (tester) async {

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsProvider.overrideWith(
              () => SettingsNotifier(
                const AppSettings(hasAcceptedDisclaimer: false),
              ),
            ),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                return Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () => LegalDisclaimerDialog.show(
                        context,
                        isMandatory: true,
                      ),
                      child: const Text('Open Disclaimer'),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );

      // Open dialog
      await tester.tap(find.text('Open Disclaimer'));
      await tester.pumpAndSettle();

      expect(find.text('Legal Disclaimer & Privacy Notice'), findsOneWidget);
      expect(
        find.text('1. 100% Offline & Private Processing'),
        findsOneWidget,
      );
      expect(
        find.text('2. User Ownership & Copyright Compliance'),
        findsOneWidget,
      );

      // Verify "Agree & Get Started" button is initially disabled
      final agreeButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Agree & Get Started'),
      );
      expect(agreeButton.onPressed, isNull);

      // Check the acceptance checkbox
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();

      // Now button should be enabled
      final enabledAgreeButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Agree & Get Started'),
      );
      expect(enabledAgreeButton.onPressed, isNotNull);

      // Tap Agree & Get Started
      await tester.tap(find.text('Agree & Get Started'));
      await tester.pumpAndSettle();

      // Dialog is dismissed
      expect(find.text('Legal Disclaimer & Privacy Notice'), findsNothing);
    },
  );

  testWidgets(
    'AboutAppDialog renders branding, author, badges and links cleanly',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => AboutAppDialog.show(context),
                    child: const Text('Open About'),
                  ),
                ),
              );
            },
          ),
        ),
      );

      // Open About Dialog
      await tester.tap(find.text('Open About'));
      await tester.pumpAndSettle();

      expect(find.text('Image to PDF Pro'), findsWidgets);
      expect(find.text('Zero Cloud Uploads'), findsOneWidget);
      expect(find.text('Hardware Accelerated'), findsOneWidget);
      expect(find.text('Vikash Choudhary'), findsOneWidget);
      expect(find.text('View GitHub Repository'), findsOneWidget);
      expect(find.text('Legal Terms & Privacy'), findsOneWidget);

      // Close dialog
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Zero Cloud Uploads'), findsNothing);
    },
  );

  testWidgets(
    'MainNavigationHost triggers LegalDisclaimerDialog on first launch when unaccepted',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsProvider.overrideWith(
              () => SettingsNotifier(
                const AppSettings(hasAcceptedDisclaimer: false),
              ),
            ),
          ],
          child: const MaterialApp(home: MainNavigationHost()),
        ),
      );
      await tester.pumpAndSettle();

      // Disclaimer dialog should be visible automatically
      expect(find.text('Legal Disclaimer & Privacy Notice'), findsOneWidget);
      expect(find.text('Agree & Get Started'), findsOneWidget);

      // Accept
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agree & Get Started'));
      await tester.pumpAndSettle();

      // Now on home screen
      expect(find.text('Legal Disclaimer & Privacy Notice'), findsNothing);
      expect(find.text('Quick Feature Actions'), findsOneWidget);
    },
  );
}
