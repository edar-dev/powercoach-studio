import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';

/// Shared uppercase field label style for coach calculator inputs.
TextStyle coachToolFieldLabelStyle(BuildContext context) {
  return Theme.of(context).textTheme.labelSmall?.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
        color: StitchMobileColors.onSurfaceVariant,
      ) ??
      const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
        color: StitchMobileColors.onSurfaceVariant,
      );
}

/// Shared filled outline decoration for coach calculator text/dropdown fields.
InputDecoration coachToolFieldDecoration({
  String? hintText,
  String? suffixText,
  EdgeInsetsGeometry contentPadding =
      const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
}) {
  final radius = BorderRadius.circular(StitchMobileColors.radiusXl);
  const subtle = BorderSide(color: StitchMobileColors.surfaceContainerHighest);
  return InputDecoration(
    hintText: hintText,
    hintStyle: hintText == null
        ? null
        : const TextStyle(
            color: StitchMobileColors.outline,
            fontSize: 14,
          ),
    suffixText: suffixText,
    suffixStyle: suffixText == null
        ? null
        : const TextStyle(
            color: StitchMobileColors.onSurfaceVariant,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
    filled: true,
    fillColor: StitchMobileColors.surfaceContainerLow,
    contentPadding: contentPadding,
    border: OutlineInputBorder(borderRadius: radius, borderSide: subtle),
    enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: subtle),
    focusedBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: const BorderSide(
        color: StitchM3Theme.accent,
        width: 1.5,
      ),
    ),
  );
}
