import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/screens/forgot_password_screen.dart';
import 'package:masra/screens/login_screen.dart';
import 'package:masra/screens/signup_screen.dart';
import 'package:masra/theme/app_theme.dart';

// The messages under the Sign Up fields. A field shows its message only
// after the user left it or tapped Create Account, and from then on the
// message follows what is in the field now: it goes away as soon as the
// field is fixed. Going to Log In and back keeps what was typed, but not the
// messages or the scroll position.
//
// No Firebase app is needed: a valid form is never submitted, so the check
// always stops before the account is created.

const _nameRequired = 'Name is required.';
const _emailRequired = 'Email address is required.';
const _emailInvalid = 'Enter a valid email address.';
const _passwordRequired = 'Password is required.';
const _passwordRules = 'Your password must meet all the rules below.';
const _confirmRequired = 'Please confirm your password.';
const _mismatch = "Passwords don't match.";
const _match = 'Passwords match.';

const _allMessages = [
  _nameRequired,
  _emailRequired,
  _emailInvalid,
  _passwordRequired,
  _passwordRules,
  _confirmRequired,
  _mismatch,
];

// Both meet every password rule.
const _goodPassword = 'Masra#2026ok';
const _otherGoodPassword = 'Masra#2026no';

/// Loads Roboto from the Flutter SDK as the 'Arial' family (the app's font),
/// so the pages are laid out with a real font and not the square test font.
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

void _setSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

// The background animation repeats, so pumpAndSettle would never end.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _pumpSignup(WidgetTester tester, Size size) async {
  _setSurface(tester, size);
  await tester.pumpWidget(
    MaterialApp(theme: AppTheme.current, home: const SignupScreen()),
  );
  await _settle(tester);
}

// The four fields, in the order they are on the page.
Finder get _fields => find.byType(TextFormField);
Finder get _name => _fields.at(0);
Finder get _email => _fields.at(1);
Finder get _password => _fields.at(2);
Finder get _confirm => _fields.at(3);

/// The email field's own message and its green check.
Finder get _emailMessage =>
    find.descendant(of: _email, matching: find.text(_emailInvalid));
Finder get _emailCheck => find.descendant(
      of: _email,
      matching: find.byIcon(Icons.check_circle_rounded),
    );

Finder get _createAccount =>
    find.widgetWithText(ElevatedButton, 'Create Account');
Finder get _logInButton => find.widgetWithText(OutlinedButton, 'Log In');
Finder get _signUpButton => find.widgetWithText(OutlinedButton, 'Sign Up');

Future<void> _type(WidgetTester tester, Finder field, String text) async {
  await tester.enterText(field, text);
  await _settle(tester);
}

Future<void> _tapCreateAccount(WidgetTester tester) async {
  await tester.ensureVisible(_createAccount);
  await tester.pump();
  await tester.tap(_createAccount);
  await _settle(tester);
}

void _expectNoMessages() {
  for (final message in _allMessages) {
    expect(find.text(message), findsNothing, reason: message);
  }
}

