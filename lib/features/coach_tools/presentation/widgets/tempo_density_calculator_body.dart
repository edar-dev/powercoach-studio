import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../l10n/app_localizations.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/coach_mass_unit.dart';
import '../../domain/tempo_density.dart';
import 'coach_tool_labeled_dropdown.dart';
import 'coach_tool_mass_unit_dropdown.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';
import 'coach_tool_text_field.dart';

/// Live calculator: set block → work:rest ratio and density (mass/min).
class TempoDensityCalculatorBody extends StatefulWidget {
  const TempoDensityCalculatorBody({super.key});

  @override
  State<TempoDensityCalculatorBody> createState() =>
      _TempoDensityCalculatorBodyState();
}

class _TempoDensityCalculatorBodyState
    extends State<TempoDensityCalculatorBody> {
  final _setsController = TextEditingController(text: '3');
  final _repsController = TextEditingController(text: '8');
  final _loadController = TextEditingController();
  final _restController = TextEditingController(text: '90');
  final _tempoController = TextEditingController(text: '3-1-1-0');
  final _tutController = TextEditingController();

  TempoDensityInputMode _mode = TempoDensityInputMode.tempo;
  CoachMassUnit _unit = CoachMassUnit.kg;

  @override
  void initState() {
    super.initState();
    _unit = CoachToolsPrefsStore.current.massUnit;
  }

  @override
  void dispose() {
    _setsController.dispose();
    _repsController.dispose();
    _loadController.dispose();
    _restController.dispose();
    _tempoController.dispose();
    _tutController.dispose();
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
    setState(() => _unit = next);
    await CoachToolsPrefsStore.current.setMassUnit(next);
  }

  int? _parsePositiveInt(String raw) {
    final n = parseCoachToolNumber(raw);
    if (n == null) return null;
    if ((n - n.roundToDouble()).abs() > 1e-9) return null;
    return n.round();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final unitLabel = coachMassUnitLabel(l10n, _unit);
    final sets = _parsePositiveInt(_setsController.text);
    final reps = _parsePositiveInt(_repsController.text);
    final loadKg = parseCoachMassToKg(_loadController.text, _unit);
    final rest = parseCoachToolNumber(_restController.text);
    final tut = parseCoachToolNumber(_tutController.text);

    final loadEmpty = _loadController.text.trim().isEmpty;
    final setsEmpty = _setsController.text.trim().isEmpty;
    final repsEmpty = _repsController.text.trim().isEmpty;
    final restEmpty = _restController.text.trim().isEmpty;
    final tempoEmpty = _tempoController.text.trim().isEmpty;
    final tutEmpty = _tutController.text.trim().isEmpty;

    String? errorText;
    TempoDensityResult? result;

    final anyRequiredEmpty = setsEmpty ||
        repsEmpty ||
        loadEmpty ||
        restEmpty ||
        (_mode == TempoDensityInputMode.tempo ? tempoEmpty : tutEmpty);

    if (!anyRequiredEmpty) {
      if (sets == null) {
        errorText = l10n.coachToolsInvalidTempoDensitySets;
      } else if (reps == null) {
        errorText = l10n.coachToolsInvalidTempoDensityReps;
      } else if (loadKg == null || loadKg <= 0) {
        errorText = l10n.coachToolsInvalidTempoDensityLoad;
      } else if (rest == null) {
        errorText = l10n.coachToolsInvalidTempoDensityRest;
      } else if (_mode == TempoDensityInputMode.tutPerSet &&
          (tut == null || tut <= 0)) {
        errorText = l10n.coachToolsInvalidTempoDensityTut;
      } else {
        final validation = validateTempoDensityInputs(
          sets: sets,
          reps: reps,
          loadKg: loadKg,
          restBetweenSetsSec: rest,
          mode: _mode,
          tempoString: _tempoController.text,
          tutPerSetSec: tut,
        );
        if (validation == 'sets_out_of_range') {
          errorText = l10n.coachToolsInvalidTempoDensitySets;
        } else if (validation == 'reps_out_of_range') {
          errorText = l10n.coachToolsInvalidTempoDensityReps;
        } else if (validation == 'load_out_of_range') {
          errorText = l10n.coachToolsInvalidTempoDensityLoad;
        } else if (validation == 'rest_out_of_range') {
          errorText = l10n.coachToolsInvalidTempoDensityRest;
        } else if (validation == 'tempo_invalid') {
          errorText = l10n.coachToolsInvalidTempoDensityTempo;
        } else if (validation == 'tut_out_of_range') {
          errorText = l10n.coachToolsInvalidTempoDensityTut;
        } else if (validation != null) {
          errorText = l10n.coachToolsInvalidTempoDensityTempo;
        } else {
          result = calculateTempoDensity(
            sets: sets,
            reps: reps,
            loadKg: loadKg,
            restBetweenSetsSec: rest,
            mode: _mode,
            tempoString: _tempoController.text,
            tutPerSetSec: tut,
          );
        }
      }
    }

    String formatDensity(double kgPerMin) {
      final display = _unit == CoachMassUnit.kg ? kgPerMin : kgToLb(kgPerMin);
      return formatTempoDensityNumber(display);
    }

    String formatTonnage(double tonnageKg) {
      final display = _unit == CoachMassUnit.kg ? tonnageKg : kgToLb(tonnageKg);
      return formatTempoDensityNumber(display);
    }

    final densityText = result == null
        ? null
        : l10n.coachToolsTempoDensityMassPerMin(
            formatDensity(result.workDensityKgPerMin),
            unitLabel,
          );
    final densitySubtitle = result == null
        ? null
        : l10n.coachToolsTempoDensitySessionLine(
            formatDensity(result.sessionDensityKgPerMin),
            unitLabel,
            formatTonnage(result.tonnageKg),
            unitLabel,
          );
    final ratioText = result == null
        ? null
        : l10n.coachToolsTempoDensityRatioValue(
            formatTempoDensityNumber(result.workRestRatioNormalized),
          );
    final ratioSubtitle = result == null
        ? null
        : l10n.coachToolsTempoDensityTimesLine(
            formatTempoDensityNumber(result.workTimeSec),
            formatTempoDensityNumber(result.restTimeSec),
            formatTempoDensityNumber(result.tutPerSetSec),
          );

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
              Row(
                children: [
                  Expanded(
                    child: CoachToolNumericField(
                      label: l10n.coachToolsTempoDensitySetsLabel,
                      controller: _setsController,
                      hint: '3',
                      debounce: kCoachToolNumericDebounce,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: CoachToolNumericField(
                      label: l10n.coachToolsRepsLabel,
                      controller: _repsController,
                      hint: '8',
                      debounce: kCoachToolNumericDebounce,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: CoachToolNumericField(
                      label: l10n.coachToolsTempoDensityLoadLabel,
                      controller: _loadController,
                      suffixText: unitLabel,
                      hint: _unit == CoachMassUnit.kg ? '100' : '225',
                      debounce: kCoachToolNumericDebounce,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: CoachToolNumericField(
                      label: l10n.coachToolsTempoDensityRestLabel,
                      controller: _restController,
                      suffixText: l10n.coachToolsUnitSec,
                      hint: '90',
                      debounce: kCoachToolNumericDebounce,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              CoachToolLabeledDropdown<TempoDensityInputMode>(
                label: l10n.coachToolsTempoDensityModeLabel,
                value: _mode,
                items: [
                  DropdownMenuItem(
                    value: TempoDensityInputMode.tempo,
                    child: Text(l10n.coachToolsTempoDensityModeTempo),
                  ),
                  DropdownMenuItem(
                    value: TempoDensityInputMode.tutPerSet,
                    child: Text(l10n.coachToolsTempoDensityModeTut),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _mode = v);
                },
              ),
              const SizedBox(height: 14),
              if (_mode == TempoDensityInputMode.tempo)
                CoachToolTextField(
                  label: l10n.coachToolsTempoDensityTempoLabel,
                  controller: _tempoController,
                  hint: '3-1-1-0',
                  onChanged: (_) => setState(() {}),
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-\s]')),
                  ],
                )
              else
                CoachToolNumericField(
                  label: l10n.coachToolsTempoDensityTutLabel,
                  controller: _tutController,
                  suffixText: l10n.coachToolsUnitSec,
                  hint: '40',
                  textInputAction: TextInputAction.done,
                  debounce: kCoachToolNumericDebounce,
                  onChanged: (_) => setState(() {}),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultCard(
          label: l10n.coachToolsTempoDensityDensityLabel,
          valueText: densityText,
          subtitle: densitySubtitle,
          hint: errorText == null ? l10n.coachToolsTempoDensityFormulaHint : null,
          errorText: errorText,
          footer: densityText == null
              ? null
              : CoachToolShareButton(
                  shareText: buildCoachToolShareText(
                    label: l10n.coachToolsTempoDensityDensityLabel,
                    value: densityText,
                    subtitle: [
                      ?densitySubtitle,
                      if (errorText == null && ratioText != null)
                        '${l10n.coachToolsTempoDensityRatioLabel}: $ratioText'
                            '${ratioSubtitle == null ? '' : ' ($ratioSubtitle)'}',
                    ].join('\n'),
                  ),
                ),
        ),
        const SizedBox(height: 12),
        CoachToolResultCard(
          label: l10n.coachToolsTempoDensityRatioLabel,
          valueText: errorText == null ? ratioText : null,
          subtitle: errorText == null ? ratioSubtitle : null,
        ),
      ],
    );
  }
}
