import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/screens/profile_setup_screen.dart';
import 'package:masra/theme/app_colors.dart';

// The graduation date hint on Profile Setup (step 2, Career Information)
// uses the readable hint colour (AppColors.hintText) in light and dark mode.
// The other Setup hints are not part of this change. No Firebase app is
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

void main() {
  for (final dark in [false, true]) {
    testWidgets('the graduation date hint is readable '
        '(${dark ? 'dark' : 'light'} mode)', (tester) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      _setDark(dark);

      await tester.pumpWidget(const MaterialApp(home: ProfileSetupScreen()));
      await _settle(tester);

      // The date field is on the second step
      final dynamic state = tester.state(find.byType(ProfileSetupScreen));
      state.goToStep(1);
      await _settle(tester);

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
  }
}
