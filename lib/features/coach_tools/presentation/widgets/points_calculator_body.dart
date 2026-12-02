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

/// Live calculator: bodyweight + sex + total → IPF GL / DOTS / Wilks classic+2020.
class PointsCalculatorBody extends StatefulWidget {
  const PointsCalculatorBody({super.key});

  @override
  State<PointsCalculatorBody> createState() => _PointsCalculatorBodyState();
}

class _PointsCalculatorBodyState extends State<PointsCalculatorBody> {
  final _bodyweightController = TextEditingController();
  final _totalController = TextEditingController();
  final _squatController = TextEditingController();
  final _benchController = TextEditingController();
  final _deadliftController = TextEditingController();
  StrengthDivision _division = StrengthDivision.male;
  CoachMassUnit _unit = CoachMassUnit.kg;
  bool _syncingTotalFromLifts = false;

  @override
  void initState() {
    super.initState();
    _unit = CoachToolsPrefsStore.current.massUnit;
  }

  @override
  void dispose() {
    _bodyweightController.dispose();
    _totalController.dispose();
    _squatController.dispose();
    _benchController.dispose();
    _deadliftController.dispose();
    super.dispose();
  }

  Future<void> _onUnitChanged(CoachMassUnit next) async {
    if (next == _unit) return;
    for (final controller in [
      _bodyweightController,
      _totalController,
      _squatController,
      _benchController,
      _deadliftController,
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

  void _onLiftChanged() {
    final squat = parseCoachMassToKg(_squatController.text, _unit);
    final bench = parseCoachMassToKg(_benchController.text, _unit);
    final dead = parseCoachMassToKg(_deadliftController.text, _unit);
    final hasAny = (squat != null && squat > 0) ||
        (bench != null && bench > 0) ||
        (dead != null && dead > 0);
    if (!hasAny) {
      setState(() {});
      return;
    }
    final sumKg = (squat != null && squat > 0 ? squat : 0.0) +
        (bench != null && bench > 0 ? bench : 0.0) +
        (dead != null && dead > 0 ? dead : 0.0);
    _syncingTotalFromLifts = true;
    _totalController.text = formatCoachMassFromKg(sumKg, _unit);
    _syncingTotalFromLifts = false;
    setState(() {});
  }

  String _formatPoints(double value) {
    return value.toStringAsFixed(2);
  }

  String _liftPointsOrDash(double? value) =>
      value == null ? '—' : _formatPoints(value);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final unitLabel = coachMassUnitLabel(l10n, _unit);
    final bodyweightKg =
        parseCoachMassToKg(_bodyweightController.text, _unit);
    final totalKg = parseCoachMassToKg(_totalController.text, _unit);
    final squatKg = parseCoachMassToKg(_squatController.text, _unit);
    final benchKg = parseCoachMassToKg(_benchController.text, _unit);
    final deadKg = parseCoachMassToKg(_deadliftController.text, _unit);

    String? errorText;
    String? ipfText;
    String? dotsText;
    String? wilksClassicText;
    String? wilks2020Text;
    String? liftBreakdown;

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
        final ipf = calculateStrengthPointsBreakdown(
          formula: StrengthPointsFormula.ipfGl,
          bodyweightKg: bodyweightKg,
          division: _division,
          squatKg: squatKg,
          benchKg: benchKg,
          deadliftKg: deadKg,
          totalKgOverride: totalKg,
        );
        final dots = calculateStrengthPointsBreakdown(
          formula: StrengthPointsFormula.dots,
          bodyweightKg: bodyweightKg,
          division: _division,
          squatKg: squatKg,
          benchKg: benchKg,
          deadliftKg: deadKg,
          totalKgOverride: totalKg,
        );
        final wilksClassic = calculateStrengthPointsBreakdown(
          formula: StrengthPointsFormula.wilksClassic,
          bodyweightKg: bodyweightKg,
          division: _division,
          squatKg: squatKg,
          benchKg: benchKg,
          deadliftKg: deadKg,
          totalKgOverride: totalKg,
        );
        final wilks2020 = calculateStrengthPointsBreakdown(
          formula: StrengthPointsFormula.wilks2020,
          bodyweightKg: bodyweightKg,
          division: _division,
          squatKg: squatKg,
          benchKg: benchKg,
          deadliftKg: deadKg,
          totalKgOverride: totalKg,
        );

        ipfText = _formatPoints(ipf.totalPoints);
        dotsText = _formatPoints(dots.totalPoints);
        wilksClassicText = _formatPoints(wilksClassic.totalPoints);
        wilks2020Text = _formatPoints(wilks2020.totalPoints);

        if (ipf.hasLiftBreakdown) {
          liftBreakdown = l10n.coachToolsPointsLiftBreakdown(
            _liftPointsOrDash(ipf.squatPoints),
            _liftPointsOrDash(ipf.benchPoints),
            _liftPointsOrDash(ipf.deadliftPoints),
          );
        }
      }
    }

    Widget? shareFooter(String label, String? value, {String? subtitle}) {
      if (value == null) return null;
      return CoachToolShareButton(
        shareText: buildCoachToolShareText(
          label: label,
          value: value,
          subtitle: subtitle,
        ),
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
                textInputAction: TextInputAction.next,
                onChanged: (_) {
                  if (_syncingTotalFromLifts) return;
                  setState(() {});
                },
              ),
              const SizedBox(height: 14),
              Text(
                l10n.coachToolsPointsLiftFieldsHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              CoachToolNumericField(
                label: l10n.coachToolsPointsSquatLabel,
                controller: _squatController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '200' : '440',
                onChanged: (_) => _onLiftChanged(),
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsPointsBenchLabel,
                controller: _benchController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '140' : '308',
                onChanged: (_) => _onLiftChanged(),
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsPointsDeadliftLabel,
                controller: _deadliftController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '260' : '573',
                textInputAction: TextInputAction.done,
                onChanged: (_) => _onLiftChanged(),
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
          subtitle: liftBreakdown,
          hint: errorText == null ? l10n.coachToolsPointsFormulaHint : null,
          errorText: errorText,
          footer: shareFooter(
            l10n.coachToolsIpfGlResultLabel,
            ipfText,
            subtitle: liftBreakdown,
          ),
        ),
        const SizedBox(height: 12),
        CoachToolResultCard(
          label: l10n.coachToolsDotsResultLabel,
          valueText: dotsText,
          footer: shareFooter(l10n.coachToolsDotsResultLabel, dotsText),
        ),
        const SizedBox(height: 12),
        CoachToolResultCard(
          label: l10n.coachToolsWilksResultLabel,
          valueText: wilksClassicText,
          subtitle:
              wilksClassicText != null ? l10n.coachToolsWilksClassicNote : null,
          footer: shareFooter(
            l10n.coachToolsWilksResultLabel,
            wilksClassicText,
            subtitle: l10n.coachToolsWilksClassicNote,
          ),
        ),
        const SizedBox(height: 12),
        CoachToolResultCard(
          label: l10n.coachToolsWilks2020ResultLabel,
          valueText: wilks2020Text,
          subtitle:
              wilks2020Text != null ? l10n.coachToolsWilks2020Note : null,
          footer: shareFooter(
            l10n.coachToolsWilks2020ResultLabel,
            wilks2020Text,
            subtitle: l10n.coachToolsWilks2020Note,
          ),
        ),
      ],
    );
  }
}
