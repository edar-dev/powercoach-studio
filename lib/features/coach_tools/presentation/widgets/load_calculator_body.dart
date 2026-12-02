import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../workouts/domain/maximal_load_math.dart';
import '../../domain/rpe_percent_1rm.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_rpe_reps_fields.dart';
import 'coach_tool_section_card.dart';

/// Live calculator: 1RM + target reps + target RPE → suggested load.
class LoadCalculatorBody extends StatefulWidget {
  const LoadCalculatorBody({super.key});

  @override
  State<LoadCalculatorBody> createState() => _LoadCalculatorBodyState();
}

class _LoadCalculatorBodyState extends State<LoadCalculatorBody> {
  final _oneRmController = TextEditingController();
  int _reps = 5;
  double _rpe = 8.0;

  @override
  void dispose() {
    _oneRmController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final oneRm = parseCoachToolNumber(_oneRmController.text);
    final validation = validateRpeRepsInputs(reps: _reps, rpe: _rpe);

    String? errorText;
    String? valueText;
    String? subtitle;

    if (oneRm == null || oneRm <= 0) {
      if (_oneRmController.text.trim().isNotEmpty) {
        errorText = l10n.coachToolsInvalidOneRm;
      }
    } else if (validation != null) {
      errorText = validation == 'reps_out_of_range'
          ? l10n.coachToolsInvalidReps
          : l10n.coachToolsInvalidRpe;
    } else {
      final load = estimateLoad(oneRm: oneRm, reps: _reps, rpe: _rpe);
      final rounded = roundToIncrement(load, 0.5);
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
                label: l10n.coachToolsOneRmInputLabel,
                controller: _oneRmController,
                suffixText: l10n.coachToolsUnitKg,
                hint: '140',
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
          label: l10n.coachToolsSuggestedLoad,
          valueText: valueText,
          subtitle: subtitle,
          hint: l10n.coachToolsFormulaHint,
          errorText: errorText,
        ),
      ],
    );
  }
}
