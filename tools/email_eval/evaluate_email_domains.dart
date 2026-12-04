// Measures the email domain typo check (lib/utils/email_domain_check.dart)
// on the development list and, when it is there, on the held-out list.
//
// Run it from the project root:
//
//   dart run tools/email_eval/evaluate_email_domains.dart
//   dart run tools/email_eval/evaluate_email_domains.dart --compare-modes
//   dart run tools/email_eval/evaluate_email_domains.dart --write-freeze <file>
//   dart run tools/email_eval/evaluate_email_domains.dart --check-freeze <file>
//
// It prints the SHA-256 of the two frozen files (the check and the
// development list), taken over the text with \n line endings, so a
// line-ending change made by git does not count as a change. Then, for
// each list: the rates by kind, every false
// reject and every miss, and how many accepted domains passed because they
// are listed (rule 1) or by the other rules.
//
// --compare-modes runs the development list with each first-letter mode
// and applies the decision rule fixed before the freeze:
//   1. a mode is out if it rejects any accepted domain other than a
//      "near-target real name";
//   2. of the modes left, the higher reject rate wins;
//   3. "keyboard" wins only if it is at least 5 points above "plain".
// --write-freeze writes the freeze record (hashes, settings, development
// numbers of each mode). --check-freeze compares the hashes of the two
// files now with a freeze record.
//
// Thresholds, fixed before the freeze:
//   development: 100% of accept valid (near-target real names apart),
//                at least 95% of reject flagged;
//   held-out:    100% of accept valid, at least 85% of reject flagged.
// The exit code is 1 when a list misses its threshold or a hash differs.
import 'dart:convert';
import 'dart:io';

import 'package:masra/utils/email_domain_check.dart';

import '../gap_eval/eval_support.dart' show sha256OfText;

const String checkFile = 'lib/utils/email_domain_check.dart';
const String developmentFile = 'test/fixtures/email_domains/dev.json';
const String heldOutFile = 'test/fixtures/email_domains/heldout.json';

/// The accept kind measured apart on the development list.
const String nearTargetKind = 'near-target real name';

const double developmentRejectThreshold = 95;
const double heldOutRejectThreshold = 85;

/// "keyboard" must beat "plain" by this many points to be chosen.
const double keyboardMinimumGain = 5;

/// How the two frozen files are hashed, as written in a freeze record.
const String hashMethod = r'SHA-256 of the text with \n line endings';

const String usage = '''
Usage, from the project root:
  dart run tools/email_eval/evaluate_email_domains.dart
  dart run tools/email_eval/evaluate_email_domains.dart --compare-modes
  dart run tools/email_eval/evaluate_email_domains.dart --write-freeze <file>
  dart run tools/email_eval/evaluate_email_domains.dart --check-freeze <file>''';

class Entry {
  const Entry(this.domain, this.kind);

  final String domain;
  final String kind;
}

class DomainList {
  const DomainList(this.accept, this.reject);

  final List<Entry> accept;
  final List<Entry> reject;

  static DomainList read(String path) {
    final json = jsonDecode(File(path).readAsStringSync()) as Map;
    List<Entry> entries(String key) => [
          for (final item in json[key] as List)
            Entry(
              (item as Map)['domain'] as String,
              item['kind'] as String,
            ),
        ];
    return DomainList(entries('accept'), entries('reject'));
  }
}

/// The result of one list with one first-letter mode.
class ListResult {
  ListResult(this.list, this.mode, {required this.nearTargetApart}) {
    for (final entry in list.accept) {
      final verdict = EmailDomainCheck.check(entry.domain, mode: mode);
      _count(acceptByKind, entry.kind, !verdict.isTypo);
      if (nearTargetApart && entry.kind == nearTargetKind) {
        if (verdict.isTypo) nearTargetRejected.add(entry.domain);
        continue;
      }
      if (verdict.isTypo) {
        falseRejects.add(entry);
      } else if (verdict.rule == DomainRule.knownDomain) {
        passedListed++;
      } else {
        passedOther++;
      }
    }
    for (final entry in list.reject) {
      final verdict = EmailDomainCheck.check(entry.domain, mode: mode);
      _count(rejectByKind, entry.kind, verdict.isTypo);
      if (!verdict.isTypo) misses.add(entry);
    }
  }

