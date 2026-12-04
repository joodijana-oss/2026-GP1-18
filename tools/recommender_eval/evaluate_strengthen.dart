import 'dart:convert';
import 'dart:io';

import 'package:masra/models/opportunity.dart';
import 'package:masra/services/opportunity_recommender.dart';
import 'package:masra/utils/skill_matcher.dart';

import '../gap_eval/eval_support.dart' show readText, sha256OfText;
import 'ranking_metrics.dart';
import 'strengthen_baseline.dart';

/// Offline evaluation of "Strengthen my skills" on Opportunity Radar
/// (E1, role swap).
///
/// The labelled personas say which opportunities really teach which of
/// their skill gaps. "Strengthen my skills" must find opportunities that
/// work on skills the user has. So for each persona P the analysis
///   {careerGoalId: P's goal, currentSkills: P's skill gaps, skillGaps: []}
/// is ranked at P's experience level, and the list is scored against P's
/// labels. Nothing is fitted: the labels were written before this feature.
///
/// Two systems:
///  - S: the app (OpportunityRecommender.strengthenInput and
///    OpportunityRecommender.strengthenWeights, listed items only, as the
///    screen shows them);
///  - S0: strengthen_baseline.dart (the Certification Recommender's
///    counting method applied to opportunities).
///
/// Metrics on the first 10 results, per persona and as a mean:
///  - nDCG@10, SkillCov@10 (share of the swapped skills that a labelled
///    result teaches), P@10 (ranking_metrics.dart);
///  - ReasonPrec@10: of the skill names each of the first 10 results is
///    said to work on (the whole reason line, not only the first three
///    names a card shows), the share that the label's `teaches` confirms.
///    A name on an unlabelled result counts as wrong. Personas with no
///    result are left out of this mean;
///  - Unlabelled@10: how many of the first 10 results carry no label (an
///    unlabelled result counts as not relevant);
///  - the list length, and how many personas get an empty list.
/// One timing line, report only.
///
/// Run it from the project root:
///
///   dart run tools/recommender_eval/evaluate_strengthen.dart
///
/// Options:
///   --personas `file`      labelled personas (default
///                          test/fixtures/opportunity_eval_personas.json,
///                          the development set). Any other file is run
///                          only when every hash in the freeze file
///                          matches, and only with --out.
///   --freeze `file`        the freeze record (default
///                          tools/recommender_eval/strengthen_freeze.json)
///   --out `file`           also write the report to this file. Refuses a
///                          file that already exists, so the held-out set
///                          is run once.
///   --write-freeze `file`  after a development run, write the freeze
///                          record (the hashes of the frozen files and the
///                          development numbers). Refuses an existing file.
///   --top                  also print the first 10 results of each system
///
/// The held-out verdict follows tools/recommender_eval/
/// strengthen_decision_rule.txt word for word; the numbers are compared at
/// full precision and printed to 3 decimals. The tool never imports
/// Flutter or Firestore code.
final DateTime evalDate = DateTime(2026, 11, 19); // as evaluate_recommender

const String developmentPersonas =
    'test/fixtures/opportunity_eval_personas.json';
const String defaultFreeze = 'tools/recommender_eval/strengthen_freeze.json';
const String decisionRulePath =
    'tools/recommender_eval/strengthen_decision_rule.txt';
const String catalogPath = 'lib/assets/data/Masra_Opportunities.json';

/// Every file that can change the numbers, hashed in the freeze record.
const List<String> frozenFiles = [
  'lib/services/opportunity_recommender.dart',
  'lib/services/opportunity_index.dart',
  'lib/services/content_based_recommender.dart',
  'lib/utils/skill_matcher.dart',
  'lib/models/opportunity.dart',
  'lib/models/gap_link.dart',
  catalogPath,
  'tools/recommender_eval/ranking_metrics.dart',
  'tools/recommender_eval/strengthen_baseline.dart',
  'tools/recommender_eval/evaluate_strengthen.dart',
  decisionRulePath,
  developmentPersonas,
];

/// The disclosures printed in the header of every output.
const List<String> disclosures = [
  '(a) This set was used for the gap-mode evaluation on 22 Nov; its '
      'equal-weights ablation (0.816) is close to S\'s role swap.',
  '(b) Before the freeze, the planner saw this set\'s inputs (ids, goals, '
      'levels, skills, gaps, label counts), not its labels and no ranking.',
  '(c) The labels are gap labels: they show that an item works on a skill, '
      'not that it goes beyond it.',
];

