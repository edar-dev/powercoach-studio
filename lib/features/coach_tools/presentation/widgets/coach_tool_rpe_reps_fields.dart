import 'package:flutter/material.dart';

import '../../../../core/theme/marketing_dark_colors.dart';
import '../../domain/rpe_percent_1rm.dart';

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
          child: _LabeledDropdown<int>(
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
          child: _LabeledDropdown<double>(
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

class _LabeledDropdown<T> extends StatelessWidget {
  const _LabeledDropdown({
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