  final DomainList list;
  final FirstLetterMode mode;
  final bool nearTargetApart;

  /// kind -> (right, total)
  final Map<String, (int, int)> acceptByKind = {};
  final Map<String, (int, int)> rejectByKind = {};
  final List<Entry> falseRejects = [];
  final List<Entry> misses = [];
  final List<String> nearTargetRejected = [];
  int passedListed = 0;
  int passedOther = 0;

  int get acceptCounted => passedListed + passedOther + falseRejects.length;
  int get acceptValid => passedListed + passedOther;
  int get rejectFlagged => list.reject.length - misses.length;
  double get acceptRate => _percent(acceptValid, acceptCounted);
  double get rejectRate => _percent(rejectFlagged, list.reject.length);

  static void _count(Map<String, (int, int)> byKind, String kind, bool right) {
    final (rightSoFar, total) = byKind[kind] ?? (0, 0);
    byKind[kind] = (rightSoFar + (right ? 1 : 0), total + 1);
  }

  Map<String, dynamic> toJson() => {
        'acceptValid': acceptValid,
        'acceptCounted': acceptCounted,
        'acceptRate': acceptRate,
        'falseRejects': [for (final e in falseRejects) e.domain],
        'passedListed': passedListed,
        'passedOtherRules': passedOther,
        'rejectFlagged': rejectFlagged,
        'rejectTotal': list.reject.length,
        'rejectRate': rejectRate,
        'misses': [for (final e in misses) e.domain],
        if (nearTargetApart) 'nearTargetFalseRejects': nearTargetRejected,
        'acceptByKind': _kindsJson(acceptByKind),
        'rejectByKind': _kindsJson(rejectByKind),
      };

  static Map<String, String> _kindsJson(Map<String, (int, int)> byKind) => {
        for (final MapEntry(key: kind, value: (right, total))
            in byKind.entries)
          kind: '$right/$total',
      };
}

double _percent(int part, int whole) =>
    whole == 0 ? 0 : (1000 * part / whole).round() / 10;

// The text, not the raw bytes: git on Windows may write the file with
// CRLF line endings, and that is not a change.
String _sha256(String path) => sha256OfText(File(path).readAsStringSync());

Map<String, String> _hashesNow() => {
      checkFile: _sha256(checkFile),
      developmentFile: _sha256(developmentFile),
    };

/// The file path given after [flag], or null when [flag] is not given.
/// Stops with the usage text when no path follows it.
String? _pathAfter(List<String> args, String flag) {
  final at = args.indexOf(flag);
  if (at < 0) return null;
  if (at + 1 >= args.length || args[at + 1].startsWith('--')) {
    stderr.writeln('$flag needs a file path.');
    stderr.writeln(usage);
    exit(2);
  }
  return args[at + 1];
}

