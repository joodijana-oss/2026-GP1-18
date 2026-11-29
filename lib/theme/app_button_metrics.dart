import 'package:flutter/material.dart';

import 'app_radii.dart';
import 'app_text_styles.dart';

/// Sizes of Masra's buttons. Colours stay at the call site.
///
/// Heights are what the button draws. Every button keeps a touch area of
/// at least [minTapTarget] in both directions.
class AppButtonMetrics {
  /// The smallest touch area of any button, in both directions.
  static const double minTapTarget = 48;

  /// The label weight of the primary, secondary and gold buttons, most text
  /// buttons and Done above a picker. Cancel above a picker (w600), and
  /// Profile's "Replace" and the Certification Recommender's "Change" (both
  /// w800) keep their own weight.
  static const FontWeight labelWeight = FontWeight.w700;

  // Primary: navy to teal gradient with AppShadows.buttonGlow.

  /// A minimum, so the button grows with large text.
  static const double primaryMinHeight = 60;

  /// The fixed height most primary buttons still use. AI Career Analysis's
  /// two buttons use [primaryMinHeight] instead and grow with large text.
  static const double primaryHeight = primaryMinHeight;
  static const double primaryRadius = AppRadii.card;
  static const double primaryLabelSize = AppFontSize.cardTitle;

  // Primary in a bottom sheet (Profile's Save).

  static const double sheetPrimaryHeight = 52;
  static const double sheetPrimaryLabelSize = AppFontSize.listTitle;

  // Secondary: outlined, navy border at 20 %.

  static const double secondaryHeight = 55;
  static const double sheetSecondaryHeight = 52;
  static const double secondaryRadius = AppRadii.row;
  static const double secondaryLabelSize = AppFontSize.listTitle;

  // Small outlined. The Certification Recommender's "Change" button uses
  // the height (40 dp drawn inside a 48 dp touch area) and the border
  // width, and keeps its own corner radius and label size. Profile's
  // "Replace" button uses only the corner radius.

  static const double smallHeight = 40;
  static const double smallRadius = AppRadii.small;
  static const double smallLabelSize = AppFontSize.bodyLarge;
  static const double smallBorderWidth = 1.5;

  // Gold, on a navy card ("View All Features").

  static const EdgeInsets goldPadding = EdgeInsets.symmetric(
    horizontal: 19,
    vertical: 13,
  );
  static const double goldRadius = AppRadii.medium;
  static const double goldLabelSize = AppFontSize.body;

  // Text buttons and links.

  static const double textLabelSize = AppFontSize.body;

  /// Cancel and Done above a picker.
  static const double pickerLabelSize = AppFontSize.label;
}