/// A profile shaped like a real CV analysis, for the timing line only: the
/// TIMING profile of evaluate_recommender.dart (12 gaps, 25 current skills).
const Map<String, dynamic> timingProfile = {
  'careerGoalId': 'software_engineer',
  'skillGaps': [
    'Docker', 'Kubernetes', 'CI/CD', 'AWS', 'Microservices', 'REST APIs',
    'System Design', 'Unit Testing', 'React', 'Node.js', 'PostgreSQL',
    'Terraform',
  ],
  'currentSkills': [
    'Java', 'Python', 'JavaScript', 'HTML', 'CSS', 'SQL', 'MySQL', 'Git',
    'Linux', 'Object-Oriented Programming', 'Data Structures', 'Algorithms',
    'Spring Boot', 'Agile', 'Scrum', 'Jira', 'Excel', 'Communication',
    'Teamwork', 'Problem Solving', 'Bash', 'Networking', 'Flutter',
    'Firebase', 'Figma',
  ],
};

final StringBuffer _report = StringBuffer();

void _line([String text = '']) {
  stdout.writeln(text);
  _report.writeln(text);
}

Future<void> main(List<String> args) async {
  final options = _Options.parse(args);
  final development = _same(options.personasPath, developmentPersonas);

  // Everything that could stop the run is checked before anything is read
  // from the personas file.
  if (options.writeFreeze != null) {
    if (!development) _fail('--write-freeze runs on the development set only.');
    if (File(options.writeFreeze!).existsSync()) {
      _fail('${options.writeFreeze} already exists. A freeze is written once.');
    }
  }
  if (options.outPath != null && File(options.outPath!).existsSync()) {
    _fail('${options.outPath} already exists. Nothing was run.');
  }
  if (!development) {
    if (options.outPath == null) {
      _fail('A set other than the development set is run only with --out, so '
          'its one run is kept.');
    }
    final problems = _freezeProblems(options.freezePath);
    if (problems.isNotEmpty) {
      _fail('The freeze does not match, nothing was run:\n  '
          '${problems.join('\n  ')}');
    }
  }

  final catalog = _loadCatalog(catalogPath);
  final byId = {for (final o in catalog) o.id: o};
  final personas = _loadPersonas(options.personasPath, byId);

  _line('STRENGTHEN MY SKILLS EVALUATION (E1, role swap)');
  _line('Evaluation date : ${_day(evalDate)} (fixed)');
  _line('Catalogue       : ${catalog.length} opportunities, '
      '${catalog.where((o) => o.isOpen(evalDate)).length} open on that date');
  _line('Personas        : ${personas.length} (${options.personasPath})');
  if (development) {
    _line('Set             : development. Seen while the method was chosen, so '
        'the numbers are optimistic.');
  } else {
    _line('Set             : not the development set; frozen run '
        '(${options.freezePath}, every hash matches).');
  }
  _line('Method          : each persona\'s skill gaps are ranked as its '
      'current skills (role swap), at its level.');
  _line('                  S  = the app (strengthenInput + '
      'strengthenWeights, listed items only)');
  _line('                  S0 = strengthen_baseline.dart (the Certification '
      'Recommender\'s counting method)');
  _line('Disclosures about the held-out set (printed in every output):');
  for (final text in disclosures) {
    _line('  $text');
  }
  _line('Note            : differences of about 0.02 are noise at this sample '
      'size.');

  const app = OpportunityRecommender(
    weights: OpportunityRecommender.strengthenWeights,
  );
  const baseline = StrengthenBaseline();

  final sRuns = <_Run>[];
  final s0Runs = <_Run>[];
  for (final persona in personas) {
    final swapped = persona.swapped;
    final listed = app
        .recommend(
          analysis: OpportunityRecommender.strengthenInput(swapped),
          opportunities: catalog,
          now: evalDate,
          experienceLevel: persona.experienceLevel,
        )
        .listed;
    sRuns.add(_Run([
      for (final m in listed) (id: m.opportunity.id, claims: m.gapSkills),
    ]));
    final ranked = baseline.rank(
      analysis: swapped,
      opportunities: catalog,
      now: evalDate,
      experienceLevel: persona.experienceLevel,
    );
    s0Runs.add(_Run([
      for (final m in ranked) (id: m.opportunity.id, claims: m.matchedSkills),
    ]));
  }

  final sMetrics = <_Metrics>[];
  final s0Metrics = <_Metrics>[];
  for (var i = 0; i < personas.length; i++) {
    final persona = personas[i];
    final s = _Metrics.of(persona, sRuns[i]);
    final s0 = _Metrics.of(persona, s0Runs[i]);
    sMetrics.add(s);
    s0Metrics.add(s0);

    _line();
    _line('${persona.id}  (${persona.experienceLevel ?? 'no level'}, '
        '${persona.skills.length} skills, ${persona.grades.length} labels)');
    _line('  ${''.padRight(18)}${'S'.padLeft(10)}${'S0'.padLeft(10)}'
        '${'S - S0'.padLeft(10)}');
    _row('nDCG@10', s.ndcg10, s0.ndcg10);
    _row('SkillCov@10', s.skillCov10, s0.skillCov10);
    _row('P@10', s.precision10, s0.precision10);
    _row('ReasonPrec@10', s.reasonPrec10, s0.reasonPrec10);
    _row('Unlabelled@10', s.unlabelled10.toDouble(), s0.unlabelled10.toDouble(),
        digits: 0);
    _row('List length', s.length.toDouble(), s0.length.toDouble(), digits: 0);
    if (options.top) {
      _printTop('S', persona, sRuns[i]);
      _printTop('S0', persona, s0Runs[i]);
    }
  }

  final sMean = _Means.of(sMetrics);
  final s0Mean = _Means.of(s0Metrics);
  _line();
  _line('MEAN OVER ${personas.length} PERSONAS');
  _line('  ${''.padRight(18)}${'S'.padLeft(10)}${'S0'.padLeft(10)}'
      '${'S - S0'.padLeft(10)}');
  _row('nDCG@10', sMean.ndcg10, s0Mean.ndcg10);
  _row('SkillCov@10', sMean.skillCov10, s0Mean.skillCov10);
  _row('P@10', sMean.precision10, s0Mean.precision10);
  _row('ReasonPrec@10', sMean.reasonPrec10, s0Mean.reasonPrec10);
  _row('Unlabelled@10', sMean.unlabelled10, s0Mean.unlabelled10, digits: 2);
  _row('List length', sMean.length, s0Mean.length, digits: 1);
  _row('Empty lists', sMean.empty.toDouble(), s0Mean.empty.toDouble(),
      digits: 0);
  _line('  (ReasonPrec@10 over the personas with a result: '
      '${sMean.reasonCount} for S, ${s0Mean.reasonCount} for S0.)');

  _line();
  if (development) {
    final ok = sMean.ndcg10 >= s0Mean.ndcg10;
    _line('DEVELOPMENT CHECK: S nDCG@10 ${_f(sMean.ndcg10)} '
        '${ok ? '>=' : '<'} S0 ${_f(s0Mean.ndcg10)}: '
        '${ok ? 'passed, the method may be frozen.' : 'FAILED. Stop and report; do not tune.'}');
  } else {
    _line('VERDICT ($decisionRulePath): ${_verdict(sMean, s0Mean)}');
    _line('  nDCG@10 S - S0 = ${_signed(sMean.ndcg10 - s0Mean.ndcg10)}, '
        'ReasonPrec@10 S - S0 = '
        '${_signed(sMean.reasonPrec10 - s0Mean.reasonPrec10)}, '
        'Unlabelled@10 S0 - S = '
        '${_signed(s0Mean.unlabelled10 - sMean.unlabelled10, digits: 2)}');
  }

  _printTiming(catalog);

  if (options.outPath != null) {
    File(options.outPath!).writeAsStringSync(_report.toString());
    stdout.writeln('Written to ${options.outPath}.');
  }
  if (options.writeFreeze != null) {
    _writeFreeze(options.writeFreeze!, sMean, s0Mean);
    stdout.writeln('Freeze written to ${options.writeFreeze}.');
  }
}

