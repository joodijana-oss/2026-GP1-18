import '../../models/certification.dart';
import '../../services/content_based_recommender.dart';
import '../../utils/skill_matcher.dart';

/// Which certifications of a catalogue the CV already lists.
///
/// A CV line names one certificate in the CV's own words: the issuer in
/// front, behind or left out, "Certificate" for "Certification", an exam
/// code added, other punctuation. The line holds a catalogue certification
/// when all of this is true:
///  - It says nothing the certification does not say: every word of the
///    line is a word of the certification's name, short name, exam code or
///    issuer. So "CCNA Security" does not hold "CCNA".
///  - It says everything that tells the certification apart: every word of
///    one of its names, other than its issuer's words, is in the line.
///    Level and specialty words count, so "Associate" is not
///    "Professional".
///  - A version that is given does not contradict: 17 is not 21. A missing
///    version contradicts nothing, unless the number is all that tells the
///    name from another certification's ("AI-200" and "AI-300").
///  - An issuer that is given is the certification's issuer. The same
///    title from another issuer is another certificate, or a course. An
///    issuer that names only part of the certification's issuer
///    ("Coursera" for "Google (Coursera)") does not say the rest of it.
///  - Exactly one certification fits. When a line fits two equally well it
///    is not known which one the user holds, and nothing is hidden: showing
///    a certification the user has is a smaller mistake than hiding one
///    they do not have.
/// An exam code that only one certification of the catalogue has also
/// names that certification.
///
/// Every word comes from the catalogue row itself. The only fixed word
/// sets are small general English ones ([_filler], [_joining]); there is
/// no list of certification names, issuers or levels.
class HeldCertifications {
  /// Reads [catalogue] once. Prefer [HeldCertifications.of], which keeps
  /// the result for the next call.
  HeldCertifications(List<Certification> catalogue)
    : _items = List<Certification>.of(catalogue, growable: false),
      _rows = [for (final item in catalogue) _Row(item)] {
    // An exam code names a certification only when no other certification
    // has it: some codes are one shared exam of two certifications.
    final timesSeen = <String, int>{};
    for (final row in _rows) {
      for (final code in row.codes) {
        timesSeen[code] = (timesSeen[code] ?? 0) + 1;
      }
    }
    for (final row in _rows) {
      row.codes.removeWhere((code) => timesSeen[code] != 1);
    }

    // Names that differ only in their number ("AI-200" and "AI-300", "OCP
    // Java SE 17" and "OCP Java SE 21"): the number is what tells them
    // apart, so a line without a number names none of them.
    String titleKey(_Variant variant) =>
        (variant.title.toList()..sort()).join(' ');
    final rowsByTitle = <String, Set<String>>{};
    for (final row in _rows) {
      for (final variant in row.variants) {
        (rowsByTitle[titleKey(variant)] ??= <String>{}).add(row.id);
      }
    }
    for (final row in _rows) {
      for (final variant in row.variants) {
        variant.numberNeeded =
            variant.versions.isNotEmpty &&
            rowsByTitle[titleKey(variant)]!.length > 1;
      }
    }
  }

  final List<Certification> _items;
  final List<_Row> _rows;

  static final Expando<HeldCertifications> _cache =
      Expando<HeldCertifications>();

  /// The rule for [catalogue], built on the first call and reused while
  /// the list still holds the same certifications. Building reads every
  /// name of the catalogue, and the screens ask again on every change of
  /// the user's choices.
  static HeldCertifications of(List<Certification> catalogue) {
    final cached = _cache[catalogue];
    if (cached != null && cached._sameItems(catalogue)) return cached;
    return _cache[catalogue] = HeldCertifications(catalogue);
  }

  bool _sameItems(List<Certification> list) {
    if (list.length != _items.length) return false;
    for (var i = 0; i < list.length; i++) {
      if (!identical(list[i], _items[i])) return false;
    }
    return true;
  }

