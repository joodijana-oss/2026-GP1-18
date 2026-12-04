import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/features/certifications/certification_setup_memory.dart';
import 'package:masra/features/certifications/certifications_screen.dart';
import 'package:masra/features/opportunities/opportunities_screen.dart';
import 'package:masra/features/opportunities/opportunity_labels.dart';
import 'package:masra/features/opportunities/opportunity_setup_memory.dart';
import 'package:masra/models/certification.dart';
import 'package:masra/models/opportunity.dart';
import 'package:masra/services/certification_service.dart';
import 'package:masra/services/opportunity_index.dart';
import 'package:masra/services/opportunity_recommender.dart';
import 'package:masra/services/opportunity_service.dart';
import 'package:masra/services/user_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Opportunity Radar with fake services: the same setup step as the
// Certification Recommender (when it shows, Change and back, what is saved),
// the results for each choice, the messages when nothing is listed, and
// pull to refresh. No Firebase app is needed.

const _setupHero = 'Find Opportunities That Fit You';
const _findButton = 'Find Opportunities';
const _resultsTitle = 'Your Opportunity Matches';
const _matching = 'Matching opportunities to your skill gaps';
const _noAnalysisHero = 'Start With Your AI Career Analysis';
const _loadError =
    'We could not load your opportunities. Check your connection and try again.';
const _gaps = 'Close my skill gaps';
const _skills = 'Strengthen my skills';

/// An opportunity card: the only place with this icon.
final _cards = find.byIcon(Icons.chevron_right_rounded);

/// Gives the screen a saved analysis instead of reading Firestore. Any
/// other UserService call is recorded and throws: the screen may only read
/// the valid analysis and the profile (an outdated analysis must never
/// reach it).
class _FakeUserService implements UserService {
  Map<String, dynamic>? analysis;
  int analysisCalls = 0;
  final List<Symbol> unexpected = [];

  _FakeUserService(this.analysis);

  @override
  Future<Map<String, dynamic>?> getValidLatestAnalysis() async {
    analysisCalls++;
    return analysis;
  }

  @override
  Future<Map<String, dynamic>?> getUser() async =>
      {'experienceLevel': 'Beginner'};

  @override
  dynamic noSuchMethod(Invocation invocation) {
    unexpected.add(invocation.memberName);
    return super.noSuchMethod(invocation);
  }
}

/// Gives the screen the same list object on every read (so the search
/// index built in setUp is reused and no isolate starts) and counts reads.
class _FakeOpportunityService implements OpportunityService {
  final List<Opportunity> list;
  int calls = 0;
  int refreshCalls = 0;

  /// How many of the next reads fail, as if the phone were offline.
  int failuresLeft = 0;

  /// When set, a pull to refresh waits for it.
  Completer<void>? refreshGate;

  _FakeOpportunityService(this.list);

