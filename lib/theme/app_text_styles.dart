import 'package:flutter/material.dart';

/// Font sizes of the Masra type scale.
///
/// Ten sizes, each the one the app already used most for its role. Half
/// sizes round down (13.5 to 13, 12.5 to 12), so no text gets wider.
///
/// Some texts keep their own sizes on purpose, for example the Soon badge
/// (9.5 and 11.5), the splash word-mark (34), Home's logo fallback "Masra"
/// (27), Profile's avatar letter (35), Home's "Continue" button (12.5),
/// Profile's "Replace" / "Upload CV" button (12) and two 18 sp titles
/// (Home's "Your Next Step" and Profile's edit sheet).
///
/// Plain numbers, so they also work inside `const` text styles.
class AppFontSize {
  /// Page titles: Home's greeting, Profile.
  static const double pageTitle = 29;

  /// The big title on a feature screen.
  static const double featureTitle = 26;

  /// Titles on hero cards.
  static const double heroTitle = 23;

  /// Section titles, sheet and dialog titles, and the screen header beside
  /// the back arrow.
  static const double sectionTitle = 20;

  /// Titles of section and result cards, and the primary button label.
  static const double cardTitle = 17;

  /// Titles of list cards, and the secondary button label.
  static const double listTitle = 16;

  /// Labels on a page, and the Cancel and Done bar above a picker.
  static const double label = 15;

  /// Paragraphs and the text inside a field.
  static const double bodyLarge = 14;

  /// List items, descriptions and text buttons.
  static const double body = 13;

  /// Captions, pills and chips. The smallest text size.
  static const double caption = 12;
}

/// Text styles of the Masra type scale: size, weight and line height.
///
/// The colour is set where the style is used, for example
/// `AppTextStyles.body.copyWith(color: AppColors.secondaryText)`.
class AppTextStyles {
  static const pageTitle = TextStyle(
    fontSize: AppFontSize.pageTitle,
    fontWeight: FontWeight.w800,
    height: 1.2,
  );

  static const featureTitle = TextStyle(
    fontSize: AppFontSize.featureTitle,
    fontWeight: FontWeight.w800,
    height: 1.2,
  );

  static const heroTitle = TextStyle(
    fontSize: AppFontSize.heroTitle,
    fontWeight: FontWeight.w800,
    height: 1.25,
  );

  static const sectionTitle = TextStyle(
    fontSize: AppFontSize.sectionTitle,
    fontWeight: FontWeight.w800,
    height: 1.3,
  );

  /// The title beside a back arrow.
  static const screenHeader = TextStyle(
    fontSize: AppFontSize.sectionTitle,
    fontWeight: FontWeight.w700,
    height: 1.3,
  );

  static const cardTitle = TextStyle(
    fontSize: AppFontSize.cardTitle,
    fontWeight: FontWeight.w800,
    height: 1.3,
  );

  static const listTitle = TextStyle(
    fontSize: AppFontSize.listTitle,
    fontWeight: FontWeight.w800,
    height: 1.3,
  );

  static const label = TextStyle(
    fontSize: AppFontSize.label,
    fontWeight: FontWeight.w700,
    height: 1.3,
  );

  static const bodyLarge = TextStyle(
    fontSize: AppFontSize.bodyLarge,
    fontWeight: FontWeight.w500,
    height: 1.4,
  );

  static const body = TextStyle(
    fontSize: AppFontSize.body,
    fontWeight: FontWeight.w500,
    height: 1.4,
  );

  static const caption = TextStyle(
    fontSize: AppFontSize.caption,
    height: 1.35,
  );

  /// The label inside a pill.
  static const pillLabel = TextStyle(
    fontSize: AppFontSize.caption,
    fontWeight: FontWeight.w700,
    height: 1.35,
  );
}
