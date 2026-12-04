// The email domain typo check (lib/utils/email_domain_check.dart): it
// flags a domain that looks like a misspelt mail provider domain, by its
// similarity to the real provider domains, with no list of misspellings.
//
// Settings, chosen on the development list (fixtures/email_domains/dev.json)
// before the held-out run, with
// `dart run tools/email_eval/evaluate_email_domains.dart --compare-modes`:
//   first-letter mode: keyboard (plain was the other choice);
//   edits allowed from a target name: 1 up to 7 letters, 2 from 8 letters;
//   targets: gmail, googlemail, icloud, ymail, rocketmail, protonmail,
//   hotmail, outlook, yahoo, yandex.
// Development numbers (115 accept, 9 near-target real names, 110 reject):
//   plain:    accept 115/115 valid, reject 94/110 flagged (85.5%);
//   keyboard: accept 115/115 valid, reject 107/110 flagged (97.3%), chosen:
//             no accept rejected and 11.8 points above plain (at least 5).
//   Near-target real names rejected by keyboard (its measured cost):
//   ucloud.com, kcloud.com, gail.com, yandel.com, outlooks.com, hey.co
//   (plain rejects the last four too).
// The held-out list is run once by QA with that tool, not in this test.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:masra/utils/email_domain_check.dart';
import 'package:masra/utils/validators.dart';

const _developmentFile = 'test/fixtures/email_domains/dev.json';
const _heldOutFile = 'test/fixtures/email_domains/heldout.json';
const _nearTargetKind = 'near-target real name';

const _acceptKinds = {
  'provider',
  'provider country variant',
  'small provider',
  'university',
  'company',
  'government',
  'short domain',
  _nearTargetKind,
};

const _rejectKinds = {
  'name typo',
  'suffix typo',
  'name and suffix typo',
  'wrong suffix on an exclusive provider',
};

/// The fixtures that exist now. The held-out list is added by QA after the
/// freeze.
List<String> get _fixtures => [
      _developmentFile,
      if (File(_heldOutFile).existsSync()) _heldOutFile,
    ];

