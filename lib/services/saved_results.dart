import 'package:cloud_firestore/cloud_firestore.dart';

/// What happens to users/{uid}/analysis/latest when the career goal changes.
enum AnalysisChange {
  /// Nothing to change: no analysis, or only the data read from the CV.
  none,

  /// Keep the data read from the CV and remove the goal-based result.
  keepCvData,

  /// Remove the whole analysis (it was made from an older CV).
  remove,
}

/// What a career goal change does to the saved results.
class GoalChangePlan {
  const GoalChangePlan({required this.analysis, required this.removeReview});

  final AnalysisChange analysis;

  /// The CV review (users/{uid}/cvImprovement/latest) is removed.
  final bool removeReview;

  /// True when something the user could see is removed.
  bool get clearsResults => analysis != AnalysisChange.none || removeReview;
}

/// The writes a CV replace or a career goal change makes to the saved
/// results. Worked out from what the save read, before anything is written.
class ResultWrites {
  const ResultWrites({
    this.keptAnalysis,
    this.removeAnalysis = false,
    this.removeReview = false,
  });

  /// Written in place of users/{uid}/analysis/latest: only the data read
  /// from the CV. Null = the analysis is not rewritten.
  final Map<String, dynamic>? keptAnalysis;

  /// users/{uid}/analysis/latest is removed.
  final bool removeAnalysis;

  /// The CV review (users/{uid}/cvImprovement/latest) is removed.
  final bool removeReview;

  /// True when something the user could see is removed.
  bool get clearsResults =>
      keptAnalysis != null || removeAnalysis || removeReview;
}

/// The rules for the saved results (the AI Career Analysis and the CV
/// review): which CV and career goal they belong to, and what stays when
/// the career goal changes. No Firestore calls, so the rules can be tested.
abstract final class SavedResults {
  /// The analysis fields read from the CV. Profile shows them.
  static const List<String> cvProfileFields = [
    'currentSkills',
    'education',
    'certifications',
    'projects',
    'experience',
  ];

  /// The only analysis fields kept when the career goal changes. Every
  /// other field depends on the goal and is removed, also one added later.
  static const List<String> keptOnGoalChange = [
    ...cvProfileFields,
    'cvUploadedAt',
    'analyzedAt',
  ];

  /// True when both career goal ids are filled and equal.
  static bool sameCareerGoal(dynamic current, dynamic saved) {
    final a = current?.toString().trim() ?? '';
    final b = saved?.toString().trim() ?? '';
    return a.isNotEmpty && a == b;
  }

  /// True when the analysis was made from the CV the user has now.
  static bool belongsToCurrentCv(
    Map<String, dynamic>? analysis,
    Map<String, dynamic>? user,
  ) {
    if (analysis == null || user == null) return false;

    final cvData = user['cv'];
    if (cvData is! Map) return false;

    final currentCvUploadedAt = cvData['uploadedAt'];
    final analyzedCvUploadedAt = analysis['cvUploadedAt'];

    return currentCvUploadedAt is Timestamp &&
        analyzedCvUploadedAt is Timestamp &&
        currentCvUploadedAt == analyzedCvUploadedAt;
  }

  /// True when the analysis belongs to the current CV and career goal.
  static bool isValidAnalysis(
    Map<String, dynamic>? analysis,
    Map<String, dynamic>? user,
  ) {
    if (!belongsToCurrentCv(analysis, user)) return false;

    // The analysis was made for one career goal. If the user changed the
    // goal in the profile, this saved analysis belongs to the old goal.
    return sameCareerGoal(user!['careerGoalId'], analysis!['careerGoalId']);
  }

  /// True when the analysis has any field that depends on the career goal.
  static bool hasGoalResult(Map<String, dynamic> analysis) {
    return analysis.keys.any(
      (key) => key != 'updatedAt' && !keptOnGoalChange.contains(key),
    );
  }

