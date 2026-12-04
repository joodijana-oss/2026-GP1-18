// ============================================================
// EMAIL DOMAIN TYPO CHECK
// Says whether the part after the @ looks like a misspelling of
// a well-known mail provider's domain. It compares the domain
// with the real provider domains below, by how many letters
// differ: it keeps no list of misspellings. Used by
// Validators.email (Sign Up and Change Email).
// No Flutter import, so tools/email_eval can run it with dart run.
// ============================================================

/// Which first letters a misspelt provider name may start with (rule 4).
enum FirstLetterMode {
  /// Only the provider name's own first letter.
  plain,

  /// The provider name's first letter, a key next to it on a QWERTY
  /// keyboard, or its first two letters swapped.
  keyboard,
}

/// The rule that decided a domain, in the order the rules are tried.
enum DomainRule {
  /// 1. A real provider domain: valid.
  knownDomain,

  /// 2. A university, school, government or military domain: valid.
  institutional,

  /// 3. A provider's exact name with an ending it does not use.
  providerEnding,

  /// 4. A name close to a well-known provider's name: misspelt.
  nearProviderName,

  /// 5. None of the rules above: valid.
  other,
}

/// The answer for one domain: whether it looks misspelt, and which rule
/// decided.
class DomainVerdict {
  const DomainVerdict(this.isTypo, this.rule);

  final bool isTypo;
  final DomainRule rule;
}

/// A mail provider's real domain endings, separated by spaces.
/// [exclusive]: it gives addresses only on these endings.
/// [target]: a misspelt name of it is flagged (rule 4).
class _Provider {
  const _Provider(this.endings, {this.exclusive = false, this.target = false});

  final String endings;
  final bool exclusive;
  final bool target;

  List<String> get suffixes => endings.split(' ');
}

class EmailDomainCheck {
  EmailDomainCheck._();

  // ----------------------------------------------------------
  // Settings, chosen on the development list
  // (test/fixtures/email_domains/dev.json) before the held-out run.
  // ----------------------------------------------------------

  /// Rule 4's first-letter condition.
  static const FirstLetterMode firstLetterMode = FirstLetterMode.keyboard;

  /// How many edits rule 4 allows from a target name: one for names of up
  /// to 7 letters, two for names of [longNameLength] letters or more.
  static const int shortNameEdits = 1;
  static const int longNameEdits = 2;
  static const int longNameLength = 8;

  // ----------------------------------------------------------
  // Real provider domains: name -> the endings it gives addresses on.
  // Only domains with real public addresses, checked against the
  // provider's mail servers. Never a misspelling.
  // ----------------------------------------------------------