/// The verdict of strengthen_decision_rule.txt.
String _verdict(_Means s, _Means s0) {
  if (s0.unlabelled10 - s.unlabelled10 >= 2) return 'inconclusive (label pool)';
  final ndcg = s.ndcg10 - s0.ndcg10;
  final reason = s.reasonPrec10 - s0.reasonPrec10;
  if (ndcg > 0.02 && reason >= -0.02) return 'confirmed on the held-out set';
  if (ndcg.abs() <= 0.02) return 'no difference shown';
  return 'not confirmed';
}

// ---------------------------------------------------------
// FREEZE
// ---------------------------------------------------------

String _hashOf(String path) => sha256OfText(readText(path));

void _writeFreeze(String path, _Means s, _Means s0) {
  final record = {
    'what': 'Opportunity Radar, Strengthen my skills: E1 role swap, S against '
        'S0. Frozen before any held-out run.',
    'frozenOn': _day(DateTime.now()),
    'decisionRule': decisionRulePath,
    'files': {for (final file in frozenFiles) file: _hashOf(file)},
    'development': {
      'personas': developmentPersonas,
      'S': s.toJson(),
      'S0': s0.toJson(),
    },
    'heldOutRun': 'QA only, once: dart run '
        'tools/recommender_eval/evaluate_strengthen.dart --personas '
        'test/fixtures/opportunity_eval_personas_heldout.json --out '
        'evaluation/recommender/strengthen_heldout_2026-12-03.txt',
  };
  File(path).writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(record)}\n');
}