void main(List<String> args) {
  final checkPath = _pathAfter(args, '--check-freeze');
  final freezePath = _pathAfter(args, '--write-freeze');
  if (checkPath != null && !File(checkPath).existsSync()) {
    stderr.writeln('No freeze record at $checkPath.');
    exit(2);
  }

  for (final path in [checkFile, developmentFile]) {
    if (!File(path).existsSync()) {
      stdout.writeln('Missing $path. Run this from the project root.');
      exit(2);
    }
  }

  var failed = false;

  stdout.writeln('EMAIL DOMAIN TYPO CHECK');
  stdout.writeln('$hashMethod:');
  final hashes = _hashesNow();
  for (final MapEntry(key: path, value: hash) in hashes.entries) {
    stdout.writeln('  $hash  $path');
  }
  stdout.writeln('Settings: first-letter mode '
      '${EmailDomainCheck.firstLetterMode.name}, '
      '${EmailDomainCheck.shortNameEdits} edit for target names of up to '
      '${EmailDomainCheck.longNameLength - 1} letters, '
      '${EmailDomainCheck.longNameEdits} for longer ones');
  stdout.writeln('Targets: ${EmailDomainCheck.targetNames.join(', ')}');

  if (checkPath != null) {
    failed |= !_checkFreeze(checkPath, hashes);
  }

  final development = DomainList.read(developmentFile);
  final compare = args.contains('--compare-modes') || freezePath != null;
  final results = {
    for (final mode in FirstLetterMode.values)
      if (compare || mode == EmailDomainCheck.firstLetterMode)
        mode: ListResult(development, mode, nearTargetApart: true),
  };

  // Only the mode the check uses counts for the exit code
  for (final result in results.values) {
    final met = _report(
      'DEVELOPMENT LIST ($developmentFile), mode ${result.mode.name}',
      result,
      developmentRejectThreshold,
    );
    if (result.mode == EmailDomainCheck.firstLetterMode) failed |= !met;
  }

  if (compare) {
    final chosen = _decide(results);
    stdout.writeln('');
    stdout.writeln('DECISION: ${chosen?.name ?? 'no mode passes'}');
    if (chosen != null && chosen != EmailDomainCheck.firstLetterMode) {
      stdout.writeln('  The check uses '
          '${EmailDomainCheck.firstLetterMode.name}, not ${chosen.name}.');
      failed = true;
    }
    if (freezePath != null) {
      _writeFreeze(freezePath, hashes, results, chosen);
    }
  }

  if (File(heldOutFile).existsSync()) {
    final heldOut = DomainList.read(heldOutFile);
    final inBoth = {for (final e in heldOut.accept) e.domain}
      ..addAll([for (final e in heldOut.reject) e.domain]);
    inBoth.retainAll({
      for (final e in [...development.accept, ...development.reject])
        e.domain,
    });
    stdout.writeln('');
    stdout.writeln('Held-out domains also in the development list: '
        '${inBoth.length}${inBoth.isEmpty ? '' : ' (${inBoth.join(', ')})'}');
    failed |= inBoth.isNotEmpty;
    failed |= !_report(
      'HELD-OUT LIST ($heldOutFile), mode '
      '${EmailDomainCheck.firstLetterMode.name}',
      ListResult(
        heldOut,
        EmailDomainCheck.firstLetterMode,
        nearTargetApart: false,
      ),
      heldOutRejectThreshold,
    );
  } else {
    stdout.writeln('');
    stdout.writeln('No held-out list ($heldOutFile).');
  }

  exit(failed ? 1 : 0);
}

/// Prints one result. True when it meets its thresholds.
bool _report(String title, ListResult result, double rejectThreshold) {
  final acceptOk = result.falseRejects.isEmpty;
  final rejectOk = result.rejectRate >= rejectThreshold;

  stdout.writeln('');
  stdout.writeln(title);
  stdout.writeln('  Accept valid: ${result.acceptValid}/${result.acceptCounted}'
      ' (${result.acceptRate}%) - threshold 100%: '
      '${acceptOk ? 'met' : 'MISSED'}');
  stdout.writeln('    passed because listed (rule 1): ${result.passedListed},'
      ' by the other rules: ${result.passedOther}');
  for (final MapEntry(key: kind, value: (right, total))
      in result.acceptByKind.entries) {
    stdout.writeln('    $kind: $right/$total valid');
  }
  for (final entry in result.falseRejects) {
    stdout.writeln('    FALSE REJECT: ${entry.domain} (${entry.kind})');
  }
  if (result.nearTargetApart) {
    stdout.writeln('  Near-target real names rejected (measured cost, not in '
        'the 100% rule): ${result.nearTargetRejected.length}'
        '${result.nearTargetRejected.isEmpty ? '' : ' - '}'
        '${result.nearTargetRejected.join(', ')}');
  }
  stdout.writeln('  Reject flagged: ${result.rejectFlagged}/'
      '${result.list.reject.length} (${result.rejectRate}%) - threshold '
      '$rejectThreshold%: ${rejectOk ? 'met' : 'MISSED'}');
  for (final MapEntry(key: kind, value: (right, total))
      in result.rejectByKind.entries) {
    stdout.writeln('    $kind: $right/$total flagged');
  }
  for (final entry in result.misses) {
    stdout.writeln('    MISS: ${entry.domain} (${entry.kind})');
  }
  return acceptOk && rejectOk;
}

