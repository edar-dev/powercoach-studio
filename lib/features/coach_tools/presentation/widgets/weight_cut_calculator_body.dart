import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/coach_mass_unit.dart';
import '../../domain/weight_cut.dart';
import 'coach_tool_choice_chip.dart';
import 'coach_tool_mass_unit_dropdown.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_list_card.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';

const _kDayPresets = [1, 2, 3, 7, 14, 21];

/// Live calculator: educational weigh-in / weight-cut pacing estimate.
class WeightCutCalculatorBody extends StatefulWidget {
  const WeightCutCalculatorBody({super.key});

  @override
  State<WeightCutCalculatorBody> createState() =>
      _WeightCutCalculatorBodyState();
}

class _WeightCutCalculatorBodyState extends State<WeightCutCalculatorBody> {
  final _currentBwController = TextEditingController();
  final _targetController = TextEditingController();
  final _daysController = TextEditingController(text: '7');
  CoachMassUnit _unit = CoachMassUnit.kg;
  int _daysToWeighIn = 7;

  @override
  void initState() {
    super.initState();
    _unit = CoachToolsPrefsStore.current.massUnit;
  }

  @override
  void dispose() {
    _currentBwController.dispose();
    _targetController.dispose();
    _daysController.dispose();
    super.dispose();
  }

