import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_mobile_colors.dart';

/// Soft grouping chrome for calculator input fields.
class CoachToolSectionCard extends StatelessWidget {
  const CoachToolSectionCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: StitchMobileColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(StitchMobileColors.radiusXl),
        border: Border.all(
          color: StitchMobileColors.surfaceContainerHighest,
        ),
      ),
      child: child,
    );
  }
}
