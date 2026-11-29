import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/screens/profile_setup_screen.dart';
import 'package:masra/theme/app_colors.dart';
import 'package:masra/theme/app_theme.dart';
import 'package:masra/utils/cv_validator.dart';

// The CV error on the last step of Profile Setup uses AppColors.errorText,
// which reads at 4.5:1 or more on the page and on the upload card in light
// and dark mode (the old #C94C4C did not). Screen readers read the message
// as soon as it appears. Every other error on Setup uses the same colour:
// the field messages and borders, the error message bar and Remove File.
// No Firebase app is needed.

void _setDark(bool dark) {
  AppColors.isDark = dark;
  addTearDown(() => AppColors.isDark = false);
}

/// WCAG contrast ratio of two opaque colours.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

// The background animation repeats, so pumpAndSettle would never end.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// Opens Profile Setup on the CV step with a CV error showing.
Future<void> _pumpCvError(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(const MaterialApp(home: ProfileSetupScreen()));
  await _settle(tester);

  final dynamic state = tester.state(find.byType(ProfileSetupScreen));
  state.goToStep(2);
  await _settle(tester);
  state.cvError = CvValidator.noTextMessage;
  state.setState(() {});
  await _settle(tester);
}

/// Opens Profile Setup on step 1 with the app's own theme.
Future<void> _pumpWithAppTheme(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(theme: AppTheme.current, home: const ProfileSetupScreen()),
  );
  await _settle(tester);
}

final _message = find.text(CvValidator.noTextMessage);

void main() {
  test('errorText is a dark red in light mode and a light pink in dark mode',
      () {
    expect(AppColors.errorText, const Color(0xFFB3261E));

    _setDark(true);
    expect(AppColors.errorText, const Color(0xFFF2B8B5));
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    test('errorText reads at 4.5:1 or more on the page and the card '
        '($mode mode)', () {
      _setDark(dark);
      expect(
        _contrast(AppColors.errorText, AppColors.background),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(AppColors.errorText, AppColors.softBackground),
        greaterThanOrEqualTo(4.5),
      );
    });

    testWidgets('the CV error and its icon use errorText ($mode mode)', (
      tester,
    ) async {
      _setDark(dark);
      await _pumpCvError(tester);

      expect(_message, findsOneWidget);
      expect(tester.widget<Text>(_message).style?.color, AppColors.errorText);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.error_outline_rounded)).color,
        AppColors.errorText,
      );
    });

    testWidgets('the field errors on step 1 use errorText too ($mode mode)', (
      tester,
    ) async {
      _setDark(dark);
      // The app's theme, whose own error red is not errorText
      await _pumpWithAppTheme(tester);

      tester.state<FormState>(find.byType(Form).first).validate();
      await tester.pump();

      final messages = find.text('This field is required.');
      expect(messages, findsWidgets);
      for (final element in messages.evaluate()) {
        expect((element.widget as Text).style?.color, AppColors.errorText);
        // The field draws its error border in the theme's error colour
        expect(Theme.of(element).colorScheme.error, AppColors.errorText);
      }
    });

    testWidgets('the error message bar and Remove File use errorText '
        '($mode mode)', (tester) async {
      _setDark(dark);
      await _pumpWithAppTheme(tester);
      final dynamic state = tester.state(find.byType(ProfileSetupScreen));

      // Remove File, shown once a CV is chosen
      state.goToStep(2);
      await _settle(tester);
      state.selectedCvName = 'cv.pdf';
      state.selectedCvText = 'CV text';
      state.setState(() {});
      await _settle(tester);
      final remove = find.ancestor(
        of: find.text('Remove File'),
        matching: find.byWidgetPredicate((widget) => widget is TextButton),
      );
      expect(
        tester
            .widget<TextButton>(remove)
            .style
            ?.foregroundColor
            ?.resolve(<WidgetState>{}),
        AppColors.errorText,
      );

      // The error message bar: its icon on a tint of the same red, on the
      // bar's softBackground, reads at 4.5:1 or more
      state.showMessage('Something went wrong.', isError: true);
      await _settle(tester);
      final icon = find.descendant(
        of: find.byType(SnackBar),
        matching: find.byIcon(Icons.error_outline_rounded),
      );
      expect(tester.widget<Icon>(icon).color, AppColors.errorText);
      final tile = tester.widget<Container>(
        find.ancestor(of: icon, matching: find.byType(Container)).first,
      );
      final tileColor = Color.alphaBlend(
        (tile.decoration! as BoxDecoration).color!,
        AppColors.softBackground,
      );
      expect(
        _contrast(AppColors.errorText, tileColor),
        greaterThanOrEqualTo(4.5),
      );
    });
  }

  test('no error on Setup uses the old #C94C4C', () {
    final source = File(
      'lib/screens/profile_setup_screen.dart',
    ).readAsStringSync();
    expect(source, isNot(contains('0xFFC94C4C')));
  });

  testWidgets('screen readers read the CV error when it appears', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pumpCvError(tester);

    expect(
      tester.getSemantics(_message),
      isSemantics(isLiveRegion: true, label: CvValidator.noTextMessage),
    );

    semantics.dispose();
  });
}
