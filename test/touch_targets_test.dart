import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Small controls keep their look but get a touch area of at least 48 x 48 dp
// and a button role for screen readers. Profile needs a Firebase app, so its
// source text is checked.

/// The source of the method that starts with [signature] in [path], up to
/// the first line that is only "  }".
String _method(String path, String signature) {
  final source = File(path).readAsStringSync();
  final start = source.indexOf(signature);
  expect(start, isNot(-1), reason: signature);
  final end = source.indexOf(RegExp(r'\n  \}\r?\n'), start);
  return source.substring(start, end);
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
}
