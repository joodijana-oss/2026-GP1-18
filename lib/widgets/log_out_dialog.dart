import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../theme/app_text_styles.dart';

// Same red as the Log Out tile in Profile.
const Color _logoutRed = Color(0xFFD64545);

/// Asks "Are you sure you want to log out?" with Cancel and Confirm, and
/// returns true only for Confirm. Used by Log Out in Profile and by the
/// back arrow on the first step of Profile Setup, which also logs out.
Future<bool> confirmLogOut(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        backgroundColor: AppColors.softBackground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.large),
        ),
        title: Text(
          'Log Out',
          style: TextStyle(
            color: AppColors.navyText,
            fontSize: AppFontSize.sectionTitle,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Text(
          'Are you sure you want to log out?',
          style: TextStyle(
            color: AppColors.secondaryText,
            fontSize: AppFontSize.body,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: AppColors.secondaryText,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              'Confirm',
              style: TextStyle(
                color: _logoutRed,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      );
    },
  );

  return confirmed == true;
}
