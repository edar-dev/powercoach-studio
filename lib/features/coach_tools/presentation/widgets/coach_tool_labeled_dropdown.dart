import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_mobile_colors.dart';
import 'coach_tool_field_decoration.dart';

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
        Text(label.toUpperCase(), style: coachToolFieldLabelStyle(context)),
        const SizedBox(height: 6),
        DropdownButtonFormField<T>(
          initialValue: value,
          items: items,
          onChanged: onChanged,
          isExpanded: true,
          dropdownColor: StitchMobileColors.surfaceContainerHigh,
          style: const TextStyle(
            color: StitchMobileColors.onSurface,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          iconEnabledColor: StitchMobileColors.onSurfaceVariant,
          decoration: coachToolFieldDecoration(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
      ],
    );
  }
}
