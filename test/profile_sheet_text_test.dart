import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Text in Profile's edit sheets is not cut at large text sizes. Profile needs
// a Firebase app, so its source text is checked.

/// The source of the method that starts with [signature] in Profile, up to
/// the first line that is only "  }".
String _profileMethod(String signature) {
  final source = File('lib/screens/profile_screen.dart').readAsStringSync();
  final start = source.indexOf(signature);
  expect(start, isNot(-1), reason: signature);
  final end = source.indexOf(RegExp(r'\n  \}\r?\n'), start);
  return source.substring(start, end);
}

void main() {
  test('the Save label gets the whole 52 dp height (no top or bottom '
      'padding)', () {
    final sheet = _profileMethod('Future<void> _showEditSheet(');
    final label = sheet.indexOf("'Save'");
    expect(label, isNot(-1));
    final styleStart = sheet.lastIndexOf('ElevatedButton.styleFrom(', label);
    expect(styleStart, isNot(-1));
    final saveStyle = sheet.substring(styleStart, label);
    expect(
      saveStyle,
      matches(RegExp(r'padding:\s*const EdgeInsets\.symmetric\(\s*'
          r'horizontal:\s*16,?\s*\)')),
    );
  });

  test('field messages in the edit sheets can use up to three lines', () {
    // Every field in the sheets (text, dropdown, date) uses this decoration.
    final decoration = _profileMethod('InputDecoration _inputDecoration(');
    expect(decoration, contains('errorMaxLines: 3'));
  });
}