  static const Map<String, _Provider> _providers = {
    // Addresses only on these domains
    'gmail': _Provider('com', exclusive: true, target: true),
    'googlemail': _Provider('com', exclusive: true, target: true),
    'icloud': _Provider('com', exclusive: true, target: true),
    'me': _Provider('com', exclusive: true),
    'mac': _Provider('com', exclusive: true),
    'msn': _Provider('com', exclusive: true),
    'windowslive': _Provider('com', exclusive: true),
    'ymail': _Provider('com', exclusive: true, target: true),
    'rocketmail': _Provider('com', exclusive: true, target: true),
    'aim': _Provider('com', exclusive: true),
    'proton': _Provider('me', exclusive: true),
    'protonmail': _Provider('com ch', exclusive: true, target: true),
    'pm': _Provider('me', exclusive: true),

    // Big providers with country domains
    'hotmail': _Provider(
      'com co.uk fr de it es be nl se dk no fi gr ch at ie cz sk hu lt lv '
      'rs ca cl my sg ph com.au co.jp co.kr co.nz co.il co.th co.in co.za '
      'com.br com.ar com.tw com.hk com.vn',
      target: true,
    ),
    'outlook': _Provider(
      'com sa fr de it es be ie dk at cz sk hu pt ro lv cl jp kr in ph sg '
      'my co.il co.th co.id co.nz com.au com.br com.ar com.pe com.tr '
      'com.vn com.gr',
      target: true,
    ),
    'live': _Provider(
      'com co.uk fr de it nl be ca ie se dk no at ch cl jp in ru cn hk '
      'com.au com.ar com.mx com.pt com.sg com.my com.ph com.pk co.za co.kr',
    ),
    'yahoo': _Provider(
      'com co.uk fr de it es ca ie gr se dk no fi pl ro cz be at pt cl in '
      'co.in co.jp co.id co.nz co.th co.za co.il com.au com.br com.ar '
      'com.mx com.sg com.hk com.tw com.ph com.vn com.tr com.co com.my '
      'com.pe com.ve',
      target: true,
    ),
    'aol': _Provider(
      'com co.uk fr de it es nl be se ch at in jp com.au com.br com.ar '
      'com.mx',
    ),
    'yandex': _Provider('com ru by kz com.tr', target: true),
    'ya': _Provider('ru'),
    'gmx': _Provider('com net de at ch fr es us co.uk'),
    'mail': _Provider('com ru'),
    'email': _Provider('com cz it'),
    'zoho': _Provider('com eu in'),
    'zohomail': _Provider('com eu in'),
    'inbox': _Provider('ru lv'),
    'fastmail': _Provider('com fm'),
    'tutanota': _Provider('com de'),
    'tuta': _Provider('io com'),
    'hey': _Provider('com'),

    // Regional providers and internet companies
    'qq': _Provider('com'),
    '163': _Provider('com'),
    '126': _Provider('com'),
    'naver': _Provider('com'),
    'daum': _Provider('net'),
    'hanmail': _Provider('net'),
    'web': _Provider('de'),
    't-online': _Provider('de'),
    'freenet': _Provider('de'),
    'orange': _Provider('fr'),
    'wanadoo': _Provider('fr'),
    'free': _Provider('fr'),
    'sfr': _Provider('fr'),
    'laposte': _Provider('net'),
    'libero': _Provider('it'),
    'virgilio': _Provider('it'),
    'seznam': _Provider('cz'),
    'wp': _Provider('pl'),
    'o2': _Provider('pl'),
    'interia': _Provider('pl'),
    'onet': _Provider('pl'),
    'rambler': _Provider('ru'),
    'list': _Provider('ru'),
    'bk': _Provider('ru'),
    'ukr': _Provider('net'),
    'att': _Provider('net'),
    'comcast': _Provider('net'),
    'verizon': _Provider('net'),
    'sbcglobal': _Provider('net'),
    'bellsouth': _Provider('net'),
    'cox': _Provider('net'),
    'earthlink': _Provider('net'),
    'btinternet': _Provider('com'),
    'sky': _Provider('com'),
    'virginmedia': _Provider('com'),
    'ntlworld': _Provider('com'),
    'bigpond': _Provider('com net.au'),
    'optusnet': _Provider('com.au'),
    'shaw': _Provider('ca'),
    'rogers': _Provider('com'),
    'uol': _Provider('com.br'),
    'bol': _Provider('com.br'),
    'terra': _Provider('com.br'),
    'rediffmail': _Provider('com'),
    'mynet': _Provider('com'),
    'hushmail': _Provider('com'),
    'mailfence': _Provider('com'),
    'posteo': _Provider('de net'),
    'runbox': _Provider('com'),
    'lycos': _Provider('com'),
    'juno': _Provider('com'),
    'netzero': _Provider('net'),
  };

  /// Labels that come before a 2-letter country code in a domain ending
  /// (co.uk, com.sa, edu.sa).
  static const Set<String> _secondLevelLabels = {
    'co', 'com', 'net', 'org', 'ac', 'edu', 'gov', 'sch', 'med', 'ne',
    'or', 'go', 'mil',
  };

  /// Ending labels used by universities, schools and governments, never by
  /// mail providers.
  static const Set<String> _institutionalLabels = {
    'edu', 'gov', 'ac', 'mil', 'sch',
  };

  /// The letter keys of a QWERTY keyboard, top row first. Each row sits
  /// about half a key to the right of the row above it.
  static const List<String> _keyboardRows = [
    'qwertyuiop',
    'asdfghjkl',
    'zxcvbnm',
  ];

  // ----------------------------------------------------------
  // Checks
  // ----------------------------------------------------------

  /// True when [domain] looks like a misspelling of a well-known mail
  /// provider's domain.
  static bool isProviderTypo(String domain) => check(domain).isTypo;

  /// Checks [domain] with the rules in order; the first that decides wins.
  static DomainVerdict check(
    String domain, {
    FirstLetterMode mode = firstLetterMode,
  }) {
    final parts = split(domain);
    if (parts == null) return const DomainVerdict(false, DomainRule.other);
    final (:name, :suffix) = parts;

    // 1. A real provider domain
    final provider = _providers[name];
    if (provider != null && provider.suffixes.contains(suffix)) {
      return const DomainVerdict(false, DomainRule.knownDomain);
    }

    // 2. Universities and governments
    if (suffix.split('.').any(_institutionalLabels.contains)) {
      return const DomainVerdict(false, DomainRule.institutional);
    }

    // 3. A provider's exact name with an ending it does not use. Two
    // country endings are not compared: real ones often differ by one
    // letter (de, dk).
    if (provider != null) {
      final nearOwnEnding = provider.suffixes.any(
        (real) =>
            !(_isCountryEnding(suffix) && _isCountryEnding(real)) &&
            editDistance(suffix, real) <= 1,
      );
      final typo = nearOwnEnding || (provider.exclusive && provider.target);
      return DomainVerdict(typo, DomainRule.providerEnding);
    }

    // 4. A name close to a well-known provider's name, with that
    // provider's ending or one edit from it
    for (final MapEntry(key: target, value: data) in _providers.entries) {
      if (!data.target) continue;
      final maxEdits =
          target.length >= longNameLength ? longNameEdits : shortNameEdits;
      if (editDistance(name, target) <= maxEdits &&
          _firstLetterMatches(name, target, mode) &&
          data.suffixes.any((real) => editDistance(suffix, real) <= 1)) {
        return const DomainVerdict(true, DomainRule.nearProviderName);
      }
    }

    // 5. Anything else
    return const DomainVerdict(false, DomainRule.other);
  }

