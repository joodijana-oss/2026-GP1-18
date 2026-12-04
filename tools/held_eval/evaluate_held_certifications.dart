// Measures the rule that decides which certifications the CV already
// lists (lib/features/certifications/held_certifications.dart) against
// the name comparison of the recommender it replaces on the screens.
//
// Run it from the project root:
//
//   dart run tools/held_eval/evaluate_held_certifications.dart
//   dart run tools/held_eval/evaluate_held_certifications.dart --timing
//   dart run tools/held_eval/evaluate_held_certifications.dart --write-freeze <record>
//   dart run tools/held_eval/evaluate_held_certifications.dart --check-freeze <record>
//   dart run tools/held_eval/evaluate_held_certifications.dart --list <file> --check-freeze <record> --out <report>
//
// A list holds certificates as a CV analysis stores them ({name, issuer}):
//   "same": the CV holds catalogue certification "id". It must be hidden,
//           and nothing else.
//   "near": the CV holds "id" (a catalogue id, or "" when it is not in the
//           catalogue). "notHide" is the catalogue certification it looks
//           like. Only wrong hides count.
//
// For the old comparison and for the rule it prints, counted over the
// whole catalogue:
//   missed hides: "same" entries whose certification is not hidden;
//   wrong hides:  hidden certifications other than the entry's own;
//   the catalogue against itself: every certification's name and short
//   name, with and without its issuer, must hide that certification and
//   no other.
//
// The catalogue is split in two halves by id (sorted, every second one).
// The rule was worked out on the development half: the development list
// (test/fixtures/held_certifications/dev.json), together with the
// catalogue against itself, which covers both halves. Any other list is
// about the other half. It is run only when every file that can change
// the numbers is the same as in a freeze record, and only with --out, so
// its one run is kept. For such a list the tool prints a verdict:
//   1. the rule makes no wrong hide;
//   2. the rule misses fewer hides than the old comparison;
//   3. the catalogue against itself gives no missed and no wrong hide.
// The exit code is 1 when the verdict is FAIL or a file differs from the
// freeze record.
//
// The tool never imports Flutter or Firestore code.
import 'dart:convert';
import 'dart:io';

import 'package:masra/features/certifications/held_certifications.dart';
import 'package:masra/models/certification.dart';
import 'package:masra/services/content_based_recommender.dart';
import 'package:masra/utils/skill_matcher.dart';

import '../gap_eval/eval_support.dart'
    show Args, fail, loadCertifications, readText, sha256Hex, sha256OfText;

const String ruleFile = 'lib/features/certifications/held_certifications.dart';
const String toolFile = 'tools/held_eval/evaluate_held_certifications.dart';
const String developmentList = 'test/fixtures/held_certifications/dev.json';
const String catalogueFile = 'lib/assets/data/Masra_IT_Certifications.csv';

/// Every file that can change the numbers, hashed in the freeze record:
/// the rule and what it reads, the old comparison, this tool and its data.
const List<String> frozenFiles = [
  ruleFile,
  toolFile,
  developmentList,
  catalogueFile,
  'lib/utils/skill_matcher.dart',
  'lib/services/content_based_recommender.dart',
  'lib/models/certification.dart',
];

/// How many certifications the catalogue holds. A catalogue that is read
/// wrongly gives none, and a measure over no certification finds no
/// mistake, so the count is checked before anything is measured.
const int catalogueSize = 294;

const String hashMethod =
    r'SHA-256 of the text with \n line endings, without a byte order mark';

const List<String> verdictRule = [
  'the rule makes no wrong hide',
  'the rule misses fewer hides than the old comparison',
  'the catalogue against itself gives no missed and no wrong hide',
];

/// The career path every certification gets in the copy of the catalogue
/// that the old comparison is measured on, so no certification is left
/// out for its career path.
const String probePath = 'probe';

final StringBuffer _report = StringBuffer();

void _line([String text = '']) {
  stdout.writeln(text);
  _report.writeln(text);
}

/// One line of a list.
class Entry {
  const Entry({
    required this.same,
    required this.id,
    required this.name,
    required this.issuer,
    required this.notHide,
  });

  /// True for "same", false for "near".
  final bool same;
  final String id;
  final String name;
  final String issuer;
  final String notHide;

