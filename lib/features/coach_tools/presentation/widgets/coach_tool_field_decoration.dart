import 'package:flutter/material.dart';

import '../../../../core/theme/marketing_dark_colors.dart';

/// Shared uppercase field label style for coach calculator inputs.
const TextStyle coachToolFieldLabelStyle = TextStyle(
  fontSize: 11,
  fontWeight: FontWeight.w600,
  letterSpacing: 0.8,
  color: MarketingDarkColors.slate300,
);

/// Shared filled outline decoration for coach calculator text/dropdown fields.
InputDecoration coachToolFieldDecoration({
  String? hintText,
  String? suffixText,
  EdgeInsetsGeometry contentPadding =
      const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
}) {
  final radius = BorderRadius.circular(MarketingDarkColors.radiusXl);
  const subtle = BorderSide(color: MarketingDarkColors.borderSubtle);
  return InputDecoration(
    hintText: hintText,
    hintStyle: hintText == null
        ? null
        : const TextStyle(
            color: MarketingDarkColors.slate500,
            fontSize: 14,
          ),
    suffixText: suffixText,
    suffixStyle: suffixText == null
        ? null
        : const TextStyle(
            color: MarketingDarkColors.slate400,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
    filled: true,
    fillColor: MarketingDarkColors.surfaceInput,
    contentPadding: contentPadding,
    border: OutlineInputBorder(borderRadius: radius, borderSide: subtle),
    enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: subtle),
    focusedBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: const BorderSide(
        color: MarketingDarkColors.brandMid,
        width: 1.5,
      ),
    ),
  );
}