  /// The analysis without everything that depends on the career goal.
  static Map<String, dynamic> keptAfterGoalChange(
    Map<String, dynamic> analysis,
  ) {
    return {
      for (final key in keptOnGoalChange)
        if (analysis.containsKey(key)) key: analysis[key],
    };
  }

  /// What to do with the saved results when the career goal really changes.
  /// [analysis] is null when there is no analysis; [hasReview] says whether
  /// a CV review is saved.
  static GoalChangePlan planGoalChange({
    required Map<String, dynamic>? user,
    required Map<String, dynamic>? analysis,
    required bool hasReview,
  }) {
    var change = AnalysisChange.none;

    if (analysis != null) {
      if (!belongsToCurrentCv(analysis, user)) {
        change = AnalysisChange.remove;
      } else if (hasGoalResult(analysis)) {
        change = AnalysisChange.keepCvData;
      }
    }

    return GoalChangePlan(analysis: change, removeReview: hasReview);
  }

  /// The writes for a change to [careerGoalId]. Null when it is the goal
  /// already saved: then nothing is written and nothing is removed.
  static ResultWrites? goalChangeWrites({
    required String careerGoalId,
    required Map<String, dynamic>? user,
    required Map<String, dynamic>? analysis,
    required bool hasReview,
  }) {
    if (sameCareerGoal(user?['careerGoalId'], careerGoalId)) return null;

    final plan = planGoalChange(
      user: user,
      analysis: analysis,
      hasReview: hasReview,
    );

    return ResultWrites(
      keptAnalysis: plan.analysis == AnalysisChange.keepCvData
          ? keptAfterGoalChange(analysis!)
          : null,
      removeAnalysis: plan.analysis == AnalysisChange.remove,
      removeReview: plan.removeReview,
    );
  }

  /// The writes for a CV replace: every saved result was made from the old
  /// CV, so the analysis (with the profile data read from that CV) and the
  /// CV review are removed, when they exist.
  static ResultWrites cvReplaceWrites({
    required bool hasAnalysis,
    required bool hasReview,
  }) {
    return ResultWrites(removeAnalysis: hasAnalysis, removeReview: hasReview);
  }

  /// True when an analysis that has just finished must not be saved: the
  /// user replaced the CV or changed the career goal while it was running.
  /// [analyzedCvUploadedAt] is the upload time of the CV that was analysed;
  /// when it is not known, only the career goal is checked.
  static bool isOutdatedSave({
    required Map<String, dynamic>? user,
    required dynamic analysisGoalId,
    required Object? analyzedCvUploadedAt,
  }) {
    if (analyzedCvUploadedAt != null) {
      final cvData = user?['cv'];
      final currentCvUploadedAt = cvData is Map ? cvData['uploadedAt'] : null;
      if (currentCvUploadedAt != analyzedCvUploadedAt) return true;
    }

    return !sameCareerGoal(user?['careerGoalId'], analysisGoalId);
  }

  /// The analysis as it is saved, with the upload time of the CV it was
  /// made from. Null when it must not be saved ([isOutdatedSave]). When
  /// [analyzedCvUploadedAt] is not known, the current CV's time is used.
  static Map<String, dynamic>? analysisToSave(
    Map<String, dynamic> analysis, {
    required Map<String, dynamic>? user,
    required Object? analyzedCvUploadedAt,
  }) {
    if (isOutdatedSave(
      user: user,
      analysisGoalId: analysis['careerGoalId'],
      analyzedCvUploadedAt: analyzedCvUploadedAt,
    )) {
      return null;
    }

    final cvData = user?['cv'];
    final currentCvUploadedAt =
        cvData is Map && cvData['uploadedAt'] is Timestamp
            ? cvData['uploadedAt'] as Timestamp
            : null;

    return {
      ...analysis,
      'cvUploadedAt': analyzedCvUploadedAt ?? currentCvUploadedAt,
    };
  }
}
