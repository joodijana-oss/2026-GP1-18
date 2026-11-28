import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/screens/signup_screen.dart';
import 'package:masra/theme/app_theme.dart';

// Sign Up on a Pixel 8 (1080 x 2400 at 2.625, so 411 x 914 dp): the whole
// form, with "Already with us?" and the Log In button, fits on the screen
// without scrolling. The page keeps its order: Create Account, the divider
// with "Already with us?", then Log In.
//
// Roboto is loaded under the name 'Arial' (the theme's font), because the
// default test font is wider and taller than any real font. No Firebase app
// is needed, and no button is tapped.

// Pixel 8 in physical pixels: status bar 50.3 dp, gesture bar 24 dp,
// three-button bar 48 dp.
const _statusBar = 132.0;
const _gestureBar = 63.0;
const _threeButtonBar = 126.0;

const _pixelRatio = 2.625;
const _screenHeight = 2400 / _pixelRatio;

/// Loads Roboto from the Flutter SDK as the 'Arial' family.
Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) {
    fail('FLUTTER_ROOT is not set, so Roboto cannot be found. '
        'Run this file with "flutter test".');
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
      fail('${file.path} is missing, so the page would be measured with the '
          'square test font instead of Roboto.');
    }
    loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  }
  await loader.load();
}

Future<void> _pumpSignup(WidgetTester tester, {required double bottom}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = _pixelRatio;
  tester.view.padding = FakeViewPadding(top: _statusBar, bottom: bottom);
  tester.view.viewPadding = FakeViewPadding(top: _statusBar, bottom: bottom);
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(theme: AppTheme.current, home: const SignupScreen()),
  );
  // The background animation repeats, so pumpAndSettle would never end.
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Finder get _logIn => find.widgetWithText(OutlinedButton, 'Log In');
Finder get _createAccount =>
    find.widgetWithText(ElevatedButton, 'Create Account');

/// The scroll position of the page itself (the text fields have their own
/// small scrollables).
ScrollPosition _pagePosition(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(SingleChildScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

void main() {
  setUpAll(_loadFonts);

  testWidgets('Pixel 8, gesture navigation: Log In shows without scrolling',
      (tester) async {
    await _pumpSignup(tester, bottom: _gestureBar);

    // At least 16 dp are left between the button and the gesture bar.
    final visibleBottom = _screenHeight - _gestureBar / _pixelRatio;
    expect(
      tester.getRect(_logIn).bottom,
      lessThanOrEqualTo(visibleBottom - 16),
    );
    expect(_pagePosition(tester).maxScrollExtent, 0);
  });

  testWidgets('Pixel 8, three-button navigation: Log In is not cut',
      (tester) async {
    await _pumpSignup(tester, bottom: _threeButtonBar);

    final visibleBottom = _screenHeight - _threeButtonBar / _pixelRatio;
    expect(tester.getRect(_logIn).bottom, lessThanOrEqualTo(visibleBottom));
  });

  testWidgets('Create Account, then "Already with us?", then Log In',
      (tester) async {
    await _pumpSignup(tester, bottom: _gestureBar);

    final createAccount = tester.getRect(_createAccount);
    final divider = tester.getRect(find.text('Already with us?'));
    final logIn = tester.getRect(_logIn);

    expect(createAccount.bottom, lessThan(divider.top));
    expect(divider.bottom, lessThan(logIn.top));
    // The two buttons keep their size: Log In is still the full-width
    // outlined button.
    expect(logIn.height, 55);
    expect(logIn.width, greaterThan(300));
    expect(createAccount.height, 60);
  });
}
