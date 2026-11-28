import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/theme/app_colors.dart';
import 'package:masra/widgets/labeled_field.dart';

// The name shown above each field on the Profile edit sheets, and the hint
// colour inside those fields. Profile needs Firebase, so the fields are
// built here the same way the sheets build them.

void _setDark(bool dark) {
  AppColors.isDark = dark;
  addTearDown(() => AppColors.isDark = false);
}

/// The Email sheet's two fields and a dropdown sheet's field.
Widget _sheetFields() {
  return MaterialApp(
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(22),
        child: Form(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const LabeledField(
                label: 'New Email Address',
                child: TextField(
                  decoration: InputDecoration(hintText: 'name@example.com'),
                ),
              ),
              const SizedBox(height: 14),
              LabeledField(
                label: 'Current Password',
                child: TextField(
                  obscureText: true,
                  decoration: InputDecoration(
                    hintText: 'Enter your current password',
                    suffixIcon: IconButton(
                      tooltip: 'Show or hide password',
                      onPressed: () {},
                      icon: const Icon(Icons.visibility_off_outlined),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              LabeledField(
                label: 'University',
                child: DropdownButtonFormField<String>(
                  items: const [
                    DropdownMenuItem(value: 'a', child: Text('University A')),
                  ],
                  onChanged: (_) {},
                  decoration: const InputDecoration(
                    hintText: 'Select your university',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The one semantics node whose label contains this field name.
SemanticsNode _nodeFor(String name) {
  final nodes = find.semantics
      .byPredicate((node) => node.label.contains(name))
      .evaluate()
      .toList();
  expect(nodes, hasLength(1), reason: '"$name" is read once');
  return nodes.single;
}

void main() {
  group('the hintText colour', () {
    test('is a darker grey in light mode and secondaryText in dark mode', () {
      expect(AppColors.hintText, const Color(0xFF4F6577));

      _setDark(true);
      expect(AppColors.hintText, const Color(0xFF9DB0BD));
      expect(AppColors.hintText, AppColors.secondaryText);
    });

    test('reads at 4.5:1 or more on the field fill, and still looks like a '
        'hint next to typed text', () {
      double contrast(Color a, Color b) {
        final la = a.computeLuminance();
        final lb = b.computeLuminance();
        return ((la > lb ? la : lb) + 0.05) / ((la > lb ? lb : la) + 0.05);
      }

      for (final dark in [false, true]) {
        AppColors.isDark = dark;
        expect(
          contrast(AppColors.hintText, AppColors.softBackground),
          greaterThanOrEqualTo(4.5),
          reason: dark ? 'dark' : 'light',
        );
        expect(
          contrast(AppColors.hintText, AppColors.background),
          greaterThanOrEqualTo(4.5),
          reason: dark ? 'dark' : 'light',
        );
      }
      AppColors.isDark = false;
      // Typed text is navy, so the hint is clearly lighter than it
      expect(
        contrast(AppColors.hintText, AppColors.navyText),
        greaterThan(1.5),
      );
    });

  });

  // Profile needs Firebase, so its source text is checked instead.
  group('the Profile edit sheets', () {
    test('use the hintText colour', () {
      final profile = File('lib/screens/profile_screen.dart').readAsStringSync();
      expect(
        profile,
        matches(
          RegExp(
            r'hintStyle: TextStyle\(\s*color: AppColors\.hintText,\s*'
            r'fontSize: AppFontSize\.body,',
          ),
        ),
      );
      // It was only used for the faint hint
      expect(profile, isNot(contains('AppColors.onBrandMuted')));
    });

    test('label every field and fit small phones', () {
      final profile = File('lib/screens/profile_screen.dart').readAsStringSync();
      final labels = RegExp(r"LabeledField\(\s*label: ('[^']*'|label),")
          .allMatches(profile)
          .map((match) => match.group(1))
          .toList();
      expect(labels, [
        "'New Email Address'",
        "'Current Password'",
        "'Name'",
        // University, Degree, Major, Career Goal, Current Experience Level
        'label',
        "'Academic Status'",
        "'Graduation Date'",
        "'Graduation Date'",
      ]);
      // A tall sheet scrolls and stays below the status bar. Only the code of
      // _showEditSheet is checked, because the Profile page body has its own
      // scroll view.
      final start = profile.indexOf('Future<void> _showEditSheet(');
      expect(start, isNot(-1));
      final bodyStart = profile.indexOf(') async {', start);
      final bodyEnd = profile.indexOf(RegExp(r'\n  \}\r?\n'), bodyStart);
      expect(bodyStart, isNot(-1));
      expect(bodyEnd, isNot(-1));
      final sheet = profile.substring(bodyStart, bodyEnd);
      expect(sheet, contains('useSafeArea: true'));
      // The scroll view holds the form, so every field and Save can be reached
      final scrollView = sheet.indexOf('child: SingleChildScrollView(');
      expect(scrollView, isNot(-1));
      expect(scrollView, lessThan(sheet.indexOf('key: formKey')));
    });
  });

  group('LabeledField', () {
    for (final dark in [false, true]) {
      testWidgets('shows the name in the Log In label style '
          '(${dark ? 'dark' : 'light'} mode)', (tester) async {
        _setDark(dark);
        await tester.pumpWidget(_sheetFields());

        final label = tester.widget<Text>(find.text('New Email Address'));
        expect(label.style?.fontSize, 13);
        expect(label.style?.fontWeight, FontWeight.w700);
        expect(label.style?.color, AppColors.navyText);

        // Above its field, 8 apart
        final labelRect = tester.getRect(find.text('New Email Address'));
        final fieldRect = tester.getRect(find.byType(TextField).first);
        expect(fieldRect.top - labelRect.bottom, 8);
      });
    }

    testWidgets('the name stays on screen while typing', (tester) async {
      await tester.pumpWidget(_sheetFields());

      await tester.enterText(find.byType(TextField).first, 'a@b.com');
      await tester.enterText(find.byType(TextField).at(1), 'secret');
      await tester.pump();

      expect(find.text('New Email Address'), findsOneWidget);
      expect(find.text('Current Password'), findsOneWidget);
    });

    testWidgets('screen readers read the name with the field, not on its own',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_sheetFields());

      final email = _nodeFor('New Email Address');
      expect(email.label, startsWith('New Email Address'));
      expect(email, isSemantics(isTextField: true));

      final password = _nodeFor('Current Password');
      expect(password.label, startsWith('Current Password'));
      expect(password, isSemantics(isTextField: true, isObscured: true));

      final university = _nodeFor('University');
      expect(university.label, startsWith('University'));

      // Still read with the field after typing
      await tester.enterText(find.byType(TextField).first, 'a@b.com');
      await tester.pump();
      final typed = _nodeFor('New Email Address');
      expect(typed, isSemantics(isTextField: true, value: 'a@b.com'));

      semantics.dispose();
    });

    testWidgets('the show password button is still its own button', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_sheetFields());

      final eye = tester.getSemantics(find.byTooltip('Show or hide password'));
      expect(eye, isSemantics(isButton: true));
      expect(eye.id, isNot(_nodeFor('Current Password').id));

      semantics.dispose();
    });
  });
}
