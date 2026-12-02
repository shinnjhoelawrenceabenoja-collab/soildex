import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:soildex/main.dart';
import 'package:soildex/screens/register_screen.dart';
import 'package:soildex/screens/scan_screen.dart';

void main() {
  testWidgets('Login screen is the first screen', (WidgetTester tester) async {
    await tester.pumpWidget(const SoilDexApp());

    expect(find.text('SoilDex'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
  });

  testWidgets('login validates an email before contacting the API', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const SoilDexApp());

    await tester.enterText(find.byType(TextFormField).first, 'not-an-email');
    await tester.tap(find.text('Log in'));
    await tester.pump();

    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets('registration requires account details and matching passwords', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: RegisterScreen()));

    await tester.ensureVisible(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    await tester.pump();

    expect(find.text('Enter your full name.'), findsOneWidget);
    expect(find.text('Enter your email.'), findsOneWidget);
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    expect(find.text('Confirm your password.'), findsOneWidget);
  });

  testWidgets('manual soil entry stays available with BLE switched off', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: ScanScreen()));

    expect(
      find.text(
        'Manual readings remain available with Bluetooth off or no probe.',
      ),
      findsOneWidget,
    );
    expect(find.text('Soil pH'), findsOneWidget);
    expect(find.text('Moisture (%)'), findsOneWidget);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
  });
}
