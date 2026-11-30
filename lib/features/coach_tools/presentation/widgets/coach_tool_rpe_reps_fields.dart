import 'package:flutter/material.dart';

import '../../domain/rpe_percent_1rm.dart';
import 'coach_tool_labeled_dropdown.dart';

/// Shared reps + RPE controls for the 1RM and load calculators.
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

  static const List<double> rpeOptions = [
    6.0,
    6.5,
    7.0,
    7.5,
    8.0,
    8.5,
    9.0,
    9.5,
    10.0,
  ];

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
                  child: Text(_formatRpe(option)),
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

  static String _formatRpe(double value) {
    if (value == value.roundToDouble()) {
      return value.toStringAsFixed(0);
    }
    return value.toStringAsFixed(1);
  }
}