  @override
  Future<List<Opportunity>> getAll({bool forceRefresh = false}) async {
    calls++;
    if (forceRefresh) {
      refreshCalls++;
      final gate = refreshGate;
      if (gate != null) await gate.future;
    }
    if (failuresLeft > 0) {
      failuresLeft--;
      throw Exception('No connection');
    }
    return list;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// For the side-by-side check with the Certification Recommender.
class _FakeCertificationService implements CertificationService {
  @override
  Future<List<Certification>> getAll({bool forceRefresh = false}) async =>
      const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Opportunity _opp(
  String id,
  String title, {
  String type = 'Course',
  String source = 'coursera',
  List<String> skills = const [],
  List<String> paths = const [],
}) {
  return Opportunity(
    id: id,
    source: source,
    provider: '',
    type: type,
    title: title,
    description: 'Description',
    objectives: const [],
    requirements: const [],
    field: 'Field',
    location: 'Online',
    isFree: true,
    price: '',
    duration: '',
    url: 'https://example.com',
    skills: skills,
    careerPathIds: paths,
    startDate: null,
    endDate: null,
    registrationDeadline: null,
  );
}

/// Unrelated opportunities, so that a skill found in a few records is rare
/// in the catalogue, as it is in the real data.
List<Opportunity> _fillers() => [
      for (var i = 0; i < 20; i++)
        _opp('filler_$i', 'Cooking class $i',
            skills: const ['Cooking'], paths: const ['chef']),
    ];

/// Self-paced, so always open. SQL and Power BI are the gaps, Python and
/// Excel the current skills; Career Day only fits the career goal.
final List<Opportunity> _catalogue = List.unmodifiable([
  ..._fillers(),
  _opp('sql', 'SQL Fundamentals', paths: const ['data_analyst']),
  _opp('bi', 'Power BI Dashboards', type: 'Bootcamp', source: 'tuwaiq'),
  _opp('python_sql', 'Python and SQL for Analysts'),
  _opp('python', 'Python for Data Analysis'),
  _opp('excel', 'Excel Essentials', type: 'Training Program',
      source: 'doroob'),
  _opp('career_day', 'Career Day',
      type: 'Meetup', source: 'tuwaiq', paths: const ['data_analyst']),
]);

/// Two courses that differ only in their skill: with equal weights for the
/// current skills they tie and keep the title order, whatever the CV order.
final List<Opportunity> _pair = List.unmodifiable([
  ..._fillers(),
  _opp('kubernetes', 'Kubernetes Basics'),
  _opp('terraform', 'Terraform Basics'),
]);

/// A course whose tag stands for Firewall, Network Security and VPN (one
/// synonym group), and that names only Network Security itself.
final List<Opportunity> _networks = List.unmodifiable([
  ..._fillers(),
  _opp('linux_net', 'Linux Server Basics',
      skills: const ['Network Security']),
]);

/// Many SQL courses, for "How many?".
final List<Opportunity> _manySql = List.unmodifiable([
  ..._fillers(),
  for (var i = 1; i <= 7; i++) _opp('sql_$i', 'SQL Course $i'),
  _opp('bi', 'Power BI Dashboards', type: 'Bootcamp', source: 'tuwaiq'),
]);

/// An analysis shaped like the one saved in Firestore.
Map<String, dynamic> analysisMap({
  int seconds = 1700000000,
  String goal = 'data_analyst',
  List<String> gaps = const ['SQL', 'Power BI'],
  List<String> current = const ['Python', 'Excel'],
}) {
  return {
    'analyzedAt': Timestamp(seconds, 0),
    'careerGoalId': goal,
    'careerGoalName':
        goal == 'data_analyst' ? 'Data Analyst' : 'Software Engineer',
    'skillGaps': gaps,
    'currentSkills': current,
  };
}

/// What is kept after a career goal change: the CV data, no career goal.
Map<String, dynamic> reducedAnalysis() => {
      'analyzedAt': Timestamp(1700000000, 0),
      'currentSkills': ['Python', 'Excel'],
    };

/// A saved choice for a user, as the screen stores it.
Map<String, Object> savedRun(
  String uid, {
  String goal = 'closeGaps',
  String analysisKey = '1700000000.0',
  String careerGoalId = 'data_analyst',
}) {
  return {
    OpportunitySetupMemory.goalKey(uid): goal,
    OpportunitySetupMemory.analysisKeyFor(uid): analysisKey,
    OpportunitySetupMemory.careerGoalKey(uid): careerGoalId,
  };
}

/// A page with an "Open" button below the screen, so back can be tested
/// and reopening creates a new screen each time.
Widget _launcher({
  required _FakeUserService users,
  required _FakeOpportunityService opportunities,
  required String? Function() uid,
  bool asksHowMany = false,
}) {
  return MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => OpportunitiesScreen(
                  userService: users,
                  opportunityService: opportunities,
                  currentUserId: uid,
                  asksHowMany: asksHowMany,
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
}

// The hero icon moves forever, so the tests never wait for everything to
// settle. They pump long enough for the 900 ms matching view instead.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 1000));
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> openScreen(WidgetTester tester) async {
  await tester.tap(find.text('Open'));
  await settle(tester);
}

/// Scrolls [finder] into view. The page is a list of slivers, so a part
/// scrolled far away is offstage and is looked up with skipOffstage off.
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
}

/// The header scrolls with the page, so it is scrolled back into view first.
Future<void> tapBackArrow(WidgetTester tester) async {
  await scrollTo(
    tester,
    find.byIcon(Icons.arrow_back_ios_new_rounded, skipOffstage: false),
  );
  await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
  await settle(tester);
}

Future<void> tapText(WidgetTester tester, String text) async {
  await scrollTo(tester, find.text(text, skipOffstage: false).first);
  await tester.tap(find.text(text).first);
  await tester.pump();
}

Future<void> tapFind(WidgetTester tester) async {
  await tapText(tester, _findButton);
  await settle(tester);
}

/// Pulls the page down from [text] far enough to refresh.
Future<void> pullToRefresh(WidgetTester tester, String text) async {
  await tester.fling(find.text(text).first, const Offset(0, 400), 1000);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

/// True when the option with this title is shown as selected.
bool isSelected(WidgetTester tester, String title) {
  final semantics = tester.widget<Semantics>(
    find.ancestor(of: find.text(title), matching: find.byType(Semantics)).first,
  );
  return semantics.properties.selected ?? false;
}

/// The plain text of every reason line (and other rich text) on screen.
List<String> richTexts(WidgetTester tester) => [
      for (final widget in tester.widgetList<RichText>(find.byType(RichText)))
        widget.text.toPlainText(),
    ];

void expectSetup() {
  expect(find.text(_setupHero), findsOneWidget);
  expect(find.text(_findButton), findsOneWidget);
  expect(find.text(_resultsTitle), findsNothing);
}

/// [label] is "Your choice" while "How many?" is off.
void expectResults(String choices, {String label = 'Your choice'}) {
  expect(find.text(_resultsTitle), findsOneWidget);
  expect(find.text(label), findsOneWidget);
  expect(find.text(label == 'Your choice' ? 'Your choices' : 'Your choice'),
      findsNothing);
  expect(find.text(choices), findsWidgets);
  expect(find.text('Change'), findsOneWidget);
  expect(find.text(_setupHero), findsNothing);
}

Future<Map<String, Object?>> stored() async {
  final prefs = await SharedPreferences.getInstance();
  return {for (final key in prefs.getKeys()) key: prefs.get(key)};
}

void main() {
  late _FakeUserService users;
  late _FakeOpportunityService opportunities;
  late String? uid;

  setUpAll(() {
    // Built here, outside the test clock, so the screen ranks on the kept
    // index and never starts an isolate.
    OpportunityIndex.of(_catalogue);
    OpportunityIndex.of(_manySql);
    OpportunityIndex.of(_pair);
    OpportunityIndex.of(_networks);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    users = _FakeUserService(analysisMap());
    opportunities = _FakeOpportunityService(_catalogue);
    uid = 'uid-a';
  });

  tearDown(() {
    expect(users.unexpected, isEmpty,
        reason: 'The screen may only call getValidLatestAnalysis and getUser.');
  });

  Future<void> start(WidgetTester tester, {bool asksHowMany = false}) async {
    await tester.pumpWidget(_launcher(
      users: users,
      opportunities: opportunities,
      uid: () => uid,
      asksHowMany: asksHowMany,
    ));
  }

  // ---------------------------------------------------------
  // THE SETUP STEP (as in the Certification Recommender)
  // ---------------------------------------------------------

  testWidgets('the first time shows the setup, then remembers the choice', (
    tester,
  ) async {
    await start(tester);
    await openScreen(tester);
    expectSetup();
    expect(find.text('What do you want?'), findsOneWidget);
    expect(find.text('2 skill gaps from your latest analysis'), findsOneWidget);
    expect(isSelected(tester, _gaps), isTrue);

    await tapFind(tester);
    expectResults(_gaps);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(OpportunitySetupMemory.goalKey('uid-a')),
        'closeGaps');
    expect(prefs.getString(OpportunitySetupMemory.analysisKeyFor('uid-a')),
        '1700000000.0');
    expect(prefs.getString(OpportunitySetupMemory.careerGoalKey('uid-a')),
        'data_analyst');
    // "How many?" is off, so no limit is stored.
    expect(prefs.containsKey(OpportunitySetupMemory.limitKey('uid-a')),
        isFalse);
  });

  testWidgets('there is no "How many?"', (tester) async {
    await start(tester);
    await openScreen(tester);
    expectSetup();
    expect(find.text('How many?'), findsNothing);
    expect(find.text('Top 5'), findsNothing);
    expect(find.text('All'), findsNothing);
  });

  testWidgets('nothing changed: the results open and the setup never shows', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(savedRun('uid-a'));
    await start(tester);
    await tester.tap(find.text('Open'));
    var sawMatching = false;
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text(_setupHero), findsNothing);
      expect(find.text(_findButton), findsNothing);
      if (find.text(_matching).evaluate().isNotEmpty) sawMatching = true;
    }
    await settle(tester);

    expect(sawMatching, isTrue);
    expectResults(_gaps);
  });

