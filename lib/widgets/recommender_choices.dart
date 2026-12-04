import 'package:flutter/material.dart';

import '../features/certifications/certification_setup_memory.dart';
import '../services/content_based_recommender.dart';
import '../theme/app_button_metrics.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../theme/app_shadows.dart';
import '../theme/app_text_styles.dart';

// The two pieces the Certification Recommender and Opportunity Radar share,
// so their setup pages and results look the same: "What do you want?" (and
// "How many?") on the setup page, and the "Your choices" row above the
// results. Moved from certifications_screen.dart without changes to their
// look.

/// "What do you want?" and "How many?" on the setup page. The results show
/// them as one "Your choices" row instead ([YourChoicesRow]).
class RecommenderChoices extends StatelessWidget {
  const RecommenderChoices({
    super.key,
    required this.goal,
    required this.onGoal,
    required this.gapsSubtitle,
    required this.skillsSubtitle,
    this.limits,
    this.limit,
    this.onLimit,
  });

  /// The selected option.
  final CertificationGoal goal;
  final ValueChanged<CertificationGoal> onGoal;

  /// The small text under "Close my skill gaps" and "Strengthen my skills".
  final String gapsSubtitle;
  final String skillsSubtitle;

  /// The "How many?" tiles (Top 5 / Top 10 / All). Null: no "How many?".
  final List<int?>? limits;
  final int? limit;
  final ValueChanged<int?>? onLimit;

