import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/body_composition.dart';
import 'coach_tool_labeled_dropdown.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_section_card.dart';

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

  StrengthDivision _division = StrengthDivision.male;

  @override
  void dispose() {
    _heightController.dispose();
    _weightController.dispose();
    _bodyFatController.dispose();
    _ageController.dispose();
    super.dispose();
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final height = parseCoachToolNumber(_heightController.text);
    final weight = parseCoachToolNumber(_weightController.text);
    final bodyFat = parseCoachToolNumber(_bodyFatController.text);
    final age = parseCoachToolNumber(_ageController.text);

    final heightEmpty = _heightController.text.trim().isEmpty;
    final weightEmpty = _weightController.text.trim().isEmpty;
    final bodyFatEmpty = _bodyFatController.text.trim().isEmpty;
    final ageEmpty = _ageController.text.trim().isEmpty;

    String? errorText;
    BodyCompositionBmiOnlyResult? bmiOnly;
    BodyCompositionResult? full;

    if (!heightEmpty && (height == null || height <= 0)) {
      errorText = l10n.coachToolsInvalidBodyCompHeight;
    } else if (!weightEmpty && (weight == null || weight <= 0)) {
      errorText = l10n.coachToolsInvalidBodyCompWeight;
    } else if (!bodyFatEmpty && (bodyFat == null || bodyFat <= 0)) {
      errorText = l10n.coachToolsInvalidBodyCompBodyFat;
    } else if (!ageEmpty && (age == null || age <= 0)) {
      errorText = l10n.coachToolsInvalidBodyCompAge;
    } else if (height != null && weight != null) {
      final sizeError = validateBodyCompositionSizeInputs(
        heightCm: height,
        bodyweightKg: weight,
      );
      if (sizeError == 'height_out_of_range') {
        errorText = l10n.coachToolsInvalidBodyCompHeight;
      } else if (sizeError == 'bodyweight_out_of_range') {
        errorText = l10n.coachToolsInvalidBodyCompWeight;
      } else {
        final leanError = validateBodyCompositionLeanInputs(
          bodyFatPercent: bodyFatEmpty ? null : bodyFat,
          ageYears: ageEmpty ? null : age,
          requireLeanInputs: false,
        );
        if (leanError == 'body_fat_out_of_range') {
          errorText = l10n.coachToolsInvalidBodyCompBodyFat;
        } else if (leanError == 'age_out_of_range') {
          errorText = l10n.coachToolsInvalidBodyCompAge;
        } else if (!bodyFatEmpty || !ageEmpty) {
          try {
            full = calculateBodyComposition(
              heightCm: height,
              bodyweightKg: weight,
              division: _division,
              bodyFatPercent: bodyFatEmpty ? null : bodyFat,
              ageYears: ageEmpty ? null : age,
            );
          } on ArgumentError catch (e) {
            final code = e.message?.toString();
            if (code == 'body_fat_out_of_range') {
              errorText = l10n.coachToolsInvalidBodyCompBodyFat;
            } else if (code == 'age_out_of_range') {
              errorText = l10n.coachToolsInvalidBodyCompAge;
            } else {
              errorText = l10n.coachToolsInvalidBodyCompBodyFat;
            }
          }
        } else {
          bmiOnly = calculateBodyCompositionBmiOnly(
            heightCm: height,
            bodyweightKg: weight,
            division: _division,
          );
        }
      }
    }

    final bmiValue = full?.bmi ?? bmiOnly?.bmi;
    final bmiCategory = full?.bmiCategory ?? bmiOnly?.bmiCategory;
    final bmiText =
        bmiValue == null ? null : formatBodyCompositionNumber(bmiValue);
    final bmiSubtitle = bmiCategory == null
        ? null
        : _bmiCategoryLabel(l10n, bmiCategory);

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
            formatBodyCompositionNumber(full.fatFreeMassKg),
            formatBodyCompositionNumber(full.bodyFatPercent),
            full.bodyFatSource == BodyFatSource.estimated
                ? l10n.coachToolsBodyCompBodyFatEstimated
                : l10n.coachToolsBodyCompBodyFatMeasured,
          );
    final bandText = !hasLean ? null : _ffmiBandLabel(l10n, full.ffmiBand);
    final bandSubtitle = !hasLean
        ? null
        : l10n.coachToolsBodyCompBandSubtitle(
            formatBodyCompositionNumber(full.normalizedFfmi),
            formatBodyCompositionNumber(full.fmi),
          );

    final leanHint = errorText == null &&
            bmiOnly != null &&
            bodyFatEmpty &&
            ageEmpty
        ? l10n.coachToolsBodyCompLeanHint
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CoachToolSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                      suffixText: l10n.coachToolsUnitKg,
                      hint: '80',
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
              Row(
                children: [
                  Expanded(
                    child: CoachToolNumericField(
                      label: l10n.coachToolsBodyCompBodyFatLabel,
                      controller: _bodyFatController,
                      suffixText: l10n.coachToolsUnitPercent,
                      hint: '15',
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: CoachToolNumericField(
                      label: l10n.coachToolsBodyCompAgeLabel,
                      controller: _ageController,
                      suffixText: l10n.coachToolsUnitYears,
                      hint: '30',
                      textInputAction: TextInputAction.done,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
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
        ),
        const SizedBox(height: 12),
        CoachToolResultCard(
          label: l10n.coachToolsBodyCompFfmiLabel,
          valueText: ffmiText,
          subtitle: ffmiSubtitle ?? leanHint,
          hint: errorText == null && hasLean
              ? l10n.coachToolsBodyCompFormulaHint
              : null,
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
