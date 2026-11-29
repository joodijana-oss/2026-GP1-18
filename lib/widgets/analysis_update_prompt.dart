import 'package:flutter/material.dart';

import '../features/career_analysis/career_analysis_screen.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../theme/app_text_styles.dart';

/// Shown after the user replaces the CV in the profile.
///
/// The saved analysis, matches and CV review belong to the old CV. The main
/// button opens AI Career Analysis (the user starts the analysis there). The
/// CV review is made again only from CV Improvement Assistant.
Future<void> showAnalysisUpdatePrompt(BuildContext context) async {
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
          'Update Your Results',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.navyText,
            fontSize: AppFontSize.sectionTitle,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Text(
          'Your new CV is saved. Your results were based on your old CV, so run AI Career Analysis again. Then start a new review in CV Improvement Assistant.',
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
  }
}
