import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/coach_mass_unit.dart';
import '../../domain/points_compare.dart';
import 'coach_tool_labeled_dropdown.dart';
import 'coach_tool_mass_unit_dropdown.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_list_card.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';

/// Live calculator: side-by-side IPF GL / DOTS / Wilks for one or two athletes.
class PointsCompareCalculatorBody extends StatefulWidget {
  const PointsCompareCalculatorBody({super.key});

  @override
  State<PointsCompareCalculatorBody> createState() =>
      _PointsCompareCalculatorBodyState();
}

class _PointsCompareCalculatorBodyState
    extends State<PointsCompareCalculatorBody> {
  final _bwAController = TextEditingController();
  final _totalAController = TextEditingController();
  final _bwBController = TextEditingController();
  final _totalBController = TextEditingController();
  StrengthDivision _divisionA = StrengthDivision.male;
  StrengthDivision _divisionB = StrengthDivision.male;
  CoachMassUnit _unit = CoachMassUnit.kg;

  @override
  void initState() {
    super.initState();
    _unit = CoachToolsPrefsStore.current.massUnit;
  }

  @override
  void dispose() {
    _bwAController.dispose();
    _totalAController.dispose();
    _bwBController.dispose();
    _totalBController.dispose();
    super.dispose();
  }

  Future<void> _onUnitChanged(CoachMassUnit next) async {
    if (next == _unit) return;
    for (final controller in [
      _bwAController,
      _totalAController,
      _bwBController,
      _totalBController,
    ]) {
      rewriteCoachMassController(
        read: () => controller.text,
        write: (v) => controller.text = v,
        from: _unit,
        to: next,
      );
    }
    setState(() => _unit = next);
    await CoachToolsPrefsStore.current.setMassUnit(next);
  }

  String _formatPoints(double value) => value.toStringAsFixed(2);

  String _formulaLabel(AppLocalizations l10n, StrengthPointsFormula formula) {
    switch (formula) {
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

  String _formatSignedDelta(double delta) {
    final abs = _formatPoints(delta.abs());
    if (delta > 0) return '+$abs';
    if (delta < 0) return '-$abs';
    return abs;
  }

  String _rowText(AppLocalizations l10n, PointsCompareRow row) {
    final name = _formulaLabel(l10n, row.formula);
    if (row.pointsB == null || row.delta == null) {
      return l10n.coachToolsPointsCompareRowSingle(
        name,
        _formatPoints(row.pointsA),
      );
    }
    return l10n.coachToolsPointsCompareRowCompare(
      name,
      _formatPoints(row.pointsA),
      _formatPoints(row.pointsB!),
      _formatSignedDelta(row.delta!),
    );
  }

  Widget _athleteSection({
    required AppLocalizations l10n,
    required String title,
    required String? hint,
    required TextEditingController bwController,
    required TextEditingController totalController,
    required StrengthDivision division,
    required ValueChanged<StrengthDivision> onDivisionChanged,
    required String unitLabel,
  }) {
    return CoachToolSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: StitchMobileColors.onSurface,
                  fontWeight: FontWeight.w800,
                ),
          ),
          if (hint != null) ...[
            const SizedBox(height: 6),
            Text(
              hint,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: StitchMobileColors.onSurfaceVariant,
                  ),
            ),
          ],
          const SizedBox(height: 14),
          CoachToolLabeledDropdown<StrengthDivision>(
            label: l10n.coachToolsDivisionLabel,
            value: division,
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
              if (v != null) onDivisionChanged(v);
            },
          ),
          const SizedBox(height: 14),
          CoachToolNumericField(
            label: l10n.coachToolsBodyweightLabel,
            controller: bwController,
            suffixText: unitLabel,
            hint: _unit == CoachMassUnit.kg ? '90' : '198',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          CoachToolNumericField(
            label: l10n.coachToolsTotalLabel,
            controller: totalController,
            suffixText: unitLabel,
            hint: _unit == CoachMassUnit.kg ? '600' : '1323',
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final unitLabel = coachMassUnitLabel(l10n, _unit);

    final bwA = parseCoachMassToKg(_bwAController.text, _unit);
    final totalA = parseCoachMassToKg(_totalAController.text, _unit);
    final bwB = parseCoachMassToKg(_bwBController.text, _unit);
    final totalB = parseCoachMassToKg(_totalBController.text, _unit);

    final bwAEmpty = _bwAController.text.trim().isEmpty;
    final totalAEmpty = _totalAController.text.trim().isEmpty;
    final bwBEmpty = _bwBController.text.trim().isEmpty;
    final totalBEmpty = _totalBController.text.trim().isEmpty;
    final athleteBEmpty = bwBEmpty && totalBEmpty;
    final athleteBPartial = !athleteBEmpty && (bwBEmpty || totalBEmpty);

    String? errorText;
    PointsCompareResult? result;

    if (!bwAEmpty && (bwA == null || bwA <= 0)) {
      errorText = l10n.coachToolsInvalidBodyweight;
    } else if (!totalAEmpty && (totalA == null || totalA <= 0)) {
      errorText = l10n.coachToolsInvalidTotal;
    } else if (athleteBPartial) {
      errorText = l10n.coachToolsPointsCompareAthleteBIncomplete;
    } else if (!bwBEmpty && (bwB == null || bwB <= 0)) {
      errorText = l10n.coachToolsInvalidBodyweight;
    } else if (!totalBEmpty && (totalB == null || totalB <= 0)) {
      errorText = l10n.coachToolsInvalidTotal;
    } else if (bwA != null && totalA != null) {
      final errorA = validatePointsCompareAthlete(
        bodyweightKg: bwA,
        totalKg: totalA,
      );
      if (errorA == 'bodyweight_out_of_range') {
        errorText = l10n.coachToolsInvalidBodyweight;
      } else if (errorA == 'total_out_of_range') {
        errorText = l10n.coachToolsInvalidTotal;
      } else {
        PointsCompareAthlete? athleteB;
        if (!athleteBEmpty && bwB != null && totalB != null) {
          final errorB = validatePointsCompareAthlete(
            bodyweightKg: bwB,
            totalKg: totalB,
          );
          if (errorB == 'bodyweight_out_of_range') {
            errorText = l10n.coachToolsInvalidBodyweight;
          } else if (errorB == 'total_out_of_range') {
            errorText = l10n.coachToolsInvalidTotal;
          } else {
            athleteB = PointsCompareAthlete(
              bodyweightKg: bwB,
              totalKg: totalB,
              division: _divisionB,
            );
          }
        }
        if (errorText == null) {
          result = compareStrengthPoints(
            athleteA: PointsCompareAthlete(
              bodyweightKg: bwA,
              totalKg: totalA,
              division: _divisionA,
            ),
            athleteB: athleteB,
          );
        }
      }
    }

    final resolved = result;
    final lines = resolved == null
        ? null
        : [
            for (final row in resolved.rows)
              Text(
                _rowText(l10n, row),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: StitchMobileColors.onSurface,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                ),
              ),
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CoachToolSectionCard(
          child: CoachToolMassUnitDropdown(
            value: _unit,
            onChanged: _onUnitChanged,
          ),
        ),
        const SizedBox(height: 12),
        _athleteSection(
          l10n: l10n,
          title: l10n.coachToolsPointsCompareAthleteALabel,
          hint: null,
          bwController: _bwAController,
          totalController: _totalAController,
          division: _divisionA,
          onDivisionChanged: (v) => setState(() => _divisionA = v),
          unitLabel: unitLabel,
        ),
        const SizedBox(height: 12),
        _athleteSection(
          l10n: l10n,
          title: l10n.coachToolsPointsCompareAthleteBLabel,
          hint: l10n.coachToolsPointsCompareAthleteBOptionalHint,
          bwController: _bwBController,
          totalController: _totalBController,
          division: _divisionB,
          onDivisionChanged: (v) => setState(() => _divisionB = v),
          unitLabel: unitLabel,
        ),
        const SizedBox(height: 20),
        CoachToolResultListCard(
          label: l10n.coachToolsPointsCompareResultLabel,
          lines: lines,
          errorText: errorText,
          hint: errorText == null
              ? l10n.coachToolsPointsCompareFormulaHint
              : null,
          footer: resolved == null
              ? null
              : CoachToolShareButton(
                  shareText: buildCoachToolShareText(
                    label: l10n.coachToolsPointsCompareResultLabel,
                    value: [
                      for (final row in resolved.rows) _rowText(l10n, row),
                    ].join('\n'),
                  ),
                ),
        ),
      ],
    );
  }
}
