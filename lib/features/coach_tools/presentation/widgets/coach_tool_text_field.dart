import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';
import 'coach_tool_field_decoration.dart';

/// Labeled multiline/single-line text field using coach-tool chrome.
class CoachToolTextField extends StatelessWidget {
  const CoachToolTextField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.onChanged,
    this.onSubmitted,
    this.minLines = 1,
    this.maxLines = 1,
    this.maxLength,
    this.hideCounter = false,
    this.textInputAction,
    this.keyboardType,
    this.inputFormatters,
    this.suffixText,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int minLines;
  final int maxLines;
  final int? maxLength;
  final bool hideCounter;
  final TextInputAction? textInputAction;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final String? suffixText;

  @override
  Widget build(BuildContext context) {
    final isMultiline = maxLines > 1 || minLines > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label.toUpperCase(), style: coachToolFieldLabelStyle(context)),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          minLines: minLines,
          maxLines: maxLines,
          maxLength: maxLength,
          keyboardType: keyboardType ??
              (isMultiline ? TextInputType.multiline : TextInputType.text),
          textInputAction: textInputAction ??
              (isMultiline ? TextInputAction.newline : TextInputAction.done),
          inputFormatters: inputFormatters,
          style: TextStyle(
            color: StitchMobileColors.onSurface,
            fontSize: isMultiline ? 15 : 16,
            fontWeight: isMultiline ? FontWeight.w500 : FontWeight.w600,
            height: isMultiline ? 1.35 : null,
          ),
          cursorColor: StitchM3Theme.accent,
          decoration: coachToolFieldDecoration(
            hintText: hint,
            suffixText: suffixText,
          ).copyWith(
            counterText: hideCounter ? '' : null,
          ),
        ),
      ],
    );
  }
}
