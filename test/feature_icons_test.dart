import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/features/career_comparator/career_comparator_screen.dart';
import 'package:masra/features/cv_improvement/cv_improvement_screen.dart';
import 'package:masra/features/heatmap/heatmap_screen.dart';
import 'package:masra/features/job_match/job_match_screen.dart';
import 'package:masra/features/learning_roadmap/learning_roadmap_screen.dart';
import 'package:masra/features/mock_interview/mock_interview_screen.dart';
import 'package:masra/features/project_discovery/project_discovery_screen.dart';
import 'package:masra/screens/explore_screen.dart';
import 'package:masra/screens/home_screen.dart';
import 'package:masra/widgets/analysis_update_prompt.dart';
import 'package:masra/widgets/feature_placeholder.dart';

// Each feature has one icon everywhere it is shown: its Explore card, its
// Coming soon page, the Home quick action, the Home journey stage and the
// Saudi Market Insight card. AI Career Analysis also keeps its icon on its
// own page and wherever another screen sends the user to it, and CV
// Improvement Assistant keeps its icon on its own page. Explore, Home,
// the Coming soon pages and the outdated-results dialog are pumped without
// a Firebase app; the other screens need one, so their source is checked.

/// The source of the method that starts with [signature] in [path], up to
/// the first line that is only "  }".
String _method(String path, String signature) {
  final source = File(path).readAsStringSync();
  final start = source.indexOf(signature);
  expect(start, isNot(-1), reason: signature);
  final end = source.indexOf(RegExp(r'\n  \}\r?\n'), start);
  return source.substring(start, end);
}

/// Checks that [source] has an Icon whose glyph is [glyph], in tealText at
/// [size]. Only that Icon's own arguments count, in any order and spacing.
void _expectTealIcon(
  String source,
  String glyph,
  int size, {
  required String reason,
}) {
  final icon = RegExp(
    r'\bIcon\(\s*' +
        RegExp.escape(glyph) +
        r'\s*,((?:[^()]|\([^()]*\))*)\)',
  ).firstMatch(source);
  expect(icon, isNotNull, reason: '$reason: no Icon($glyph, ...)');
  final arguments = icon![1]!;
  expect(arguments, matches(RegExp(r'\bcolor:\s*AppColors\.tealText\b')),
      reason: reason);
  expect(arguments, matches(RegExp(r'\bsize:\s*' '$size' r'\b')),
      reason: reason);
}

/// The icon each Explore card shows.
const _exploreIcons = {
  'AI Career Analysis': Icons.document_scanner_outlined,
  'Career Path Comparator': Icons.alt_route_rounded,
  'Personalized Learning Roadmap': Icons.account_tree_outlined,
  'Certification Recommender': Icons.workspace_premium_outlined,
  'Opportunity Radar': Icons.track_changes_rounded,
  'Smart Project Discovery': Icons.code_rounded,
  'CV Improvement Assistant': CVImprovementScreen.icon,
  'Job Match': Icons.work_outline_rounded,
  'AI Mock Interview Simulator': Icons.chat_bubble_outline_rounded,
  'Job Demand Heatmap': Icons.map_outlined,
};

const _comingSoonPages = <Widget>[
  CareerComparatorScreen(),
  LearningRoadmapScreen(),
  ProjectDiscoveryScreen(),
  JobMatchScreen(),
  MockInterviewScreen(),
  HeatmapScreen(),
];

void _setSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The first icon inside the closest [type] around [text].
IconData? _iconNear(WidgetTester tester, Finder text, Type type) {
  final around = find.ancestor(of: text, matching: find.byType(type)).first;
  return tester
      .widget<Icon>(
        find.descendant(of: around, matching: find.byType(Icon)).first,
      )
      .icon;
}

