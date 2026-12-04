import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:masra/utils/validators.dart';

void main() {
  group('email', () {
    test('accepts normal addresses', () {
      for (final email in [
        'name@domain.com',
        'sara.alharbi@ksu.edu.sa',
        'first_last+tag@mail.example.org',
        ' padded@example.com ',
      ]) {
        expect(Validators.email(email), isNull, reason: email);
      }
    });

    test('rejects malformed addresses', () {
      for (final email in [
        'abc',
        'sara@mail',
        'a@b..com',
        '.a@b.com',
        'a.@b.com',
        'a..b@c.com',
        'a@.b.com',
        'a@b.c',
      ]) {
        expect(Validators.email(email), 'Enter a valid email address.',
            reason: email);
      }
    });

    test('empty email has its own message', () {
      expect(Validators.email('  '), 'Email address is required.');
    });

    test('malformed addresses get the format error', () {
      expect(Validators.email('abc'), Validators.invalidEmailMessage);
      expect(Validators.email('a@b.c'), Validators.invalidEmailMessage);
    });

    test('a misspelt mail provider domain gets the domain error', () {
      for (final email in [
        'sara@gmial.com',
        'sara@gmail.con',
        'sara@hotmial.com',
        'sara@outlok.com',
        'sara@yaho.com',
        ' Sara@GMIAL.COM ',
      ]) {
        expect(Validators.email(email), Validators.emailDomainMessage,
            reason: email);
      }
    });

    test('real provider, country, university and company addresses pass',
        () {
      for (final email in [
        'sara@gmail.com',
        'sara@outlook.sa',
        'sara@hotmail.co.uk',
        'sara@ksu.edu.sa',
        'sara@mail.com',
        'sara@ymail.com',
        'sara@proton.com',
        'Sara@GMAIL.COM',
      ]) {
        expect(Validators.email(email), isNull, reason: email);
      }
    });

    test('the domain error is the plain format text, with no hint', () {
      expect(Validators.emailDomainMessage, 'Enter a valid email address.');
      expect(Validators.invalidEmailMessage, 'Enter a valid email address.');
    });
  });

  group('existingEmail (Log In, Forgot Password)', () {
    test('checks the format only, so a misspelt-looking domain passes', () {
      expect(Validators.existingEmail('sara@gmial.com'), isNull);
      expect(Validators.existingEmail('sara@gmail.com'), isNull);
    });

    test('gives the same empty and format messages as email', () {
      for (final value in ['', '  ', 'abc', 'sara@mail', 'a@b..com']) {
        expect(Validators.existingEmail(value), Validators.email(value),
            reason: value);
      }
      expect(Validators.existingEmail('  '), 'Email address is required.');
      expect(Validators.existingEmail('abc'), Validators.invalidEmailMessage);
    });
  });

  group('which message each branch returns (source)', () {
    // Both messages have the same words today, so only the source can
    // show which branch returns which. The checks allow any spacing and an
    // if with or without braces, and skip // comments.
    String code(String path) => File(path).readAsStringSync().replaceAllMapped(
          RegExp(r'(^|\s)//.*$', multiLine: true),
          (comment) => comment[1]!,
        );

    String method(String signature) {
      final source = code('lib/utils/validators.dart');
      final start = source.indexOf(signature);
      expect(start, isNot(-1), reason: signature);
      final end = source.indexOf(RegExp(r'\n  \}\r?\n'), start);
      return source.substring(start, end);
    }

    // "if (<condition>)", then "return <message>;", with or without braces
    RegExp ifReturns(String condition, String message) => RegExp(
          r'if\s*\(\s*' +
              condition +
              r'\s*\)\s*\{?\s*return\s+' +
              message +
              r'\s*;',
        );

    // A call's arguments, with at most one level of brackets inside
    const arguments = r'\((?:[^()]|\([^()]*\))*\)';

    test('email returns the domain error only after the typo check', () {
      final email = method('static String? email(');
      expect(email, isNot(contains('invalidEmailMessage')));
      expect('emailDomainMessage'.allMatches(email), hasLength(1));
      expect(
        email,
        matches(ifReturns(
          r'EmailDomainCheck\s*\.\s*isProviderTypo\s*' + arguments,
          'emailDomainMessage',
        )),
      );
    });

    test('existingEmail returns the format error only after the format '
        'check', () {
      final existing = method('static String? existingEmail(');
      expect(existing, isNot(contains('emailDomainMessage')));
      expect(existing, isNot(contains('EmailDomainCheck')));
      expect('invalidEmailMessage'.allMatches(existing), hasLength(1));
      expect(
        existing,
        matches(ifReturns(
          r'!\s*_emailRegex\s*\.\s*hasMatch\s*' + arguments,
          'invalidEmailMessage',
        )),
      );
    });

    test('only Sign Up and Change Email check for a misspelt domain', () {
      final email = RegExp(r'Validators\s*\.\s*email\b');
      final existingEmail = RegExp(r'Validators\s*\.\s*existingEmail\b');
      for (final path in [
        'lib/screens/signup_screen.dart',
        'lib/screens/profile_screen.dart',
      ]) {
        expect(code(path), matches(email), reason: path);
      }
      for (final path in [
        'lib/screens/login_screen.dart',
        'lib/screens/forgot_password_screen.dart',
      ]) {
        final source = code(path);
        expect(source, matches(existingEmail), reason: path);
        expect(source, isNot(matches(email)), reason: path);
      }
    });
  });

  group('password special characters', () {
    test('every symbol in the Firebase policy counts', () {
      for (final symbol in r'''^$*.[]{}()?"!@#%&/\,><':;|_~`=+-'''.split('')) {
        expect(PasswordValidator.hasSpecial('Abcdefg1$symbol'), isTrue,
            reason: symbol);
      }
    });

    test('letters, digits and spaces are not special', () {
      expect(PasswordValidator.hasSpecial('Abcdefg12'), isFalse);
      expect(PasswordValidator.hasSpecial('Abc defg12'), isFalse);
    });

    test('a strong password passes, a weak one lists what is missing', () {
      expect(PasswordValidator.validate('Abcdefg1~'), isNull);
      final message = PasswordValidator.validate('abcdefgh')!;
      expect(message, contains('an uppercase letter'));
      expect(message, contains('a number'));
      expect(message, contains('a special character'));
    });
  });
}
