import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/coach_mass_unit.dart';
import '../../domain/strength_points.dart';
import 'coach_tool_labeled_dropdown.dart';
import 'coach_tool_mass_unit_dropdown.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';

/// Modes for the ideal BW / points-target calculator.
enum PointsTargetMode {
  /// Sex + BW + formula + target points → required competition total.
  requiredTotal,

  /// Sex + total + formula + target points → BW inside published clamps.
  requiredBodyweight,
}

/// Live calculator: invert IPF GL / DOTS / Wilks for total or bodyweight goals.
class PointsTargetCalculatorBody extends StatefulWidget {
  const PointsTargetCalculatorBody({super.key});

  @override
  State<PointsTargetCalculatorBody> createState() =>
      _PointsTargetCalculatorBodyState();
}

class _PointsTargetCalculatorBodyState
    extends State<PointsTargetCalculatorBody> {
  final _bodyweightController = TextEditingController();
  final _totalController = TextEditingController();
  final _targetPointsController = TextEditingController();

  PointsTargetMode _mode = PointsTargetMode.requiredTotal;
  StrengthDivision _division = StrengthDivision.male;
  StrengthPointsFormula _formula = StrengthPointsFormula.ipfGl;
  CoachMassUnit _unit = CoachMassUnit.kg;

  @override
  void initState() {
    super.initState();
    _unit = CoachToolsPrefsStore.current.massUnit;
  }

  @override
  void dispose() {
    _bodyweightController.dispose();
    _totalController.dispose();
    _targetPointsController.dispose();
    super.dispose();
  }

  Future<void> _onUnitChanged(CoachMassUnit next) async {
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
    await CoachToolsPrefsStore.current.setMassUnit(next);
  }

  String _formatMassFromKg(double kg) => formatCoachMassFromKg(kg, _unit);

  String _formatPoints(double value) => value.toStringAsFixed(2);

  String _formulaLabel(AppLocalizations l10n) {
    switch (_formula) {
      case StrengthPointsFormula.ipfGl:
        return l10n.coachToolsIpfGlResultLabel;
      case StrengthPointsFormula.dots:
        return l10n.coachToolsDotsResultLabel;
      case StrengthPointsFormula.wilksClassic:
        return l10n.coachToolsWilksResultLabel;
      case StrengthPointsFormula.wilks2020:
        return l10n.coachToolsWilks2020ResultLabel;
    }
  }

  String? _formulaSubtitle(AppLocalizations l10n) {
    switch (_formula) {
      case StrengthPointsFormula.wilksClassic:
        return l10n.coachToolsWilksClassicNote;
      case StrengthPointsFormula.wilks2020:
        return l10n.coachToolsWilks2020Note;
      case StrengthPointsFormula.ipfGl:
      case StrengthPointsFormula.dots:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final unitLabel = coachMassUnitLabel(l10n, _unit);
    final needsBodyweight = _mode == PointsTargetMode.requiredTotal;
    final needsTotal = _mode == PointsTargetMode.requiredBodyweight;

    final bodyweightKg =
        parseCoachMassToKg(_bodyweightController.text, _unit);
    final totalKg = parseCoachMassToKg(_totalController.text, _unit);
    final targetPoints = parseCoachToolNumber(_targetPointsController.text);

    final bodyweightEmpty = _bodyweightController.text.trim().isEmpty;
    final totalEmpty = _totalController.text.trim().isEmpty;
    final targetEmpty = _targetPointsController.text.trim().isEmpty;

    String? errorText;
    String? valueText;
    String? subtitle;
    String? hint;

    if (!targetEmpty && (targetPoints == null || targetPoints <= 0)) {
      errorText = l10n.coachToolsInvalidTargetPoints;
    } else if (targetPoints != null &&
        validateTargetPointsInput(targetPoints) != null) {
      errorText = l10n.coachToolsInvalidTargetPoints;
    } else if (needsBodyweight &&
        !bodyweightEmpty &&
        (bodyweightKg == null || bodyweightKg <= 0)) {
      errorText = l10n.coachToolsInvalidBodyweight;
    } else if (needsBodyweight &&
        bodyweightKg != null &&
        validateStrengthPointsInputs(
              bodyweightKg: bodyweightKg,
              totalKg: 1.0,
            ) ==
            'bodyweight_out_of_range') {
      errorText = l10n.coachToolsInvalidBodyweight;
    } else if (needsTotal && !totalEmpty && (totalKg == null || totalKg <= 0)) {
      errorText = l10n.coachToolsInvalidTotal;
    } else if (needsTotal &&
        totalKg != null &&
        validateStrengthPointsInputs(
              bodyweightKg: kMinBodyweightKg,
              totalKg: totalKg,
            ) ==
            'total_out_of_range') {
      errorText = l10n.coachToolsInvalidTotal;
    } else if (targetPoints != null) {
      if (_mode == PointsTargetMode.requiredTotal && bodyweightKg != null) {
        final requiredTotal = requiredTotalForTargetPoints(
          bodyweightKg: bodyweightKg,
          targetPoints: targetPoints,
          division: _division,
          formula: _formula,
        );
        if (!requiredTotal.isFinite ||
            requiredTotal <= kMinTotalKg ||
            requiredTotal > kMaxTotalKg) {
          errorText = l10n.coachToolsPointsTargetUnreachable;
        } else {
          valueText = l10n.coachToolsResultMass(
            _formatMassFromKg(requiredTotal),
            unitLabel,
          );
          hint = l10n.coachToolsPointsTargetTotalHint(
            _formatPoints(targetPoints),
            _formulaLabel(l10n),
          );
          subtitle = _formulaSubtitle(l10n);
        }
      } else if (_mode == PointsTargetMode.requiredBodyweight &&
          totalKg != null) {
        final solved = solveBodyweightForTargetPoints(
          totalKg: totalKg,
          targetPoints: targetPoints,
          division: _division,
          formula: _formula,
        );
        if (!solved.isOk) {
          errorText = l10n.coachToolsPointsTargetUnreachable;
        } else {
          valueText = l10n.coachToolsResultMass(
            _formatMassFromKg(solved.bodyweightKg!),
            unitLabel,
          );
          final clamp = strengthPointsBodyweightClamp(
            formula: _formula,
            division: _division,
          );
          hint = l10n.coachToolsPointsTargetBwHint(
            _formatPoints(targetPoints),
            _formulaLabel(l10n),
            _formatMassFromKg(clamp.minKg),
            _formatMassFromKg(clamp.maxKg),
          );
          subtitle = _formulaSubtitle(l10n);
        }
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
              CoachToolLabeledDropdown<PointsTargetMode>(
                label: l10n.coachToolsPointsTargetModeLabel,
                value: _mode,
                items: [
                  DropdownMenuItem(
                    value: PointsTargetMode.requiredTotal,
                    child: Text(l10n.coachToolsPointsTargetModeTotal),
                  ),
                  DropdownMenuItem(
                    value: PointsTargetMode.requiredBodyweight,
                    child: Text(l10n.coachToolsPointsTargetModeBodyweight),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _mode = v);
                },
              ),
              const SizedBox(height: 14),
              CoachToolLabeledDropdown<StrengthPointsFormula>(
                label: l10n.coachToolsPointsTargetFormulaLabel,
                value: _formula,
                items: [
                  DropdownMenuItem(
                    value: StrengthPointsFormula.ipfGl,
                    child: Text(l10n.coachToolsIpfGlResultLabel),
                  ),
                  DropdownMenuItem(
                    value: StrengthPointsFormula.dots,
                    child: Text(l10n.coachToolsDotsResultLabel),
                  ),
                  DropdownMenuItem(
                    value: StrengthPointsFormula.wilksClassic,
                    child: Text(l10n.coachToolsWilksResultLabel),
                  ),
                  DropdownMenuItem(
                    value: StrengthPointsFormula.wilks2020,
                    child: Text(l10n.coachToolsWilks2020ResultLabel),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _formula = v);
                },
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
              if (needsBodyweight)
                CoachToolNumericField(
                  label: l10n.coachToolsBodyweightLabel,
                  controller: _bodyweightController,
                  suffixText: unitLabel,
                  hint: _unit == CoachMassUnit.kg ? '90' : '198',
                  onChanged: (_) => setState(() {}),
                ),
              if (needsTotal)
                CoachToolNumericField(
                  label: l10n.coachToolsTotalLabel,
                  controller: _totalController,
                  suffixText: unitLabel,
                  hint: _unit == CoachMassUnit.kg ? '600' : '1323',
                  onChanged: (_) => setState(() {}),
                ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsTargetPointsLabel,
                controller: _targetPointsController,
                hint: _formula == StrengthPointsFormula.ipfGl ? '100' : '400',
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultCard(
          label: needsBodyweight
              ? l10n.coachToolsPointsTargetTotalResultLabel
              : l10n.coachToolsPointsTargetBwResultLabel,
          valueText: valueText,
          subtitle: subtitle,
          hint: errorText == null
              ? (hint ?? l10n.coachToolsPointsTargetFormulaHint)
              : null,
          errorText: errorText,
          footer: valueText == null
              ? null
              : CoachToolShareButton(
                  shareText: buildCoachToolShareText(
                    label: needsBodyweight
                        ? l10n.coachToolsPointsTargetTotalResultLabel
                        : l10n.coachToolsPointsTargetBwResultLabel,
                    value: valueText,
                    subtitle: subtitle,
                  ),
                ),
        ),
      ],
    );
  }
}