void main() {
  testWidgets('every Explore card shows its feature\'s icon', (tester) async {
    // Tall, so every card is built
    _setSurface(tester, const Size(390, 3000));
    await tester.pumpWidget(const MaterialApp(home: ExploreScreen()));
    await tester.pump(const Duration(seconds: 1));

    for (final MapEntry(key: title, value: icon) in _exploreIcons.entries) {
      expect(_iconNear(tester, find.text(title), InkWell), icon, reason: title);
    }
  });

  testWidgets('each Coming soon page shows its Explore card\'s icon', (
    tester,
  ) async {
    for (final page in _comingSoonPages) {
      await tester.pumpWidget(MaterialApp(home: page));
      final placeholder = tester.widget<FeaturePlaceholder>(
        find.byType(FeaturePlaceholder),
      );
      expect(
        placeholder.icon,
        _exploreIcons[placeholder.title],
        reason: placeholder.title,
      );
    }
  });

  testWidgets('Home shows the same icons as Explore', (tester) async {
    _setSurface(tester, const Size(390, 2600));
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    // Home's background animation repeats, so pumpAndSettle would never end.
    await tester.pump(const Duration(seconds: 2));

    // Quick actions
    for (final (label, feature) in [
      ('AI Career\nAnalysis', 'AI Career Analysis'),
      ('Improve CV', 'CV Improvement Assistant'),
      ('Match a Job', 'Job Match'),
      ('Practice\nInterview', 'AI Mock Interview Simulator'),
    ]) {
      expect(
        _iconNear(tester, find.text(label), Expanded),
        _exploreIcons[feature],
        reason: label,
      );
    }

    // Each journey stage shows the icon of the feature it opens
    for (final (stage, feature) in [
      ('Analyze', 'AI Career Analysis'),
      ('Develop', 'Personalized Learning Roadmap'),
      ('Build', 'Smart Project Discovery'),
      ('Prepare', 'AI Mock Interview Simulator'),
    ]) {
      final node = tester.widget<JourneyNode>(
        find.byWidgetPredicate((w) => w is JourneyNode && w.title == stage),
      );
      expect(node.icon, _exploreIcons[feature], reason: stage);
    }

    // Saudi Market Insight opens the Job Demand Heatmap
    expect(
      _iconNear(tester, find.text('Technology roles are in demand'), Row),
      _exploreIcons['Job Demand Heatmap'],
    );
  });

  testWidgets('the outdated-results dialog shows AI Career Analysis\'s '
      'icon', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showAnalysisUpdatePrompt(context),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
    expect(
      (dialog.icon! as Icon).icon,
      _exploreIcons['AI Career Analysis'],
    );
  });

  test('AI Career Analysis\'s own page and the cards that send the user to '
      'it show its icon', () {
    const careerAnalysis =
        'lib/features/career_analysis/career_analysis_screen.dart';
    const certifications =
        'lib/features/certifications/certifications_screen.dart';
    const radar = 'lib/features/opportunities/opportunities_screen.dart';

    for (final (path, method, count) in [
      // The page's hero and the icon while the CV is analysed
      (careerAnalysis, 'Widget _buildHeroSection(', 1),
      (careerAnalysis, 'Widget _buildAnalyzingIcon(', 1),
      // "Start With Your AI Career Analysis" and its info card
      (certifications, 'Widget _buildNoAnalysis(', 2),
      (radar, 'Widget _buildNoAnalysis(', 2),
      // The card that names the results "from your latest analysis"
      (certifications, 'Widget _buildAnalysisCard(', 1),
    ]) {
      final source = _method(path, method);
      final reason = '$path $method';
      expect(
        'Icons.document_scanner_outlined'.allMatches(source).length,
        count,
        reason: reason,
      );
      for (final other in [
        'Icons.auto_awesome_rounded',
        'Icons.insights_rounded',
        'Icons.analytics_rounded',
      ]) {
        expect(source, isNot(contains(other)), reason: reason);
      }
    }
  });

  test('CV Improvement Assistant\'s icon is a page with a magnifying glass, '
      'used by no other feature', () {
    // The feature reviews the CV and never edits it, so no pencil
    expect(CVImprovementScreen.icon, Icons.find_in_page_outlined);
    expect(CVImprovementScreen.icon, isNot(Icons.edit_document));
    expect(CVImprovementScreen.icon, isNot(Icons.document_scanner_outlined));
    expect(
      _exploreIcons.values.where((icon) => icon == CVImprovementScreen.icon),
      hasLength(1),
    );
  });

  test('CV Improvement Assistant\'s own page shows its icon, and the '
      '"Your CV stays unchanged" note shows the info icon', () {
    const cvImprovement =
        'lib/features/cv_improvement/cv_improvement_screen.dart';

    // The hero and the icon while the CV is reviewed: only the glyph
    // changed, each keeps its size
    for (final (method, size) in [
      ('Widget _buildHeroSection(', 30),
      ('Widget _buildReviewingIcon(', 34),
    ]) {
      final source = _method(cvImprovement, method);
      expect(
        'CVImprovementScreen.icon'.allMatches(source).length,
        1,
        reason: method,
      );
      _expectTealIcon(source, 'CVImprovementScreen.icon', size,
          reason: method);
    }

    // No pencil icon is left anywhere in the app
    final dartFiles = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
    for (final file in dartFiles) {
      expect(
        file.readAsStringSync(),
        isNot(contains('Icons.edit_document')),
        reason: file.path,
      );
    }

    // The app's note glyph, with the badge's colour and size unchanged
    final badge = _method(cvImprovement, 'class _SuggestionsOnlyBadge');
    expect(badge, isNot(contains('lock_outline_rounded')));
    _expectTealIcon(badge, 'Icons.info_outline_rounded', 14,
        reason: '_SuggestionsOnlyBadge');
  });
}