  String get shown => issuer.isEmpty ? '"$name"' : '"$name" / "$issuer"';
}

/// What one way of deciding hides for each entry of a list.
class Result {
  Result(this.entries, this.hidden);

  final List<Entry> entries;

  /// The hidden ids, per entry.
  final List<Set<String>> hidden;

  bool missedAt(int i) => entries[i].same && !hidden[i].contains(entries[i].id);

  /// The hidden certifications that are not the entry's own.
  Set<String> wrongAt(int i) => hidden[i].difference({entries[i].id});

  int missed([bool Function(Entry)? only]) => [
    for (var i = 0; i < entries.length; i++)
      if ((only == null || only(entries[i])) && missedAt(i)) i,
  ].length;

  int wrong([bool Function(Entry)? only]) {
    var count = 0;
    for (var i = 0; i < entries.length; i++) {
      if (only == null || only(entries[i])) count += wrongAt(i).length;
    }
    return count;
  }

  int wrongEntries([bool Function(Entry)? only]) => [
    for (var i = 0; i < entries.length; i++)
      if ((only == null || only(entries[i])) && wrongAt(i).isNotEmpty) i,
  ].length;

  Map<String, int> toJson() => {
    'missedHides': missed(),
    'wrongHides': wrong(),
    'entriesWithAWrongHide': wrongEntries(),
  };
}

String _hashOf(String path) => sha256OfText(readText(path));