  @override
  Widget build(BuildContext context) {
    final limits = this.limits;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _choiceLabel('What do you want?'),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _goalOption(
                  goal: CertificationGoal.closeGaps,
                  icon: Icons.trending_up_rounded,
                  title: CertificationSetupMemory.goalTitle(
                    CertificationGoal.closeGaps,
                  ),
                  subtitle: gapsSubtitle,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _goalOption(
                  goal: CertificationGoal.strengthenSkills,
                  icon: Icons.bolt_rounded,
                  title: CertificationSetupMemory.goalTitle(
                    CertificationGoal.strengthenSkills,
                  ),
                  subtitle: skillsSubtitle,
                ),
              ),
            ],
          ),
        ),
        if (limits != null) ...[
          const SizedBox(height: 20),
          _choiceLabel('How many?'),
          const SizedBox(height: 10),
          // All three tiles take the height of the tallest, so they stay even
          // when large text makes a label wrap.
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < limits.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(child: _limitOption(limits[i])),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _choiceLabel(String text) {
    return Text(
      text,
      style: TextStyle(
        color: AppColors.navyText,
        fontSize: AppFontSize.label,
        fontWeight: FontWeight.w800,
      ),
    );
  }

  Widget _goalOption({
    required CertificationGoal goal,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final selected = this.goal == goal;
    // No label of its own: the texts inside give it, so screen readers say
    // the title once, then the small text.
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: () => onGoal(goal),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected ? AppColors.teal : AppColors.softBackground,
            borderRadius: BorderRadius.circular(AppRadii.row),
            border: Border.all(
              color: selected ? AppColors.teal : AppColors.lightGray,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                color: selected ? AppColors.onBrand : AppColors.tealText,
                size: 22,
              ),
              const SizedBox(height: 8),
              Text(
                title,
                style: TextStyle(
                  color: selected ? AppColors.onBrand : AppColors.navyText,
                  fontSize: AppFontSize.body,
                  fontWeight: FontWeight.w800,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(
                  color: selected
                      ? AppColors.onBrand.withValues(alpha: 0.85)
                      : AppColors.secondaryText,
                  fontSize: AppFontSize.caption,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _limitOption(int? limit) {
    final selected = this.limit == limit;
    final label = CertificationSetupMemory.limitLabel(limit);
    // The text inside gives the label, so it is said once.
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: () => onLimit?.call(limit),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          // A minimum height instead of a fixed one, so large text does not
          // spill out of the tile.
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.navy : AppColors.softBackground,
            borderRadius: BorderRadius.circular(AppRadii.field),
            border: Border.all(
              color: selected ? AppColors.navy : AppColors.lightGray,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: selected ? AppColors.onBrand : AppColors.navyText,
              fontSize: AppFontSize.bodyLarge,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

/// "Your choices" above the results: what the list was made with, and a
/// "Change" button that opens the setup page again.
///
/// On a small phone or with large text there is not enough room for the
/// choices beside the button, so the button moves under them.
class YourChoicesRow extends StatelessWidget {
  const YourChoicesRow({
    super.key,
    required this.summary,
    required this.onChange,
    this.label = twoChoicesLabel,
  });

  /// The label above [summary]: one choice (Opportunity Radar while "How
  /// many?" is off) or two.
  static const String oneChoiceLabel = 'Your choice';
  static const String twoChoicesLabel = 'Your choices';

  /// For example "Close my skill gaps · Top 5".
  final String summary;
  final VoidCallback onChange;

  /// [oneChoiceLabel] or [twoChoicesLabel].
  final String label;

  static const TextStyle _changeLabelStyle = TextStyle(
    fontSize: 13.5,
    fontWeight: FontWeight.w800,
  );

  @override
  Widget build(BuildContext context) {
    const tileSize = 43.0;
    const iconGap = 13.0;
    const buttonGap = 12.0;

    final icon = _iconTile(
      Icons.tune_rounded,
      size: tileSize,
      radius: AppRadii.small,
      iconSize: 22,
    );

    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: AppColors.secondaryText,
            fontSize: AppFontSize.caption,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        // No line limit, so "Top 5", "Top 10" or "All" is never cut off.
        Text(
          summary,
          style: TextStyle(
            color: AppColors.navyText,
            fontSize: AppFontSize.bodyLarge,
            fontWeight: FontWeight.w800,
            height: 1.3,
          ),
        ),
      ],
    );

    final changeButton = OutlinedButton(
      onPressed: onChange,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.tealText,
        side: BorderSide(color: AppColors.tealText, width: AppButtonMetrics.smallBorderWidth),
        // A minimum height instead of a fixed one, so large text does not
        // clip.
        minimumSize: const Size(0, AppButtonMetrics.smallHeight),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
        ),
      ),
      // The style is on the text (not the button) so it keeps the app font.
      child: const Text('Change', style: _changeLabelStyle),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: _cardDecoration(radius: AppRadii.card),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Room left for the texts when the button sits beside them. They
          // need about 120 dp at normal text size to show the choices on
          // two lines, and more as the text gets larger.
          final textRoom = constraints.maxWidth -
              tileSize -
              iconGap -
              buttonGap -
              _changeButtonWidth(context);
          final textScale =
              MediaQuery.textScalerOf(context).scale(AppFontSize.bodyLarge) / AppFontSize.bodyLarge;

          if (textRoom >= 120 * textScale) {
            return Row(
              children: [
                icon,
                const SizedBox(width: iconGap),
                Expanded(child: texts),
                const SizedBox(width: buttonGap),
                changeButton,
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  icon,
                  const SizedBox(width: iconGap),
                  Expanded(child: texts),
                ],
              ),
              const SizedBox(height: 12),
              // Lined up with the texts above.
              Padding(
                padding: const EdgeInsets.only(left: tileSize + iconGap),
                child: changeButton,
              ),
            ],
          );
        },
      ),
    );
  }

  /// How wide the "Change" button is at the phone's text size: the label
  /// plus the button's padding on both sides.
  double _changeButtonWidth(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: 'Change',
        style: DefaultTextStyle.of(context).style.merge(_changeLabelStyle),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width + 2 * 16;
    painter.dispose();
    return width;
  }
}

// The same card and icon tile as the two screens.
BoxDecoration _cardDecoration({required double radius}) {
  return BoxDecoration(
    color: AppColors.softBackground,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: AppColors.lightGray),
    boxShadow: AppShadows.card,
  );
}

Widget _iconTile(
  IconData icon, {
  required double size,
  required double radius,
  double iconSize = 23,
}) {
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: AppColors.lightTeal,
      borderRadius: BorderRadius.circular(radius),
    ),
    child: Icon(icon, color: AppColors.tealText, size: iconSize),
  );
}