  /// The ids of the certifications that the CV's list holds.
  /// [cvCertifications] is `analysis['certifications']`: a list of
  /// {name, issuer, year}. A plain text entry is a name with no issuer.
  /// Anything else holds nothing.
  Set<String> idsIn(dynamic cvCertifications) {
    if (cvCertifications is! List) return const <String>{};
    final held = <String>{};
    for (final entry in cvCertifications) {
      final name = entry is Map ? entry['name'] : entry;
      final issuer = entry is Map ? entry['issuer'] : null;
      held.addAll(idsOf(name?.toString() ?? '', issuer?.toString() ?? ''));
    }
    return held;
  }

  /// The ids that one CV line holds: one id, or none.
  Set<String> idsOf(String name, [String issuer = '']) {
    final line = _Words(name);
    // A line with no word (empty, only a number, another script) names
    // nothing that can be compared.
    if (line.words.isEmpty) return const <String>{};
    final lineLetters = {for (final word in line.words) _letters(word)};
    final issuerLetters = _lettersOf(_Words(issuer).words);
    final spaced = ' ${SkillMatcher.identityKey(name)} ';

    final fits = <String>[];
    final fitsWithoutIssuer = <String>[];
    for (final row in _rows) {
      if (!row.issuerFits(issuerLetters)) continue;
      var fit = row.fit(line, lineLetters, issuer: issuerLetters);
      if (fit != _Fit.full &&
          row.codes.any((code) => spaced.contains(' $code '))) {
        fit = _Fit.full;
      }
      if (fit == _Fit.full) fits.add(row.id);
      if (fit == _Fit.withoutIssuer) fitsWithoutIssuer.add(row.id);
    }

    if (fits.length == 1) return {fits.single};
    if (fits.isNotEmpty) return const <String>{};
    if (fitsWithoutIssuer.length == 1) return {fitsWithoutIssuer.single};
    return const <String>{};
  }
}

/// The certifications for the user's career goal, without the ones the CV
/// already lists ([HeldCertifications]).
///
/// The ranking is the [recommender]'s own, on the whole catalogue: the
/// held certifications are taken out of its result, so the others keep
/// the place and the order they have without this step. The recommender's
/// own name comparison gets nothing to hide, so one rule alone decides
/// what is held. `hiddenOwned` keeps its meaning: held certifications for
/// the career goal.
CertificationRecommendations recommendCertificationsNotHeld(
  ContentBasedRecommender recommender, {
  required Map<String, dynamic> analysis,
  required List<Certification> certifications,
  String? experienceLevel,
  CertificationGoal goal = CertificationGoal.closeGaps,
}) {
  final held = HeldCertifications.of(certifications)
      .idsIn(analysis['certifications']);
  final all = recommender.recommendCertifications(
    analysis: {...analysis, 'certifications': const <dynamic>[]},
    certifications: certifications,
    experienceLevel: experienceLevel,
    goal: goal,
  );
  if (held.isEmpty) return all;

  List<CertificationMatch> notHeld(List<CertificationMatch> matches) => [
    for (final match in matches)
      if (!held.contains(match.certification.id)) match,
  ];
  final matched = notHeld(all.matched);
  final others = notHeld(all.others);
  return CertificationRecommendations(
    goal: all.goal,
    careerGoalId: all.careerGoalId,
    targetSkills: all.targetSkills,
    matched: matched,
    others: others,
    hiddenOwned: all.total - matched.length - others.length,
  );
}

/// How well a CV line fits one certification.
enum _Fit {
  none,

  /// The title fits, but neither the line nor the CV's issuer says the
  /// issuer words this name carries. Counts only when no certification
  /// fits fully.
  withoutIssuer,

  full,
}

/// Words every certificate name may carry; they tell no two apart.
const Set<String> _filler = {
  'certificate',
  'certification',
  'certifications',
  'certified',
  'exam',
  'credential',
};

/// Joining words. "&" is read as "and" before this.
const Set<String> _joining = {
  'the',
  'and',
  'of',
  'in',
  'for',
  'with',
  'on',
  'to',
};

