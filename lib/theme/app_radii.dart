/// Masra corner radii.
///
/// Eleven values, each the one the app already used most for its roles.
/// Values that were 1 or 2 dp away snap to the nearest one (for example 27
/// to 28). A value exactly halfway between two follows a fixed choice (for
/// example 15 to 14 and 26 to 28), except 13: it goes to 12 on 42 dp icon
/// tiles and to 14 on 43 dp icon tiles.
class AppRadii {
  /// Progress bars and sheet handles.
  static const double bar = 4;

  /// The Soon badge.
  static const double badge = 8;

  /// Small icon tiles, small buttons, and links and boxes inside a card.
  static const double small = 12;

  /// Text fields and icon tiles.
  static const double field = 14;

  /// Gold and on-navy buttons, Home's avatar and segmented controls.
  static const double medium = 16;

  /// Rows and empty states inside a card, secondary buttons and snackbars.
  static const double row = 18;

  /// Standard cards, primary buttons, pills and chips.
  static const double card = 20;

  /// Large cards (Home's recommendations), dialogs, most bottom sheets and
  /// Profile's avatar.
  static const double large = 24;

  /// Hero cards, the section cards of Profile and Home, and the menu sheet
  /// that opens from Profile's avatar.
  static const double extraLarge = 28;

  /// The curved header of the sign-in screens.
  static const double headerCurve = 38;

  /// The curved bottom of Profile's header.
  static const double profileHeader = 42;
}
