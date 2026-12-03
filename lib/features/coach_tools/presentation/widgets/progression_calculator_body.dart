import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/coach_mass_unit.dart';
import '../../domain/progression.dart';
import '../../domain/rpe_conversion_table.dart';
import 'coach_tool_choice_chip.dart';
import 'coach_tool_labeled_dropdown.dart';
import 'coach_tool_mass_unit_dropdown.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_rpe_reps_fields.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';

/// Live calculator: current set / %1RM → next-week load prescription.
class ProgressionCalculatorBody extends StatefulWidget {
  const ProgressionCalculatorBody({super.key});

  @override
  State<ProgressionCalculatorBody> createState() =>
      _ProgressionCalculatorBodyState();
}

class _ProgressionCalculatorBodyState extends State<ProgressionCalculatorBody> {
  final _loadController = TextEditingController();
  final _oneRmController = TextEditingController();
  final _currentPercentController = TextEditingController(text: '80');
  final _targetPercentController = TextEditingController(text: '80');
  final _incrementController = TextEditingController(text: '2.5');

  ProgressionBasis _basis = ProgressionBasis.workingSet;
  int _reps = 6;
  double _currentRpe = 8.0;
  double _targetRpe = 8.0;
  CoachMassUnit _unit = CoachMassUnit.kg;

  static const _incrementPresets = <double>[1, 2.5, 5];

  @override
  void initState() {
    super.initState();
    _unit = CoachToolsPrefsStore.current.massUnit;
  }

  @override
  void dispose() {
    _loadController.dispose();
    _oneRmController.dispose();
    _currentPercentController.dispose();
    _targetPercentController.dispose();
    _incrementController.dispose();
    super.dispose();
  }

  Future<void> _onUnitChanged(CoachMassUnit next) async {
    if (next == _unit) return;
    rewriteCoachMassController(
      read: () => _loadController.text,
      write: (v) => _loadController.text = v,
      from: _unit,
      to: next,
    );
    rewriteCoachMassController(
      read: () => _oneRmController.text,
      write: (v) => _oneRmController.text = v,
      from: _unit,
      to: next,
    );
    setState(() => _unit = next);
    await CoachToolsPrefsStore.current.setMassUnit(next);
  }