final RegExp _version = RegExp(r'^v?(\d+)$');
final RegExp _leadingZeros = RegExp(r'^0+(?=\d)');
final RegExp _digit = RegExp(r'\d');
final RegExp _onlyDigits = RegExp(r'^\d+$');
final RegExp _brackets = RegExp(r'\([^)]*\)');

/// A word without its digits, for comparing issuers: "ISC2", "(ISC)2" and
/// "(ISC)²" are one issuer.
String _letters(String word) => word.replaceAll(_digit, '');

/// [_letters] of each word, in the same order.
List<String> _lettersOf(Iterable<String> words) => [
  for (final word in words)
    if (_letters(word).isNotEmpty) _letters(word),
];

/// The words and the version numbers of a text.
class _Words {
  _Words(String text) {
    // identityKey keeps "+" and "#" as words: "Linux+" is not "Linux".
    for (final token in SkillMatcher.identityKey(text).split(' ')) {
      if (token.isEmpty ||
          _filler.contains(token) ||
          _joining.contains(token)) {
        continue;
      }
      final number = _version.firstMatch(token);
      if (number == null) {
        // "sy0", "5g" and "19c" stay words.
        words.add(token);
      } else {
        // "v4", "4" and "04" are one version.
        versions.add(number.group(1)!.replaceFirst(_leadingZeros, ''));
      }
    }
  }

  /// In the order written, each word once.
  final Set<String> words = <String>{};
  final Set<String> versions = <String>{};
}

/// One way of writing a certification: its name, its short name, its exam
/// code.
class _Variant {
  _Variant(_Words text, Set<String> issuer)
    : versions = text.versions,
      title = text.words.difference(issuer),
      issuerWords = text.words.intersection(issuer);

  /// The words that tell the certification apart.
  final Set<String> title;

  /// The words of this name that are the issuer's.
  final Set<String> issuerWords;
  final Set<String> versions;

  /// True when another certification has a name with the same title
  /// words, so the number of this one must be in the line.
  bool numberNeeded = false;
}

/// One certification of the catalogue as the rule needs it.
class _Row {
  _Row(Certification item) : id = item.id {
    final issuer = _Words(item.issuer).words;
    issuerLetters = _lettersOf(issuer);
    issuerLetterSet = issuerLetters.toSet();
    vocabulary.addAll(issuer);

    final texts = <String>[
      item.name,
      item.shortName,
      // "Certified Ethical Hacker (CEH v13)" is also written without the
      // part in brackets.
      item.name.replaceAll(_brackets, ' '),
    ];
    // "JSE - Certified Entry-Level JavaScript Programmer" is also written
    // without the short name in front.
    final afterShortName = _afterShortName(item.name, item.shortName);
    if (afterShortName != null) texts.add(afterShortName);
    for (final part in item.examCode.split('/')) {
      final code = part.replaceAll(_brackets, ' ');
      texts.add(code);
      final key = SkillMatcher.identityKey(code);
      // A code names a certification by itself only when it is more than
      // a number: "004" is also the end of many other codes.
      if (_digit.hasMatch(key) && !_onlyDigits.hasMatch(key)) codes.add(key);
    }

    final seen = <String>{};
    for (final text in texts) {
      final words = _Words(text);
      if (words.words.isEmpty) continue;
      vocabulary.addAll(words.words);
      final variant = _Variant(words, issuer);
      // A name made of the issuer's words alone tells nothing apart.
      if (variant.title.isEmpty) continue;
      final key = '${words.words.join(' ')}|${words.versions.join(' ')}';
      if (seen.add(key)) variants.add(variant);
    }
  }

  final String id;
  final List<_Variant> variants = [];

  /// Every word of the certification's names, exam code and issuer.
  final Set<String> vocabulary = <String>{};

  /// The issuer's words without digits, in the order written.
  late final List<String> issuerLetters;
  late final Set<String> issuerLetterSet;