Map<String, dynamic> _read(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

List<Map<String, dynamic>> _entries(Map<String, dynamic> fixture, String key) =>
    (fixture[key] as List).cast<Map<String, dynamic>>();

void _expectVerdict(String domain, bool isTypo, DomainRule rule) {
  final verdict = EmailDomainCheck.check(domain);
  expect(verdict.isTypo, isTypo, reason: domain);
  expect(verdict.rule, rule, reason: domain);
}

/// Rule 4's name test (edits and first letter, keyboard mode), built from
/// the public parts, so it can be asked about a listed provider name too.
bool _nearTarget(String name, String target) {
  final maxEdits = target.length >= EmailDomainCheck.longNameLength
      ? EmailDomainCheck.longNameEdits
      : EmailDomainCheck.shortNameEdits;
  if (EmailDomainCheck.editDistance(name, target) > maxEdits) return false;
  return name[0] == target[0] ||
      EmailDomainCheck.isNeighbourKey(name[0], target[0]) ||
      (name.length > 1 && name[0] == target[1] && name[1] == target[0]);
}

Set<String> get _providerNames => {
      for (final domain in EmailDomainCheck.providerDomains)
        EmailDomainCheck.split(domain)!.name,
    };

void main() {
  group('editDistance', () {
    test('counts inserts, deletes, substitutions and swaps as one each', () {
      for (final (a, b, distance) in [
        ('gmail', 'gmail', 0),
        ('gmial', 'gmail', 1), // swap
        ('gmal', 'gmail', 1), // missing letter
        ('gmaill', 'gmail', 1), // doubled letter
        ('gnail', 'gmail', 1), // other letter
        ('con', 'com', 1),
        ('hotmart', 'hotmail', 2),
        ('icould', 'icloud', 2),
        ('', 'com', 3),
        ('com', '', 3),
      ]) {
        expect(EmailDomainCheck.editDistance(a, b), distance,
            reason: '$a / $b');
        expect(EmailDomainCheck.editDistance(b, a), distance,
            reason: '$b / $a');
      }
    });

    test('a swapped pair is not edited again (optimal string alignment)', () {
      expect(EmailDomainCheck.editDistance('ca', 'abc'), 3);
    });
  });

  group('split', () {
    test('takes the name and its ending by structure only', () {
      for (final (domain, name, suffix) in [
        ('gmail.com', 'gmail', 'com'),
        ('hotmail.co.uk', 'hotmail', 'co.uk'),
        ('student.ksu.edu.sa', 'ksu', 'edu.sa'),
        ('stc.com.sa', 'stc', 'com.sa'),
        ('mail.example.org', 'example', 'org'),
        ('outlook.sa', 'outlook', 'sa'),
        (' GMail.COM ', 'gmail', 'com'),
      ]) {
        expect(EmailDomainCheck.split(domain), (name: name, suffix: suffix),
            reason: domain);
      }
    });

    test('a domain without two labels has no parts', () {
      expect(EmailDomainCheck.split('localhost'), isNull);
      expect(EmailDomainCheck.split('a..com'), isNull);
    });
  });

  group('rules', () {
    test('1. a real provider domain is valid', () {
      for (final domain in [
        'gmail.com',
        'mail.com',
        'ymail.com',
        'email.com',
        'proton.me',
        'hotmail.co.uk',
        'outlook.sa',
        'yahoo.co.uk',
      ]) {
        _expectVerdict(domain, false, DomainRule.knownDomain);
      }
    });

    test('2. university and government domains are valid', () {
      for (final domain in [
        'ksu.edu.sa',
        'student.ksu.edu.sa',
        'mit.edu',
        'ox.ac.uk',
        'moe.gov.sa',
      ]) {
        _expectVerdict(domain, false, DomainRule.institutional);
      }
    });

    test('3. a provider name with an ending one edit from its own is '
        'misspelt', () {
      for (final domain in [
        'gmail.con',
        'gmail.co',
        'gmail.cm',
        'gmail.om',
        'gmail.ocm',
        'hotmail.comm',
        'outlook.con',
        'live.con',
        'aol.con',
        'me.con',
        'yahoo.cm',
      ]) {
        _expectVerdict(domain, true, DomainRule.providerEnding);
      }
    });

    test('3. any other ending on gmail, icloud and the other one-domain '
        'targets is misspelt', () {
      for (final domain in ['gmail.sa', 'gmail.com.sa', 'icloud.sa']) {
        _expectVerdict(domain, true, DomainRule.providerEnding);
      }
    });

    test('3. other endings on a provider name stay valid', () {
      for (final domain in [
        // proton, me and mac give addresses on one domain but are not
        // targets
        'proton.com',
        'mac.org',
        'me.sa',
        // Country endings are not compared with each other
        'outlook.com.sa',
        'outlook.co.uk',
        'live.sa',
      ]) {
        _expectVerdict(domain, false, DomainRule.providerEnding);
      }
    });

    test('4. a name close to a well-known provider name is misspelt', () {
      for (final domain in [
        'gmial.com',
        'hotmial.com',
        'outlok.com',
        'yaho.com',
        'iclod.com',
        'hotmial.co.uk',
        'gmial.con',
        // Two edits from a target of 8 letters or more
        'prtonmial.com',
      ]) {
        _expectVerdict(domain, true, DomainRule.nearProviderName);
      }
    });

    test('5. real domains near a provider name stay valid', () {
      for (final domain in [
        'hotmart.com', // two edits from a 7-letter name
        'outloud.com',
        'gail.co.in', // an ending far from gmail's
        'cloud.com', // a missing first letter never matches
        'wahoo.com', // w is not next to y
        'google.com',
      ]) {
        _expectVerdict(domain, false, DomainRule.other);
      }
    });
  });

  group('first-letter mode', () {
    test('keyboard is the chosen mode', () {
      expect(EmailDomainCheck.firstLetterMode, FirstLetterMode.keyboard);
    });

    test('a neighbouring key or swapped first letters match only in '
        'keyboard mode', () {
      for (final domain in ['fmail.com', 'mgail.com']) {
        expect(EmailDomainCheck.isProviderTypo(domain), isTrue,
            reason: domain);
        expect(
          EmailDomainCheck.check(domain, mode: FirstLetterMode.plain).isTypo,
          isFalse,
          reason: domain,
        );
      }
    });

    test('a missing first letter matches in neither mode', () {
      for (final mode in FirstLetterMode.values) {
        expect(EmailDomainCheck.check('cloud.com', mode: mode).isTypo,
            isFalse,
            reason: mode.name);
      }
    });

    test('neighbouring keys follow the QWERTY layout', () {
      for (final (a, b) in [('g', 'h'), ('g', 't'), ('g', 'y'), ('g', 'b'),
          ('y', 'u'), ('i', 'k'), ('a', 'z'), ('o', 'p')]) {
        expect(EmailDomainCheck.isNeighbourKey(a, b), isTrue, reason: '$a$b');
      }
      for (final (a, b) in [('y', 'w'), ('i', 'c'), ('g', 'r'), ('a', 'x'),
          ('g', 'g')]) {
        expect(EmailDomainCheck.isNeighbourKey(a, b), isFalse,
            reason: '$a$b');
      }
      // The same both ways
      const letters = 'abcdefghijklmnopqrstuvwxyz';
      for (final a in letters.split('')) {
        for (final b in letters.split('')) {
          expect(EmailDomainCheck.isNeighbourKey(a, b),
              EmailDomainCheck.isNeighbourKey(b, a),
              reason: '$a$b');
        }
      }
    });
  });

  group('provider data', () {
    // No test can show offline that an entry is a real mail domain (the
    // mail server checks in the build notes do that). These check what
    // can be checked: rule 1 reaches every entry, and no entry has the
    // shape of a misspelling.

    test('rule 1 reaches every listed domain, and none is listed twice', () {
      final domains = EmailDomainCheck.providerDomains;
      expect(domains.toSet(), hasLength(domains.length));
      for (final domain in domains) {
        final parts = EmailDomainCheck.split(domain);
        expect(parts == null ? null : '${parts.name}.${parts.suffix}', domain,
            reason: 'splits back to itself: $domain');
        _expectVerdict(domain, false, DomainRule.knownDomain);
        expect(Validators.existingEmail('name@$domain'), isNull,
            reason: domain);
      }
    });

    test('every listed ending is a country code, com or net', () {
      // A country code alone or after co, com or net (sa, co.uk, net.au),
      // or com or net. So "con" or "comm" cannot be listed; a new generic
      // ending has to be added here on purpose.
      final ending = RegExp(r'^(((co|com|net)\.)?[a-z]{2}|com|net)$');
      for (final domain in EmailDomainCheck.providerDomains) {
        expect(EmailDomainCheck.split(domain)!.suffix, matches(ending),
            reason: domain);
      }
    });

    test('the name test used here agrees with rule 4', () {
      // Every name in the development list that is not a provider name,
      // with ".com" (an ending of every target): the check flags it
      // exactly when the test above finds a target it is near.
      final development = _read(_developmentFile);
      final names = {
        for (final key in ['accept', 'reject'])
          for (final entry in _entries(development, key))
            EmailDomainCheck.split(entry['domain'] as String)!.name,
      }.difference(_providerNames);
      expect(names.length, greaterThan(100));
      for (final name in names) {
        expect(
          EmailDomainCheck.targetNames.any((t) => _nearTarget(name, t)),
          EmailDomainCheck.isProviderTypo('$name.com'),
          reason: name,
        );
      }
    });

    test('no listed name is near a target, other than the targets', () {
      // A misspelt name listed as a provider would pass by rule 1. It
      // would be near the provider it misspells, so it fails here (or, if
      // listed as a target, in the next test).
      final targets = EmailDomainCheck.targetNames.toSet();
      for (final name in _providerNames.difference(targets)) {
        for (final target in targets) {
          expect(_nearTarget(name, target), isFalse, reason: '$name / $target');
        }
      }
    });

    test('the targets are the big providers only', () {
      expect(EmailDomainCheck.targetNames.toSet(), {
        'gmail',
        'googlemail',
        'hotmail',
        'outlook',
        'yahoo',
        'ymail',
        'rocketmail',
        'icloud',
        'protonmail',
        'yandex',
      });
    });
  });

  group('fixtures', () {
    test('every fixture has the agreed format', () {
      for (final path in _fixtures) {
        final fixture = _read(path);
        expect(fixture.keys.toSet(), {'about', 'accept', 'reject'},
            reason: path);
        expect(fixture['about'], isA<String>(), reason: path);

        final seen = <String>{};
        for (final (key, kinds) in [
          ('accept', _acceptKinds),
          ('reject', _rejectKinds),
        ]) {
          final entries = _entries(fixture, key);
          expect(entries.length, greaterThanOrEqualTo(60), reason: path);
          for (final entry in entries) {
            final domain = entry['domain'];
            expect(entry.keys.toSet(), {'domain', 'kind'}, reason: '$entry');
            expect(domain, isA<String>(), reason: '$entry');
            expect(kinds, contains(entry['kind']), reason: '$entry');
            expect(domain, (domain as String).trim().toLowerCase(),
                reason: domain);
            // In email format, so only the domain check can decide
            expect(Validators.existingEmail('name@$domain'), isNull,
                reason: domain);
            expect(seen.add(domain), isTrue, reason: 'twice: $domain');
          }
        }
        if (path != _developmentFile) {
          expect(
            _entries(fixture, 'accept').map((e) => e['kind']),
            isNot(contains(_nearTargetKind)),
            reason: '$path: near-target real names are for development only',
          );
        }
      }
    });

    test('the development list meets its thresholds', () {
      final fixture = _read(_developmentFile);
      for (final entry in _entries(fixture, 'accept')) {
        if (entry['kind'] == _nearTargetKind) continue;
        expect(EmailDomainCheck.isProviderTypo(entry['domain'] as String),
            isFalse,
            reason: '${entry['domain']} (${entry['kind']})');
      }
      final reject = _entries(fixture, 'reject');
      final flagged = reject
          .where((e) => EmailDomainCheck.isProviderTypo(e['domain'] as String))
          .length;
      expect(flagged / reject.length, greaterThanOrEqualTo(0.95),
          reason: '$flagged of ${reject.length} flagged');
    });

    test('no domain is in both fixtures', () {
      if (!File(_heldOutFile).existsSync()) return;
      Set<String> domains(String path) => {
            for (final key in ['accept', 'reject'])
              for (final entry in _entries(_read(path), key))
                entry['domain'] as String,
          };
      expect(
        domains(_developmentFile).intersection(domains(_heldOutFile)),
        isEmpty,
      );
    });

    test('no misspelt domain or name is written in the app '
        '(understand, don\'t memorize)', () {
      final providerNames = _providerNames;
      final sources = {
        for (final file in Directory('lib').listSync(recursive: true))
          if (file is File && file.path.endsWith('.dart'))
            file.path: file.readAsStringSync(),
      };
      for (final path in _fixtures) {
        for (final entry in _entries(_read(path), 'reject')) {
          final domain = entry['domain'] as String;
          expect(EmailDomainCheck.providerDomains, isNot(contains(domain)),
              reason: domain);
          final name = EmailDomainCheck.split(domain)!.name;
          final words = [domain, if (!providerNames.contains(name)) name];
          for (final word in words) {
            // The word on its own, in any quotes or none, in code or a
            // comment. A domain inside a longer one ("hotmail.co" in
            // "hotmail.co.uk") does not count; a name before a dot does.
            final end = word.contains('.')
                ? r'(?![a-z0-9-]|\.[a-z0-9])'
                : r'(?![a-z0-9-])';
            final written = RegExp(
              '(?<![a-z0-9-])${RegExp.escape(word)}$end',
              caseSensitive: false,
            );
            for (final MapEntry(key: file, value: source) in sources.entries) {
              expect(source, isNot(matches(written)), reason: '$file $word');
            }
          }
        }
      }
    });
  });
}