/// The decision rule fixed before the freeze. Null when no mode passes.
FirstLetterMode? _decide(Map<FirstLetterMode, ListResult> results) {
  final left = {
    for (final MapEntry(key: mode, value: result) in results.entries)
      if (result.falseRejects.isEmpty) mode: result.rejectRate,
  };
  final plain = left[FirstLetterMode.plain];
  final keyboard = left[FirstLetterMode.keyboard];
  if (plain == null && keyboard == null) return null;
  if (plain == null) return FirstLetterMode.keyboard;
  if (keyboard == null) return FirstLetterMode.plain;
  return keyboard - plain >= keyboardMinimumGain
      ? FirstLetterMode.keyboard
      : FirstLetterMode.plain;
}

void _writeFreeze(
  String path,
  Map<String, String> hashes,
  Map<FirstLetterMode, ListResult> results,
  FirstLetterMode? chosen,
) {
  final chosenResult = chosen == null ? null : results[chosen];
  final record = {
    'about': 'Freeze of the email domain typo check before the held-out '
        'run. After this, neither file below changes. QA checks that the '
        'hashes printed by tools/email_eval/evaluate_email_domains.dart '
        'equal these, then runs it once with the held-out list.',
    'frozenOn': DateTime.now().toIso8601String().substring(0, 10),
    'hashMethod': hashMethod,
    'hashes': hashes,
    'settings': {
      'firstLetterMode': EmailDomainCheck.firstLetterMode.name,
      'shortNameEdits': EmailDomainCheck.shortNameEdits,
      'longNameEdits': EmailDomainCheck.longNameEdits,
      'longNameLength': EmailDomainCheck.longNameLength,
      'targets': EmailDomainCheck.targetNames,
      'providerDomains': EmailDomainCheck.providerDomains.length,
    },
    'decisionRule': 'A mode is out if it rejects any development accept '
        'domain other than a "$nearTargetKind". Of the modes left, the '
        'higher reject rate wins; "keyboard" only if at least '
        '$keyboardMinimumGain points above "plain".',
    'decision': chosen?.name,
    'thresholds': {
      'development': '100% accept valid ($nearTargetKind apart), reject '
          '>= $developmentRejectThreshold%',
      'heldOut': '100% accept valid, reject >= $heldOutRejectThreshold%',
    },
    'development': {
      for (final MapEntry(key: mode, value: result) in results.entries)
        mode.name: result.toJson(),
    },
    'measuredCostOfChosenMode':
        chosenResult?.nearTargetRejected ?? const <String>[],
  };
  File(path).writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(record)}\n',
  );
  stdout.writeln('Freeze record written to $path');
}

/// Compares [hashes] with the freeze record at [path]. True when equal.
bool _checkFreeze(String path, Map<String, String> hashes) {
  final record = jsonDecode(File(path).readAsStringSync()) as Map;
  final frozen = (record['hashes'] as Map).cast<String, String>();
  final recordMethod = record['hashMethod'];
  if (recordMethod != hashMethod) {
    // Records written before the change say "raw file bytes"
    stdout.writeln('  The record says "$recordMethod"; this tool hashes the '
        'text with \\n line endings. Both give the same value for a file '
        'with no CR byte and no byte order mark.');
  }
  var same = true;
  for (final MapEntry(key: file, value: hash) in hashes.entries) {
    final equal = frozen[file] == hash;
    same &= equal;
    stdout.writeln('  ${equal ? 'same as the freeze' : 'DIFFERENT from the '
        'freeze'}: $file');
  }
  return same;
}
