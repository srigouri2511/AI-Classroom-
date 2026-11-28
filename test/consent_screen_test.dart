import 'package:contineo_attendance/screens/consent_screen.dart';
import 'package:contineo_attendance/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ConsentRecord? accepted;
  var declined = false;

  setUp(() {
    accepted = null;
    declined = false;
  });

  Future<void> pumpConsent(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ConsentScreen(
          onAccepted: (record) => accepted = record,
          onDeclined: () => declined = true,
        ),
      ),
    );
  }

  final agreeButton = find.widgetWithText(FilledButton, 'I agree and continue');

  testWidgets('cannot continue until the box is ticked', (tester) async {
    await pumpConsent(tester);

    expect(tester.widget<FilledButton>(agreeButton).onPressed, isNull);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(tester.widget<FilledButton>(agreeButton).onPressed, isNotNull);

    await tester.tap(find.byType(Checkbox)); // untick again
    await tester.pump();
    expect(tester.widget<FilledButton>(agreeButton).onPressed, isNull);
  });

  testWidgets('agreeing records the wording version and the time',
      (tester) async {
    await pumpConsent(tester);
    final before = DateTime.now();

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(agreeButton);
    await tester.pump();

    expect(accepted, isNotNull);
    expect(accepted!.version, consentVersion);
    expect(accepted!.acceptedAt.isBefore(before), isFalse);
    expect(declined, isFalse);
  });

  testWidgets('declining works without ticking and records no consent',
      (tester) async {
    await pumpConsent(tester);

    await tester.tap(find.text('I do not agree'));
    await tester.pump();

    expect(declined, isTrue);
    expect(accepted, isNull);
  });
}
