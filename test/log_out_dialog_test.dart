import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/widgets/log_out_dialog.dart';

// The Log Out dialog is shared by Log Out in Profile and by the back arrow on
// the first step of Profile Setup. Cancel returns false and Confirm returns
// true; both close the dialog. Profile needs a Firebase app, so its source
// text is checked instead.

/// A page with one button that opens the dialog and keeps its answer.
Widget _launcher(List<bool> answers) {
  return MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () async => answers.add(await confirmLogOut(context)),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the Log Out question with Cancel and Confirm', (
    tester,
  ) async {
    await tester.pumpWidget(_launcher([]));
    await _open(tester);

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Log Out'), findsOneWidget);
    expect(find.text('Are you sure you want to log out?'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Confirm'), findsOneWidget);
  });

  testWidgets('Cancel returns false and closes the dialog', (tester) async {
    final answers = <bool>[];
    await tester.pumpWidget(_launcher(answers));
    await _open(tester);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(answers, [false]);
  });

  testWidgets('Confirm returns true and closes the dialog', (tester) async {
    final answers = <bool>[];
    await tester.pumpWidget(_launcher(answers));
    await _open(tester);

    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(answers, [true]);
  });

  test('Log Out in Profile uses the shared dialog', () {
    final profile = File('lib/screens/profile_screen.dart').readAsStringSync();
    expect(profile, contains('confirmLogOut('));
    expect(profile, isNot(contains("'Are you sure you want to log out?'")));
  });
}