/// What does not match between the freeze record and the files now.
List<String> _freezeProblems(String path) {
  final file = File(path);
  if (!file.existsSync()) return ['No freeze record at $path.'];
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
    } else if (!File(name).existsSync()) {
      problems.add('$name is missing.');
    } else if (_hashOf(name) != frozen) {
      problems.add('$name changed after the freeze.');
    }
  }
  for (final name in files.keys) {
    if (!frozenFiles.contains(name)) {
      problems.add('$name is in the freeze record but not frozen by this '
          'tool.');
    }
  }
  return problems;
}

// ---------------------------------------------------------
// TIMING (report only)
// ---------------------------------------------------------

void _printTiming(List<Opportunity> catalog) {
  const gap = OpportunityRecommender();
  const strengthen = OpportunityRecommender(
    weights: OpportunityRecommender.strengthenWeights,
  );
  final strengthenAnalysis =
      OpportunityRecommender.strengthenInput(timingProfile);

  double milliseconds(void Function() action) {
    final watch = Stopwatch()..start();
    action();
    return watch.elapsedMicroseconds / 1000;
  }

  void runGap() => gap.recommend(
        analysis: timingProfile,
        opportunities: catalog,
        now: evalDate,
        experienceLevel: 'Intermediate',
      );
  void runStrengthen() => strengthen.recommend(
        analysis: strengthenAnalysis,
        opportunities: catalog,
        now: evalDate,
        experienceLevel: 'Intermediate',
      );

  // The index is built and the skills are searched once before measuring.
  runGap();
  runStrengthen();
  final gapTimes = [for (var i = 0; i < 30; i++) milliseconds(runGap)];
  final strengthenTimes = [
    for (var i = 0; i < 30; i++) milliseconds(runStrengthen),
  ];
  final gapMedian = median(gapTimes);
  final strengthenMedian = median(strengthenTimes);
  _line();
  _line('TIMING (report only; this computer, JIT, index built, median of 30, '
      'TIMING profile with 25 current skills)');
  _line('  strengthen recommend(): ${strengthenMedian.toStringAsFixed(2)} ms, '
      'gap mode recommend(): ${gapMedian.toStringAsFixed(2)} ms '
      '(${gapMedian > 0 ? (strengthenMedian / gapMedian).toStringAsFixed(2) : '-'} x)');
}

// ---------------------------------------------------------
// PERSONAS AND RUNS
// ---------------------------------------------------------

class _Persona {
  final String id;
  final String careerGoalId;
  final String? experienceLevel;

  /// The persona's skill gaps: the skills to strengthen in the role swap.
  final List<String> skills;

  /// opportunity id -> grade (1 or 2).
  final Map<String, int> grades;

  /// opportunity id -> normalized names of the skills it teaches.
  final Map<String, Set<String>> teaches;

  const _Persona({
    required this.id,
    required this.careerGoalId,
    required this.experienceLevel,
    required this.skills,
    required this.grades,
    required this.teaches,
  });

  /// The analysis of the role swap.
  Map<String, dynamic> get swapped => {
        'careerGoalId': careerGoalId,
        'currentSkills': skills,
        'skillGaps': const <String>[],
      };
}

