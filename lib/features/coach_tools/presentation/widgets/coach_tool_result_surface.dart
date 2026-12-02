import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';

/// Shared accent-bordered result chrome used by scalar and list result cards.
class CoachToolResultSurface extends StatelessWidget {
  const CoachToolResultSurface({
    super.key,
    required this.label,
    required this.content,
    this.errorText,
    this.hint,
    this.footer,
    this.padding = const EdgeInsets.all(20),
  });

  final String label;

  /// Non-error body (value, list rows, table, etc.). Ignored when [errorText]
  /// is non-empty.
  final Widget content;
  final String? errorText;
  final String? hint;
  final Widget? footer;
  final EdgeInsetsGeometry padding;

  static const TextStyle labelStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.9,
    color: StitchMobileColors.primary,
  );

  /// Empty-state dash used when a calculator has no result yet.
  static Widget emptyDash(BuildContext context) {
    return Text(
      '—',
      style: Theme.of(context).textTheme.displaySmall?.copyWith(
            color: StitchMobileColors.outline,
            fontWeight: FontWeight.w700,
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasError = errorText != null && errorText!.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: StitchMobileColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(StitchMobileColors.radiusXl),
        border: Border.all(
          color: hasError
              ? StitchMobileColors.error.withValues(alpha: 0.55)
              : StitchM3Theme.accent.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: labelStyle),
          const SizedBox(height: 10),
          if (hasError)
            Text(
              errorText!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: StitchMobileColors.error,
                height: 1.4,
              ),
            )
          else
            content,
          if (!hasError && footer != null) ...[
            const SizedBox(height: 14),
            footer!,
          ],
          if (hint != null && !hasError) ...[
            const SizedBox(height: 14),
            Text(
              hint!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: StitchMobileColors.outline,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
