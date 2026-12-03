import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';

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
    this.badge,
  });

  final String label;
  final String? valueText;
  final String? subtitle;
  final String? hint;
  final String? errorText;
  final Widget? footer;

  /// Optional trailing chip in the header row (e.g. reliability label).
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasError = errorText != null && errorText!.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  label.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                    color: StitchMobileColors.primary,
                  ),
                ),
              ),
              if (badge != null && badge!.trim().isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: StitchMobileColors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badge!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: StitchMobileColors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (hasError)
            Text(
              errorText!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: StitchMobileColors.error,
                height: 1.4,
              ),
            )
          else if (valueText != null) ...[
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
          ] else
            Text(
              '—',
              style: theme.textTheme.displaySmall?.copyWith(
                color: StitchMobileColors.outline,
                fontWeight: FontWeight.w700,
              ),
            ),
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
