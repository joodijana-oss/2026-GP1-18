import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/screens/home_screen.dart';
import 'package:masra/theme/app_theme.dart';

// Buttons that only open AI Career Analysis are named after it: "Go to AI
// Career Analysis", or "AI Career Analysis" where space is short. "Analyze
// CV" stays only on the button that starts the analysis. Home is pumped on a
// 360 dp phone with Roboto loaded as Arial, the app's font, so the longer
// labels are measured as on a phone. Without Firebase, Home shows its
// recommendations error message ("Try Again"); the message before an
// analysis uses the same row, so its label is checked in the source.

/// Loads Roboto as Arial, as test/onboarding_screen_test.dart does.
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
        '${file.path} is missing, so Home would be measured with the '
        'square test font instead of Roboto.',
      );
    }
    loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  }
  await loader.load();
}

const _home = 'lib/screens/home_screen.dart';
const _nextStepLabel = 'Go to AI Career Analysis';
const _errorMessage =
    'Could not load your recommendations. Check your connection.';

void _setSurface(
  WidgetTester tester,
  double textScale, {
  double width = 360,
}) {
  tester.view.physicalSize = Size(width, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Pumps Home. At 200% text Home already overflows in other rows, so
/// overflow errors do not fail the test; the checks look at where the labels
/// are drawn. Any other error still fails it.
Future<void> _pumpHome(WidgetTester tester) async {
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    if (!details.toString().contains('overflowed')) previous?.call(details);
  };
  try {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.current, home: const HomeScreen()),
    );
    // Home's background animation repeats, so pumpAndSettle would never end.
    await tester.pump(const Duration(seconds: 2));
  } finally {
    FlutterError.onError = previous;
  }
}

/// How many lines the text found by [finder] is drawn on.
int _lines(WidgetTester tester, Finder finder) {
  final paragraph = tester.renderObject<RenderParagraph>(finder);
  final length = paragraph.text.toPlainText().length;
  return paragraph
      .getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: length))
      .map((box) => box.top)
      .toSet()
      .length;
}

/// The closest box around [finder] whose decoration passes [test].
Rect _card(
  WidgetTester tester,
  Finder finder,
  bool Function(BoxDecoration decoration) test,
) => tester.getRect(
  find
      .ancestor(
        of: finder,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              test(widget.decoration! as BoxDecoration),
        ),
      )
      .first,
);

void _expectInside(Rect inner, Rect outer, String reason) {
  expect(inner.left, greaterThanOrEqualTo(outer.left), reason: reason);
  expect(inner.right, lessThanOrEqualTo(outer.right), reason: reason);
}

void main() {
  setUpAll(_loadFonts);

  test('Home names AI Career Analysis on the buttons that only open it', () {
    final source = File(_home).readAsStringSync();
    // "Your Next Step" before an analysis
    expect(source, contains("buttonLabel: '$_nextStepLabel'"));
    // The quick action tile, on two lines like "Practice\nInterview"
    expect(source, contains(r"title: 'AI Career\nAnalysis'"));

    // The recommendations message before an analysis
    final start = source.indexOf('else if (!_hasAnalysis)');
    final end = source.indexOf('else if (recommendations.isEmpty)', start);
    expect(start, isNot(-1));
    final noAnalysis = source.substring(start, end);
    expect(noAnalysis, contains("buttonLabel: 'AI Career Analysis'"));
    expect(noAnalysis, contains('const CareerAnalysisScreen()'));
  });

  test('"Analyze CV" is only on the button that starts the analysis', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
    final withAnalyzeCv = <String>[];
    for (final file in files) {
      final path = file.path.replaceAll('\\', '/');
      final source = file.readAsStringSync();
      expect(source, isNot(contains("'Start Analysis'")), reason: path);
      if (source.contains("'Analyze CV'")) withAnalyzeCv.add(path);
    }
    expect(withAnalyzeCv, [
      'lib/features/career_analysis/career_analysis_screen.dart',
    ]);
  });

  testWidgets('at normal text the labels fit a 360 dp phone', (tester) async {
    _setSurface(tester, 1);
    await _pumpHome(tester);

    final label = find.text(_nextStepLabel);
    expect(label, findsOneWidget);
    expect(_lines(tester, label), 1);

    // The tile label is two lines, the same height as "Practice Interview",
    // so the tiles still line up.
    final tile = find.text('AI Career\nAnalysis');
    expect(tile, findsOneWidget);
    expect(_lines(tester, tile), 2);
    expect(
      tester.getSize(tile).height,
      tester.getSize(find.text('Practice\nInterview')).height,
    );
  });

  testWidgets('at 200% text the labels wrap inside their cards', (
    tester,
  ) async {
    _setSurface(tester, 2);
    await _pumpHome(tester);

    // "Your Next Step": the label wraps and the arrow stays on the card.
    final label = find.text(_nextStepLabel);
    final card = _card(
      tester,
      find.text('Your Next Step'),
      (decoration) => decoration.gradient != null,
    );
    expect(_lines(tester, label), greaterThan(1));
    _expectInside(tester.getRect(label), card, 'label');
    _expectInside(
      tester.getRect(
        find.descendant(
          of: find.ancestor(of: label, matching: find.byType(Row)).first,
          matching: find.byIcon(Icons.arrow_forward_rounded),
        ),
      ),
      card,
      'arrow',
    );

    // The recommendations link gets at most half of the width it shares
    // with the message (more only if its longest word needs it), so a long
    // label such as "AI Career Analysis" wraps on the card instead of
    // running off it or squeezing the message.
    final link = find.ancestor(
      of: find.text('Try Again'),
      matching: find.byType(TextButton),
    );
    final message = find.text(_errorMessage);
    expect(
      tester.renderObject<RenderBox>(link).constraints.hasBoundedWidth,
      isTrue,
    );
    expect(
      tester.getSize(link).width,
      lessThanOrEqualTo(tester.getSize(message).width),
    );
    final messageCard = _card(
      tester,
      message,
      (decoration) => decoration.border != null,
    );
    _expectInside(tester.getRect(link), messageCard, 'link');
  });

  testWidgets('at normal text on a Pixel 8 the recommendations row is as it '
      'was before the new labels', (tester) async {
    _setSurface(tester, 1, width: 411);
    await _pumpHome(tester);

    final link = find.ancestor(
      of: find.text('Try Again'),
      matching: find.byType(TextButton),
    );
    final message = find.text(_errorMessage);
    final card = _card(
      tester,
      message,
      (decoration) => decoration.border != null,
    );

    // "Try Again" takes only its own width, at the right edge of the card's
    // content (inside its 18 dp padding and 1 dp border), so no space is
    // left empty beside it.
    expect(tester.getRect(link).right, card.right - 18 - 1);

    // The message gets the rest: 184 dp and three lines, as measured before
    // the labels changed (with a Flexible link it was 132.5 dp and four).
    expect(tester.getSize(message).width, moreOrLessEquals(184, epsilon: 0.5));
    expect(_lines(tester, message), 3);
  });
}
