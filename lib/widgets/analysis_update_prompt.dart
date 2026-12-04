import 'package:flutter/material.dart';

import '../features/career_analysis/career_analysis_screen.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../theme/app_text_styles.dart';

/// Why the saved results were removed.
enum AnalysisUpdateReason {
  /// The CV was replaced in the profile.
  newCv,

  /// The career goal was changed in the profile.
  newCareerGoal,
}

/// Shown after the user replaces the CV or changes the career goal in the
/// profile, when saved results were removed because of it.
///
/// The analysis, matches and CV review belonged to the old CV or the old
/// career goal, so they are gone. After a new CV the profile sections read
/// from the CV are gone too; after a new career goal they are kept. The main
/// button opens AI Career Analysis (the user starts the analysis there). The
/// CV review is made again only from CV Improvement Assistant.
///
/// Returns true when the user went to AI Career Analysis, and false for
/// Later (also Back or a tap outside the dialog).
Future<bool> showAnalysisUpdatePrompt(
  BuildContext context, {
  AnalysisUpdateReason reason = AnalysisUpdateReason.newCv,
}) async {
  // One title for both cases; the message says what was removed and why.
  final message = switch (reason) {
    AnalysisUpdateReason.newCv =>
      'Results and profile sections from the old CV were removed. Run AI Career Analysis. It fills them from your new CV. Then use CV Improvement Assistant.',
    AnalysisUpdateReason.newCareerGoal =>
      'Results based on the old career goal were removed. Profile sections from your CV are kept. Run AI Career Analysis. Then use CV Improvement Assistant.',
  };

  final runNow = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        backgroundColor: AppColors.softBackground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.large),
        ),
        // At large text sizes on a small phone the message is taller than the
        // screen. It scrolls instead of being cut off.
        scrollable: true,
        icon: Icon(
          Icons.document_scanner_outlined,
          color: AppColors.tealText,
          size: 32,
        ),
        title: Text(
          'Results Removed',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.navyText,
            fontSize: AppFontSize.sectionTitle,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.secondaryText,
            fontSize: AppFontSize.body,
            height: 1.45,
          ),
        ),
        // On a small phone the two buttons do not fit on one row. They stack
        // centred, like the rest of the dialog, with the main button on top.
        actionsAlignment: MainAxisAlignment.center,
        actionsOverflowAlignment: OverflowBarAlignment.center,
        actionsOverflowDirection: VerticalDirection.up,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              'Later',
              style: TextStyle(
                color: AppColors.secondaryText,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              'Go to AI Career Analysis',
              style: TextStyle(
                color: AppColors.tealText,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      );
    },
  );

  if (runNow == true && context.mounted) {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CareerAnalysisScreen()),
    );
    return true;
  }
  return false;
}
