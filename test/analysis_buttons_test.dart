import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// "Analyze CV" and "Create My Roadmap" on AI Career Analysis are at least
// 60 dp tall and grow with a large system font, so their labels are never
// cut off. The screen needs Firebase, so its source text is checked.

/// The body of the method [name] in the AI Career Analysis screen.
String _method(String name) {
  final source = File(
    'lib/features/career_analysis/career_analysis_screen.dart',
  ).readAsStringSync();
  final start = source.indexOf('Widget $name() {');
  expect(start, isNot(-1), reason: name);
  final end = source.indexOf('\n  }', start);
  return source.substring(start, end);
}

void main() {
  for (final name in ['_buildAnalyzeButton', '_buildRoadmapButton']) {
    test('$name has a minimum height instead of a fixed one', () {
      final button = _method(name);
      expect(button, isNot(contains('height: 60')));
      expect(button, isNot(contains('height: AppButtonMetrics.primaryHeight')));
      expect(
        button,
        matches(
          RegExp(
            r'constraints: const BoxConstraints\(\s*'
            r'minHeight: AppButtonMetrics\.primaryMinHeight,?\s*\)',
          ),
        ),
      );
      expect(
        button,
        contains(
          'padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12)',
        ),
      );
    });
  }
}
