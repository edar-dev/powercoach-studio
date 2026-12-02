import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/coach_mass_unit.dart';
import '../../domain/strength_points.dart';
import 'coach_tool_labeled_dropdown.dart';
import 'coach_tool_mass_unit_dropdown.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_section_card.dart';

/// Live calculator: bodyweight + sex + total → IPF GL / DOTS / Wilks classic+2020.
class PointsCalculatorBody extends StatefulWidget {
  const PointsCalculatorBody({super.key});

  @override
  State<PointsCalculatorBody> createState() => _PointsCalculatorBodyState();
}

class _PointsCalculatorBodyState extends State<PointsCalculatorBody> {
  final _bodyweightController = TextEditingController();
  final _totalController = TextEditingController();
  StrengthDivision _division = StrengthDivision.male;
  CoachMassUnit _unit = CoachMassUnit.kg;

  @override
  void dispose() {
    _bodyweightController.dispose();
    _totalController.dispose();
    super.dispose();
  }

  void _onUnitChanged(CoachMassUnit next) {
    if (next == _unit) return;
    rewriteCoachMassController(
      read: () => _bodyweightController.text,
      write: (v) => _bodyweightController.text = v,
      from: _unit,
      to: next,
    );
    rewriteCoachMassController(
      read: () => _totalController.text,
      write: (v) => _totalController.text = v,
      from: _unit,
      to: next,
    );
    setState(() => _unit = next);
  }

  String _formatPoints(double value) {
    // Display to two decimals — common for meet sheets / coach tools.
    return value.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final unitLabel = coachMassUnitLabel(l10n, _unit);
    final bodyweightKg =
        parseCoachMassToKg(_bodyweightController.text, _unit);
    final totalKg = parseCoachMassToKg(_totalController.text, _unit);

    String? errorText;
    String? ipfText;
    String? dotsText;
    String? wilksClassicText;
    String? wilks2020Text;

    final bodyweightEmpty = _bodyweightController.text.trim().isEmpty;
    final totalEmpty = _totalController.text.trim().isEmpty;

    if (!bodyweightEmpty && (bodyweightKg == null || bodyweightKg <= 0)) {
      errorText = l10n.coachToolsInvalidBodyweight;
    } else if (!totalEmpty && (totalKg == null || totalKg <= 0)) {
      errorText = l10n.coachToolsInvalidTotal;
    } else if (bodyweightKg != null && totalKg != null) {
      final validation = validateStrengthPointsInputs(
        bodyweightKg: bodyweightKg,
        totalKg: totalKg,
      );
      if (validation == 'bodyweight_out_of_range') {
        errorText = l10n.coachToolsInvalidBodyweight;
      } else if (validation == 'total_out_of_range') {
        errorText = l10n.coachToolsInvalidTotal;
      } else {
        ipfText = _formatPoints(
          calculateIpfGlPoints(
            bodyweightKg: bodyweightKg,
            totalKg: totalKg,
            division: _division,
          ),
        );
        dotsText = _formatPoints(
          calculateDotsPoints(
            bodyweightKg: bodyweightKg,
            totalKg: totalKg,
            division: _division,
          ),
        );
        wilksClassicText = _formatPoints(
          calculateWilksPoints(
            bodyweightKg: bodyweightKg,
            totalKg: totalKg,
            division: _division,
          ),
        );
        wilks2020Text = _formatPoints(
          calculateWilks2020Points(
            bodyweightKg: bodyweightKg,
            totalKg: totalKg,
            division: _division,
          ),
        );
      }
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
              CoachToolNumericField(
                label: l10n.coachToolsBodyweightLabel,
                controller: _bodyweightController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '90' : '198',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsTotalLabel,
                controller: _totalController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '600' : '1323',
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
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
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultCard(
          label: l10n.coachToolsIpfGlResultLabel,
          valueText: ipfText,
          hint: errorText == null ? l10n.coachToolsPointsFormulaHint : null,
          errorText: errorText,
        ),
        const SizedBox(height: 12),
        CoachToolResultCard(
          label: l10n.coachToolsDotsResultLabel,
          valueText: dotsText,
        ),
        const SizedBox(height: 12),
        CoachToolResultCard(
          label: l10n.coachToolsWilksResultLabel,
          valueText: wilksClassicText,
          subtitle:
              wilksClassicText != null ? l10n.coachToolsWilksClassicNote : null,
        ),
        const SizedBox(height: 12),
        CoachToolResultCard(
          label: l10n.coachToolsWilks2020ResultLabel,
          valueText: wilks2020Text,
          subtitle:
              wilks2020Text != null ? l10n.coachToolsWilks2020Note : null,
        ),
      ],
    );
  }
}
