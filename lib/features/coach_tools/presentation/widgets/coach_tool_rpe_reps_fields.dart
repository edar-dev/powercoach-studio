import 'package:flutter/material.dart';

import '../../domain/rpe_conversion_table.dart';
import '../../domain/rpe_percent_1rm.dart';
import 'coach_tool_labeled_dropdown.dart';

/// Shared reps + RPE controls for the 1RM, load, and RPE-table calculators.
class CoachToolRpeRepsFields extends StatelessWidget {
  const CoachToolRpeRepsFields({
    super.key,
    required this.repsLabel,
    required this.rpeLabel,
    required this.reps,
    required this.rpe,
    required this.onRepsChanged,
    required this.onRpeChanged,
  });

  final String repsLabel;
  final String rpeLabel;
  final int reps;
  final double rpe;
  final ValueChanged<int> onRepsChanged;
  final ValueChanged<double> onRpeChanged;

  /// Alias kept for existing call sites / tests.
  static const List<double> rpeOptions = kRpeHalfStepOptions;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: CoachToolLabeledDropdown<int>(
            label: repsLabel,
            value: reps.clamp(kMinReps, kMaxReps),
            items: [
              for (var r = kMinReps; r <= kMaxReps; r++)
                DropdownMenuItem(value: r, child: Text('$r')),
            ],
            onChanged: (v) {
              if (v != null) onRepsChanged(v);
            },
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: CoachToolLabeledDropdown<double>(
            label: rpeLabel,
            value: rpe,
            items: [
              for (final option in rpeOptions)
                DropdownMenuItem(
                  value: option,
                  child: Text(formatRpeLabel(option)),
                ),
            ],
            onChanged: (v) {
              if (v != null) onRpeChanged(v);
            },
          ),
        ),
      ],
    );
  }
}