void main(List<String> arguments) {
  final args = Args(
    arguments,
    known: {'--list', '--check-freeze', '--write-freeze', '--out', '--timing'},
  );
  final listPath = args.value('--list') ?? developmentList;
  final checkPath = args.value('--check-freeze');
  final writePath = args.value('--write-freeze');
  final outPath = args.value('--out');

  for (final path in [...frozenFiles, listPath]) {
    if (!File(path).existsSync()) {
      fail('File not found: $path (run this from the project root).');
    }
  }

  // Everything that could stop the run is checked before a single entry
  // of the list is read. The list is the development list when its text
  // is the development list's, wherever the file is.
  final listHash = _hashOf(listPath);
  final development = listHash == _hashOf(developmentList);
  if (writePath != null) {
    if (!development) fail('--write-freeze runs on the development list only.');
    if (File(writePath).existsSync()) {
      fail('$writePath already exists. A freeze is written once.');
    }
  }
  if (outPath != null && File(outPath).existsSync()) {
    fail('$outPath already exists. Nothing was run.');
  }
  if (!development) {
    if (checkPath == null) {
      fail(
        'A list other than the development list is run only with '
        '--check-freeze <record>.',
      );
    }
    if (outPath == null) {
      fail(
        'A list other than the development list is run only with --out, '
        'so its one run is kept.',
      );
    }
  }
  final problems = checkPath == null
      ? const <String>[]
      : _freezeProblems(checkPath);
  if (!development && problems.isNotEmpty) {
    fail(
      'The freeze does not match, nothing was run:\n  '
      '${problems.join('\n  ')}',
    );
  }

  final catalogue = loadCertifications(catalogueFile);
  if (catalogue.length != catalogueSize) {
    fail(
      '$catalogueFile gave ${catalogue.length} certifications, not '
      '$catalogueSize. Nothing was measured.',
    );
  }
  final ids = [for (final item in catalogue) item.id]..sort();
  if (ids.toSet().length != ids.length) fail('The catalogue repeats an id.');
  final developmentHalf = {for (var i = 0; i < ids.length; i += 2) ids[i]};
  final half = development
      ? developmentHalf
      : ids.toSet().difference(developmentHalf);

  final entries = _readList(listPath);
  final invalid = _listProblems(entries, ids.toSet(), half);
  if (invalid.isNotEmpty) {
    fail(
      '$listPath is not a valid list, nothing was measured:\n  '
      '${invalid.take(20).join('\n  ')}'
      '${invalid.length > 20 ? '\n  and ${invalid.length - 20} more' : ''}',
    );
  }

  _line('CERTIFICATIONS THE CV ALREADY LISTS');
  _line('$hashMethod:');
  for (final path in frozenFiles) {
    _line('  ${_hashOf(path)}  $path');
  }
  _line(
    'List: $listPath (${development ? 'the development list' : 'not '
              'the development list'})',
  );
  _line('  $listHash');
  if (checkPath != null) {
    _line('Freeze record: $checkPath');
    if (problems.isEmpty) {
      _line('  every frozen file is the same as in the record');
    } else {
      for (final problem in problems) {
        _line('  $problem');
      }
    }
  }
  final sameCount = entries.where((e) => e.same).length;
  _line(
    'Catalogue: ${catalogue.length} certifications. Entries: '
    '${entries.length} ($sameCount same, ${entries.length - sameCount} '
    'near), about the ${development ? 'development' : 'other'} half of '
    'the catalogue (${half.length} certifications).',
  );

  final old = _OldComparison(catalogue);
  final rule = HeldCertifications(catalogue);
  final oldResult = Result(entries, [
    for (final e in entries) old.hidden(e.name, e.issuer),
  ]);
  final ruleResult = Result(entries, [
    for (final e in entries) rule.idsOf(e.name, e.issuer),
  ]);

  _line();
  _line('THE LIST');
  _printTotals('Old comparison', oldResult, sameCount);
  _printTotals('Rule', ruleResult, sameCount);
  _line();
  _printFailures('Old comparison', oldResult);
  _line();
  _printFailures('Rule', ruleResult);
  _line();
  _line('Hidden by the old comparison and not by the rule:');
  var lost = 0;
  for (var i = 0; i < entries.length; i++) {
    if (entries[i].same && !oldResult.missedAt(i) && ruleResult.missedAt(i)) {
      lost++;
      _line('  ${entries[i].id}: ${entries[i].shown}');
    }
  }
  if (lost == 0) _line('  none');

  if (!development) {
    _line();
    _line('PARTS OF THE LIST (shown apart; the verdict is on all entries)');
    final names = <String>{
      for (final item in catalogue) ...[
        SkillMatcher.identityKey(item.name),
        SkillMatcher.identityKey(item.shortName),
      ],
    }..remove('');
    bool written(Entry e) => names.contains(SkillMatcher.identityKey(e.name));
    final seenIds = {
      for (final e in _readList(developmentList))
        if (!e.same && e.id.isNotEmpty && !developmentHalf.contains(e.id)) e.id,
    };
    bool seen(Entry e) => seenIds.contains(e.id);
    _printPart(
      'Name written as a catalogue name or short name (the catalogue '
      'against itself already measures these)',
      written,
      oldResult,
      ruleResult,
    );
    _printPart(
      'About one of the ${seenIds.length} certifications of this half that '
      'a near entry of the development list holds',
      seen,
      oldResult,
      ruleResult,
    );
    _printPart(
      'All other entries',
      (e) => !written(e) && !seen(e),
      oldResult,
      ruleResult,
    );
  }

  _line();
  final selfOld = _selfTest('Old comparison', catalogue, old.hidden);
  final selfRule = _selfTest('Rule', catalogue, rule.idsOf);

  var failed = checkPath != null && problems.isNotEmpty;
  if (!development) {
    final checks = [
      ruleResult.wrong() == 0,
      ruleResult.missed() < oldResult.missed(),
      selfRule.missed == 0 && selfRule.wrong == 0,
    ];
    final numbers = [
      '${ruleResult.wrong()} wrong',
      '${ruleResult.missed()} against ${oldResult.missed()}',
      'missed ${selfRule.missed}, wrong ${selfRule.wrong}',
    ];
    _line();
    _line('VERDICT');
    for (var i = 0; i < checks.length; i++) {
      _line(
        '  ${i + 1}. ${verdictRule[i]}: ${checks[i] ? 'yes' : 'NO'} '
        '(${numbers[i]})',
      );
    }
    final pass = checks.every((ok) => ok);
    _line('  ${pass ? 'PASS' : 'FAIL'}');
    // How many hides the rule may miss is not part of the verdict; the
    // share is printed so it can be judged.
    _line(
      '  Shown only, not part of the verdict: the rule misses '
      '${_percent(ruleResult.missed(), sameCount)} of the "same" entries, '
      'the old comparison ${_percent(oldResult.missed(), sameCount)}.',
    );
    failed |= !pass;
  }

  if (args.has('--timing')) _printTiming(catalogue);

  if (outPath != null) {
    File(outPath).writeAsStringSync(_report.toString());
    stdout.writeln('Written to $outPath.');
  }
  if (writePath != null) {
    _writeFreeze(
      writePath,
      entries: entries,
      old: oldResult,
      rule: ruleResult,
      selfOld: selfOld,
      selfRule: selfRule,
    );
    stdout.writeln('Freeze record written to $writePath.');
  }
  exit(failed ? 1 : 0);
}