  void _applyIncrementPreset(double percent) {
    _incrementController.text = formatProgressionNumber(percent);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final unitLabel = coachMassUnitLabel(l10n, _unit);
    final increment = parseCoachToolNumber(_incrementController.text);

    String? errorText;
    String? valueText;
    String? subtitle;
    ProgressionResult? result;

    final incrementEmpty = _incrementController.text.trim().isEmpty;

    if (!incrementEmpty) {
      if (increment == null) {
        errorText = l10n.coachToolsInvalidProgressionIncrement;
      } else {
        switch (_basis) {
          case ProgressionBasis.workingSet:
            final loadEmpty = _loadController.text.trim().isEmpty;
            final loadKg = parseCoachMassToKg(_loadController.text, _unit);
            if (loadEmpty) {
              // Keep empty result until load entered.
            } else if (loadKg == null || loadKg <= 0) {
              errorText = l10n.coachToolsInvalidWeight;
            } else {
              final validation = validateProgressionInputs(
                basis: ProgressionBasis.workingSet,
                currentLoadKg: loadKg,
                reps: _reps,
                nextReps: _reps,
                currentRpe: _currentRpe,
                targetRpe: _targetRpe,
                incrementPercent: increment,
              );
              errorText = _mapValidation(l10n, validation);
              if (errorText == null) {
                result = calculateProgression(
                  basis: ProgressionBasis.workingSet,
                  currentLoadKg: loadKg,
                  reps: _reps,
                  nextReps: _reps,
                  currentRpe: _currentRpe,
                  targetRpe: _targetRpe,
                  incrementPercent: increment,
                );
              }
            }
          case ProgressionBasis.percentOfOneRm:
            final oneRmEmpty = _oneRmController.text.trim().isEmpty;
            final curPctEmpty = _currentPercentController.text.trim().isEmpty;
            final tgtPctEmpty = _targetPercentController.text.trim().isEmpty;
            final oneRmKg = parseCoachMassToKg(_oneRmController.text, _unit);
            final curPct = parseCoachToolNumber(_currentPercentController.text);
            final tgtPct = parseCoachToolNumber(_targetPercentController.text);
            if (oneRmEmpty || curPctEmpty || tgtPctEmpty) {
              // Wait for required fields.
            } else if (oneRmKg == null || oneRmKg <= 0) {
              errorText = l10n.coachToolsInvalidOneRm;
            } else if (curPct == null || tgtPct == null) {
              errorText = l10n.coachToolsInvalidPercentOfOneRm;
            } else {
              final validation = validateProgressionInputs(
                basis: ProgressionBasis.percentOfOneRm,
                oneRmKg: oneRmKg,
                currentPercentOfOneRm: curPct,
                targetPercentOfOneRm: tgtPct,
                incrementPercent: increment,
              );
              errorText = _mapValidation(l10n, validation);
              if (errorText == null) {
                result = calculateProgression(
                  basis: ProgressionBasis.percentOfOneRm,
                  oneRmKg: oneRmKg,
                  currentPercentOfOneRm: curPct,
                  targetPercentOfOneRm: tgtPct,
                  incrementPercent: increment,
                );
              }
            }
        }
      }
    }

    if (result != null) {
      valueText = l10n.coachToolsResultMass(
        formatCoachMassFromKg(result.nextLoadKg, _unit),
        unitLabel,
      );
      final deltaDisplay = _unit == CoachMassUnit.kg
          ? result.deltaKg
          : kgToLb(result.deltaKg);
      final sign = result.deltaKg >= 0 ? '+' : '';
      subtitle = l10n.coachToolsProgressionDeltaLine(
        '$sign${formatProgressionNumber(deltaDisplay)}',
        unitLabel,
        formatProgressionNumber(result.deltaPercent),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CoachToolSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CoachToolMassUnitDropdown(
                value: _unit,
                onChanged: _onUnitChanged,
              ),
              const SizedBox(height: 14),
              CoachToolLabeledDropdown<ProgressionBasis>(
                label: l10n.coachToolsProgressionBasisLabel,
                value: _basis,
                items: [
                  DropdownMenuItem(
                    value: ProgressionBasis.workingSet,
                    child: Text(l10n.coachToolsProgressionBasisWorkingSet),
                  ),
                  DropdownMenuItem(
                    value: ProgressionBasis.percentOfOneRm,
                    child: Text(l10n.coachToolsProgressionBasisPercent),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _basis = v);
                },
              ),
              const SizedBox(height: 14),
              if (_basis == ProgressionBasis.workingSet) ...[
                CoachToolNumericField(
                  label: l10n.coachToolsProgressionCurrentLoadLabel,
                  controller: _loadController,
                  suffixText: unitLabel,
                  hint: _unit == CoachMassUnit.kg ? '100' : '220',
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 14),
                CoachToolRpeRepsFields(
                  repsLabel: l10n.coachToolsRepsLabel,
                  rpeLabel: l10n.coachToolsProgressionCurrentRpeLabel,
                  reps: _reps,
                  rpe: _currentRpe,
                  onRepsChanged: (v) => setState(() => _reps = v),
                  onRpeChanged: (v) => setState(() => _currentRpe = v),
                ),
                const SizedBox(height: 14),
                CoachToolLabeledDropdown<double>(
                  label: l10n.coachToolsProgressionTargetRpeLabel,
                  value: _targetRpe,
                  items: [
                    for (final option in kRpeHalfStepOptions)
                      DropdownMenuItem(
                        value: option,
                        child: Text(formatRpeLabel(option)),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _targetRpe = v);
                  },
                ),
              ] else ...[
                CoachToolNumericField(
                  label: l10n.coachToolsOneRmInputLabel,
                  controller: _oneRmController,
                  suffixText: unitLabel,
                  hint: _unit == CoachMassUnit.kg ? '140' : '308',
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: CoachToolNumericField(
                        label: l10n.coachToolsProgressionCurrentPercentLabel,
                        controller: _currentPercentController,
                        suffixText: '%',
                        hint: '80',
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: CoachToolNumericField(
                        label: l10n.coachToolsProgressionTargetPercentLabel,
                        controller: _targetPercentController,
                        suffixText: '%',
                        hint: '80',
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsProgressionIncrementLabel,
                controller: _incrementController,
                suffixText: '%',
                hint: '2.5',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in _incrementPresets)
                    CoachToolChoiceChip(
                      label: '+${formatProgressionNumber(preset)}%',
                      selected: increment != null &&
                          (increment - preset).abs() < 1e-9,
                      onTap: () => _applyIncrementPreset(preset),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultCard(
          label: l10n.coachToolsProgressionResultLabel,
          valueText: valueText,
          subtitle: subtitle,
          hint: l10n.coachToolsProgressionFormulaHint,
          errorText: errorText,
          footer: valueText == null
              ? null
              : CoachToolShareButton(
                  shareText: buildCoachToolShareText(
                    label: l10n.coachToolsProgressionResultLabel,
                    value: valueText,
                    subtitle: subtitle,
                  ),
                ),
        ),
      ],
    );
  }

  String? _mapValidation(AppLocalizations l10n, String? code) {
    switch (code) {
      case null:
        return null;
      case 'load_out_of_range':
        return l10n.coachToolsInvalidWeight;
      case 'one_rm_out_of_range':
        return l10n.coachToolsInvalidOneRm;
      case 'reps_out_of_range':
        return l10n.coachToolsInvalidReps;
      case 'rpe_out_of_range':
        return l10n.coachToolsInvalidRpe;
      case 'percent_out_of_range':
        return l10n.coachToolsInvalidPercentOfOneRm;
      case 'increment_out_of_range':
        return l10n.coachToolsInvalidProgressionIncrement;
      default:
        return l10n.coachToolsInvalidProgressionIncrement;
    }
  }
}
