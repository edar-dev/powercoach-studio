import 'package:flutter/material.dart';

import '../../../../core/theme/marketing_dark_colors.dart';

/// Uppercase label + dark dropdown shared by coach calculator forms.
class CoachToolLabeledDropdown<T> extends StatelessWidget {
  const CoachToolLabeledDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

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
        DropdownButtonFormField<T>(
          initialValue: value,
          items: items,
          onChanged: onChanged,
          dropdownColor: MarketingDarkColors.surface800,
          style: const TextStyle(
            color: MarketingDarkColors.text,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          iconEnabledColor: MarketingDarkColors.slate400,
          decoration: InputDecoration(
            filled: true,
            fillColor: MarketingDarkColors.surfaceInput,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
