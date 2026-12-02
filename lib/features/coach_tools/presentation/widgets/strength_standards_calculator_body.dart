import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/coach_mass_unit.dart';
import '../../domain/strength_standards.dart';
import 'coach_tool_choice_chip.dart';
import 'coach_tool_labeled_dropdown.dart';
import 'coach_tool_mass_unit_dropdown.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_list_card.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';

/// Live calculator: novice→elite RAW standards by BW / sex / lift.
class StrengthStandardsCalculatorBody extends StatefulWidget {
  const StrengthStandardsCalculatorBody({super.key});

  @override
  State<StrengthStandardsCalculatorBody> createState() =>
      _StrengthStandardsCalculatorBodyState();
}

class _StrengthStandardsCalculatorBodyState
    extends State<StrengthStandardsCalculatorBody> {
  final _bwController = TextEditingController();
  final _liftController = TextEditingController();
  StrengthDivision _division = StrengthDivision.male;
  StrengthStandardLift _lift = StrengthStandardLift.squat;
  CoachMassUnit _unit = CoachMassUnit.kg;

  @override
  void initState() {
    super.initState();
    _unit = CoachToolsPrefsStore.current.massUnit;
  }

  @override
  void dispose() {
    _bwController.dispose();
    _liftController.dispose();
    super.dispose();
  }

  Future<void> _onUnitChanged(CoachMassUnit next) async {
    if (next == _unit) return;
    for (final controller in [_bwController, _liftController]) {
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

  String _liftLabel(AppLocalizations l10n, StrengthStandardLift lift) {
    switch (lift) {
      case StrengthStandardLift.squat:
        return l10n.coachToolsLiftSquat;
      case StrengthStandardLift.bench:
        return l10n.coachToolsLiftBench;
      case StrengthStandardLift.deadlift:
        return l10n.coachToolsLiftDeadlift;
    }
  }

  String _levelLabel(AppLocalizations l10n, StrengthStandardLevel level) {
    switch (level) {
      case StrengthStandardLevel.novice:
        return l10n.coachToolsStrengthStandardsLevelNovice;
      case StrengthStandardLevel.intermediate:
        return l10n.coachToolsStrengthStandardsLevelIntermediate;
      case StrengthStandardLevel.advanced:
        return l10n.coachToolsStrengthStandardsLevelAdvanced;
      case StrengthStandardLevel.elite:
        return l10n.coachToolsStrengthStandardsLevelElite;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final unitLabel = coachMassUnitLabel(l10n, _unit);

    final bwKg = parseCoachMassToKg(_bwController.text, _unit);
    final liftKg = parseCoachMassToKg(_liftController.text, _unit);
    final bwEmpty = _bwController.text.trim().isEmpty;
    final liftEmpty = _liftController.text.trim().isEmpty;

    String? errorText;
    StrengthStandardsResult? result;

    if (!bwEmpty && (bwKg == null || bwKg <= 0)) {
      errorText = l10n.coachToolsInvalidStrengthStandardsBw;
    } else if (!liftEmpty && (liftKg == null || liftKg <= 0)) {
      errorText = l10n.coachToolsInvalidStrengthStandardsLift;
    } else if (bwKg != null) {
      final validation = validateStrengthStandardsInputs(
        bodyweightKg: bwKg,
        liftKg: liftEmpty ? null : liftKg,
      );
      if (validation == 'bodyweight_out_of_range') {
        errorText = l10n.coachToolsInvalidStrengthStandardsBw;
      } else if (validation == 'lift_out_of_range') {
        errorText = l10n.coachToolsInvalidStrengthStandardsLift;
      } else {
        result = lookupStrengthStandards(
          division: _division,
          lift: _lift,
          bodyweightKg: bwKg,
          liftKg: liftEmpty ? null : liftKg,
        );
      }
    }

    final resolved = result;
    String? classificationSubtitle;
    if (resolved != null) {
      if (resolved.belowNovice) {
        classificationSubtitle = l10n.coachToolsStrengthStandardsBelowNovice;
      } else if (resolved.classifiedLevel != null) {
        classificationSubtitle = l10n.coachToolsStrengthStandardsYourLevel(
          _levelLabel(l10n, resolved.classifiedLevel!),
        );
      }
    }

    final lines = resolved == null
        ? null
        : [
            if (classificationSubtitle != null) ...[
              Text(
                classificationSubtitle,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: StitchM3Theme.accent,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
            for (final row in resolved.rows)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _levelLabel(l10n, row.level),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: resolved.classifiedLevel == row.level
                            ? StitchM3Theme.accent
                            : StitchMobileColors.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '${formatCoachMassFromKg(row.loadKg, _unit)} $unitLabel',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: resolved.classifiedLevel == row.level
                          ? StitchM3Theme.accent
                          : StitchMobileColors.onSurface,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
          ];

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
              Text(
                l10n.coachToolsStrengthStandardsLiftLabel,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: StitchMobileColors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final lift in StrengthStandardLift.values)
                    CoachToolChoiceChip(
                      label: _liftLabel(l10n, lift),
                      selected: _lift == lift,
                      onTap: () => setState(() => _lift = lift),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsBodyweightLabel,
                controller: _bwController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '90' : '198',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsStrengthStandardsYourLiftLabel,
                controller: _liftController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '160' : '353',
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultListCard(
          label: l10n.coachToolsStrengthStandardsResultLabel,
          lines: lines,
          errorText: errorText,
          hint: errorText == null
              ? l10n.coachToolsStrengthStandardsFormulaHint
              : null,
          footer: resolved == null
              ? null
              : CoachToolShareButton(
                  shareText: buildCoachToolShareText(
                    label: l10n.coachToolsStrengthStandardsResultLabel,
                    value: [
                      ?classificationSubtitle,
                      for (final row in resolved.rows)
                        '${_levelLabel(l10n, row.level)}: '
                            '${formatCoachMassFromKg(row.loadKg, _unit)} '
                            '$unitLabel',
                    ].join('\n'),
                    subtitle: l10n.coachToolsStrengthStandardsFormulaHint,
                  ),
                ),
        ),
      ],
    );
  }
}
