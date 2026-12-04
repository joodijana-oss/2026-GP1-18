import 'package:flutter/material.dart';

import '../../models/opportunity.dart';
import '../../theme/app_colors.dart';

/// Small helpers shared by the Opportunity Radar screens.
class OpportunityLabels {
  OpportunityLabels._();

  /// True only once a check on held-out labels shows that "Strengthen my
  /// skills" returns opportunities that build on a skill the user has (not
  /// only ones that teach it again). Until then the neutral wording below
  /// shows. Not proven yet: the check needs graded "builds on" labels.
  static const bool buildsOnProven = false;

  /// Reason line for the user's skill gaps, on the cards and the details
  /// page.
  static const String coversGapsLabel = 'Covers your skill gaps: ';

  /// Reason line for the user's current skills, on the cards and the
  /// details page.
  static String get buildsOnLabel =>
      buildsOnProven ? 'Builds on your skills: ' : 'Related to your skills: ';

  /// Results subtitle for "Strengthen my skills".
  static String get strengthenSubtitle => buildsOnProven
      ? 'Opportunities that build on the skills you already have.'
      : 'Opportunities related to the skills you already have.';

  /// The note on the details page's Skills card for "Strengthen my skills".
  static String get strengthenSkillsNote => buildsOnProven
      ? 'Highlighted skills build on what you know'
      : 'Highlighted skills match what you know';

  /// Empty results for "Close my skill gaps" when "Strengthen my skills"
  /// has some.
  static String get strengthenInsteadText => buildsOnProven
      ? 'We keep adding new ones. For now, tap Change and choose Strengthen my skills to build on what you know.'
      : 'We keep adding new ones. For now, tap Change and choose Strengthen my skills.';

  /// No skill gaps in the analysis, and "Strengthen my skills" has some.
  static String get tryStrengthenText => buildsOnProven
      ? 'Tap Change and choose Strengthen my skills to build on what you know.'
      : 'Tap Change and choose Strengthen my skills.';

  /// Title of the empty results for "Strengthen my skills".
  static String get strengthenNothingTitle => buildsOnProven
      ? 'No opportunity builds on your skills yet'
      : 'No opportunity is related to your skills yet';

  /// The summary note for "Strengthen my skills": no opportunity works on
  /// [names].
  static String strengthenNoteText(String names) => buildsOnProven
      ? 'No opportunity in our catalog builds on $names yet.'
      : 'No opportunity in our catalog is related to $names yet.';

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// "15 Dec 2026"
  static String date(DateTime d) =>
      '${d.day} ${_months[d.month - 1]} ${d.year}';

  /// One icon for each opportunity type.
  static IconData typeIcon(String type) {
    switch (type.trim().toLowerCase()) {
      case 'hackathon':
        return Icons.emoji_events_outlined;
      case 'bootcamp':
        return Icons.rocket_launch_outlined;
      case 'training program':
        return Icons.school_outlined;
      case 'meetup':
        return Icons.groups_outlined;
      case 'webinar':
        return Icons.videocam_outlined;
      case 'course':
        return Icons.menu_book_outlined;
      default:
        return Icons.track_changes_rounded;
    }
  }

  /// "Free", the price, "Paid", or null when the cost is not known.
  static String? cost(Opportunity o) {
    if (o.isFree == true) return 'Free';
    if (o.isFree == false) {
      final price = o.price.trim();
      return price.isEmpty ? 'Paid' : price;
    }
    return null;
  }

  /// "12 days left", "1 day left" or "Last day to register".
  static String daysLeft(int days) {
    if (days < 0) return 'Registration closed';
    if (days == 0) return 'Last day to register';
    if (days == 1) return '1 day left';
    return '$days days left';
  }

  /// A deadline this close is highlighted.
  static bool isUrgent(int? days) => days != null && days <= 7;

  /// Text colour for a close deadline (readable in light and dark mode).
  static Color get urgentText => AppColors.goldText;

  /// "A, B, C" and how many are left out ("+2 more").
  static ({String shown, int more}) shortList(
    List<String> items, {
    int max = 3,
  }) {
    final shown = items.take(max).join(', ');
    final more = items.length > max ? items.length - max : 0;
    return (shown: shown, more: more);
  }
}
