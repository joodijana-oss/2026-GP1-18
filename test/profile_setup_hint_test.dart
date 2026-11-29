import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/screens/profile_setup_screen.dart';
import 'package:masra/theme/app_colors.dart';

// The hints on Profile Setup use the readable hint colour (AppColors.hintText)
// at 13 sp in light and dark mode: the graduation date hint and the six
// dropdown hints. A dropdown ignores its decoration's hintStyle and draws its
// hint itself, so each dropdown sets its own hint. Profile's dropdowns need
// Firebase, so their source text is checked instead. No Firebase app is
// needed.

void _setDark(bool dark) {
  AppColors.isDark = dark;
  addTearDown(() => AppColors.isDark = false);
}

// The background animation repeats, so pumpAndSettle would never end.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// Opens Profile Setup on [step] (0 to 2) and returns nothing.
Future<void> _pumpSetup(WidgetTester tester, {required int step}) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(const MaterialApp(home: ProfileSetupScreen()));
  await _settle(tester);

  final dynamic state = tester.state(find.byType(ProfileSetupScreen));
  state.goToStep(step);
  await _settle(tester);
}

/// The style the text [text] is drawn with.
TextStyle? _drawnStyle(WidgetTester tester, String text) =>
    tester.renderObject<RenderParagraph>(find.text(text)).text.style;

const _hintsByStep = {
  0: ['Select your university', 'Select your degree', 'Select your major'],
  1: [
    'Select your status',
    'Select your career goal',
    'Select your experience level',
  ],
};

void main() {
  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('the graduation date hint is readable ($mode mode)', (
      tester,
    ) async {
      _setDark(dark);
      // The date field is on the second step
      await _pumpSetup(tester, step: 1);

      final dateField = find.byWidgetPredicate(
        (widget) =>
            widget is InputDecorator &&
            widget.decoration.hintText ==
                'Select your graduation month and year',
      );
      expect(dateField, findsOneWidget);

      final decorator = tester.widget<InputDecorator>(dateField);
      expect(decorator.decoration.hintStyle?.color, AppColors.hintText);
    });

    _hintsByStep.forEach((step, hints) {
      testWidgets('the dropdown hints on step ${step + 1} are drawn in '
          'hintText at 13 sp ($mode mode)', (tester) async {
        _setDark(dark);
        await _pumpSetup(tester, step: step);

        for (final hint in hints) {
          expect(find.text(hint), findsOneWidget, reason: hint);
          final style = _drawnStyle(tester, hint);
          expect(style?.color, AppColors.hintText, reason: hint);
          expect(style?.fontSize, 13, reason: hint);
        }
      });
    });
  }

  test('no hint on Profile Setup uses the faint mediumGray', () {
    final setup =
        File('lib/screens/profile_setup_screen.dart').readAsStringSync();
    expect(
      setup,
      isNot(
        matches(
          RegExp(
            r'hintStyle:\s*TextStyle\(\s*color:\s*AppColors\s*\.\s*mediumGray',
          ),
        ),
      ),
    );
  });

  test('Profile\'s dropdowns draw their hint in hintText', () {
    final profile = File('lib/screens/profile_screen.dart').readAsStringSync();
    final start = profile.indexOf('Widget _dropdownField(');
    expect(start, isNot(-1));
    // The method ends at the first line that is only "  }" (its parameter
    // list ends with "  }) {").
    final end = profile.indexOf(RegExp(r'\n  \}\r?\n'), start);
    final dropdown = profile.substring(start, end);
    expect(dropdown, contains('hint: Text('));
    expect(dropdown, contains('AppColors.hintText'));
  });
}