// ---------------------------------------------------------
// THE LIST
// ---------------------------------------------------------

List<Entry> _readList(String path) {
  final dynamic decoded;
  try {
    decoded = jsonDecode(readText(path));
  } on FormatException catch (e) {
    fail('$path is not valid JSON: ${e.message}');
  }
  final raw = decoded is Map ? decoded['entries'] : null;
  if (raw is! List) fail('$path has no "entries" list.');
  final entries = <Entry>[];
  for (final item in raw) {
    final kind = item is Map ? item['kind'] : null;
    final name = item is Map ? item['name'] : null;
    if ((kind != 'same' && kind != 'near') || name is! String) {
      fail(
        '$path: entry ${entries.length + 1} needs "kind" (same or near) '
        'and "name".',
      );
    }
    entries.add(
      Entry(
        same: kind == 'same',
        id: (item as Map)['id']?.toString() ?? '',
        name: name,
        issuer: item['issuer']?.toString() ?? '',
        notHide: item['notHide']?.toString() ?? '',
      ),
    );
  }
  return entries;
}

/// What makes a list unfit to measure with. [half] holds the ids the
/// list is about.
List<String> _listProblems(
  List<Entry> entries,
  Set<String> ids,
  Set<String> half,
) {
  final problems = <String>[];
  final sameEntries = <String, int>{};
  for (var i = 0; i < entries.length; i++) {
    final e = entries[i];
    final at = 'entry ${i + 1} (${e.shown})';
    if (e.same) {
      if (!ids.contains(e.id)) {
        problems.add('$at: "${e.id}" is not a catalogue id.');
      } else if (!half.contains(e.id)) {
        problems.add('$at: "${e.id}" is in the other half of the catalogue.');
      }
      sameEntries[e.id] = (sameEntries[e.id] ?? 0) + 1;
    } else {
      if (e.id.isNotEmpty && !ids.contains(e.id)) {
        problems.add('$at: "${e.id}" is not a catalogue id.');
      }
      if (!ids.contains(e.notHide)) {
        problems.add('$at: notHide "${e.notHide}" is not a catalogue id.');
      } else if (!half.contains(e.notHide)) {
        problems.add(
          '$at: notHide "${e.notHide}" is in the other half of '
          'the catalogue.',
        );
      }
    }
  }
  // One spelling of a certification says little about the rule.
  sameEntries.forEach((id, count) {
    if (count < 2) problems.add('"$id" has only $count "same" entry.');
  });
  if (sameEntries.isEmpty) problems.add('The list has no "same" entry.');
  return problems;
}

// ---------------------------------------------------------
// THE OLD COMPARISON
// ---------------------------------------------------------

/// The recommender's own name comparison, measured through the
/// recommender itself: what it leaves out of its result is hidden.
class _OldComparison {
  _OldComparison(List<Certification> catalogue)
    : _catalogue = [
        for (final c in catalogue)
          Certification(
            id: c.id,
            name: c.name,
            shortName: c.shortName,
            issuer: c.issuer,
            examCode: c.examCode,
            level: c.level,
            category: c.category,
            description: c.description,
            descriptionAr: c.descriptionAr,
            careerPaths: const [probePath],
            skills: c.skills,
            officialUrl: c.officialUrl,
            verified: c.verified,
            statusNote: c.statusNote,
          ),
      ];

  final List<Certification> _catalogue;

  Set<String> hidden(String name, [String issuer = '']) {
    final result = const ContentBasedRecommender().recommendCertifications(
      analysis: {
        'careerGoalId': probePath,
        'skillGaps': const <String>[],
        'currentSkills': const <String>[],
        'certifications': [
          {'name': name, 'issuer': issuer},
        ],
      },
      certifications: _catalogue,
    );
    final shown = {for (final m in result.ranked) m.certification.id};
    final hidden = {
      for (final c in _catalogue)
        if (!shown.contains(c.id)) c.id,
    };
    if (hidden.length != result.hiddenOwned) {
      fail(
        'The recommender hid ${result.hiddenOwned} certifications but '
        '${hidden.length} are missing from its result.',
      );
    }
    return hidden;
  }
}