class _Run {
  final List<({String id, List<String> claims})> items;

  const _Run(this.items);

  List<String> get ids => [for (final item in items) item.id];
}

class _Metrics {
  final double ndcg10;
  final double skillCov10;
  final double precision10;

  /// Null when the list is empty.
  final double? reasonPrec10;
  final int unlabelled10;
  final int length;

  const _Metrics({
    required this.ndcg10,
    required this.skillCov10,
    required this.precision10,
    required this.reasonPrec10,
    required this.unlabelled10,
    required this.length,
  });

  factory _Metrics.of(_Persona persona, _Run run) {
    final ids = run.ids;
    final first = run.items.take(10).toList();
    var claims = 0;
    var confirmed = 0;
    for (final item in first) {
      final taught = persona.teaches[item.id] ?? const <String>{};
      for (final name in item.claims) {
        claims++;
        if (taught.contains(SkillMatcher.normalize(name))) confirmed++;
      }
    }
    return _Metrics(
      ndcg10: ndcgAt(10, ids, persona.grades) ?? 0,
      skillCov10: gapCoverageAt(10, ids, persona.teaches, persona.skills),
      precision10: precisionAt(10, ids, persona.grades),
      reasonPrec10: claims == 0 ? null : confirmed / claims,
      unlabelled10:
          first.where((item) => !persona.grades.containsKey(item.id)).length,
      length: ids.length,
    );
  }
}

class _Means {
  final double ndcg10;
  final double skillCov10;
  final double precision10;
  final double reasonPrec10;
  final int reasonCount;
  final double unlabelled10;
  final double length;
  final int empty;

  const _Means({
    required this.ndcg10,
    required this.skillCov10,
    required this.precision10,
    required this.reasonPrec10,
    required this.reasonCount,
    required this.unlabelled10,
    required this.length,
    required this.empty,
  });

  factory _Means.of(List<_Metrics> all) {
    final reasons = [
      for (final m in all)
        if (m.reasonPrec10 != null) m.reasonPrec10!,
    ];
    return _Means(
      ndcg10: mean(all.map((m) => m.ndcg10)),
      skillCov10: mean(all.map((m) => m.skillCov10)),
      precision10: mean(all.map((m) => m.precision10)),
      reasonPrec10: mean(reasons),
      reasonCount: reasons.length,
      unlabelled10: mean(all.map((m) => m.unlabelled10.toDouble())),
      length: mean(all.map((m) => m.length.toDouble())),
      empty: all.where((m) => m.length == 0).length,
    );
  }

  Map<String, dynamic> toJson() => {
        'nDCG@10': _round(ndcg10),
        'SkillCov@10': _round(skillCov10),
        'P@10': _round(precision10),
        'ReasonPrec@10': _round(reasonPrec10),
        'Unlabelled@10': _round(unlabelled10),
        'listLength': _round(length),
        'emptyLists': empty,
      };

  static double _round(double value) =>
      double.parse(value.toStringAsFixed(3));
}

void _printTop(String system, _Persona persona, _Run run) {
  _line('  First 10, $system:');
  for (final item in run.items.take(10)) {
    final grade = persona.grades[item.id];
    _line('    ${grade == null ? '-' : '$grade'}  ${item.id}  '
        '(${item.claims.join(', ')})');
  }
}

// ---------------------------------------------------------
// FILES
// ---------------------------------------------------------

List<Opportunity> _loadCatalog(String path) {
  final decoded = _readJson(path);
  if (decoded is! List) _fail('$path is not a JSON list.');
  return [
    for (final item in decoded)
      if (item is Map) Opportunity.fromMap('', Map<String, dynamic>.from(item)),
  ].where((o) => o.id.isNotEmpty && o.title.isNotEmpty).toList();
}

