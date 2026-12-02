import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_mobile_colors.dart';
import 'coach_tool_result_surface.dart';

/// Dominant result block for a coach calculator.
class CoachToolResultCard extends StatelessWidget {
  const CoachToolResultCard({
    super.key,
    required this.label,
    required this.valueText,
    this.subtitle,
    this.hint,
    this.errorText,
    this.footer,
  });

  final String label;
  final String? valueText;
  final String? subtitle;
  final String? hint;
  final String? errorText;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    late final Widget content;
    if (valueText != null) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            valueText!,
            style: theme.textTheme.displaySmall?.copyWith(
              color: StitchMobileColors.onSurface,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
              height: 1.05,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 8),
            Text(
              subtitle!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: StitchMobileColors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      );
    } else {
      content = CoachToolResultSurface.emptyDash(context);
    }

    return CoachToolResultSurface(
      label: label,
      errorText: errorText,
      hint: hint,
      footer: footer,
      content: content,
    );
  }
}
