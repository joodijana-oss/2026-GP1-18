import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/screens/home_screen.dart';
import 'package:masra/theme/app_colors.dart';
import 'package:masra/theme/app_theme.dart';

// Small controls keep their look but get a touch area of at least 48 x 48 dp
// and a button role for screen readers. Profile and Opportunity Radar need a
// Firebase app, so their source text is checked. Home is pumped.

/// The source of the method that starts with [signature] in [path], up to
/// the first line that is only "  }".
String _method(String path, String signature) {
  final source = File(path).readAsStringSync();
  final start = source.indexOf(signature);
  expect(start, isNot(-1), reason: signature);
  final end = source.indexOf(RegExp(r'\n  \}\r?\n'), start);
  return source.substring(start, end);
}

/// Loads Roboto as Arial, as test/onboarding_screen_test.dart does, so a
/// long value wraps as it does on a phone.
Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) {
    fail(
      'FLUTTER_ROOT is not set, so Roboto cannot be found. '
      'Run this file with "flutter test".',
    );
  }
  final dir = '$root/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Arial');
  for (final name in [
    'roboto-regular.ttf',
    'roboto-medium.ttf',
    'roboto-bold.ttf',
  ]) {
    final file = File('$dir/$name');
    if (!file.existsSync()) {
      fail(
        '${file.path} is missing, so the row would be measured with the '
        'square test font instead of Roboto.',
      );
    }
    loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  }
  await loader.load();
}

/// A Profile row with a pencil, built from the same parts as `_infoRow` in
/// profile_screen.dart: before AN-14 (13 padding all round and a compact
/// 40 dp pencil) or now (less padding beside the 48 dp pencil, and
/// [textPadding] above and below the text).
Widget _pencilRow(
  String value, {
  required EdgeInsets padding,
  required EdgeInsets textPadding,
  required bool compactPencil,
}) {
  return Container(
    padding: padding,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppColors.lightGray),
    ),
    child: Row(
      children: [
        const SizedBox(width: 35, height: 35),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: textPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'University',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ),
        IconButton(
          onPressed: () {},
          visualDensity: compactPencil ? VisualDensity.compact : null,
          icon: const Icon(Icons.edit_outlined, size: 18),
        ),
      ],
    ),
  );
}

void main() {
  test('Profile\'s Replace / Upload CV pill is a button with a 48 dp touch '
      'area', () {
    final pill = _method(
      'lib/screens/profile_screen.dart',
      'Widget _replaceCvButton(',
    );
    expect(pill, contains('TextButton('));
    expect(pill, contains('MaterialTapTargetSize.padded'));
    expect(pill, isNot(contains('InkWell(')));
    // Read out while the new CV uploads, when the button is disabled
    expect(pill, contains("semanticsLabel: 'Replacing CV'"));
  });

  test('Profile\'s edit pencils keep the full 48 dp touch area', () {
    final row = _method('lib/screens/profile_screen.dart', 'Widget _infoRow(');
    // Compact density cut the touch area to 40 dp.
    expect(row, isNot(contains('VisualDensity.compact')));
    // Less padding beside the pencil, so the row keeps its height.
    expect(row, contains('EdgeInsets.fromLTRB(13, 9, 9, 9)'));
  });

  testWidgets('Profile\'s pencil rows are as tall as before when the value '
      'wraps or the text is larger', (tester) async {
    // The text beside a pencil gets the 4 dp back above and below.
    final row = _method('lib/screens/profile_screen.dart', 'Widget _infoRow(');
    expect(
      row,
      contains(
        RegExp(
          r'onEdit != null\s*\?\s*const EdgeInsets\.symmetric\(vertical: 4\)',
        ),
      ),
    );

    // Profile needs Firebase, so the row is rebuilt from the same parts and
    // measured on a Pixel 8 (411 dp, less the page's and the card's padding
    // and the card's border), with a university name that takes two lines.
    await _loadFonts();
    tester.view.physicalSize = const Size(411, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    for (final value in [
      'King Fahd University of Petroleum and Minerals',
      'King Saud University',
    ]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.current,
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20 + 20 + 1),
                child: Column(
                  children: [
                    _pencilRow(
                      value,
                      padding: const EdgeInsets.all(13),
                      textPadding: EdgeInsets.zero,
                      compactPencil: true,
                    ),
                    _pencilRow(
                      value,
                      padding: const EdgeInsets.fromLTRB(13, 9, 9, 9),
                      textPadding: const EdgeInsets.symmetric(vertical: 4),
                      compactPencil: false,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        final rows = find.byType(Container);
        final before = tester.getSize(rows.at(0)).height;
        final now = tester.getSize(rows.at(1)).height;
        final reason = '$value at ${scale}x';
        expect(now, before, reason: reason);
        if (value.startsWith('King Fahd') && scale == 1) {
          // Two lines at normal text: the case that lost 8 dp
          expect(before, 80, reason: reason);
        }
      }
    }
  });

  test('Opportunity Radar\'s filter chips and Clear Filters have a 48 dp '
      'touch area', () {
    const path = 'lib/features/opportunities/opportunities_screen.dart';
    final chip = _method(path, 'Widget _filterChip(');
    expect(chip, contains('HitTestBehavior.opaque'));
    expect(chip, contains('EdgeInsets.symmetric(vertical: 4)'));

    final showing = _method(path, 'Widget _buildShowingRow(');
    expect(showing, contains('minHeight: 48'));
    expect(showing, contains('minWidth: 48'));
    // A button node of its own, apart from the "Showing" text
    expect(
      showing,
      contains(RegExp(r'Semantics\(\s*container: true,\s*button: true')),
    );
  });

  testWidgets('Home\'s Explore Market link has a 48 dp touch area', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    // Home's background animation repeats, so pumpAndSettle would never end.
    await tester.pump(const Duration(seconds: 2));

    final link = find.ancestor(
      of: find.text('Explore Market'),
      matching: find.byType(InkWell),
    );
    expect(link, findsOneWidget);
    expect(tester.getSize(link).height, greaterThanOrEqualTo(48));
  });
}
