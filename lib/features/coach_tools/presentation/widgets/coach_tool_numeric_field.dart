import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';
import 'coach_tool_field_decoration.dart';

/// Default debounce for multi-field live calculators (tempo-density, etc.).
const Duration kCoachToolNumericDebounce = Duration(milliseconds: 250);

/// Uppercase label + dark numeric field for public coach calculators.
class CoachToolNumericField extends StatefulWidget {
  const CoachToolNumericField({
    super.key,
    required this.label,
    required this.controller,
    this.suffixText,
    this.hint,
    this.onChanged,
    this.textInputAction = TextInputAction.next,
    this.debounce,
  });

  final String label;
  final TextEditingController controller;
  final String? suffixText;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final TextInputAction textInputAction;

  /// When non-null, [onChanged] fires after this delay (resets on each keystroke).
  /// Use for multi-field calculators to avoid rebuild jank while typing.
  final Duration? debounce;

  @override
  State<CoachToolNumericField> createState() => _CoachToolNumericFieldState();
}

class _CoachToolNumericFieldState extends State<CoachToolNumericField> {
  Timer? _debounceTimer;

  @override
  void dispose() {
    _debounceTimer?.cancel();
    super.dispose();
  }

  void _handleChanged(String value) {
    final onChanged = widget.onChanged;
    if (onChanged == null) return;

    final debounce = widget.debounce;
    if (debounce == null) {
      onChanged(value);
      return;
    }

    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounce, () {
      if (!mounted) return;
      onChanged(value);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.label.toUpperCase(), style: coachToolFieldLabelStyle(context)),
        const SizedBox(height: 6),
        TextField(
          controller: widget.controller,
          onChanged: widget.onChanged == null ? null : _handleChanged,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: widget.textInputAction,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          style: const TextStyle(
            color: StitchMobileColors.onSurface,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          cursorColor: StitchM3Theme.accent,
          decoration: coachToolFieldDecoration(
            hintText: widget.hint,
            suffixText: widget.suffixText,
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
