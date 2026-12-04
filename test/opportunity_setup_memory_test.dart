import 'package:flutter_test/flutter_test.dart';
import 'package:masra/features/certifications/certification_setup_memory.dart';
import 'package:masra/features/opportunities/opportunity_setup_memory.dart';
import 'package:masra/services/opportunity_recommender.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Opportunity Radar remembers the choice per user on the device, with the
// Certification Recommender's rule and its own keys.

SavedOpportunityRun run({
  String? analysisKey = '1700000000.0',
  String? careerGoalId = 'data_analyst',
}) {
  return SavedOpportunityRun(
    goal: OpportunityGoal.closeGaps,
    limit: 5,
    analysisKey: analysisKey,
    careerGoalId: careerGoalId,
  );
}

void main() {
  const memory = OpportunitySetupMemory();
  const certifications = CertificationSetupMemory();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('keys start with opportunity_radar_ and end with the user id', () {
    expect(OpportunitySetupMemory.goalKey('u1'), 'opportunity_radar_goal_u1');
    expect(OpportunitySetupMemory.limitKey('u1'), 'opportunity_radar_limit_u1');
    expect(OpportunitySetupMemory.analysisKeyFor('u1'),
        'opportunity_radar_analysis_u1');
    expect(OpportunitySetupMemory.careerGoalKey('u1'),
        'opportunity_radar_career_goal_u1');
  });

  group('when the setup shows (the shared rule)', () {
    bool decide(SavedOpportunityRun? saved,
            {String? analysisKey = '1700000000.0',
            String? careerGoalId = 'data_analyst'}) =>
        OpportunitySetupMemory.shouldShowSetup(
          saved: saved,
          analysisKey: analysisKey,
          careerGoalId: careerGoalId,
        );

    test('the first time', () => expect(decide(null), isTrue));
    test('not when nothing changed', () => expect(decide(run()), isFalse));
    test('after a new analysis',
        () => expect(decide(run(), analysisKey: '1700000100.0'), isTrue));
    test('after the career goal changed',
        () => expect(decide(run(), careerGoalId: 'software_engineer'), isTrue));
    test('when anything is unknown', () {
      expect(decide(run(), analysisKey: null), isTrue);
      expect(decide(run(), careerGoalId: null), isTrue);
      expect(decide(run(analysisKey: null)), isTrue);
      expect(decide(run(careerGoalId: null)), isTrue);
    });
  });

  test('a saved run comes back, and nothing is saved at first', () async {
    expect(await memory.load('u1'), isNull);
    await memory.saveRun(
      'u1',
      goal: OpportunityGoal.strengthenSkills,
      limit: 10,
      analysisKey: '1700000000.0',
      careerGoalId: 'data_analyst',
    );
    final saved = await memory.load('u1');
    expect(saved!.goal, OpportunityGoal.strengthenSkills);
    expect(saved.analysisKey, '1700000000.0');
    expect(saved.careerGoalId, 'data_analyst');
    expect(await memory.load('u2'), isNull);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(OpportunitySetupMemory.goalKey('u1')),
        'strengthenSkills');
  });

  test('saving here leaves the Certification Recommender untouched, and the '
      'other way round', () async {
    await memory.saveRun(
      'u1',
      goal: OpportunityGoal.strengthenSkills,
      limit: null,
      analysisKey: '1700000000.0',
      careerGoalId: 'data_analyst',
    );
    expect(await certifications.load('u1'), isNull);

    await certifications.saveRun(
      'u1',
      goal: OpportunityGoal.closeGaps,
      limit: 5,
      analysisKey: '1700000999.0',
      careerGoalId: 'software_engineer',
    );
    final radar = await memory.load('u1');
    expect(radar!.goal, OpportunityGoal.strengthenSkills);
    expect(radar.analysisKey, '1700000000.0');
    expect(radar.careerGoalId, 'data_analyst');

    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys()) {
      expect(
        key.startsWith('opportunity_radar_') ||
            key.startsWith('cert_recommender_'),
        isTrue,
        reason: key,
      );
    }
  });

  test('bad stored values fall back to Close my skill gaps', () async {
    SharedPreferences.setMockInitialValues({
      OpportunitySetupMemory.goalKey('u1'): 'somethingElse',
      OpportunitySetupMemory.analysisKeyFor('u1'): '  ',
    });
    final saved = await memory.load('u1');
    expect(saved!.goal, OpportunityGoal.closeGaps);
    expect(saved.analysisKey, isNull);
    expect(saved.limit, CertificationSetupMemory.defaultLimit);
  });

  test('the analysis key is removed first, so a save that stops halfway '
      'shows the setup', () async {
    SharedPreferences.setMockInitialValues({
      OpportunitySetupMemory.goalKey('u1'): 'closeGaps',
      OpportunitySetupMemory.analysisKeyFor('u1'): '1700000000.0',
      OpportunitySetupMemory.careerGoalKey('u1'): 'data_analyst',
    });
    await memory.saveRun(
      'u1',
      goal: OpportunityGoal.closeGaps,
      limit: 5,
      analysisKey: null,
      careerGoalId: 'data_analyst',
    );
    final saved = await memory.load('u1');
    expect(saved!.analysisKey, isNull);
    expect(
      OpportunitySetupMemory.shouldShowSetup(
        saved: saved,
        analysisKey: '1700000000.0',
        careerGoalId: 'data_analyst',
      ),
      isTrue,
    );
  });

  group('"How many?"', () {
    test('is off', () {
      expect(OpportunitySetupMemory.asksHowMany, isFalse);
    });

    test('while it is off, "Your choice" is the option title and no limit '
        'is written', () async {
      expect(
        OpportunitySetupMemory.choicesSummary(OpportunityGoal.closeGaps, 5),
        'Close my skill gaps',
      );
      expect(
        OpportunitySetupMemory.choicesSummary(
            OpportunityGoal.strengthenSkills, null),
        'Strengthen my skills',
      );
      await memory.saveRun(
        'u1',
        goal: OpportunityGoal.closeGaps,
        limit: 10,
        analysisKey: '1700000000.0',
        careerGoalId: 'data_analyst',
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(OpportunitySetupMemory.limitKey('u1')), isFalse);
    });

    test('when it is on, the summary and the limit are the Certification '
        'Recommender\'s', () async {
      expect(
        OpportunitySetupMemory.choicesSummary(OpportunityGoal.closeGaps, 5,
            howMany: true),
        CertificationSetupMemory.choicesSummary(OpportunityGoal.closeGaps, 5),
      );
      await memory.saveRun(
        'u1',
        goal: OpportunityGoal.closeGaps,
        limit: null,
        analysisKey: '1700000000.0',
        careerGoalId: 'data_analyst',
        howMany: true,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(OpportunitySetupMemory.limitKey('u1')), 0);
      expect((await memory.load('u1'))!.limit, isNull);
    });
  });
}
