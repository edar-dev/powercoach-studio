import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../workouts/domain/maximal_load_math.dart';
import '../../domain/rpe_percent_1rm.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_rpe_reps_fields.dart';
import 'coach_tool_section_card.dart';

/// Live calculator: weight × reps × RPE → estimated 1RM.
class OneRmCalculatorBody extends StatefulWidget {
  const OneRmCalculatorBody({super.key});

  @override
  State<OneRmCalculatorBody> createState() => _OneRmCalculatorBodyState();
}

class _OneRmCalculatorBodyState extends State<OneRmCalculatorBody> {
  final _weightController = TextEditingController();
  int _reps = 5;
  double _rpe = 8.0;

  @override
  void dispose() {
    _weightController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final weight = parseCoachToolNumber(_weightController.text);
    final validation = validateRpeRepsInputs(reps: _reps, rpe: _rpe);

    String? errorText;
    String? valueText;
    String? subtitle;

    if (weight == null || weight <= 0) {
      if (_weightController.text.trim().isNotEmpty) {
        errorText = l10n.coachToolsInvalidWeight;
      }
    } else if (validation != null) {
      errorText = validation == 'reps_out_of_range'
          ? l10n.coachToolsInvalidReps
          : l10n.coachToolsInvalidRpe;
    } else {
      final oneRm = estimateOneRm(weight: weight, reps: _reps, rpe: _rpe);
      final rounded = roundToIncrement(oneRm, 0.5);
      final pct = percentOfOneRm(reps: _reps, rpe: _rpe) * 100;
      valueText = l10n.coachToolsResultKg(formatMaximalDisplayKg(rounded));
      subtitle = l10n.coachToolsPercentOfOneRm(pct.toStringAsFixed(1));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CoachToolSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CoachToolNumericField(
                label: l10n.coachToolsWeightLabel,
                controller: _weightController,
                suffixText: l10n.coachToolsUnitKg,
                hint: '100',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              CoachToolRpeRepsFields(
                repsLabel: l10n.coachToolsRepsLabel,
                rpeLabel: l10n.coachToolsRpeLabel,
                reps: _reps,
                rpe: _rpe,
                onRepsChanged: (v) => setState(() => _reps = v),
                onRpeChanged: (v) => setState(() => _rpe = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultCard(
          label: l10n.coachToolsEstimatedOneRm,
          valueText: valueText,
          subtitle: subtitle,
          hint: l10n.coachToolsFormulaHint,
          errorText: errorText,
        ),
      ],
    );
  }
}