/// The scroll position of the Sign Up page itself (the text fields have
/// their own small scrollables).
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

  testWidgets('a field shows its message only after it is left',
      (tester) async {
    await _pumpSignup(tester, const Size(390, 2400));

    // Still typing the email for the first time: nothing yet.
    await _type(tester, _email, 'n');
    _expectNoMessages();

    // Typing in Confirm Password leaves the email field. Confirm itself is
    // still being typed, so it says nothing yet.
    await _type(tester, _confirm, 'x');
    expect(find.text(_emailInvalid), findsOneWidget);
    expect(find.text(_mismatch), findsNothing);
    expect(find.text(_match), findsNothing);

    // From then on the email message follows the text.
    await _type(tester, _email, 'noura@gmail.com');
    expect(find.text(_emailInvalid), findsNothing);
    // Typing in the email field left Confirm Password.
    expect(find.text(_mismatch), findsOneWidget);
  });

  testWidgets('a password typed before Create Account shows only the rules',
      (tester) async {
    await _pumpSignup(tester, const Size(390, 2400));

    await _type(tester, _password, 'a');
    await _type(tester, _name, 'Noura');

    expect(find.text(_passwordRules), findsNothing);
    expect(find.text(_passwordRequired), findsNothing);
  });

  testWidgets('messages after Create Account go away as fields are fixed',
      (tester) async {
    await _pumpSignup(tester, const Size(390, 2400));

    await _tapCreateAccount(tester);
    expect(find.text(_nameRequired), findsOneWidget);
    expect(find.text(_emailRequired), findsOneWidget);
    expect(find.text(_passwordRequired), findsOneWidget);
    expect(find.text(_confirmRequired), findsOneWidget);

    await _type(tester, _name, 'Noura');
    expect(find.text(_nameRequired), findsNothing);
    await _type(tester, _email, 'noura@gmail.com');
    expect(find.text(_emailRequired), findsNothing);
    expect(find.text(_emailInvalid), findsNothing);
    // The two fields not fixed yet keep their messages.
    expect(find.text(_passwordRequired), findsOneWidget);
    expect(find.text(_confirmRequired), findsOneWidget);

    await _type(tester, _password, 'a');
    expect(find.text(_passwordRequired), findsNothing);
    expect(find.text(_passwordRules), findsOneWidget);

    await _type(tester, _password, _goodPassword);
    expect(find.text(_passwordRules), findsNothing);
    expect(find.text(_passwordRequired), findsNothing);

    await _type(tester, _confirm, _goodPassword);
    expect(find.text(_confirmRequired), findsNothing);
    expect(find.text(_match), findsOneWidget);
    _expectNoMessages();

    // Changing the password after it was confirmed: Confirm follows both
    // fields, and Create Account is still blocked. If it were not, the test
    // would fail here with "No Firebase App".
    await _type(tester, _password, _otherGoodPassword);
    expect(find.text(_match), findsNothing);
    expect(find.text(_mismatch), findsOneWidget);

    await _tapCreateAccount(tester);
    expect(tester.takeException(), isNull);
    expect(find.byType(SignupScreen), findsOneWidget);
    expect(find.text(_mismatch), findsOneWidget);
  });

  // Used on a short page, so the form has to be scrolled to reach Log In.
  Future<void> fillAndOpenLogIn(WidgetTester tester) async {
    await _tapCreateAccount(tester);
    await _type(tester, _name, 'Noura');
    await _type(tester, _email, 'noura@gmail.com');
    await _type(tester, _password, _goodPassword);
    await _type(tester, _confirm, _goodPassword);
    expect(find.text(_match), findsOneWidget);
    // Empty the two password fields again, so there are messages to forget.
    await _type(tester, _password, '');
    await _type(tester, _confirm, '');
    expect(find.text(_passwordRequired), findsOneWidget);
    expect(find.text(_confirmRequired), findsOneWidget);

    await tester.ensureVisible(_logInButton);
    await tester.pump();
    expect(_pagePosition(tester).pixels, greaterThan(0));
    await tester.tap(_logInButton);
    await _settle(tester);
    expect(find.byType(LoginScreen), findsOneWidget);
  }

  void expectCleanSignup(WidgetTester tester) {
    expect(find.byType(LoginScreen), findsNothing);
    _expectNoMessages();
    expect(find.text(_match), findsNothing);
    expect(_pagePosition(tester).pixels, 0);
    expect(find.widgetWithText(TextFormField, 'Noura'), findsOneWidget);
    expect(
      find.widgetWithText(TextFormField, 'noura@gmail.com'),
      findsOneWidget,
    );
  }

  testWidgets('Log In then its Sign Up button: no old messages, top of form',
      (tester) async {
    await _pumpSignup(tester, const Size(390, 700));
    await fillAndOpenLogIn(tester);

    await tester.ensureVisible(_signUpButton);
    await tester.pump();
    await tester.tap(_signUpButton);
    await _settle(tester);

    expectCleanSignup(tester);

    // A new Create Account shows the messages again.
    await _tapCreateAccount(tester);
    expect(find.text(_passwordRequired), findsOneWidget);
    expect(find.text(_confirmRequired), findsOneWidget);
  });

  testWidgets("Log In then the phone's Back: no old messages, top of form",
      (tester) async {
    await _pumpSignup(tester, const Size(390, 700));
    await fillAndOpenLogIn(tester);

    await tester.binding.handlePopRoute();
    await _settle(tester);

    expectCleanSignup(tester);
  });

  testWidgets('Log In still clears a message when its field is fixed',
      (tester) async {
    _setSurface(tester, const Size(390, 2400));
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.current, home: const LoginScreen()),
    );
    await _settle(tester);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Log In'));
    await _settle(tester);
    expect(find.text(_emailRequired), findsOneWidget);
    expect(find.text(_passwordRequired), findsOneWidget);

    await _type(tester, _fields.at(0), 'noura@example.com');
    expect(find.text(_emailRequired), findsNothing);
    expect(find.text(_emailInvalid), findsNothing);
    expect(find.text(_passwordRequired), findsOneWidget);
  });

  // A misspelt mail provider domain gets the same message, in the same
  // place, as an address that is not in email format.
  testWidgets('a misspelt provider domain shows the email message and no '
      'check', (tester) async {
    await _pumpSignup(tester, const Size(390, 2400));

    // Typing in Full Name leaves the email field, so its message shows
    await _type(tester, _email, 'sara@gmial');
    await _type(tester, _name, 'Sara');
    expect(_emailMessage, findsOneWidget);
    final formatErrorHeight = tester.getSize(_email).height;

    for (final typo in [
      'sara@gmial.com',
      'sara@gmail.con',
      ' Sara@Gmial.Com ',
    ]) {
      await _type(tester, _email, typo);
      expect(_emailMessage, findsOneWidget, reason: typo);
      expect(_emailCheck, findsNothing, reason: typo);
      expect(tester.getSize(_email).height, formatErrorHeight, reason: typo);
    }

    // Fixed: the message goes and the check comes back
    await _type(tester, _email, 'sara@gmail.com');
    expect(_emailMessage, findsNothing);
    expect(_emailCheck, findsOneWidget);
    expect(tester.getSize(_email).height, lessThan(formatErrorHeight));
  });

  testWidgets('Create Account stops at a misspelt provider domain',
      (tester) async {
    await _pumpSignup(tester, const Size(390, 2400));
    await _type(tester, _name, 'Sara');
    await _type(tester, _email, 'sara@hotmial.com');
    await _type(tester, _password, _goodPassword);
    await _type(tester, _confirm, _goodPassword);

    // Every other field is valid. If the form went on, the test would fail
    // here with "No Firebase App".
    await _tapCreateAccount(tester);
    expect(tester.takeException(), isNull);
    expect(find.byType(SignupScreen), findsOneWidget);
    expect(_emailMessage, findsOneWidget);
    for (final message in _allMessages) {
      if (message == _emailInvalid) continue;
      expect(find.text(message), findsNothing, reason: message);
    }
    expect(find.text(_match), findsOneWidget);
  });

  // An existing account is never checked for a misspelt domain, so it can
  // always sign in or reset its password. "abc" shows the field is checked.
  for (final (name, page) in const [
    ('Log In', LoginScreen()),
    ('Forgot Password', ForgotPasswordScreen()),
  ]) {
    testWidgets('$name says nothing about a misspelt provider domain',
        (tester) async {
      _setSurface(tester, const Size(390, 2400));
      await tester.pumpWidget(MaterialApp(theme: AppTheme.current, home: page));
      await _settle(tester);
      final email = _fields.first;

      await _type(tester, email, 'abc');
      expect(find.text(_emailInvalid), findsOneWidget);

      await _type(tester, email, 'sara@gmial.com');
      expect(find.text(_emailInvalid), findsNothing);
    });
  }

  // A new address must use an allowed domain. One outside the list gets
  // the same message, in the same place, as an address that is not in
  // email format, and the green check only comes for an allowed domain.
  testWidgets('a domain outside the allowed list shows the email message '
      'and no check', (tester) async {
    await _pumpSignup(tester, const Size(390, 2400));

    // Typing in Full Name leaves the email field, so its message shows
    await _type(tester, _email, 'sara@gmial');
    await _type(tester, _name, 'Sara');
    expect(_emailMessage, findsOneWidget);
    final formatErrorHeight = tester.getSize(_email).height;

    for (final address in [
      '2@me.com',
      'name@gam.co',
      'sara@outlook.sa',
      'sara@stc.com.sa',
      'sara@edu.sa',
      ' Sara@Example.com ',
    ]) {
      await _type(tester, _email, address);
      expect(_emailMessage, findsOneWidget, reason: address);
      expect(_emailCheck, findsNothing, reason: address);
      expect(tester.getSize(_email).height, formatErrorHeight,
          reason: address);
    }

    for (final address in [
      'Name@GMAIL.com',
      'sara@student.ksu.edu.sa',
      'sara@moe.gov.sa',
    ]) {
      await _type(tester, _email, address);
      expect(_emailMessage, findsNothing, reason: address);
      expect(_emailCheck, findsOneWidget, reason: address);
      expect(tester.getSize(_email).height, lessThan(formatErrorHeight),
          reason: address);
    }
  });

  testWidgets('Create Account stops at a domain outside the allowed list',
      (tester) async {
    await _pumpSignup(tester, const Size(390, 2400));
    await _type(tester, _name, 'Sara');
    await _type(tester, _email, 'sara@me.com');
    await _type(tester, _password, _goodPassword);
    await _type(tester, _confirm, _goodPassword);

    // Every other field is valid. If the form went on, the test would fail
    // here with "No Firebase App".
    await _tapCreateAccount(tester);
    expect(tester.takeException(), isNull);
    expect(find.byType(SignupScreen), findsOneWidget);
    expect(_emailMessage, findsOneWidget);
    for (final message in _allMessages) {
      if (message == _emailInvalid) continue;
      expect(find.text(message), findsNothing, reason: message);
    }
    expect(find.text(_match), findsOneWidget);
  });

  // An existing account may use any domain, so Log In and Forgot Password
  // never ask for the allowed list: nobody is locked out.
  for (final (name, page) in const [
    ('Log In', LoginScreen()),
    ('Forgot Password', ForgotPasswordScreen()),
  ]) {
    testWidgets('$name accepts a domain outside the allowed list',
        (tester) async {
      _setSurface(tester, const Size(390, 2400));
      await tester.pumpWidget(MaterialApp(theme: AppTheme.current, home: page));
      await _settle(tester);
      final email = _fields.first;

      await _type(tester, email, 'abc');
      expect(find.text(_emailInvalid), findsOneWidget);

      await _type(tester, email, 'sara@stc.com.sa');
      expect(find.text(_emailInvalid), findsNothing);
    });
  }
}