  /// Exam codes ("sy0 701"). [HeldCertifications] keeps only the codes no
  /// other certification has.
  final Set<String> codes = <String>{};

  /// The rest of [name] when it starts with [shortName] and a dash or a
  /// colon, otherwise null.
  static String? _afterShortName(String name, String shortName) {
    final short = shortName.trim();
    if (short.isEmpty || !name.startsWith(short)) return null;
    final rest = name.substring(short.length).trimLeft();
    if (rest.isEmpty || !'-–—:'.contains(rest[0])) return null;
    return rest.substring(1);
  }

  /// True when the issuer the CV gives is this certification's issuer.
  /// [given] holds the CV issuer's words without digits; empty means the
  /// CV gives none.
  ///
  /// One issuer's words must all be among the other's ("Google" and
  /// "Google (Coursera)", "The Linux Foundation" and "Linux Foundation"),
  /// or one is the initials of the other ("Amazon Web Services" and
  /// "AWS"). One shared word is not enough: "Alibaba Cloud" is not
  /// "Google Cloud", and "Linux Foundation" is not "Linux Professional
  /// Institute".
  bool issuerFits(List<String> given) =>
      given.isEmpty ||
      issuerLetterSet.containsAll(given) ||
      namesWholeIssuer(given);

  /// True when [given], the CV issuer's words without digits, names this
  /// certification's whole issuer and not only a part of it: all of its
  /// words, or its initials.
  bool namesWholeIssuer(List<String> given) {
    if (given.isEmpty) return false;
    final givenSet = given.toSet();
    return givenSet.containsAll(issuerLetterSet) ||
        (given.length >= 2 && issuerLetterSet.contains(_initials(given))) ||
        (issuerLetters.length >= 2 &&
            givenSet.contains(_initials(issuerLetters)));
  }

  static String _initials(List<String> words) =>
      [for (final word in words) word[0]].join();

  /// How the CV [line] fits this certification. [lineLetters] holds the
  /// line's words without digits, [issuer] the CV issuer's words without
  /// digits (empty when the CV gives none).
  _Fit fit(
    _Words line,
    Set<String> lineLetters, {
    required List<String> issuer,
  }) {
    // Nothing the certification does not say. A word that is the issuer
    // written another way ("(ISC)²" for "ISC2") is the issuer's word.
    for (final word in line.words) {
      if (!vocabulary.contains(word) &&
          !issuerLetterSet.contains(_letters(word))) {
        return _Fit.none;
      }
    }

    // The CV's issuer says the issuer words it names, or all of them when
    // it names the whole issuer. A part says nothing about the rest:
    // "Microsoft" is not the "GitHub" of "GitHub (Microsoft)", nor
    // "Coursera" the "Google" of "Google (Coursera)", and those words tell
    // the certification apart from the other ones the issuer names.
    final wholeIssuer = namesWholeIssuer(issuer);
    var best = _Fit.none;
    for (final variant in variants) {
      if (variant.numberNeeded && line.versions.isEmpty) continue;
      if (!_versionsAgree(variant.versions, line.versions)) continue;
      // Everything that tells the certification apart.
      if (!line.words.containsAll(variant.title)) continue;
      // The issuer words this name carries are said by the line or by the
      // CV's issuer.
      if (variant.issuerWords.every(
        (word) =>
            wholeIssuer ||
            issuer.contains(_letters(word)) ||
            line.words.contains(word) ||
            lineLetters.contains(_letters(word)),
      )) {
        return _Fit.full;
      }
      // With those issuer words unsaid, one word is too little to go on.
      if (variant.title.length >= 2) best = _Fit.withoutIssuer;
    }
    return best;
  }

  /// False only when both sides give a version and neither holds all of
  /// the other's numbers.
  static bool _versionsAgree(Set<String> a, Set<String> b) =>
      a.isEmpty || b.isEmpty || a.containsAll(b) || b.containsAll(a);
}