// ---------------------------------------------------------
// PRINTING
// ---------------------------------------------------------

String _percent(int part, int whole) =>
    whole == 0 ? 'n/a' : '${(100 * part / whole).toStringAsFixed(1)}%';

void _printTotals(String title, Result result, int sameCount) {
  _line(
    '  $title: missed hides ${result.missed()} of $sameCount "same" '
    'entries (${_percent(result.missed(), sameCount)}); wrong hides '
    '${result.wrong()}, in ${result.wrongEntries()} entries '
    '(${result.wrongEntries((e) => e.same)} same, '
    '${result.wrongEntries((e) => !e.same)} near)',
  );
}

void _printFailures(String title, Result result) {
  _line('$title, missed hides:');
  var any = false;
  for (var i = 0; i < result.entries.length; i++) {
    if (!result.missedAt(i)) continue;
    any = true;
    _line('  ${result.entries[i].id}: ${result.entries[i].shown}');
  }
  if (!any) _line('  none');
  _line('$title, wrong hides:');
  any = false;
  for (var i = 0; i < result.entries.length; i++) {
    final wrong = result.wrongAt(i);
    if (wrong.isEmpty) continue;
    any = true;
    final e = result.entries[i];
    _line(
      '  ${e.same ? 'same' : 'near'} ${e.shown} hides '
      '${(wrong.toList()..sort()).join(', ')}',
    );
  }
  if (!any) _line('  none');
}

void _printPart(
  String title,
  bool Function(Entry) part,
  Result old,
  Result rule,
) {
  final count = old.entries.where(part).length;
  final same = old.entries.where((e) => part(e) && e.same).length;
  _line('  $title: entries $count, of them "same" $same');
  _line(
    '    old comparison: missed ${old.missed(part)}, wrong '
    '${old.wrong(part)}',
  );
  _line(
    '    rule:           missed ${rule.missed(part)}, wrong '
    '${rule.wrong(part)}',
  );
}

/// The catalogue against itself. Returns (probes, missed, wrong).
({int probes, int missed, int wrong}) _selfTest(
  String title,
  List<Certification> catalogue,
  Set<String> Function(String name, [String issuer]) hiddenBy,
) {
  var probes = 0;
  var missed = 0;
  var wrong = 0;
  final failures = <String>[];
  for (final item in catalogue) {
    final lines = <(String, String)>{
      for (final name in [item.name, item.shortName])
        if (name.trim().isNotEmpty) ...[(name, item.issuer), (name, '')],
    };
    for (final (name, issuer) in lines) {
      probes++;
      final hidden = hiddenBy(name, issuer);
      final others = hidden.difference({item.id});
      if (!hidden.contains(item.id)) {
        missed++;
        failures.add('  missed ${item.id}: "$name" / "$issuer"');
      }
      if (others.isNotEmpty) {
        wrong += others.length;
        failures.add(
          '  "$name" / "$issuer" of ${item.id} hides '
          '${(others.toList()..sort()).join(', ')}',
        );
      }
    }
  }
  _line(
    'THE CATALOGUE AGAINST ITSELF, ${title.toLowerCase()}: $probes '
    'names, missed $missed, wrong $wrong',
  );
  failures.forEach(_line);
  return (probes: probes, missed: missed, wrong: wrong);
}

// ---------------------------------------------------------
// FREEZE
// ---------------------------------------------------------

void _writeFreeze(
  String path, {
  required List<Entry> entries,
  required Result old,
  required Result rule,
  required ({int probes, int missed, int wrong}) selfOld,
  required ({int probes, int missed, int wrong}) selfRule,
}) {
  Map<String, int> self(({int probes, int missed, int wrong}) result) => {
    'names': result.probes,
    'missedHides': result.missed,
    'wrongHides': result.wrong,
  };
  final record = {
    'what':
        'The rule that decides which certifications the CV already '
        'lists, frozen before any list other than the development list is '
        'run. After this, none of the files below changes.',
    'frozenOn': DateTime.now().toIso8601String().substring(0, 10),
    'hashMethod': hashMethod,
    'files': {for (final file in frozenFiles) file: _hashOf(file)},
    'sha256OfTheBytes': {
      for (final file in frozenFiles)
        file: sha256Hex(File(file).readAsBytesSync()),
    },
    'verdictRule': verdictRule,
    'development': {
      'list': developmentList,
      'entries': entries.length,
      'same': entries.where((e) => e.same).length,
      'oldComparison': old.toJson(),
      'rule': rule.toJson(),
      'catalogueAgainstItself': {
        'oldComparison': self(selfOld),
        'rule': self(selfRule),
      },
    },
    'otherListRun':
        'Once: dart run $toolFile --list <list> --check-freeze '
        '<this record> --out <report>',
  };
  File(path).writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(record)}\n',
  );
}

