import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/services/career_analysis_pipeline.dart';
import 'package:masra/services/saved_results.dart';

import 'career_analysis_pipeline_test.dart'
    show FakeAi, cv, jobs, names, withLinks;

// The rules for the saved results: which CV and career goal an analysis
// belongs to, and what is kept when the career goal changes. The analysis
// under test is what the app's own pipeline returns, saved the way
// UserService.saveLatestAnalysis saves it.

final _cvTime = Timestamp(1764700000, 0);
final _olderCvTime = Timestamp(1764000000, 0);

/// The analysis fields that depend on the career goal. A goal change
/// removes all of them.
const _goalFields = [
  'strengths',
  'skillGaps',
  'targetSkills',
  'careerGoalId',
  'careerGoalName',
  'marketJobCount',
  'analysisSource',
  'marketBased',
  'analysisVersion',
  'gapMethod',
  'targetSkillStatus',
  'gapLinks',
];

/// A user document with this CV upload time and career goal.
Map<String, dynamic> _user({
  Object? cvUploadedAt,
  Object? goal = 'product_manager',
}) =>
    {
      'fullName': 'Sara Example',
      'careerGoalId': goal,
      'cv': {'fileName': 'cv.pdf', 'uploadedAt': cvUploadedAt ?? _cvTime},
    };

/// The saved analysis of the current CV for the goal "product_manager".
Future<Map<String, dynamic>> _savedAnalysis() async {
  final analysis = await CareerAnalysisPipeline(
    FakeAi(),
    settings: withLinks,
    names: names,
  ).run(
    cvText: cv,
    careerGoalId: 'product_manager',
    careerName: 'Product Manager',
    jobs: jobs,
  );

  return {
    ...analysis,
    'cvUploadedAt': _cvTime,
    'analyzedAt': Timestamp(1764700100, 0),
    'updatedAt': Timestamp(1764700100, 0),
  };
}

