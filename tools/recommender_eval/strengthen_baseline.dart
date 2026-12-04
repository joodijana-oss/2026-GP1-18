import 'dart:math';

import 'package:masra/models/opportunity.dart';
import 'package:masra/services/content_based_recommender.dart';
import 'package:masra/services/opportunity_index.dart';
import 'package:masra/services/opportunity_recommender.dart';

/// Baseline S0 for "Strengthen my skills" on Opportunity Radar, frozen for
/// the evaluation in evaluate_strengthen.dart. Never used by the app.
///
/// It is the Certification Recommender's method
/// (ContentBasedRecommender.recommendCertifications with
/// CertificationGoal.strengthenSkills) applied to opportunities:
///  - an open opportunity is listed when it has evidence for at least one
///    current skill ([OpportunityIndex.hitsFor] with
///    [FieldHits.hasEvidence], the opportunity ranking's own search);
///  - order: more current skills with evidence first, then listed for the
///    career goal, then the next level up (one level above the user's,
///    as [ContentBasedRecommender.preferredLevel] does for this choice;
///    an unknown level last), then dated events first, then title, then id.
///
/// Do not change it after the freeze (tools/recommender_eval/
/// strengthen_freeze.json holds its hash).
class StrengthenBaseline {
  const StrengthenBaseline();

  /// [analysis] holds `careerGoalId` and `currentSkills` (the skills to
  /// strengthen).
  List<StrengthenBaselineMatch> rank({
    required Map<String, dynamic> analysis,
    required List<Opportunity> opportunities,
    required DateTime now,
    String? experienceLevel,
  }) {
    final goalId = analysis['careerGoalId']?.toString().trim() ?? '';
    final skills = ContentBasedRecommender.currentSkillsOf(analysis);
    final index = OpportunityIndex.of(opportunities);
    final open = index.openOn(now);
    final hits = [for (final skill in skills) index.hitsFor(skill)];

    final user = OpportunityRecommender.userLevelOf(experienceLevel);
    final wanted =
        user == null ? null : min(user + 1, OpportunityRecommender.advancedLevel);

    final matches = <StrengthenBaselineMatch>[];
    for (var i = 0; i < index.size; i++) {
      if (!open[i]) continue;
      final matched = [
        for (var k = 0; k < skills.length; k++)
          if (hits[k][i]?.hasEvidence ?? false) skills[k],
      ];
      if (matched.isEmpty) continue;
      final opportunity = index.opportunityAt(i);
      matches.add(StrengthenBaselineMatch(
        opportunity: opportunity,
        matchedSkills: matched,
        goalRelated:
            goalId.isNotEmpty && opportunity.careerPathIds.contains(goalId),
        level: index.levelAt(i),
      ));
    }

    // As the Certification Recommender: an unknown level counts as 3, and
    // without a known user level the lower level comes first.
    int levelDistance(StrengthenBaselineMatch m) {
      final level = m.level ?? 3;
      return wanted == null ? level : (level - wanted).abs();
    }

    matches.sort((a, b) {
      final byCount = b.matchedSkills.length.compareTo(a.matchedSkills.length);
      if (byCount != 0) return byCount;
      final byGoal = (b.goalRelated ? 1 : 0).compareTo(a.goalRelated ? 1 : 0);
      if (byGoal != 0) return byGoal;
      final byLevel = levelDistance(a).compareTo(levelDistance(b));
      if (byLevel != 0) return byLevel;
      final byDated = (b.opportunity.hasDates ? 1 : 0)
          .compareTo(a.opportunity.hasDates ? 1 : 0);
      if (byDated != 0) return byDated;
      final byTitle = a.opportunity.title
          .toLowerCase()
          .compareTo(b.opportunity.title.toLowerCase());
      if (byTitle != 0) return byTitle;
      return a.opportunity.id.compareTo(b.opportunity.id);
    });
    return matches;
  }
}

/// One opportunity in the S0 list and the current skills it has evidence
/// for (in the order of the analysis).
class StrengthenBaselineMatch {
  final Opportunity opportunity;
  final List<String> matchedSkills;
  final bool goalRelated;

  /// 0, 1, 2 as in [OpportunityIndex.levelOf]; null when unknown.
  final int? level;

  const StrengthenBaselineMatch({
    required this.opportunity,
    required this.matchedSkills,
    required this.goalRelated,
    required this.level,
  });
}
