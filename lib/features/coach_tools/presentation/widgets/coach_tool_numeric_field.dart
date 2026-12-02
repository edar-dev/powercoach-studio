import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'coach_tool_text_field.dart';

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
    return CoachToolTextField(
      label: label,
      controller: controller,
      suffixText: suffixText,
      hint: hint,
      onChanged: onChanged,
      textInputAction: textInputAction,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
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
