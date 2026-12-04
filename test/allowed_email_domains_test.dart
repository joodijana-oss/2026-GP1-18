// The allowed list for a new email address
// (lib/utils/allowed_email_domains.dart): exactly five mail provider
// domains, plus any domain that ends with .edu.sa or .gov.sa. Sign Up and
// Change Email use it through Validators.email; Log In and Forgot Password
// do not.
//
// The list only looks at the domain and expects the format check to have
// run first, so the full-address rows go through Validators.email.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:masra/utils/allowed_email_domains.dart';
import 'package:masra/utils/email_domain_check.dart';
import 'package:masra/utils/validators.dart';

const _fixtures = [
  'test/fixtures/email_domains/dev.json',
  'test/fixtures/email_domains/heldout.json',
];

List<String> _fixtureDomains(String path, String key) {
  final fixture =
      jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
  return [
    for (final entry in (fixture[key] as List).cast<Map<String, dynamic>>())
      entry['domain'] as String,
  ];
}

String _domainOf(String address) {
  final trimmed = address.trim();
  return trimmed.substring(trimmed.lastIndexOf('@') + 1);
}

/// Accepted on Sign Up and Change Email.
const _accepted = [
  'name@gmail.com',
  'name@hotmail.com',
  'name@outlook.com',
  'name@yahoo.com',
  'name@icloud.com',
  // Lower-cased and trimmed before the list is asked
  'Name@GMAIL.com',
  'NAME@GMAIL.COM',
  '  sara@Gmail.Com  ',
  // Only the domain is checked, not the part before the @
  'sara+jobs@gmail.com',
  '2@gmail.com',
  // A Saudi university or government domain, at any depth
  'sara@ksu.edu.sa',
  'sara@student.ksu.edu.sa',
  'sara@moe.gov.sa',
  'sara@sub.moe.gov.sa',
  'sara@KSU.EDU.SA',
  'sara@king-saud.edu.sa',
  'sara@xn--abc.edu.sa',
  'sara@gmail.edu.sa',
  // The shared format check allows a label of only hyphens; the ending
  // then matches. Kept as it is, because the format check is shared
  // with Log In.
  'sara@-.edu.sa',
];

/// In email format, but the domain is not allowed.
const _refused = [
  // Addresses outside the list that the earlier rule let through
  '2@me.com',
  'name@gam.co',
  // Other domains of the same companies
  'sara@outlook.sa',
  'sara@live.com',
  'sara@msn.com',
  'sara@me.com',
  'sara@yahoo.co.uk',
  'sara@googlemail.com',
  // Only an exact match counts
  'sara@gmail.com.sa',
  'sara@mail.gmail.com',
  'sara@xgmail.com',
  'sara@gmail.co',
  'sara@g-mail.com',
  // No name before the ending
  'sara@edu.sa',
  'sara@gov.sa',
  // The ending must be a whole label
  'sara@fakeedu.sa',
  // Not a Saudi university or government ending
  'sara@ksu.edu.sa.com',
  'sara@ksu.edu',
  'sara@mit.edu',
  'sara@ox.ac.uk',
  // Company, example and small provider domains
  'sara@stc.com.sa',
  'sara@aramco.com',
  'sara@example.com',
  'sara@proton.me',
  // Misspellings: outside the list, so refused as before
  'sara@gmial.com',
  'sara@gmail.con',
];

/// Not in email format: the format check stops these before the list is
/// asked.
const _badFormat = [
  // Trailing dot
  'sara@gmail.com.',
  'sara@ksu.edu.sa.',
  // A space inside
  'sara@gmail .com',
  'sara @gmail.com',
  // Letters outside A to Z: a Cyrillic letter that looks like "a", Arabic
  // letters, and the Kelvin sign, which lower-cases to "k"
  'sara@gm\u0430il.com',
  '\u0646\u0648\u0631\u0629@gmail.com',
  'sara@\u062c\u0627\u0645\u0639\u0629.edu.sa',
  'sara@\u212asu.edu.sa',
  // An empty label
  'sara@.edu.sa',
  'sara@ksu..edu.sa',
];

void main() {
  group('the list', () {
    test('is exactly the five provider domains and the two endings', () {
      expect(AllowedEmailDomains.domains, {
        'gmail.com',
        'hotmail.com',
        'outlook.com',
        'yahoo.com',
        'icloud.com',
      });
      expect(AllowedEmailDomains.endings, ['.edu.sa', '.gov.sa']);
    });

    test('is switched on', () {
      expect(AllowedEmailDomains.enabled, isTrue);
    });

    test('holds no misspelling: each domain is a known provider domain', () {
      for (final domain in AllowedEmailDomains.domains) {
        expect(EmailDomainCheck.providerDomains, contains(domain),
            reason: domain);
        expect(EmailDomainCheck.check(domain).rule, DomainRule.knownDomain,
            reason: domain);
      }
    });
  });

  group('Validators.email with the list', () {
    test('accepts the five providers and Saudi university and government '
        'addresses', () {
      for (final address in _accepted) {
        expect(Validators.email(address), isNull, reason: address);
        expect(AllowedEmailDomains.isAllowed(_domainOf(address)), isTrue,
            reason: address);
      }
    });

    test('refuses any other domain with the domain error', () {
      for (final address in _refused) {
        // In email format, so only the list can refuse it
        expect(Validators.existingEmail(address), isNull, reason: address);
        expect(Validators.email(address), Validators.emailDomainMessage,
            reason: address);
        expect(AllowedEmailDomains.isAllowed(_domainOf(address)), isFalse,
            reason: address);
      }
    });

    test('an address not in email format gets the format error first', () {
      for (final address in _badFormat) {
        expect(Validators.existingEmail(address),
            Validators.invalidEmailMessage,
            reason: address);
        expect(Validators.email(address), Validators.invalidEmailMessage,
            reason: address);
      }
    });

    test('an empty address keeps its own message', () {
      for (final value in ['', '   ']) {
        expect(Validators.email(value), 'Email address is required.',
            reason: '"$value"');
      }
    });
  });

  group('isAllowed on its own', () {
    test('trims and ignores case', () {
      expect(AllowedEmailDomains.isAllowed(' GMAIL.COM '), isTrue);
    });

    test('needs the whole domain, and a name before an ending', () {
      for (final domain in ['', '.edu.sa', 'edu.sa', 'gmail.com.']) {
        expect(AllowedEmailDomains.isAllowed(domain), isFalse,
            reason: '"$domain"');
      }
    });
  });

  // With the list on, the misspelling check is not called. These show it
  // would add nothing: every misspelling is refused by the list anyway,
  // and every domain the list accepts passes the misspelling check.
  group('the misspelling check adds nothing while the list is on', () {
    test('every misspelling in the fixtures is outside the list', () {
      for (final path in _fixtures) {
        final reject = _fixtureDomains(path, 'reject');
        expect(reject, isNotEmpty, reason: path);
        for (final domain in reject) {
          expect(AllowedEmailDomains.isAllowed(domain), isFalse,
              reason: '$path: $domain');
        }
      }
    });

    test('every domain the list accepts passes the misspelling check', () {
      final allowed = [
        for (final path in _fixtures)
          ..._fixtureDomains(path, 'accept')
              .where(AllowedEmailDomains.isAllowed),
        for (final address in _accepted) _domainOf(address),
      ];
      expect(allowed.length, greaterThan(_accepted.length));
      for (final domain in allowed) {
        expect(EmailDomainCheck.isProviderTypo(domain), isFalse,
            reason: domain);
      }
    });
  });
}
