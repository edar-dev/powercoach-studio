import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';

/// List-style dominant result chrome (warm-up sets, plates per side).
class CoachToolResultListCard extends StatelessWidget {
  const CoachToolResultListCard({
    super.key,
    required this.label,
    this.errorText,
    this.hint,
    this.lines,
    this.footer,
  });

  final String label;
  final String? errorText;
  final String? hint;

  /// Content rows shown when there is no error.
  ///
  /// Pass `null` (or omit) when no result is ready yet — the card shows `—`.
  /// Pass an empty list only when you intentionally have a custom empty row
  /// already represented (prefer a single placeholder widget in [lines]).
  final List<Widget>? lines;

  /// Optional trailing block under the lines (e.g. achieved / remainder).
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasError = errorText != null && errorText!.isNotEmpty;
    final hasLines = lines != null && lines!.isNotEmpty;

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
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: StitchMobileColors.primary,
            ),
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
          else if (hasLines)
            for (var i = 0; i < lines!.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              lines![i],
            ]
          else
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