/// What does not match between the freeze record and the files now.
List<String> _freezeProblems(String path) {
  if (!File(path).existsSync()) return ['No freeze record at $path.'];
  final dynamic decoded;
  try {
    decoded = jsonDecode(readText(path));
  } on FormatException catch (e) {
    return ['$path is not valid JSON: ${e.message}'];
  }
  final files = decoded is Map ? decoded['files'] : null;
  if (files is! Map) return ['$path has no "files" map.'];
  final problems = <String>[];
  for (final name in frozenFiles) {
    final frozen = files[name];
    if (frozen is! String) {
      problems.add('$name is not in the freeze record.');
    } else if (_hashOf(name) != frozen) {
      problems.add('$name changed after the freeze.');
    }
  }
  for (final name in files.keys) {
    if (!frozenFiles.contains(name)) {
      problems.add(
        '$name is in the freeze record but not frozen by this '
        'tool.',
      );
    }
  }
  return problems;
}

// ---------------------------------------------------------
// TIMING (report only)
// ---------------------------------------------------------

void _printTiming(List<Certification> catalogue) {
  // The career path with the most certifications, and a CV that holds
  // three of them, written as the catalogue writes them.
  final perPath = <String, int>{};
  for (final item in catalogue) {
    for (final path in item.careerPaths) {
      perPath[path] = (perPath[path] ?? 0) + 1;
    }
  }
  final goal =
      (perPath.keys.toList()..sort((a, b) {
            final byCount = perPath[b]!.compareTo(perPath[a]!);
            return byCount != 0 ? byCount : a.compareTo(b);
          }))
          .first;
  final onPath = [
    for (final item in catalogue)
      if (item.careerPaths.contains(goal)) item,
  ];
  final analysis = <String, dynamic>{
    'careerGoalId': goal,
    'skillGaps': {for (final item in onPath) ...item.skills}.take(12).toList(),
    'currentSkills': const <String>[],
    'certifications': [
      for (final item in onPath.take(3))
        {'name': item.name, 'issuer': item.issuer},
    ],
  };
  final held = analysis['certifications'];

  double median(void Function() action, {int runs = 41}) {
    final times = <int>[];
    for (var i = 0; i < runs; i++) {
      final watch = Stopwatch()..start();
      action();
      times.add(watch.elapsedMicroseconds);
    }
    times.sort();
    return times[runs ~/ 2] / 1000;
  }

  // Warm up, so the first measured run is not the slowest by far.
  for (var i = 0; i < 20; i++) {
    HeldCertifications(catalogue).idsIn(held);
  }
  const recommender = ContentBasedRecommender();
  final builtEachCall = median(() => HeldCertifications(catalogue).idsIn(held));
  final kept = median(() => HeldCertifications.of(catalogue).idsIn(held));
  final alone = median(
    () => recommender.recommendCertifications(
      analysis: analysis,
      certifications: catalogue,
    ),
  );
  final whole = median(
    () => recommendCertificationsNotHeld(
      recommender,
      analysis: analysis,
      certifications: catalogue,
    ),
  );

  String ms(double value) => '${value.toStringAsFixed(2)} ms';
  _line();
  _line(
    'TIMING (report only; this machine, median of 41 calls, '
    '${catalogue.length} certifications, a CV with 3 certificates, career '
    'path $goal)',
  );
  _line('  Held ids, the rule built on every call: ${ms(builtEachCall)}');
  _line('  Held ids, the rule kept for the list:   ${ms(kept)}');
  _line('  The recommender alone:                  ${ms(alone)}');
  _line('  The recommender with the rule (kept):   ${ms(whole)}');
}
