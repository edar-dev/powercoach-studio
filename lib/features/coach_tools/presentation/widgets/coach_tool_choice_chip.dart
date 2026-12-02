import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';

/// Shared selectable chip for coach-tool presets / plate filters.
class CoachToolChoiceChip extends StatelessWidget {
  const CoachToolChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.enabled = true,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final border = selected
        ? StitchM3Theme.accent
        : StitchMobileColors.surfaceContainerHighest;
    final bg = selected
        ? StitchM3Theme.accent.withValues(alpha: 0.22)
        : StitchMobileColors.surfaceContainerLow;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(StitchMobileColors.radiusXl),
        child: Ink(
          decoration: BoxDecoration(
            color: enabled ? bg : bg.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(StitchMobileColors.radiusXl),
            border: Border.all(color: border),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Text(
              label,
              style: TextStyle(
                color: enabled
                    ? Colors.white
                    : StitchMobileColors.outline,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
