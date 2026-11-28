import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Masra shadows: one setting per role.
///
/// Each value is the one the app already used most for that role. They are
/// getters because [AppColors] changes with light and dark mode, so they
/// cannot be `const`. Dark mode keeps today's look: the shadows use the dark
/// theme's navy and teal.
class AppShadows {
  /// Content cards on the cream page.
  static List<BoxShadow> get card => [
        BoxShadow(
          color: AppColors.navy.withValues(alpha: 0.035),
          blurRadius: 14,
          offset: const Offset(0, 6),
        ),
      ];

  /// Navy hero cards, such as Home's Next Step and Explore Masra.
  static List<BoxShadow> get hero => [
        BoxShadow(
          color: AppColors.navy.withValues(alpha: 0.17),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ];

  /// The glow under the gradient primary button.
  static List<BoxShadow> get buttonGlow => [
        BoxShadow(
          color: AppColors.teal.withValues(alpha: 0.24),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
      ];

  /// The floating icon tile at the top of a feature screen.
  static List<BoxShadow> get iconTile => [
        BoxShadow(
          color: AppColors.teal.withValues(alpha: 0.08),
          blurRadius: 16,
          offset: const Offset(0, 7),
        ),
      ];

  /// The bottom navigation bar. The shadow falls upwards.
  static List<BoxShadow> get bottomBar => [
        BoxShadow(
          color: AppColors.navy.withValues(alpha: 0.055),
          blurRadius: 18,
          offset: const Offset(0, -5),
        ),
      ];

  /// Home's avatar.
  static List<BoxShadow> get avatar => [
        BoxShadow(
          color: AppColors.teal.withValues(alpha: 0.15),
          blurRadius: 12,
          offset: const Offset(0, 5),
        ),
      ];

  /// The glow around the current stage of Home's career journey.
  static List<BoxShadow> get journeyGlow => [
        BoxShadow(
          color: AppColors.gold.withValues(alpha: 0.16),
          blurRadius: 16,
          spreadRadius: 2,
        ),
      ];
}
