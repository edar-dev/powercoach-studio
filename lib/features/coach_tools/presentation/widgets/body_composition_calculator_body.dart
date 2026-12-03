import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/body_composition.dart';
import '../../domain/coach_mass_unit.dart';
import 'coach_tool_labeled_dropdown.dart';
import 'coach_tool_mass_unit_dropdown.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';

/// Live calculator: height / weight / sex → BMI, FFMI, Tanner–MacDougall band.
class BodyCompositionCalculatorBody extends StatefulWidget {
  const BodyCompositionCalculatorBody({super.key});

  @override
  State<BodyCompositionCalculatorBody> createState() =>
      _BodyCompositionCalculatorBodyState();
}

class _BodyCompositionCalculatorBodyState
    extends State<BodyCompositionCalculatorBody> {
  final _heightController = TextEditingController();
  final _weightController = TextEditingController();
  final _bodyFatController = TextEditingController();
  final _ageController = TextEditingController();
  final _neckController = TextEditingController();
  final _waistController = TextEditingController();
  final _hipController = TextEditingController();
  final _skinfold1Controller = TextEditingController();
  final _skinfold2Controller = TextEditingController();
  final _thighController = TextEditingController();

  StrengthDivision _division = StrengthDivision.male;
  BodyFatEstimationMethod _method = BodyFatEstimationMethod.deurenberg;
  CoachMassUnit _unit = CoachMassUnit.kg;

  @override
  void initState() {
    super.initState();
    _unit = CoachToolsPrefsStore.current.massUnit;
  }

  @override
  void dispose() {
    _heightController.dispose();
    _weightController.dispose();
    _bodyFatController.dispose();
    _ageController.dispose();
    _neckController.dispose();
    _waistController.dispose();
    _hipController.dispose();
    _skinfold1Controller.dispose();
    _skinfold2Controller.dispose();
    _thighController.dispose();
    super.dispose();
  }

  Future<void> _onUnitChanged(CoachMassUnit next) async {
    if (next == _unit) return;
    rewriteCoachMassController(
      read: () => _weightController.text,
      write: (v) => _weightController.text = v,
      from: _unit,
      to: next,
    );
    setState(() => _unit = next);
    await CoachToolsPrefsStore.current.setMassUnit(next);
  }

  String _bmiCategoryLabel(AppLocalizations l10n, BmiCategory category) {
    switch (category) {
      case BmiCategory.underweight:
        return l10n.coachToolsBodyCompBmiUnderweight;
      case BmiCategory.normal:
        return l10n.coachToolsBodyCompBmiNormal;
      case BmiCategory.overweight:
        return l10n.coachToolsBodyCompBmiOverweight;
      case BmiCategory.obese:
        return l10n.coachToolsBodyCompBmiObese;
    }
  }

  String _ffmiBandLabel(AppLocalizations l10n, FfmiBand band) {
    switch (band) {
      case FfmiBand.belowAverage:
        return l10n.coachToolsBodyCompBandBelowAverage;
      case FfmiBand.average:
        return l10n.coachToolsBodyCompBandAverage;
      case FfmiBand.aboveAverage:
        return l10n.coachToolsBodyCompBandAboveAverage;
      case FfmiBand.athletic:
        return l10n.coachToolsBodyCompBandAthletic;
      case FfmiBand.advanced:
        return l10n.coachToolsBodyCompBandAdvanced;
      case FfmiBand.uncommon:
        return l10n.coachToolsBodyCompBandUncommon;
    }
  }

  String _bfSourceLabel(AppLocalizations l10n, BodyCompositionResult full) {
    switch (full.estimationMethod) {
      case BodyFatEstimationMethod.measured:
        return l10n.coachToolsBodyCompBodyFatMeasured;
      case BodyFatEstimationMethod.deurenberg:
        return l10n.coachToolsBodyCompBodyFatEstimated;
      case BodyFatEstimationMethod.navy:
        return l10n.coachToolsBodyCompBodyFatNavy;
      case BodyFatEstimationMethod.jacksonPollock3:
        return l10n.coachToolsBodyCompBodyFatJacksonPollock;
    }
  }

  String _mapError(AppLocalizations l10n, String? code) {
    switch (code) {
      case 'height_out_of_range':
        return l10n.coachToolsInvalidBodyCompHeight;
      case 'bodyweight_out_of_range':
        return l10n.coachToolsInvalidBodyCompWeight;
      case 'body_fat_out_of_range':
        return l10n.coachToolsInvalidBodyCompBodyFat;
      case 'age_out_of_range':
        return l10n.coachToolsInvalidBodyCompAge;
      case 'circumference_out_of_range':
      case 'hip_required':
        return l10n.coachToolsInvalidBodyCompCircumference;
      case 'skinfold_out_of_range':
        return l10n.coachToolsInvalidBodyCompSkinfold;
      default:
        return l10n.coachToolsInvalidBodyCompBodyFat;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final unitLabel = coachMassUnitLabel(l10n, _unit);
    final height = parseCoachToolNumber(_heightController.text);
    final weightKg = parseCoachMassToKg(_weightController.text, _unit);
    final bodyFat = parseCoachToolNumber(_bodyFatController.text);
    final age = parseCoachToolNumber(_ageController.text);
    final neck = parseCoachToolNumber(_neckController.text);
    final waist = parseCoachToolNumber(_waistController.text);
    final hip = parseCoachToolNumber(_hipController.text);
    final fold1 = parseCoachToolNumber(_skinfold1Controller.text);
    final fold2 = parseCoachToolNumber(_skinfold2Controller.text);
    final thigh = parseCoachToolNumber(_thighController.text);

    final heightEmpty = _heightController.text.trim().isEmpty;
    final weightEmpty = _weightController.text.trim().isEmpty;

    String? errorText;
    BodyCompositionBmiOnlyResult? bmiOnly;
    BodyCompositionResult? full;

    if (!heightEmpty && (height == null || height <= 0)) {
      errorText = l10n.coachToolsInvalidBodyCompHeight;
    } else if (!weightEmpty && (weightKg == null || weightKg <= 0)) {
      errorText = l10n.coachToolsInvalidBodyCompWeight;
    } else if (height != null && weightKg != null) {
      final sizeError = validateBodyCompositionSizeInputs(
        heightCm: height,
        bodyweightKg: weightKg,
      );
      if (sizeError != null) {
        errorText = _mapError(l10n, sizeError);
      } else {
        try {
          switch (_method) {
            case BodyFatEstimationMethod.measured:
              if (_bodyFatController.text.trim().isEmpty) {
                bmiOnly = calculateBodyCompositionBmiOnly(
                  heightCm: height,
                  bodyweightKg: weightKg,
                  division: _division,
                );
              } else if (bodyFat == null || bodyFat <= 0) {
                errorText = l10n.coachToolsInvalidBodyCompBodyFat;
              } else {
                full = calculateBodyCompositionForMethod(
                  heightCm: height,
                  bodyweightKg: weightKg,
                  division: _division,
                  method: BodyFatEstimationMethod.measured,
                  bodyFatPercent: bodyFat,
                );
              }
            case BodyFatEstimationMethod.deurenberg:
              if (_ageController.text.trim().isEmpty) {
                bmiOnly = calculateBodyCompositionBmiOnly(
                  heightCm: height,
                  bodyweightKg: weightKg,
                  division: _division,
                );
              } else if (age == null || age <= 0) {
                errorText = l10n.coachToolsInvalidBodyCompAge;
              } else {
                full = calculateBodyCompositionForMethod(
                  heightCm: height,
                  bodyweightKg: weightKg,
                  division: _division,
                  method: BodyFatEstimationMethod.deurenberg,
                  ageYears: age,
                );
              }
            case BodyFatEstimationMethod.navy:
              if (_neckController.text.trim().isEmpty ||
                  _waistController.text.trim().isEmpty ||
                  (_division == StrengthDivision.female &&
                      _hipController.text.trim().isEmpty)) {
                bmiOnly = calculateBodyCompositionBmiOnly(
                  heightCm: height,
                  bodyweightKg: weightKg,
                  division: _division,
                );
              } else if (neck == null ||
                  waist == null ||
                  (_division == StrengthDivision.female && hip == null)) {
                errorText = l10n.coachToolsInvalidBodyCompCircumference;
              } else {
                full = calculateBodyCompositionForMethod(
                  heightCm: height,
                  bodyweightKg: weightKg,
                  division: _division,
                  method: BodyFatEstimationMethod.navy,
                  navy: NavyCircumferenceInputs(
                    neckCm: neck,
                    waistCm: waist,
                    hipCm: hip,
                  ),
                );
              }
            case BodyFatEstimationMethod.jacksonPollock3:
              if (_ageController.text.trim().isEmpty ||
                  _skinfold1Controller.text.trim().isEmpty ||
                  _skinfold2Controller.text.trim().isEmpty ||
                  _thighController.text.trim().isEmpty) {
                bmiOnly = calculateBodyCompositionBmiOnly(
                  heightCm: height,
                  bodyweightKg: weightKg,
                  division: _division,
                );
              } else if (age == null ||
                  fold1 == null ||
                  fold2 == null ||
                  thigh == null) {
                errorText = l10n.coachToolsInvalidBodyCompSkinfold;
              } else {
                full = calculateBodyCompositionForMethod(
                  heightCm: height,
                  bodyweightKg: weightKg,
                  division: _division,
                  method: BodyFatEstimationMethod.jacksonPollock3,
                  ageYears: age,
                  jacksonPollock3: JacksonPollock3Inputs(
                    site1Mm: fold1,
                    site2Mm: fold2,
                    thighMm: thigh,
                  ),
                );
              }
          }
        } on ArgumentError catch (e) {
          errorText = _mapError(l10n, e.message?.toString());
        }
      }
    }

    final bmiValue = full?.bmi ?? bmiOnly?.bmi;
    final bmiCategory = full?.bmiCategory ?? bmiOnly?.bmiCategory;
    final bmiText =
        bmiValue == null ? null : formatBodyCompositionNumber(bmiValue);
    final bmiSubtitle =
        bmiCategory == null ? null : _bmiCategoryLabel(l10n, bmiCategory);

    final hasLean = full != null && errorText == null;
    final ffmiText = !hasLean
        ? null
        : l10n.coachToolsBodyCompFfmiValue(
            formatBodyCompositionNumber(full.ffmi),
            formatBodyCompositionNumber(full.normalizedFfmi),
          );
    final ffmiSubtitle = !hasLean
        ? null
        : l10n.coachToolsBodyCompFfmiSubtitle(
            formatCoachMassFromKg(full.fatFreeMassKg, _unit),
            unitLabel,
            formatBodyCompositionNumber(full.bodyFatPercent),
            _bfSourceLabel(l10n, full),
          );
    final bandText = !hasLean ? null : _ffmiBandLabel(l10n, full.ffmiBand);
    final bandSubtitle = !hasLean
        ? null
        : l10n.coachToolsBodyCompBandSubtitle(
            formatBodyCompositionNumber(full.normalizedFfmi),
            formatBodyCompositionNumber(full.fmi),
          );

    final leanHint = errorText == null && bmiOnly != null && !hasLean
        ? l10n.coachToolsBodyCompLeanHint
        : null;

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
                      label: l10n.coachToolsBodyCompHeightLabel,
                      controller: _heightController,
                      suffixText: l10n.coachToolsUnitCm,
                      hint: '178',
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: CoachToolNumericField(
                      label: l10n.coachToolsBodyweightLabel,
                      controller: _weightController,
                      suffixText: unitLabel,
                      hint: _unit == CoachMassUnit.kg ? '80' : '176',
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              CoachToolLabeledDropdown<StrengthDivision>(
                label: l10n.coachToolsDivisionLabel,
                value: _division,
                items: [
                  DropdownMenuItem(
                    value: StrengthDivision.male,
                    child: Text(l10n.coachToolsDivisionMale),
                  ),
                  DropdownMenuItem(
                    value: StrengthDivision.female,
                    child: Text(l10n.coachToolsDivisionFemale),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _division = v);
                },
              ),
              const SizedBox(height: 14),
              CoachToolLabeledDropdown<BodyFatEstimationMethod>(
                label: l10n.coachToolsBodyCompMethodLabel,
                value: _method,
                items: [
                  DropdownMenuItem(
                    value: BodyFatEstimationMethod.measured,
                    child: Text(l10n.coachToolsBodyCompMethodMeasured),
                  ),
                  DropdownMenuItem(
                    value: BodyFatEstimationMethod.deurenberg,
                    child: Text(l10n.coachToolsBodyCompMethodDeurenberg),
                  ),
                  DropdownMenuItem(
                    value: BodyFatEstimationMethod.navy,
                    child: Text(l10n.coachToolsBodyCompMethodNavy),
                  ),
                  DropdownMenuItem(
                    value: BodyFatEstimationMethod.jacksonPollock3,
                    child: Text(l10n.coachToolsBodyCompMethodJacksonPollock3),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _method = v);
                },
              ),
              const SizedBox(height: 14),
              if (_method == BodyFatEstimationMethod.measured)
                CoachToolNumericField(
                  label: l10n.coachToolsBodyCompBodyFatLabel,
                  controller: _bodyFatController,
                  suffixText: l10n.coachToolsUnitPercent,
                  hint: '15',
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() {}),
                ),
              if (_method == BodyFatEstimationMethod.deurenberg)
                CoachToolNumericField(
                  label: l10n.coachToolsBodyCompAgeLabel,
                  controller: _ageController,
                  suffixText: l10n.coachToolsUnitYears,
                  hint: '30',
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() {}),
                ),
              if (_method == BodyFatEstimationMethod.navy) ...[
                CoachToolNumericField(
                  label: l10n.coachToolsBodyCompNeckLabel,
                  controller: _neckController,
                  suffixText: l10n.coachToolsUnitCm,
                  hint: '38',
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 14),
                CoachToolNumericField(
                  label: l10n.coachToolsBodyCompWaistLabel,
                  controller: _waistController,
                  suffixText: l10n.coachToolsUnitCm,
                  hint: '85',
                  onChanged: (_) => setState(() {}),
                ),
                if (_division == StrengthDivision.female) ...[
                  const SizedBox(height: 14),
                  CoachToolNumericField(
                    label: l10n.coachToolsBodyCompHipLabel,
                    controller: _hipController,
                    suffixText: l10n.coachToolsUnitCm,
                    hint: '95',
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ],
              if (_method == BodyFatEstimationMethod.jacksonPollock3) ...[
                CoachToolNumericField(
                  label: l10n.coachToolsBodyCompAgeLabel,
                  controller: _ageController,
                  suffixText: l10n.coachToolsUnitYears,
                  hint: '30',
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 14),
                CoachToolNumericField(
                  label: _division == StrengthDivision.male
                      ? l10n.coachToolsBodyCompSkinfoldChestLabel
                      : l10n.coachToolsBodyCompSkinfoldTricepsLabel,
                  controller: _skinfold1Controller,
                  suffixText: 'mm',
                  hint: '10',
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 14),
                CoachToolNumericField(
                  label: _division == StrengthDivision.male
                      ? l10n.coachToolsBodyCompSkinfoldAbdomenLabel
                      : l10n.coachToolsBodyCompSkinfoldSuprailiacLabel,
                  controller: _skinfold2Controller,
                  suffixText: 'mm',
                  hint: '20',
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 14),
                CoachToolNumericField(
                  label: l10n.coachToolsBodyCompSkinfoldThighLabel,
                  controller: _thighController,
                  suffixText: 'mm',
                  hint: '15',
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultCard(
          label: l10n.coachToolsBodyCompBmiLabel,
          valueText: errorText == null ? bmiText : null,
          subtitle: errorText == null ? bmiSubtitle : null,
          hint: errorText == null ? l10n.coachToolsBodyCompDisclaimer : null,
          errorText: errorText,
          footer: errorText == null && bmiText != null
              ? CoachToolShareButton(
                  shareText: buildCoachToolShareText(
                    label: l10n.coachToolsBodyCompBmiLabel,
                    value: bmiText,
                    subtitle: bmiSubtitle,
                  ),
                )
              : null,
        ),
        const SizedBox(height: 12),
        CoachToolResultCard(
          label: l10n.coachToolsBodyCompFfmiLabel,
          valueText: ffmiText,
          subtitle: ffmiSubtitle ?? leanHint,
          hint: errorText == null && hasLean
              ? l10n.coachToolsBodyCompFormulaHint
              : null,
          footer: ffmiText == null
              ? null
              : CoachToolShareButton(
                  shareText: buildCoachToolShareText(
                    label: l10n.coachToolsBodyCompFfmiLabel,
                    value: ffmiText,
                    subtitle: ffmiSubtitle,
                  ),
                ),
        ),
        const SizedBox(height: 12),
        CoachToolResultCard(
          label: l10n.coachToolsBodyCompBandLabel,
          valueText: bandText,
          subtitle: bandSubtitle,
          hint: errorText == null && hasLean
              ? l10n.coachToolsBodyCompBandHint
              : null,
        ),
      ],
    );
  }
}
