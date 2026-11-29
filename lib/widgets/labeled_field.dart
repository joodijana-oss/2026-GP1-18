import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// A field with its name above it, in the same style as the labels on
/// Log In and Sign Up. The name stays on screen while typing, and screen
/// readers read it with the field ("New Email Address, edit box")
/// instead of only the hint.
class LabeledField extends StatelessWidget {
  final String label;
  final Widget child;

  const LabeledField({super.key, required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Read with the field below, so it is not read twice
        ExcludeSemantics(
          child: Text(
            label,
            style: TextStyle(
              color: AppColors.navyText,
              fontSize: AppFontSize.body,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Semantics(label: label, child: child),
      ],
    );
  }
}
