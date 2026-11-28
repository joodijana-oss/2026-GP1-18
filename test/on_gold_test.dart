import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/screens/home_screen.dart';
import 'package:masra/theme/app_colors.dart';

// Text and icons on a gold fill use AppColors.onGold, a navy that reads at
// 4.5:1 or more on the gold in light and dark mode (the gold is the same in
// both). The only gold-filled button is "View All Features" on Home, which is
// pumped without a Firebase app.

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

void main() {
  test('onGold is navy in both modes', () {
    expect(AppColors.onGold, const Color(0xFF06365A));
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    test('onGold reads at 4.5:1 or more on the gold ($mode mode)', () {
      _setDark(dark);
      expect(
        _contrast(AppColors.onGold, AppColors.gold),
        greaterThanOrEqualTo(4.5),
      );
    });

    testWidgets('View All Features on Home has onGold text and arrow '
        '($mode mode)', (tester) async {
      tester.view.physicalSize = const Size(390, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      _setDark(dark);

      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      // Home's background animation repeats, so pumpAndSettle would never end.
      await tester.pump(const Duration(seconds: 2));

      final label = find.text('View All Features');
      expect(label, findsOneWidget);
      final button = tester.widget<ElevatedButton>(
        find.ancestor(of: label, matching: find.byType(ElevatedButton)),
      );
      expect(button.style?.backgroundColor?.resolve({}), AppColors.gold);
      expect(button.style?.foregroundColor?.resolve({}), AppColors.onGold);
      // The label is drawn in that colour.
      expect(
        tester.renderObject<RenderParagraph>(label).text.style?.color,
        AppColors.onGold,
      );
    });
  }
}
