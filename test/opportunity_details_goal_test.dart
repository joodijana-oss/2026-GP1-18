import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/features/opportunities/opportunity_details_screen.dart';
import 'package:masra/features/opportunities/opportunity_labels.dart';
import 'package:masra/models/opportunity.dart';
import 'package:masra/services/opportunity_recommender.dart';

// Opportunity Details names the skills the way the user chose on
// Opportunity Radar: the chosen ones first, then the career goal, then the
// other list.

const _opportunity = Opportunity(
  id: 'python_sql',
  source: 'coursera',
  provider: 'Example University',
  type: 'Course',
  title: 'Python and SQL for Analysts',
  description: 'Description',
  objectives: [],
  requirements: [],
  field: 'Data',
  location: 'Online',
  isFree: true,
  price: '',
  duration: '',
  url: 'https://example.com',
  skills: ['Python', 'SQL', 'Statistics'],
  careerPathIds: ['data_analyst'],
  startDate: null,
  endDate: null,
  registrationDeadline: null,
);

/// With Strengthen my skills the match's gapSkills are the current skills
/// it works on and its currentSkills the gaps it also covers.
OpportunityMatch _match({required bool strengthen}) => OpportunityMatch(
      opportunity: _opportunity,
      gapSkills: strengthen ? const ['Python'] : const ['SQL'],
      currentSkills: strengthen ? const ['SQL'] : const ['Python'],
      goalRelated: true,
      score: 0.5,
    );

Future<void> _open(WidgetTester tester, OpportunityDetailsScreen screen) async {
  tester.view.physicalSize = const Size(411, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 1000));
}

/// The reason lines of the "Why It Is Recommended" card, top to bottom.
List<String> _reasons(WidgetTester tester) {
  const starts = [
    OpportunityLabels.coversGapsLabel,
    'Related to your',
    'Builds on',
    'Matches your',
  ];
  return [
    for (final text in tester.widgetList<Text>(find.byType(Text)))
      if (text.data == null)
        if (text.textSpan!.toPlainText() case final line
            when starts.any(line.startsWith))
          line,
  ];
}

/// True when the skill chip shows the check mark of a highlighted skill.
bool _highlighted(WidgetTester tester, String skill) {
  final chip = find.ancestor(of: find.text(skill), matching: find.byType(Row));
  return find
      .descendant(of: chip.first, matching: find.byIcon(Icons.check_rounded))
      .evaluate()
      .isNotEmpty;
}

void main() {
  testWidgets('without a choice the lines are today\'s, with the neutral '
      'current-skills label', (tester) async {
    await _open(
      tester,
      OpportunityDetailsScreen(
        match: _match(strengthen: false),
        careerGoalName: 'Data Analyst',
      ),
    );

    expect(_reasons(tester), [
      'Covers your skill gaps: SQL.',
      'Related to your career goal: Data Analyst.',
      '${OpportunityLabels.buildsOnLabel}Python.',
    ]);
    expect(find.textContaining('Builds on: '), findsNothing);
  });

  testWidgets('Strengthen my skills: the current skills come first, and the '
      'gaps it also covers are called gaps', (tester) async {
    await _open(
      tester,
      OpportunityDetailsScreen(
        match: _match(strengthen: true),
        careerGoalName: 'Data Analyst',
        goal: OpportunityGoal.strengthenSkills,
      ),
    );

    expect(_reasons(tester), [
      '${OpportunityLabels.buildsOnLabel}Python.',
      'Related to your career goal: Data Analyst.',
      'Covers your skill gaps: SQL.',
    ]);
  });

  testWidgets('the Skills card highlights the chosen skills and says so', (
    tester,
  ) async {
    await _open(
      tester,
      OpportunityDetailsScreen(
        match: _match(strengthen: false),
        careerGoalName: 'Data Analyst',
        goal: OpportunityGoal.closeGaps,
      ),
    );
    expect(find.text('Highlighted skills cover your gaps'), findsOneWidget);
    expect(_highlighted(tester, 'SQL'), isTrue);
    expect(_highlighted(tester, 'Python'), isFalse);

    await _open(
      tester,
      OpportunityDetailsScreen(
        key: UniqueKey(),
        match: _match(strengthen: true),
        careerGoalName: 'Data Analyst',
        goal: OpportunityGoal.strengthenSkills,
      ),
    );
    expect(find.text(OpportunityLabels.strengthenSkillsNote), findsOneWidget);
    expect(find.text('Highlighted skills cover your gaps'), findsNothing);
    expect(_highlighted(tester, 'Python'), isTrue);
    expect(_highlighted(tester, 'SQL'), isFalse);
    expect(_highlighted(tester, 'Statistics'), isFalse);
  });
}