void main() {
  group('what a career goal change keeps', () {
    test('the saved analysis has every goal-based field to begin with',
        () async {
      final analysis = await _savedAnalysis();

      for (final field in _goalFields) {
        expect(analysis, contains(field), reason: field);
      }
      for (final field in SavedResults.keptOnGoalChange) {
        expect(analysis, contains(field), reason: field);
      }
    });

    test('only the CV data and its two dates are kept', () async {
      final analysis = await _savedAnalysis();
      final kept = SavedResults.keptAfterGoalChange(analysis);

      expect(kept.keys.toSet(), SavedResults.keptOnGoalChange.toSet());
      for (final field in _goalFields) {
        expect(kept, isNot(contains(field)), reason: field);
      }
      expect(kept, isNot(contains('updatedAt')));

      // The kept values are the saved ones, unchanged.
      for (final field in SavedResults.keptOnGoalChange) {
        expect(kept[field], analysis[field], reason: field);
      }
      expect(kept['currentSkills'], ['Figma', 'SQL']);
    });

    test('the keep-list is the five CV fields and the two dates', () {
      expect(SavedResults.cvProfileFields, [
        'currentSkills',
        'education',
        'certifications',
        'projects',
        'experience',
      ]);
      expect(SavedResults.keptOnGoalChange, [
        ...SavedResults.cvProfileFields,
        'cvUploadedAt',
        'analyzedAt',
      ]);
      for (final field in _goalFields) {
        expect(SavedResults.keptOnGoalChange, isNot(contains(field)));
      }
    });

    test('a field added to the analysis later is removed too', () async {
      final analysis = {
        ...await _savedAnalysis(),
        'aFieldAddedLater': 'depends on the goal',
      };

      expect(
        SavedResults.keptAfterGoalChange(analysis),
        isNot(contains('aFieldAddedLater')),
      );
    });

    test('a field the analysis does not have is not added', () {
      final kept = SavedResults.keptAfterGoalChange({
        'currentSkills': ['SQL'],
        'strengths': ['Talks to customers'],
      });

      expect(kept, {
        'currentSkills': ['SQL'],
      });
    });

    test('the analysis has a goal result before, and none after', () async {
      final analysis = await _savedAnalysis();
      expect(SavedResults.hasGoalResult(analysis), isTrue);

      final kept = SavedResults.keptAfterGoalChange(analysis);
      expect(SavedResults.hasGoalResult(kept), isFalse);

      // As it is stored: with the time of the write.
      expect(
        SavedResults.hasGoalResult({...kept, 'updatedAt': _cvTime}),
        isFalse,
      );
    });

    test('Profile still has its CV data, and no screen takes the kept '
        'analysis for a result', () async {
      final kept = SavedResults.keptAfterGoalChange(await _savedAnalysis());
      final userWithNewGoal = _user(goal: 'data_analyst');

      expect(SavedResults.belongsToCurrentCv(kept, userWithNewGoal), isTrue);
      expect(SavedResults.isValidAnalysis(kept, userWithNewGoal), isFalse);

      // Not even when the user goes back to the old goal.
      expect(SavedResults.isValidAnalysis(kept, _user()), isFalse);
    });
  });

  group('belongsToCurrentCv', () {
    test('true when both CV upload times are the same', () async {
      expect(
        SavedResults.belongsToCurrentCv(await _savedAnalysis(), _user()),
        isTrue,
      );
      expect(
        SavedResults.belongsToCurrentCv(
          {'cvUploadedAt': Timestamp(1764700000, 0)},
          _user(cvUploadedAt: Timestamp(1764700000, 0)),
        ),
        isTrue,
      );
    });

    test('false when the CV was replaced after the analysis', () async {
      expect(
        SavedResults.belongsToCurrentCv(
          {...await _savedAnalysis(), 'cvUploadedAt': _olderCvTime},
          _user(),
        ),
        isFalse,
      );
    });

    test('false when a side is missing, null or not a time', () {
      final analysis = <String, dynamic>{'cvUploadedAt': _cvTime};

      expect(SavedResults.belongsToCurrentCv(null, _user()), isFalse);
      expect(SavedResults.belongsToCurrentCv(analysis, null), isFalse);
      expect(SavedResults.belongsToCurrentCv({}, _user()), isFalse);
      expect(
        SavedResults.belongsToCurrentCv({'cvUploadedAt': null}, _user()),
        isFalse,
      );
      expect(
        SavedResults.belongsToCurrentCv(
          {'cvUploadedAt': _cvTime.toString()},
          _user(),
        ),
        isFalse,
      );
      // The user has no CV, or its upload time is not a time.
      expect(
        SavedResults.belongsToCurrentCv(analysis, {'careerGoalId': 'x'}),
        isFalse,
      );
      expect(
        SavedResults.belongsToCurrentCv(analysis, {
          'cv': {'fileName': 'cv.pdf'},
        }),
        isFalse,
      );
      expect(
        SavedResults.belongsToCurrentCv(analysis, {'cv': 'cv.pdf'}),
        isFalse,
      );
      expect(
        SavedResults.belongsToCurrentCv(analysis, {
          'cv': {'uploadedAt': _cvTime.toString()},
        }),
        isFalse,
      );
    });
  });

  group('isValidAnalysis', () {
    test('true for the current CV and the current goal', () async {
      expect(
        SavedResults.isValidAnalysis(await _savedAnalysis(), _user()),
        isTrue,
      );
    });

    test('false for another goal, another CV, or nothing saved', () async {
      final analysis = await _savedAnalysis();

      expect(
        SavedResults.isValidAnalysis(analysis, _user(goal: 'data_analyst')),
        isFalse,
      );
      expect(
        SavedResults.isValidAnalysis(
          analysis,
          _user(cvUploadedAt: Timestamp(1764800000, 0)),
        ),
        isFalse,
      );
      expect(SavedResults.isValidAnalysis(null, _user()), isFalse);
      expect(SavedResults.isValidAnalysis(analysis, null), isFalse);
    });
  });

  group('planGoalChange', () {
    test('no analysis and no review: nothing to do', () {
      final plan = SavedResults.planGoalChange(
        user: _user(),
        analysis: null,
        hasReview: false,
      );

      expect(plan.analysis, AnalysisChange.none);
      expect(plan.removeReview, isFalse);
      expect(plan.clearsResults, isFalse);
    });

    test('an analysis of an older CV is removed', () async {
      final plan = SavedResults.planGoalChange(
        user: _user(),
        analysis: {...await _savedAnalysis(), 'cvUploadedAt': _olderCvTime},
        hasReview: false,
      );

      expect(plan.analysis, AnalysisChange.remove);
      expect(plan.clearsResults, isTrue);
    });

    test('an analysis of the current CV keeps its CV data', () async {
      final plan = SavedResults.planGoalChange(
        user: _user(),
        analysis: await _savedAnalysis(),
        hasReview: true,
      );

      expect(plan.analysis, AnalysisChange.keepCvData);
      expect(plan.removeReview, isTrue);
      expect(plan.clearsResults, isTrue);
    });

    test('CV data only (the goal changed before): nothing to do', () async {
      final kept = {
        ...SavedResults.keptAfterGoalChange(await _savedAnalysis()),
        'updatedAt': _cvTime,
      };
      final plan = SavedResults.planGoalChange(
        user: _user(goal: 'data_analyst'),
        analysis: kept,
        hasReview: false,
      );

      expect(plan.analysis, AnalysisChange.none);
      expect(plan.clearsResults, isFalse);
    });

    test('a CV review alone is removed', () {
      final plan = SavedResults.planGoalChange(
        user: _user(),
        analysis: null,
        hasReview: true,
      );

      expect(plan.analysis, AnalysisChange.none);
      expect(plan.removeReview, isTrue);
      expect(plan.clearsResults, isTrue);
    });
  });

  // The writes the career goal transaction makes come from here: it applies
  // them one for one (checked in outdated_results_test.dart).
  group('goalChangeWrites', () {
    test('the goal already saved: nothing is written, nothing removed',
        () async {
      final analysis = await _savedAnalysis();

      for (final goal in ['product_manager', ' product_manager ']) {
        expect(
          SavedResults.goalChangeWrites(
            careerGoalId: goal,
            user: _user(),
            analysis: analysis,
            hasReview: true,
          ),
          isNull,
          reason: goal,
        );
      }
    });

    test('a new goal with an analysis of the current CV and a review: the '
        'CV data is kept, everything else is removed', () async {
      final analysis = await _savedAnalysis();
      final writes = SavedResults.goalChangeWrites(
        careerGoalId: 'data_analyst',
        user: _user(),
        analysis: analysis,
        hasReview: true,
      )!;

      // The analysis is cut down, not removed: Profile keeps its sections.
      expect(writes.removeAnalysis, isFalse);
      expect(writes.removeReview, isTrue);
      expect(writes.clearsResults, isTrue);

      final kept = writes.keptAnalysis!;
      expect(kept.keys.toSet(), SavedResults.keptOnGoalChange.toSet());
      for (final field in SavedResults.keptOnGoalChange) {
        expect(kept[field], analysis[field], reason: field);
      }
      for (final field in _goalFields) {
        expect(kept, isNot(contains(field)), reason: field);
      }
      expect(kept['currentSkills'], ['Figma', 'SQL']);
    });

    test('a new goal with an analysis of an older CV: the analysis is '
        'removed, nothing is kept', () async {
      final writes = SavedResults.goalChangeWrites(
        careerGoalId: 'data_analyst',
        user: _user(),
        analysis: {...await _savedAnalysis(), 'cvUploadedAt': _olderCvTime},
        hasReview: false,
      )!;

      expect(writes.keptAnalysis, isNull);
      expect(writes.removeAnalysis, isTrue);
      expect(writes.removeReview, isFalse);
      expect(writes.clearsResults, isTrue);
    });

    test('a new goal with nothing saved: only the goal is saved', () {
      for (final user in [_user(), _user(goal: null)]) {
        final writes = SavedResults.goalChangeWrites(
          careerGoalId: 'data_analyst',
          user: user,
          analysis: null,
          hasReview: false,
        );

        expect(writes, isNotNull);
        expect(writes!.keptAnalysis, isNull);
        expect(writes.removeAnalysis, isFalse);
        expect(writes.removeReview, isFalse);
        expect(writes.clearsResults, isFalse);
      }
    });

    test('a new goal when only the CV data is left: nothing is rewritten',
        () async {
      final cvDataOnly = {
        ...SavedResults.keptAfterGoalChange(await _savedAnalysis()),
        'updatedAt': _cvTime,
      };
      final writes = SavedResults.goalChangeWrites(
        careerGoalId: 'product_manager',
        user: _user(goal: 'data_analyst'),
        analysis: cvDataOnly,
        hasReview: false,
      )!;

      expect(writes.keptAnalysis, isNull);
      expect(writes.removeAnalysis, isFalse);
      expect(writes.clearsResults, isFalse);
    });

    test('a new goal with only a review: the review is removed', () {
      final writes = SavedResults.goalChangeWrites(
        careerGoalId: 'data_analyst',
        user: _user(),
        analysis: null,
        hasReview: true,
      )!;

      expect(writes.keptAnalysis, isNull);
      expect(writes.removeAnalysis, isFalse);
      expect(writes.removeReview, isTrue);
      expect(writes.clearsResults, isTrue);
    });

    test('the analysis is never both kept and removed', () async {
      final analysis = await _savedAnalysis();

      for (final saved in [
        null,
        analysis,
        {...analysis, 'cvUploadedAt': _olderCvTime},
        SavedResults.keptAfterGoalChange(analysis),
      ]) {
        for (final hasReview in [false, true]) {
          final writes = SavedResults.goalChangeWrites(
            careerGoalId: 'data_analyst',
            user: _user(),
            analysis: saved,
            hasReview: hasReview,
          )!;

          expect(
            writes.keptAnalysis != null && writes.removeAnalysis,
            isFalse,
          );
          expect(writes.removeReview, hasReview);
        }
      }
    });
  });

  group('cvReplaceWrites', () {
    test('removes the analysis and the review that exist, keeps nothing', () {
      for (final hasAnalysis in [false, true]) {
        for (final hasReview in [false, true]) {
          final writes = SavedResults.cvReplaceWrites(
            hasAnalysis: hasAnalysis,
            hasReview: hasReview,
          );
          final reason = 'analysis $hasAnalysis, review $hasReview';

          expect(writes.keptAnalysis, isNull, reason: reason);
          expect(writes.removeAnalysis, hasAnalysis, reason: reason);
          expect(writes.removeReview, hasReview, reason: reason);
          expect(writes.clearsResults, hasAnalysis || hasReview,
              reason: reason);
        }
      }
    });
  });

  // UserService.saveLatestAnalysis writes what this returns, or refuses
  // the save when it returns null.
  group('analysisToSave', () {
    test('the same CV and goal: saved with the analysed CV time', () async {
      final fresh = {...await _savedAnalysis()}
        ..remove('cvUploadedAt')
        ..remove('analyzedAt')
        ..remove('updatedAt');
      final user = _user();

      final saved = SavedResults.analysisToSave(
        fresh,
        user: user,
        analyzedCvUploadedAt: Timestamp(1764700000, 0),
      );

      expect(saved, isNotNull);
      expect(saved!['cvUploadedAt'], _cvTime);
      for (final entry in fresh.entries) {
        expect(saved[entry.key], entry.value, reason: entry.key);
      }
      expect(saved.keys.toSet(), {...fresh.keys, 'cvUploadedAt'});

      // Every screen then takes it for the current result.
      expect(SavedResults.isValidAnalysis(saved, user), isTrue);
    });

    test('the CV was replaced or the goal changed while it ran: not saved',
        () async {
      final fresh = await _savedAnalysis();

      expect(
        SavedResults.analysisToSave(
          fresh,
          user: _user(cvUploadedAt: Timestamp(1764800000, 0)),
          analyzedCvUploadedAt: _cvTime,
        ),
        isNull,
      );
      expect(
        SavedResults.analysisToSave(
          fresh,
          user: _user(goal: 'data_analyst'),
          analyzedCvUploadedAt: _cvTime,
        ),
        isNull,
      );
    });

    test('the analysed CV time is the one saved, not an older one in the '
        'analysis', () async {
      final saved = SavedResults.analysisToSave(
        {...await _savedAnalysis(), 'cvUploadedAt': _olderCvTime},
        user: _user(),
        analyzedCvUploadedAt: _cvTime,
      );

      expect(saved!['cvUploadedAt'], _cvTime);
    });

    test('the analysed CV time is not known: the current CV time is saved',
        () async {
      final fresh = await _savedAnalysis();

      expect(
        SavedResults.analysisToSave(
          fresh,
          user: _user(cvUploadedAt: Timestamp(1764800000, 0)),
          analyzedCvUploadedAt: null,
        )!['cvUploadedAt'],
        Timestamp(1764800000, 0),
      );

      // No CV time to use either.
      final noCvTime = SavedResults.analysisToSave(
        fresh,
        user: {
          'careerGoalId': 'product_manager',
          'cv': {'fileName': 'cv.pdf'},
        },
        analyzedCvUploadedAt: null,
      );
      expect(noCvTime, contains('cvUploadedAt'));
      expect(noCvTime!['cvUploadedAt'], isNull);

      // The goal is still checked.
      expect(
        SavedResults.analysisToSave(
          fresh,
          user: _user(goal: 'data_analyst'),
          analyzedCvUploadedAt: null,
        ),
        isNull,
      );
    });
  });

  group('isOutdatedSave', () {
    test('the CV was replaced while the analysis ran', () {
      expect(
        SavedResults.isOutdatedSave(
          user: _user(cvUploadedAt: Timestamp(1764800000, 0)),
          analysisGoalId: 'product_manager',
          analyzedCvUploadedAt: _cvTime,
        ),
        isTrue,
      );
    });

    test('the career goal was changed while the analysis ran', () {
      expect(
        SavedResults.isOutdatedSave(
          user: _user(goal: 'data_analyst'),
          analysisGoalId: 'product_manager',
          analyzedCvUploadedAt: _cvTime,
        ),
        isTrue,
      );
    });

    test('the same CV and the same goal', () {
      expect(
        SavedResults.isOutdatedSave(
          user: _user(),
          analysisGoalId: 'product_manager',
          analyzedCvUploadedAt: Timestamp(1764700000, 0),
        ),
        isFalse,
      );
    });

    test('the analysed CV time is not known: only the goal is checked', () {
      expect(
        SavedResults.isOutdatedSave(
          user: _user(cvUploadedAt: Timestamp(1764800000, 0)),
          analysisGoalId: 'product_manager',
          analyzedCvUploadedAt: null,
        ),
        isFalse,
      );
      expect(
        SavedResults.isOutdatedSave(
          user: _user(goal: 'data_analyst'),
          analysisGoalId: 'product_manager',
          analyzedCvUploadedAt: null,
        ),
        isTrue,
      );
    });
  });

  group('sameCareerGoal', () {
    test('ignores spaces around the ids', () {
      expect(
        SavedResults.sameCareerGoal(' product_manager ', 'product_manager'),
        isTrue,
      );
      expect(
        SavedResults.sameCareerGoal('product_manager', 'data_analyst'),
        isFalse,
      );
    });

    test('an empty or missing id is never the same', () {
      expect(SavedResults.sameCareerGoal('', ''), isFalse);
      expect(SavedResults.sameCareerGoal('  ', '  '), isFalse);
      expect(SavedResults.sameCareerGoal(null, null), isFalse);
      expect(SavedResults.sameCareerGoal(null, 'product_manager'), isFalse);
      expect(SavedResults.sameCareerGoal('product_manager', null), isFalse);
    });
  });

  test('every analysis field Profile shows is kept on a goal change', () {
    final source = File('lib/screens/profile_screen.dart').readAsStringSync();
    final keys = RegExp(r"_analysis(?:Strings|Maps)\('([^']+)'\)")
        .allMatches(source)
        .map((match) => match.group(1)!)
        .toSet();

    // Skills, Certifications, Projects and Experience
    expect(keys, hasLength(greaterThanOrEqualTo(4)));
    for (final key in keys) {
      expect(SavedResults.cvProfileFields, contains(key));
    }
  });
}