  /// Splits [domain] into the name and its ending, by structure only: the
  /// ending is the last two labels when the last is a 2-letter country code
  /// after a second-level label (co.uk, edu.sa), otherwise the last label.
  /// The name is the label just before the ending. Null when the domain
  /// has fewer than two labels or an empty label.
  static ({String name, String suffix})? split(String domain) {
    final labels = domain.trim().toLowerCase().split('.');
    if (labels.length < 2 || labels.any((label) => label.isEmpty)) {
      return null;
    }
    final twoLabelEnding = labels.length >= 3 &&
        labels.last.length == 2 &&
        _secondLevelLabels.contains(labels[labels.length - 2]);
    final endingLength = twoLabelEnding ? 2 : 1;
    return (
      name: labels[labels.length - endingLength - 1],
      suffix: labels.sublist(labels.length - endingLength).join('.'),
    );
  }

  /// The number of single-letter inserts, deletes, substitutions and swaps
  /// of two neighbouring letters that turn [a] into [b] (restricted
  /// Damerau-Levenshtein, also called optimal string alignment).
  static int editDistance(String a, String b) {
    final d = List.generate(
      a.length + 1,
      (i) => List<int>.generate(b.length + 1, (j) => i == 0 ? j : 0),
    );
    for (var i = 1; i <= a.length; i++) {
      d[i][0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        var best = d[i - 1][j - 1] + cost;
        if (d[i - 1][j] + 1 < best) best = d[i - 1][j] + 1;
        if (d[i][j - 1] + 1 < best) best = d[i][j - 1] + 1;
        if (i > 1 &&
            j > 1 &&
            a[i - 1] == b[j - 2] &&
            a[i - 2] == b[j - 1] &&
            d[i - 2][j - 2] + 1 < best) {
          best = d[i - 2][j - 2] + 1;
        }
        d[i][j] = best;
      }
    }
    return d[a.length][b.length];
  }

  /// True when keys [a] and [b] touch on a QWERTY keyboard: the key to the
  /// left or right, or one of the two touching keys in the row above or
  /// below.
  static bool isNeighbourKey(String a, String b) {
    for (var row = 0; row < _keyboardRows.length; row++) {
      final column = _keyboardRows[row].indexOf(a);
      if (column < 0) continue;
      return _keyAt(row, column - 1) == b ||
          _keyAt(row, column + 1) == b ||
          _keyAt(row - 1, column) == b ||
          _keyAt(row - 1, column + 1) == b ||
          _keyAt(row + 1, column - 1) == b ||
          _keyAt(row + 1, column) == b;
    }
    return false;
  }

  /// Every real provider domain in the data, such as gmail.com.
  static List<String> get providerDomains => [
        for (final MapEntry(key: name, value: data) in _providers.entries)
          for (final suffix in data.suffixes) '$name.$suffix',
      ];

  /// The provider names whose misspellings rule 4 flags.
  static List<String> get targetNames => [
        for (final MapEntry(key: name, value: data) in _providers.entries)
          if (data.target) name,
      ];

  // ----------------------------------------------------------
  // Helpers
  // ----------------------------------------------------------

  /// A 2-letter country ending, alone or after a second-level label
  /// (sa, co.uk, com.au).
  static bool _isCountryEnding(String suffix) =>
      suffix.split('.').last.length == 2;

  static bool _firstLetterMatches(
    String name,
    String target,
    FirstLetterMode mode,
  ) {
    if (name.isEmpty) return false;
    if (name[0] == target[0]) return true;
    if (mode == FirstLetterMode.plain) return false;
    if (isNeighbourKey(name[0], target[0])) return true;
    // The first two letters swapped
    return name.length > 1 && name[0] == target[1] && name[1] == target[0];
  }

  static String? _keyAt(int row, int column) {
    if (row < 0 || row >= _keyboardRows.length) return null;
    final keys = _keyboardRows[row];
    if (column < 0 || column >= keys.length) return null;
    return keys[column];
  }
}
