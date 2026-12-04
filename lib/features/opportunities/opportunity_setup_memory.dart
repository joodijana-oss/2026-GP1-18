import 'package:shared_preferences/shared_preferences.dart';

import '../../services/opportunity_recommender.dart';
import '../certifications/certification_setup_memory.dart';

/// The choice a user last ran Opportunity Radar with, and the analysis and
/// career goal it was for.
class SavedOpportunityRun {
  /// Close my skill gaps or Strengthen my skills.
  final OpportunityGoal goal;

  /// 5, 10, or null for All. Only used while
  /// [OpportunitySetupMemory.asksHowMany] is on.
  final int? limit;

  /// Which analysis the choice was run for. Null when it was not known.
  final String? analysisKey;

  /// The career goal the choice was run for. Null when it was not known.
  final String? careerGoalId;

  const SavedOpportunityRun({
    required this.goal,
    required this.limit,
    this.analysisKey,
    this.careerGoalId,
  });
}

/// Remembers the Opportunity Radar choice on this device, separately for
/// each signed-in user, with the same rule as the Certification
/// Recommender ([CertificationSetupMemory]): the setup page shows the first
/// time, after a new analysis, or when the career goal changed; otherwise
/// the results open straight away with the choice saved here.
///
/// The keys are separate from the Certification Recommender's, so a choice
/// made in one feature never changes the other. Nothing is saved in
/// Firestore.
class OpportunitySetupMemory {
  const OpportunitySetupMemory();

  /// "How many?" (Top 5 / Top 10 / All) on the setup page. Off: programs
  /// have deadlines, so a Top-N cut could hide one that closes soon, and
  /// the results already have the Type and Source filters. Turn it on here.
  static const bool asksHowMany = false;

  // Keys end with the user id so two accounts on one phone never share them.
  static String goalKey(String uid) => 'opportunity_radar_goal_$uid';

  /// 0 means All. Written only while "How many?" is on.
  static String limitKey(String uid) => 'opportunity_radar_limit_$uid';
  static String analysisKeyFor(String uid) => 'opportunity_radar_analysis_$uid';
  static String careerGoalKey(String uid) =>
      'opportunity_radar_career_goal_$uid';

  /// True when the setup page should show instead of the results. The
  /// Certification Recommender's rule, so both features behave the same.
  static bool shouldShowSetup({
    required SavedOpportunityRun? saved,
    required String? analysisKey,
    required String? careerGoalId,
  }) {
    return CertificationSetupMemory.shouldShowSetup(
      saved: saved == null
          ? null
          : SavedCertificationRun(
              goal: saved.goal,
              limit: saved.limit,
              analysisKey: saved.analysisKey,
              careerGoalId: saved.careerGoalId,
            ),
      analysisKey: analysisKey,
      careerGoalId: careerGoalId,
    );
  }

  /// What "Your choices" shows: the option title, plus "· Top 5" (as in the
  /// Certification Recommender) when [howMany] is on.
  static String choicesSummary(
    OpportunityGoal goal,
    int? limit, {
    bool howMany = asksHowMany,
  }) {
    return howMany
        ? CertificationSetupMemory.choicesSummary(goal, limit)
        : CertificationSetupMemory.goalTitle(goal);
  }

  // ---------------------------------------------------------
  // LOAD AND SAVE (the same steps as CertificationSetupMemory)
  // ---------------------------------------------------------

  /// Null when nothing was saved for this user on this device.
  Future<SavedOpportunityRun?> load(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final goalName = prefs.getString(goalKey(uid));
      if (goalName == null) return null;

      final goal = OpportunityGoal.values.firstWhere(
        (g) => g.name == goalName,
        orElse: () => OpportunityGoal.closeGaps,
      );

      // 0 means All; a missing or unknown value falls back to Top 5.
      const limits = CertificationSetupMemory.limits;
      const defaultLimit = CertificationSetupMemory.defaultLimit;
      final stored = prefs.getInt(limitKey(uid));
      int? limit;
      if (stored == null) {
        limit = defaultLimit;
      } else if (stored == 0) {
        limit = null;
      } else {
        limit = limits.contains(stored) ? stored : defaultLimit;
      }

      return SavedOpportunityRun(
        goal: goal,
        limit: limit,
        analysisKey: _cleanString(prefs.getString(analysisKeyFor(uid))),
        careerGoalId: _cleanString(prefs.getString(careerGoalKey(uid))),
      );
    } catch (_) {
      // Nothing readable: behave as the first time.
      return null;
    }
  }

  /// Saves the choice and the analysis and career goal it was run for.
  /// [limit] is saved only when [howMany] is on.
  ///
  /// The analysis key is removed first and written last, so a save that
  /// stops halfway can only make the setup show next time, never open the
  /// results with an old choice.
  Future<void> saveRun(
    String uid, {
    required OpportunityGoal goal,
    required int? limit,
    required String? analysisKey,
    required String? careerGoalId,
    bool howMany = asksHowMany,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(analysisKeyFor(uid));
      await prefs.setString(goalKey(uid), goal.name);
      if (howMany) await prefs.setInt(limitKey(uid), limit ?? 0);
      if (careerGoalId == null) {
        await prefs.remove(careerGoalKey(uid));
      } else {
        await prefs.setString(careerGoalKey(uid), careerGoalId);
      }
      if (analysisKey != null) {
        await prefs.setString(analysisKeyFor(uid), analysisKey);
      }
    } catch (_) {
      // Only a convenience: the choice still works for this visit.
    }
  }

  static String? _cleanString(String? value) {
    final text = value?.trim() ?? '';
    return text.isEmpty ? null : text;
  }
}
