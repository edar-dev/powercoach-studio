import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/marketing_dark_colors.dart';

/// Uppercase label + dark numeric field for public coach calculators.
class CoachToolNumericField extends StatelessWidget {
  const CoachToolNumericField({
    super.key,
    required this.label,
    required this.controller,
    this.suffixText,
    this.hint,
    this.onChanged,
    this.textInputAction = TextInputAction.next,
  });

  final String label;
  final TextEditingController controller;
  final String? suffixText;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final TextInputAction textInputAction;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
            color: MarketingDarkColors.slate300,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          onChanged: onChanged,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: textInputAction,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          style: const TextStyle(
            color: MarketingDarkColors.text,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          cursorColor: MarketingDarkColors.brandLight,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(
              color: MarketingDarkColors.slate500,
              fontSize: 14,
            ),
            suffixText: suffixText,
            suffixStyle: const TextStyle(
              color: MarketingDarkColors.slate400,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
            filled: true,
            fillColor: MarketingDarkColors.surfaceInput,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            border: OutlineInputBorder(
              borderRadius:
                  BorderRadius.circular(MarketingDarkColors.radiusXl),
              borderSide:
                  const BorderSide(color: MarketingDarkColors.borderSubtle),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius:
                  BorderRadius.circular(MarketingDarkColors.radiusXl),
              borderSide:
                  const BorderSide(color: MarketingDarkColors.borderSubtle),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius:
                  BorderRadius.circular(MarketingDarkColors.radiusXl),
              borderSide: const BorderSide(
                color: MarketingDarkColors.brandMid,
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Parses a locale-tolerant positive number from a text field (`1,5` / `1.5`).
double? parseCoachToolNumber(String raw) {
  final trimmed = raw.trim().replaceAll(',', '.');
  if (trimmed.isEmpty) return null;
  return double.tryParse(trimmed);
}
