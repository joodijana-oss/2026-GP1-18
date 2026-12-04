import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/screens/home_screen.dart';

// The greeting at the top of Home starts each word with a capital letter, like
// the section titles under it. The greeting depends on the hour, so the page
// test accepts any of the three, and the source check covers the two that the
// clock does not show while the test runs.

void main() {
  testWidgets('Home shows the greeting with a capital second word', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    // Home's background animation repeats, so pumpAndSettle would never end.
    await tester.pump(const Duration(seconds: 2));

    // There is no signed-in user here, so the greeting is shown without a
    // name and must match one of the three exactly.
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            const {
              'Good Morning',
              'Good Afternoon',
              'Good Evening',
            }.contains(widget.data),
      ),
      findsOneWidget,
    );
  });

  test('all three greetings in the Home source start the second word with a '
      'capital letter', () {
    // The whole file is read, not one method, so the check still works if the
    // greeting code is renamed or moved into constants.
    final source = File('lib/screens/home_screen.dart').readAsStringSync();
    for (final greeting in ['Good Morning', 'Good Afternoon', 'Good Evening']) {
      expect(source, contains(greeting));
    }
    for (final old in ['Good morning', 'Good afternoon', 'Good evening']) {
      expect(source, isNot(contains(old)));
    }
  });
}