/// Reads the personas as evaluate_recommender.dart does: a label that
/// cannot be used (unknown id, closed on the evaluation date, grade not 1
/// or 2) is dropped with a warning.
List<_Persona> _loadPersonas(String path, Map<String, Opportunity> byId) {
  final decoded = _readJson(path);
  if (decoded is! List) _fail('$path is not a JSON list.');

  List<String> strings(dynamic raw) => raw is List
      ? [
          for (final value in raw)
            if (value.toString().trim().isNotEmpty) value.toString().trim(),
        ]
      : <String>[];

  final personas = <_Persona>[];
  for (final item in decoded) {
    if (item is! Map) continue;
    final id = item['id']?.toString() ?? 'persona_${personas.length + 1}';
    final skills = strings(item['skillGaps']);
    if (skills.isEmpty) {
      _line('WARNING $id: no skillGaps, persona skipped.');
      continue;
    }
    final grades = <String, int>{};
    final teaches = <String, Set<String>>{};
    final labels = item['relevant'];
    for (final label in labels is List ? labels : const []) {
      if (label is! Map) continue;
      final opportunityId = label['id']?.toString() ?? '';
      final grade = label['grade'];
      final opportunity = byId[opportunityId];
      if (opportunity == null || !opportunity.isOpen(evalDate)) {
        _line('WARNING $id: "$opportunityId" is unknown or closed on the '
            'evaluation date, label dropped.');
        continue;
      }
      if (grade != 1 && grade != 2) {
        _line('WARNING $id: "$opportunityId" has grade $grade, label '
            'dropped.');
        continue;
      }
      grades[opportunityId] = grade as int;
      teaches[opportunityId] =
          strings(label['teaches']).map(SkillMatcher.normalize).toSet();
    }
    personas.add(_Persona(
      id: id,
      careerGoalId: item['careerGoalId']?.toString() ?? '',
      experienceLevel: item['experienceLevel']?.toString(),
      skills: skills,
      grades: grades,
      teaches: teaches,
    ));
  }
  if (personas.isEmpty) _fail('$path has no usable persona.');
  return personas;
}

dynamic _readJson(String path) {
  if (!File(path).existsSync()) {
    _fail('File not found: $path (run this from the project root).');
  }
  try {
    return jsonDecode(readText(path));
  } on FormatException catch (e) {
    _fail('$path is not valid JSON: ${e.message}');
  }
}

// ---------------------------------------------------------
// OPTIONS AND PRINTING
// ---------------------------------------------------------

class _Options {
  final String personasPath;
  final String freezePath;
  final String? outPath;
  final String? writeFreeze;
  final bool top;

  const _Options({
    required this.personasPath,
    required this.freezePath,
    required this.outPath,
    required this.writeFreeze,
    required this.top,
  });

  factory _Options.parse(List<String> args) {
    // A misspelt option must stop the run, not be ignored.
    const known = {'--personas', '--freeze', '--out', '--write-freeze', '--top'};
    final unknown = [
      for (final arg in args)
        if (arg.startsWith('--') && !known.contains(arg)) arg,
    ];
    if (unknown.isNotEmpty) {
      _fail('Unknown option${unknown.length == 1 ? '' : 's'}: '
          '${unknown.join(', ')}. This tool knows: '
          '${(known.toList()..sort()).join(', ')}.');
    }
    String? valueOf(String flag) {
      final index = args.indexOf(flag);
      if (index < 0) return null;
      if (index + 1 >= args.length || args[index + 1].startsWith('--')) {
        _fail('$flag needs a value.');
      }
      return args[index + 1];
    }

    return _Options(
      personasPath: valueOf('--personas') ?? developmentPersonas,
      freezePath: valueOf('--freeze') ?? defaultFreeze,
      outPath: valueOf('--out'),
      writeFreeze: valueOf('--write-freeze'),
      top: args.contains('--top'),
    );
  }
}

/// True when two paths name the same file.
bool _same(String a, String b) =>
    File(a).absolute.path.replaceAll('\\', '/').toLowerCase() ==
    File(b).absolute.path.replaceAll('\\', '/').toLowerCase();

void _row(String name, double? s, double? s0, {int digits = 3}) {
  String cell(double? value) =>
      value == null ? '-' : value.toStringAsFixed(digits);
  final change = s == null || s0 == null ? '-' : _signed(s - s0, digits: digits);
  _line('  ${name.padRight(18)}${cell(s).padLeft(10)}${cell(s0).padLeft(10)}'
      '${change.padLeft(10)}');
}

String _f(double value) => value.toStringAsFixed(3);

String _signed(double value, {int digits = 3}) =>
    '${value >= 0 ? '+' : ''}${value.toStringAsFixed(digits)}';

String _day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

Never _fail(String message) {
  stderr.writeln(message);
  exit(1);
}