  testWidgets('a new analysis shows the setup with the last choice', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(
      savedRun('uid-a', goal: 'strengthenSkills'),
    );
    users.analysis = analysisMap(seconds: 1700000100);

    await start(tester);
    await openScreen(tester);

    expectSetup();
    expect(isSelected(tester, _skills), isTrue);
    expect(isSelected(tester, _gaps), isFalse);
    expect(
        find.text('2 current skills from your latest analysis'), findsOneWidget);
  });

  testWidgets('a changed career goal shows the setup', (tester) async {
    SharedPreferences.setMockInitialValues(savedRun('uid-a'));
    users.analysis = analysisMap(goal: 'software_engineer');
    await start(tester);
    await openScreen(tester);
    expectSetup();
  });

  testWidgets('another user on the same phone sees the setup', (tester) async {
    SharedPreferences.setMockInitialValues(savedRun('uid-a'));
    uid = 'uid-b';
    await start(tester);
    await openScreen(tester);
    expectSetup();
  });

  testWidgets('an install with only the older keys sees the setup', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'opportunity_filter_type': 'Course',
      ...{
        CertificationSetupMemory.goalKey('uid-a'): 'closeGaps',
        CertificationSetupMemory.limitKey('uid-a'): 5,
        CertificationSetupMemory.analysisKeyFor('uid-a'): '1700000000.0',
        CertificationSetupMemory.careerGoalKey('uid-a'): 'data_analyst',
      },
    });
    await start(tester);
    await openScreen(tester);
    expectSetup();
  });

  testWidgets('Change then back returns to the same results', (tester) async {
    SharedPreferences.setMockInitialValues(savedRun('uid-a'));
    await start(tester);
    await openScreen(tester);
    expectResults(_gaps);
    final callsBefore = opportunities.calls;
    final savedBefore = await stored();

    await tapText(tester, 'Change');
    await settle(tester);
    expectSetup();
    final arrowTop =
        tester.getTopLeft(find.byIcon(Icons.arrow_back_ios_new_rounded)).dy;
    expect(arrowTop, inInclusiveRange(0, 100));
    expect(isSelected(tester, _gaps), isTrue);

    await tapText(tester, _skills);
    expect(isSelected(tester, _skills), isTrue);

    // The header back arrow.
    await tapBackArrow(tester);
    expectResults(_gaps);
    expect(opportunities.calls, callsBefore);
    expect(await stored(), savedBefore);

    // The system back gesture does the same and does not close the screen.
    await tapText(tester, 'Change');
    await settle(tester);
    expectSetup();
    await tester.binding.handlePopRoute();
    await settle(tester);
    expectResults(_gaps);
    expect(find.text('Open'), findsNothing);

    // From the results, back leaves the screen.
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('back from Change keeps the filters and shows the top of the '
      'results', (tester) async {
    SharedPreferences.setMockInitialValues(savedRun('uid-a'));
    await start(tester);
    await openScreen(tester);
    await tapText(tester, 'Bootcamp');
    await tester.pump();
    expect(find.text('Showing 1 of 3'), findsOneWidget);

    await tapText(tester, 'Change');
    await settle(tester);
    expectSetup();
    // Scrolled down the setup page before going back.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await settle(tester);
    ScrollPosition position() =>
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    expect(position().pixels, greaterThan(0));

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(position().pixels, 0);
    expectResults(_gaps);
    await scrollTo(tester, find.text('Showing 1 of 3', skipOffstage: false));
    expect(find.text('Showing 1 of 3'), findsOneWidget);
  });

  testWidgets('Change and Find saves the new choice for next time', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(savedRun('uid-a'));
    await start(tester);
    await openScreen(tester);
    await tapText(tester, 'Change');
    await settle(tester);
    await tapText(tester, _skills);
    await tapFind(tester);
    expectResults(_skills);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(OpportunitySetupMemory.goalKey('uid-a')),
        'strengthenSkills');

    // Next visit: straight to these results.
    await tester.binding.handlePopRoute();
    await settle(tester);
    await openScreen(tester);
    expectResults(_skills);
  });

  testWidgets('the back arrow on a first-time setup leaves the screen', (
    tester,
  ) async {
    await start(tester);
    await openScreen(tester);
    await tapBackArrow(tester);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('leaving the setup without Find saves nothing', (tester) async {
    await start(tester);
    await openScreen(tester);
    await tapText(tester, _skills);
    await tapBackArrow(tester);
    expect(await stored(), isEmpty);
  });

  testWidgets('without a signed-in user the setup shows and nothing is saved', (
    tester,
  ) async {
    uid = null;
    await start(tester);
    await openScreen(tester);
    expectSetup();
    await tapFind(tester);
    expectResults(_gaps);
    expect(await stored(), isEmpty);
  });

  testWidgets('Find fails: Try Again shows the results', (tester) async {
    opportunities.failuresLeft = 1;
    await start(tester);
    await openScreen(tester);
    await tapFind(tester);
    expect(find.text(_loadError), findsOneWidget);

    await tapText(tester, 'Try Again');
    await settle(tester);
    expectResults(_gaps);
  });

  testWidgets('Find after Change reuses the catalogue, so it works offline', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(savedRun('uid-a'));
    await start(tester);
    await openScreen(tester);
    final callsBefore = opportunities.calls;

    opportunities.failuresLeft = 1;
    await tapText(tester, 'Change');
    await settle(tester);
    await tapText(tester, _skills);
    await tapFind(tester);

    expect(find.text(_loadError), findsNothing);
    expectResults(_skills);
    expect(opportunities.calls, callsBefore);
  });

  testWidgets('no analysis: the no-analysis page, and no ranking runs', (
    tester,
  ) async {
    users.analysis = null;
    await start(tester);
    await openScreen(tester);
    expect(find.text(_noAnalysisHero), findsOneWidget);
    expect(find.text('Go to AI Career Analysis'), findsOneWidget);
    expect(find.text(_setupHero), findsNothing);
    expect(opportunities.calls, 0);
  });

  testWidgets('an analysis without a career goal counts as no analysis: no '
      'setup and no ranking', (tester) async {
    users.analysis = reducedAnalysis();
    await start(tester);
    await openScreen(tester);
    expect(find.text(_noAnalysisHero), findsOneWidget);
    expect(find.text(_setupHero), findsNothing);
    expect(opportunities.calls, 0);
  });

  // ---------------------------------------------------------
  // RESULTS
  // ---------------------------------------------------------

  testWidgets('close my skill gaps: only opportunities that cover a gap, and '
      'their chips', (tester) async {
    tester.view.physicalSize = const Size(411, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(savedRun('uid-a'));
    await start(tester);
    await openScreen(tester);

    expect(find.text('Opportunities that close your skill gaps for your '
        'career goal.'), findsOneWidget);
    expect(_cards, findsNWidgets(3));
    expect(find.text('Career Day'), findsNothing);
    expect(find.text('Meetup'), findsNothing);
    expect(find.text('Showing 3 of 3'), findsOneWidget);
    expect(find.text('skill gaps considered'), findsOneWidget);

    final reasons = richTexts(tester);
    expect(reasons.where((t) => t.startsWith('Covers your skill gaps: ')),
        hasLength(3));
    expect(reasons, contains('Related to your skills: Python'));
    expect(reasons.any((t) => t.startsWith('Builds on: ')), isFalse);
  });

  testWidgets('strengthen my skills: only opportunities that work on a '
      'current skill, never called gaps', (tester) async {
    tester.view.physicalSize = const Size(411, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(
      savedRun('uid-a', goal: 'strengthenSkills'),
    );
    await start(tester);
    await openScreen(tester);

    expectResults(_skills);
    expect(find.text(OpportunityLabels.strengthenSubtitle), findsOneWidget);
    expect(_cards, findsNWidgets(3));
    expect(find.text('SQL Fundamentals'), findsNothing);
    expect(find.text('Power BI Dashboards'), findsNothing);
    expect(find.text('Career Day'), findsNothing);
    expect(find.text('current skills considered'), findsOneWidget);
    expect(find.text('skill gaps considered'), findsNothing);
    expect(find.text('Showing 3 of 3'), findsOneWidget);

    final reasons = richTexts(tester);
    final chosen = reasons
        .where((t) => t.startsWith(OpportunityLabels.buildsOnLabel))
        .toList();
    expect(chosen, hasLength(3));
    for (final line in reasons
        .where((t) => t.startsWith(OpportunityLabels.coversGapsLabel))) {
      expect(line, isNot(contains('Python')));
      expect(line, isNot(contains('Excel')));
    }
    expect(reasons, contains('Covers your skill gaps: SQL'));
    expect(reasons.any((t) => t.startsWith('Builds on: ')), isFalse);
  });

  testWidgets('strengthen my skills: the gap line names only the gaps that '
      'close my skill gaps names for the same opportunity', (tester) async {
    tester.view.physicalSize = const Size(411, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    opportunities = _FakeOpportunityService(_networks);
    users.analysis = analysisMap(
      gaps: ['Firewall', 'Network Security', 'VPN'],
      current: ['Linux'],
    );
    SharedPreferences.setMockInitialValues(savedRun('uid-a'));
    await start(tester);
    await openScreen(tester);

    // The tag stands for all three gaps; the course names one of them.
    expectResults(_gaps);
    expect(richTexts(tester),
        contains('Covers your skill gaps: Network Security'));

    await tapText(tester, 'Change');
    await settle(tester);
    await tapText(tester, _skills);
    await tapFind(tester);
    expectResults(_skills);
    bool namesOthers(String line) =>
        line.contains('Firewall') || line.contains('VPN');
    final reasons = richTexts(tester);
    expect(reasons, contains('${OpportunityLabels.buildsOnLabel}Linux'));
    expect(reasons, contains('Covers your skill gaps: Network Security'));
    expect(reasons.where(namesOthers), isEmpty);

    // The details page names the same gaps.
    await tapText(tester, 'Linux Server Basics');
    await settle(tester);
    final details = richTexts(tester);
    expect(details, contains('Covers your skill gaps: Network Security.'));
    expect(details.where(namesOthers), isEmpty);
  });

  testWidgets('strengthen my skills ranks with equal weights: the CV order '
      'does not decide the order of the cards', (tester) async {
    tester.view.physicalSize = const Size(411, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    opportunities = _FakeOpportunityService(_pair);
    users.analysis =
        analysisMap(gaps: ['SQL'], current: ['Terraform', 'Kubernetes']);
    SharedPreferences.setMockInitialValues(
      savedRun('uid-a', goal: 'strengthenSkills'),
    );
    await start(tester);
    await openScreen(tester);

    expectResults(_skills);
    expect(_cards, findsNWidgets(2));
    // The gap mode's falling weights would put Terraform, first in the CV,
    // first (the recommender test checks the same two courses).
    expect(tester.getTopLeft(find.text('Kubernetes Basics')).dy,
        lessThan(tester.getTopLeft(find.text('Terraform Basics')).dy));
  });

  testWidgets('saved filters: one the new list does not have becomes All for '
      'this visit, and storage changes only on a chip tap', (tester) async {
    tester.view.physicalSize = const Size(411, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      ...savedRun('uid-a'),
      'opportunity_filter_type': 'Bootcamp',
    });
    await start(tester);
    await openScreen(tester);
    // The gap list has a bootcamp: the saved filter applies.
    expect(find.text('Showing 1 of 3'), findsOneWidget);
    expect(find.text('Power BI Dashboards'), findsOneWidget);

    // The strengthen list has none: All, for this visit only.
    await tapText(tester, 'Change');
    await settle(tester);
    await tapText(tester, _skills);
    await tapFind(tester);
    expect(find.text('Showing 3 of 3'), findsOneWidget);
    var prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('opportunity_filter_type'), 'Bootcamp');

    // Back to the gaps: still All this visit.
    await tapText(tester, 'Change');
    await settle(tester);
    await tapText(tester, _gaps);
    await tapFind(tester);
    expect(find.text('Showing 3 of 3'), findsOneWidget);
    prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('opportunity_filter_type'), 'Bootcamp');

    // A chip tap is saved.
    await tapText(tester, 'Course');
    await tester.pump();
    expect(find.text('Showing 2 of 3'), findsOneWidget);
    prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('opportunity_filter_type'), 'Course');
  });

  // ---------------------------------------------------------
  // NOTHING LISTED (the Certification Recommender's card per choice)
  // ---------------------------------------------------------

  group('nothing listed', () {
    final tapChangeSkills = OpportunityLabels.strengthenInsteadText;
    const tapChangeGaps = 'We keep adding new ones. For now, tap Change and '
        'choose Close my skill gaps to learn what your career goal needs.';
    const replaceCv = 'Replace your CV or change your career goal and run a '
        'new analysis to get updated opportunity matches.';

    for (final (name, goal, gaps, current, title, subtitle) in [
      (
        'gaps, nothing covers them, strengthen has some',
        'closeGaps',
        ['Kafka'],
        ['Python'],
        'No opportunity covers your gaps yet',
        tapChangeSkills,
      ),
      (
        'gaps, nothing covers them, strengthen empty too',
        'closeGaps',
        ['Kafka'],
        ['Cobol'],
        'No opportunity covers your gaps yet',
        'We keep adding new ones.',
      ),
      (
        'skills, nothing works on them, gaps have some',
        'strengthenSkills',
        ['SQL'],
        ['Cobol'],
        OpportunityLabels.strengthenNothingTitle,
        tapChangeGaps,
      ),
      (
        'skills, nothing works on them, gaps empty too',
        'strengthenSkills',
        ['Kafka'],
        ['Cobol'],
        OpportunityLabels.strengthenNothingTitle,
        'We keep adding new ones.',
      ),
      (
        'no skill gaps, strengthen has some',
        'closeGaps',
        <String>[],
        ['Python'],
        'No skill gaps found',
        OpportunityLabels.tryStrengthenText,
      ),
      (
        'no current skills, gaps have some',
        'strengthenSkills',
        ['SQL'],
        <String>[],
        'No skills found',
        'Tap Change and choose Close my skill gaps to learn what your career '
            'goal needs.',
      ),
      (
        'no skill gaps, strengthen empty too',
        'closeGaps',
        <String>[],
        ['Cobol'],
        'No skill gaps found',
        replaceCv,
      ),
      (
        'no current skills, gaps empty too',
        'strengthenSkills',
        ['Kafka'],
        <String>[],
        'No skills found',
        replaceCv,
      ),
    ]) {
      testWidgets('$name: only the message', (tester) async {
        SharedPreferences.setMockInitialValues(savedRun('uid-a', goal: goal));
        users.analysis = analysisMap(gaps: gaps, current: current);
        await start(tester);
        await openScreen(tester);

        expectResults(goal == 'closeGaps' ? _gaps : _skills);
        expect(find.text(title), findsOneWidget);
        expect(find.text(subtitle), findsOneWidget);
        expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
        if (subtitle == replaceCv || subtitle == 'We keep adding new ones.') {
          expect(find.textContaining('tap Change'), findsNothing);
          expect(find.textContaining('Tap Change'), findsNothing);
        }
        // No list, no filters, no button.
        expect(_cards, findsNothing);
        expect(find.text('Type'), findsNothing);
        expect(find.textContaining('Showing'), findsNothing);
        expect(find.text('Refresh'), findsNothing);
        expect(find.text('Based on your analysis'), findsOneWidget);
      });
    }

    testWidgets('pull to refresh still works on the message', (tester) async {
      SharedPreferences.setMockInitialValues(savedRun('uid-a'));
      users.analysis = analysisMap(gaps: ['Kafka']);
      await start(tester);
      await openScreen(tester);
      expect(find.text('No opportunity covers your gaps yet'), findsOneWidget);

      await pullToRefresh(tester, _resultsTitle);
      expect(opportunities.refreshCalls, 1);
      expect(find.text('No opportunity covers your gaps yet'), findsOneWidget);
    });
  });

  // ---------------------------------------------------------
  // PULL TO REFRESH
  // ---------------------------------------------------------

  testWidgets('pull to refresh does nothing on the setup page', (tester) async {
    await start(tester);
    await openScreen(tester);
    expectSetup();
    final analysisCalls = users.analysisCalls;

    await pullToRefresh(tester, _setupHero);
    expect(opportunities.refreshCalls, 0);
    expect(users.analysisCalls, analysisCalls);
    expectSetup();
  });

  testWidgets('a refresh that ends after Change keeps the setup page and '
      'saves nothing', (tester) async {
    SharedPreferences.setMockInitialValues(savedRun('uid-a'));
    await start(tester);
    await openScreen(tester);
    expectResults(_gaps);
    final savedBefore = await stored();

    final gate = Completer<void>();
    opportunities.refreshGate = gate;
    await pullToRefresh(tester, _resultsTitle);
    expect(opportunities.refreshCalls, 1);

    await tapText(tester, 'Change');
    await settle(tester);
    expectSetup();
    // The refresh spinner does not stay over the setup page.
    expect(find.byType(RefreshProgressIndicator), findsNothing);

    gate.complete();
    await settle(tester);
    await settle(tester);
    expectSetup();
    expect(await stored(), savedBefore);
  });

  testWidgets('results on screen, then the analysis is no longer valid: a '
      'refresh shows the no-analysis page', (tester) async {
    SharedPreferences.setMockInitialValues(savedRun('uid-a'));
    await start(tester);
    await openScreen(tester);
    expectResults(_gaps);

    users.analysis = null;
    await pullToRefresh(tester, _resultsTitle);
    await settle(tester);
    expect(find.text(_noAnalysisHero), findsOneWidget);
    expect(find.text(_resultsTitle), findsNothing);
  });

  testWidgets('results on screen, then a refresh reads an analysis without a '
      'career goal: the no-analysis page', (tester) async {
    SharedPreferences.setMockInitialValues(savedRun('uid-a'));
    await start(tester);
    await openScreen(tester);
    expectResults(_gaps);
    final callsBefore = opportunities.calls;

    users.analysis = reducedAnalysis();
    await pullToRefresh(tester, _resultsTitle);
    await settle(tester);
    expect(find.text(_noAnalysisHero), findsOneWidget);
    expect(find.text(_setupHero), findsNothing);
    expect(opportunities.calls, callsBefore);
  });

  testWidgets('Find fails, then a pull to refresh shows the results: the '
      'choice is saved, as Try Again saves it', (tester) async {
    opportunities.failuresLeft = 1;
    await start(tester);
    await openScreen(tester);
    await tapText(tester, _skills);
    await tapFind(tester);
    expect(find.text(_loadError), findsOneWidget);
    expect(await stored(), isEmpty);

    await pullToRefresh(tester, _loadError);
    await settle(tester);
    expectResults(_skills);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(OpportunitySetupMemory.goalKey('uid-a')),
        'strengthenSkills');

    // Next visit: straight to these results.
    await tester.binding.handlePopRoute();
    await settle(tester);
    await openScreen(tester);
    expectResults(_skills);
  });

  testWidgets('a refresh that finds a new analysis shows the setup with the '
      'last choice', (tester) async {
    SharedPreferences.setMockInitialValues(
      savedRun('uid-a', goal: 'strengthenSkills'),
    );
    await start(tester);
    await openScreen(tester);
    expectResults(_skills);

    users.analysis = analysisMap(seconds: 1700000100);
    await pullToRefresh(tester, _resultsTitle);
    await settle(tester);
    expectSetup();
    expect(isSelected(tester, _skills), isTrue);
    expect(find.byType(RefreshProgressIndicator), findsNothing);
  });

  testWidgets('a refresh on the no-analysis page that finds the analysis of '
      'the saved choice opens the results', (tester) async {
    SharedPreferences.setMockInitialValues(savedRun('uid-a'));
    users.analysis = null;
    await start(tester);
    await openScreen(tester);
    expect(find.text(_noAnalysisHero), findsOneWidget);

    users.analysis = analysisMap();
    await tester.fling(
        find.text(_noAnalysisHero), const Offset(0, 400), 1000);
    // The matching view has its own spinner, so the refresh spinner leaves
    // (it animates out in about 0.2 s).
    var matching = Duration.zero;
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text(_matching).evaluate().isEmpty) continue;
      matching += const Duration(milliseconds: 100);
      if (matching >= const Duration(milliseconds: 500)) {
        expect(find.byType(RefreshProgressIndicator), findsNothing);
      }
    }
    expect(matching, greaterThanOrEqualTo(const Duration(milliseconds: 500)));
    await settle(tester);
    expectResults(_gaps);
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    await scrollTo(tester, find.text('Showing 3 of 3', skipOffstage: false));
    expect(find.text('Showing 3 of 3'), findsOneWidget);
  });

  // A pull far enough to refresh needs the default (short) test screen, so
  // the list is checked by its "Showing" row.
  testWidgets('a refresh that fails on the results keeps the list and says '
      'so', (tester) async {
    SharedPreferences.setMockInitialValues(savedRun('uid-a'));
    await start(tester);
    await openScreen(tester);
    expectResults(_gaps);
    final recsBefore = find.text('Showing 3 of 3', skipOffstage: false);
    expect(recsBefore, findsOneWidget);

    opportunities.failuresLeft = 1;
    await pullToRefresh(tester, _resultsTitle);
    expect(opportunities.refreshCalls, 1);
    expect(
      find.text('Could not refresh opportunities. Check your connection.'),
      findsOneWidget,
    );
    expectResults(_gaps);
    await scrollTo(tester, find.text('Showing 3 of 3', skipOffstage: false));
    expect(find.text('Showing 3 of 3'), findsOneWidget);
    expect(find.text(_loadError), findsNothing);
  });

  // ---------------------------------------------------------
  // "HOW MANY?" WHEN IT IS TURNED ON
  // ---------------------------------------------------------

  testWidgets('"How many?" turned on: the tiles, "· Top 5", and 5 after the '
      'filters', (tester) async {
    tester.view.physicalSize = const Size(411, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    opportunities = _FakeOpportunityService(_manySql);

    await start(tester, asksHowMany: true);
    await openScreen(tester);
    expectSetup();
    expect(find.text('How many?'), findsOneWidget);
    expect(find.text('Top 5'), findsOneWidget);
    expect(isSelected(tester, 'Top 5'), isTrue);

    await tapFind(tester);
    final summary = CertificationSetupMemory.choicesSummary(
        OpportunityGoal.closeGaps, 5);
    expectResults(summary, label: 'Your choices');
    expect(_cards, findsNWidgets(5));
    expect(find.text('Showing 5 of 8'), findsOneWidget);

    await tapText(tester, 'Course');
    await tester.pump();
    expect(_cards, findsNWidgets(5));
    expect(find.text('Showing 5 of 7'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(OpportunitySetupMemory.limitKey('uid-a')), 5);
  });

  // ---------------------------------------------------------
  // SIZES
  // ---------------------------------------------------------

  for (final (width, textScale) in [(360.0, 1.3), (320.0, 2.0)]) {
    testWidgets('"Your choice" fits ${width.toInt()} dp at text $textScale', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 740);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      SharedPreferences.setMockInitialValues(
        savedRun('uid-a', goal: 'strengthenSkills'),
      );

      await start(tester);
      await openScreen(tester);

      expect(tester.takeException(), isNull);
      expect(find.text(_resultsTitle), findsOneWidget);
      // Large text pushes the row below the first screen.
      await scrollTo(tester, find.text('Your choice', skipOffstage: false));
      expect(find.text('Your choice'), findsOneWidget);
      expect(find.text(_skills), findsWidgets);
      expect(find.text('Change'), findsOneWidget);
      final summary = tester.renderObject<RenderParagraph>(
        find.text(_skills).first,
      );
      expect(summary.didExceedMaxLines, isFalse);
      // The Change button moves under the choice, as on the Certification
      // Recommender.
      expect(
        tester.getTopLeft(find.text('Change')).dy,
        greaterThan(tester.getBottomLeft(find.text(_skills).first).dy),
      );
      expect(tester.takeException(), isNull);
    });
  }

  // 320 dp with text 2.0, the whole page at once (a tall screen, so every
  // part is laid out): nothing runs past its box.
  for (final (name, goal, gaps, current, expected) in [
    (
      'strengthen results with a 25-skill analysis and its note',
      'strengthenSkills',
      ['SQL'],
      ['Python', 'Excel', for (var i = 1; i <= 23; i++) 'Skill number $i'],
      OpportunityLabels.strengthenNoteText(
          'Skill number 1, Skill number 2, Skill number 3, and 20 more'),
    ),
    (
      'gap results',
      'closeGaps',
      ['SQL', 'Power BI'],
      ['Python', 'Excel'],
      'Showing 3 of 3',
    ),
    (
      'the message when nothing is listed',
      'closeGaps',
      ['Kafka'],
      ['Python'],
      'No opportunity covers your gaps yet',
    ),
  ]) {
    testWidgets('320 dp at text 2.0: $name fits', (tester) async {
      tester.view.physicalSize = const Size(320, 12000);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      SharedPreferences.setMockInitialValues(savedRun('uid-a', goal: goal));
      users.analysis = analysisMap(gaps: gaps, current: current);

      await start(tester);
      await openScreen(tester);

      expect(find.text(_resultsTitle), findsOneWidget);
      expect(find.textContaining(expected), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  // The two setup pages side by side: same pieces, same sizes, nothing runs
  // past its box (the hero badge wraps on both).
  for (final width in [320.0, 411.0]) {
    for (final textScale in [1.0, 2.0]) {
      testWidgets('the setup page matches the Certification Recommender\'s at '
          '${width.toInt()} dp, text $textScale', (tester) async {
        tester.view.physicalSize = Size(width, 1600);
        tester.view.devicePixelRatio = 1.0;
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        Future<Map<String, Size>> sizesOf(Widget screen, String button) async {
          await tester.pumpWidget(MaterialApp(home: screen));
          await settle(tester);
          expect(tester.takeException(), isNull);
          Size of(Finder finder) => tester.getSize(finder.first);
          return {
            'analysis card': of(find.ancestor(
              of: find.text('2 skill gaps from your latest analysis'),
              matching: find.byType(Container),
            )),
            'close gaps tile': of(find.ancestor(
              of: find.text(_gaps),
              matching: find.byType(AnimatedContainer),
            )),
            'strengthen tile': of(find.ancestor(
              of: find.text(_skills),
              matching: find.byType(AnimatedContainer),
            )),
            'button': of(find.ancestor(
              of: find.text(button),
              matching: find.byType(ElevatedButton),
            )),
          };
        }

        final radar = await sizesOf(
          OpportunitiesScreen(
            userService: users,
            opportunityService: opportunities,
            currentUserId: () => 'uid-a',
          ),
          _findButton,
        );
        final certifications = await sizesOf(
          CertificationsScreen(
            userService: users,
            certificationService: _FakeCertificationService(),
            currentUserId: () => 'uid-a',
          ),
          'Find Certifications',
        );
        expect(radar, certifications);
      });
    }
  }

  // TalkBack reads each choice tile once: the title, then the small text,
  // and whether it is selected. The same on both setup pages.
  for (final screen in ['Opportunity Radar', 'Certification Recommender']) {
    testWidgets('$screen: each choice tile is read once, title then '
        'subtitle, with its selected state', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(MaterialApp(
        home: screen == 'Opportunity Radar'
            ? OpportunitiesScreen(
                userService: users,
                opportunityService: opportunities,
                currentUserId: () => 'uid-a',
              )
            : CertificationsScreen(
                userService: users,
                certificationService: _FakeCertificationService(),
                currentUserId: () => 'uid-a',
              ),
      ));
      await settle(tester);

      SemanticsNode tile(String title) => tester.getSemantics(find
          .ancestor(of: find.text(title), matching: find.byType(Semantics))
          .first);
      expect(
        tile(_gaps),
        isSemantics(
          label: '$_gaps\nLearn what your career goal needs',
          isButton: true,
          isSelected: true,
          hasTapAction: true,
        ),
      );
      expect(
        tile(_skills),
        isSemantics(
          label: '$_skills\nProve and deepen what you know',
          isButton: true,
          isSelected: false,
          hasTapAction: true,
        ),
      );

      // Choosing the other tile moves the selected state.
      await tapText(tester, _skills);
      await tester.pump();
      expect(tile(_skills), isSemantics(isSelected: true));
      expect(tile(_gaps), isSemantics(isSelected: false));

      if (screen == 'Certification Recommender') {
        // The "How many?" tiles: each label once.
        expect(
          tile('Top 5'),
          isSemantics(label: 'Top 5', isButton: true, isSelected: true),
        );
        expect(
          tile('Top 10'),
          isSemantics(
              label: 'Top 10', isButton: true, isSelected: false),
        );
      }
      semantics.dispose();
    });
  }

  test('the strengthen texts follow buildsOnProven', () {
    const proven = OpportunityLabels.buildsOnProven;
    expect(
      OpportunityLabels.strengthenInsteadText,
      proven
          ? 'We keep adding new ones. For now, tap Change and choose '
              'Strengthen my skills to build on what you know.'
          : 'We keep adding new ones. For now, tap Change and choose '
              'Strengthen my skills.',
    );
    expect(
      OpportunityLabels.tryStrengthenText,
      proven
          ? 'Tap Change and choose Strengthen my skills to build on what you '
              'know.'
          : 'Tap Change and choose Strengthen my skills.',
    );
    expect(
      OpportunityLabels.strengthenNothingTitle,
      proven
          ? 'No opportunity builds on your skills yet'
          : 'No opportunity is related to your skills yet',
    );
    expect(
      OpportunityLabels.strengthenNoteText('Python'),
      proven
          ? 'No opportunity in our catalog builds on Python yet.'
          : 'No opportunity in our catalog is related to Python yet.',
    );
  });

  test('the strengthen note names at most three skills, then "N more"', () {
    const names = [
      'Python',
      'SQL',
      'Excel',
      'Tableau',
      'R',
      'Git',
      'Java',
      'Go',
    ];
    expect(joinShortWithAnd(names.sublist(0, 1)), 'Python');
    expect(joinShortWithAnd(names.sublist(0, 2)), 'Python and SQL');
    expect(joinShortWithAnd(names.sublist(0, 3)), 'Python, SQL, and Excel');
    expect(joinShortWithAnd(names.sublist(0, 4)),
        'Python, SQL, Excel, and 1 more');
    expect(joinShortWithAnd(names), 'Python, SQL, Excel, and 5 more');
    expect(joinShortWithAnd(const []), '');
  });
}