  Future<void> _onUnitChanged(CoachMassUnit next) async {
    if (next == _unit) return;
    for (final controller in [_currentBwController, _targetController]) {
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

  void _setDays(int days) {
    setState(() {
      _daysToWeighIn = days;
      _daysController.text = '$days';
    });
  }

  void _onDaysFieldChanged(String raw) {
    final parsed = int.tryParse(raw.trim());
    setState(() {
      if (parsed != null) _daysToWeighIn = parsed;
    });
  }

  String _paceBandLabel(AppLocalizations l10n, WeightCutPaceBand band) {
    switch (band) {
      case WeightCutPaceBand.moderate:
        return l10n.coachToolsWeightCutPaceModerate;
      case WeightCutPaceBand.aggressive:
        return l10n.coachToolsWeightCutPaceAggressive;
      case WeightCutPaceBand.extreme:
        return l10n.coachToolsWeightCutPaceExtreme;
    }
  }

  static String _formatMass(double kg, CoachMassUnit unit) {
    return formatCoachMassFromKg(kg, unit);
  }

  static String _formatPercent(double percent) {
    if ((percent - percent.roundToDouble()).abs() < 0.05) {
      return percent.round().toString();
    }
    return percent.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final unitLabel = coachMassUnitLabel(l10n, _unit);

    final currentBwKg = parseCoachMassToKg(_currentBwController.text, _unit);
    final targetKg = parseCoachMassToKg(_targetController.text, _unit);
    final currentEmpty = _currentBwController.text.trim().isEmpty;
    final targetEmpty = _targetController.text.trim().isEmpty;
    final daysEmpty = _daysController.text.trim().isEmpty;

    String? errorText;
    WeightCutEstimate? estimate;

    if (!currentEmpty && (currentBwKg == null || currentBwKg <= 0)) {
      errorText = l10n.coachToolsInvalidWeightCutCurrentBw;
    } else if (!targetEmpty && (targetKg == null || targetKg <= 0)) {
      errorText = l10n.coachToolsInvalidWeightCutTarget;
    } else if (!daysEmpty && int.tryParse(_daysController.text.trim()) == null) {
      errorText = l10n.coachToolsInvalidWeightCutDays;
    } else if (currentBwKg != null && targetKg != null && !daysEmpty) {
      final validation = validateWeightCutInputs(
        currentBwKg: currentBwKg,
        targetClassKg: targetKg,
        daysToWeighIn: _daysToWeighIn,
      );
      if (validation == 'current_bw_out_of_range') {
        errorText = l10n.coachToolsInvalidWeightCutCurrentBw;
      } else if (validation == 'target_out_of_range') {
        errorText = l10n.coachToolsInvalidWeightCutTarget;
      } else if (validation == 'days_out_of_range') {
        errorText = l10n.coachToolsInvalidWeightCutDays;
      } else {
        estimate = buildWeightCutEstimate(
          currentBwKg: currentBwKg,
          targetClassKg: targetKg,
          daysToWeighIn: _daysToWeighIn,
        );
      }
    }

    final resolved = estimate;
    List<Widget>? lines;
    if (resolved != null) {
      final lineStyle = theme.textTheme.titleSmall?.copyWith(
        color: StitchMobileColors.onSurface,
        fontWeight: FontWeight.w700,
        height: 1.35,
      );
      if (resolved.alreadyOnWeight) {
        lines = [
          Text(l10n.coachToolsWeightCutAlreadyOnWeight, style: lineStyle),
        ];
      } else {
        lines = [
          Text(
            l10n.coachToolsWeightCutDeficitLine(
              _formatMass(resolved.deficitKg, _unit),
              unitLabel,
              _formatPercent(resolved.deficitPercentOfBw),
            ),
            style: lineStyle,
          ),
          Text(
            l10n.coachToolsWeightCutDailyRateLine(
              _formatMass(resolved.dailyRateKg, _unit),
              unitLabel,
              _formatPercent(resolved.dailyRatePercentOfBw),
            ),
            style: lineStyle,
          ),
          Text(
            l10n.coachToolsWeightCutPaceBandLine(
              _paceBandLabel(l10n, resolved.band),
            ),
            style: lineStyle,
          ),
          Text(
            l10n.coachToolsWeightCutDaysModerateLine(
              '${resolved.daysAtModeratePace}',
            ),
            style: lineStyle,
          ),
          Text(
            l10n.coachToolsWeightCutDaysAggressiveLine(
              '${resolved.daysAtAggressivePace}',
            ),
            style: lineStyle,
          ),
        ];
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
                label: l10n.coachToolsWeightCutCurrentBwLabel,
                controller: _currentBwController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '93' : '205',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsWeightCutTargetLabel,
                controller: _targetController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '83' : '183',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              Text(
                l10n.coachToolsWeightCutDaysLabel,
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
                  for (final d in _kDayPresets)
                    CoachToolChoiceChip(
                      label: '$d',
                      selected: _daysToWeighIn == d,
                      onTap: () => _setDays(d),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsWeightCutDaysFieldLabel,
                controller: _daysController,
                suffixText: l10n.coachToolsUnitDays,
                hint: '7',
                textInputAction: TextInputAction.done,
                onChanged: _onDaysFieldChanged,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultListCard(
          label: l10n.coachToolsWeightCutResultLabel,
          lines: lines,
          errorText: errorText,
          hint: errorText == null
              ? (resolved == null
                  ? l10n.coachToolsWeightCutFormulaHint
                  : l10n.coachToolsWeightCutDisclaimer)
              : null,
          footer: resolved == null
              ? null
              : CoachToolShareButton(
                  shareText: buildCoachToolShareText(
                    label: l10n.coachToolsWeightCutResultLabel,
                    value: resolved.alreadyOnWeight
                        ? l10n.coachToolsWeightCutAlreadyOnWeight
                        : [
                            l10n.coachToolsWeightCutDeficitLine(
                              _formatMass(resolved.deficitKg, _unit),
                              unitLabel,
                              _formatPercent(resolved.deficitPercentOfBw),
                            ),
                            l10n.coachToolsWeightCutDailyRateLine(
                              _formatMass(resolved.dailyRateKg, _unit),
                              unitLabel,
                              _formatPercent(resolved.dailyRatePercentOfBw),
                            ),
                            l10n.coachToolsWeightCutPaceBandLine(
                              _paceBandLabel(l10n, resolved.band),
                            ),
                            l10n.coachToolsWeightCutDaysModerateLine(
                              '${resolved.daysAtModeratePace}',
                            ),
                            l10n.coachToolsWeightCutDaysAggressiveLine(
                              '${resolved.daysAtAggressivePace}',
                            ),
                          ].join('\n'),
                    subtitle: l10n.coachToolsWeightCutDisclaimer,
                  ),
                ),
        ),
      ],
    );
  }
}
