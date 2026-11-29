import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/features/learning_roadmap/learning_roadmap_screen.dart';
import 'package:masra/features/opportunities/opportunity_labels.dart';
import 'package:masra/screens/home_screen.dart';
import 'package:masra/theme/app_colors.dart';
import 'package:masra/widgets/feature_placeholder.dart';

// Gold text on a light surface uses AppColors.goldText: a dark gold in light
// mode, where the brand gold is too light to read, and the brand gold in dark
// mode, so dark mode looks the same as before. Home and the Coming soon page
// are pumped without a Firebase app. Profile and the recommendation cards
// need Firebase, so their source text is checked instead.

void _setDark(bool dark) {
  AppColors.isDark = dark;
  addTearDown(() => AppColors.isDark = false);
}

void _setSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// WCAG contrast ratio of two opaque colours.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

/// A gold-tinted pill: the brand gold at this opacity over its surface.
Color _goldPill(double alpha, Color surface) =>
    Color.alphaBlend(AppColors.gold.withValues(alpha: alpha), surface);

Color? _textColor(WidgetTester tester, Finder finder) =>
    tester.widget<Text>(finder).style?.color;

void main() {
  group('the goldText colour', () {
    test('is dark gold in light mode and the brand gold in dark mode', () {
      expect(AppColors.goldText, const Color(0xFF9A5B00));

      _setDark(true);
      expect(AppColors.goldText, const Color(0xFFF2B544));
      expect(AppColors.goldText, AppColors.gold);
    });

    test('is the colour of a close deadline on Opportunity Radar', () {
      expect(OpportunityLabels.urgentText, AppColors.goldText);

      _setDark(true);
      expect(OpportunityLabels.urgentText, AppColors.goldText);
    });

    for (final dark in [false, true]) {
      test('reads at 4.5:1 or more where it is used '
          '(${dark ? 'dark' : 'light'} mode)', () {
        _setDark(dark);
        final surfaces = {
          'Replace pill': _goldPill(0.10, AppColors.background),
          'HIGH pill': _goldPill(0.12, AppColors.softBackground),
          'Coming soon pill': _goldPill(0.14, AppColors.background),
          'recommendation card': AppColors.softBackground,
        };
        surfaces.forEach((name, surface) {
          expect(
            _contrast(AppColors.goldText, surface),
            greaterThanOrEqualTo(4.5),
            reason: name,
          );
        });
      });
    }

    // The icon beside the gold recommendation label is a graphical object, so
    // it needs 3:1 on its gold-tinted box.
    for (final dark in [false, true]) {
      test('the gold recommendation icon stands out from its box at 3:1 or '
          'more (${dark ? 'dark' : 'light'} mode)', () {
        _setDark(dark);
        expect(
          _contrast(
            AppColors.goldText,
            _goldPill(0.12, AppColors.softBackground),
          ),
          greaterThanOrEqualTo(3),
        );
      });
    }
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('the Coming soon pill uses goldText ($mode mode)', (
      tester,
    ) async {
      _setDark(dark);
      await tester.pumpWidget(
        const MaterialApp(home: LearningRoadmapScreen()),
      );
      await tester.pump();

      final pill = find.descendant(
        of: find.byType(ComingSoonMessage),
        matching: find.text('Coming soon'),
      );
      expect(pill, findsOneWidget);
      expect(_textColor(tester, pill), AppColors.goldText);
    });

    testWidgets('the HIGH label on Home uses goldText ($mode mode)', (
      tester,
    ) async {
      _setSurface(tester, const Size(390, 2600));
      _setDark(dark);
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      // Home's background animation repeats, so pumpAndSettle would never end.
      await tester.pump(const Duration(seconds: 2));

      expect(find.text('HIGH'), findsOneWidget);
      expect(_textColor(tester, find.text('HIGH')), AppColors.goldText);
    });
  }

  test('Profile\'s Replace button and the gold recommendation label and icon '
      'use goldText', () {
    final profile = File('lib/screens/profile_screen.dart').readAsStringSync();
    final start = profile.indexOf('Widget _replaceCvButton(');
    expect(start, isNot(-1));
    final end = profile.indexOf('\n  }', start);
    final replaceButton = profile.substring(start, end);
    // The label, the spinner shown while the new CV uploads, and the
    // button's foreground (its ripple)
    expect('AppColors.goldText'.allMatches(replaceButton).length, 3);
    expect(replaceButton, isNot(contains('AppColors.gold,')));

    final home = File('lib/screens/home_screen.dart').readAsStringSync();
    expect(
      home,
      matches(
        RegExp(
          r'item\.type\.toUpperCase\(\),\s*style: TextStyle\(\s*'
          r'color: goldAccent\s*\?\s*AppColors\.goldText',
        ),
      ),
    );
    // The icon beside that label has the same colour.
    expect(
      home,
      matches(
        RegExp(r'item\.icon,\s*color: goldAccent\s*\?\s*AppColors\.goldText'),
      ),
    );
  });
}
