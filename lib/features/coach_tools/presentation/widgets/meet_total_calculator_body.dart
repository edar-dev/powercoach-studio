import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/coach_mass_unit.dart';
import '../../domain/meet_total.dart';
import 'coach_tool_mass_unit_dropdown.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';

/// Live calculator: SBD sum, % of total per lift, gap vs goal.
class MeetTotalCalculatorBody extends StatefulWidget {
  const MeetTotalCalculatorBody({super.key});

  @override
  State<MeetTotalCalculatorBody> createState() =>
      _MeetTotalCalculatorBodyState();
}

class _MeetTotalCalculatorBodyState extends State<MeetTotalCalculatorBody> {
  final _squatController = TextEditingController();
  final _benchController = TextEditingController();
  final _deadliftController = TextEditingController();
  final _goalController = TextEditingController();
  CoachMassUnit _unit = CoachMassUnit.kg;

  @override
  void initState() {
    super.initState();
    _unit = CoachToolsPrefsStore.current.massUnit;
  }

  @override
  void dispose() {
    _squatController.dispose();
    _benchController.dispose();
    _deadliftController.dispose();
    _goalController.dispose();
    super.dispose();
  }

  Future<void> _onUnitChanged(CoachMassUnit next) async {
    if (next == _unit) return;
    for (final controller in [
      _squatController,
      _benchController,
      _deadliftController,
      _goalController,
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

  String _liftLabel(AppLocalizations l10n, MeetLift lift) {
    switch (lift) {
      case MeetLift.squat:
        return l10n.coachToolsLiftSquat;
      case MeetLift.bench:
        return l10n.coachToolsLiftBench;
      case MeetLift.deadlift:
        return l10n.coachToolsLiftDeadlift;
    }
  }

  String _synergyText(AppLocalizations l10n, MeetTotalResult result) {
    final deadPct = _formatPercent(
      result.shareFor(MeetLift.deadlift).percentOfTotal,
    );
    final squatPct = _formatPercent(
      result.shareFor(MeetLift.squat).percentOfTotal,
    );
    final benchPct = _formatPercent(
      result.shareFor(MeetLift.bench).percentOfTotal,
    );
    switch (result.synergyHint) {
      case MeetTotalSynergyHint.balanced:
        return l10n.coachToolsMeetTotalSynergyBalanced;
      case MeetTotalSynergyHint.squatDominant:
        return l10n.coachToolsMeetTotalSynergyDominant(
          l10n.coachToolsLiftSquat,
          squatPct,
        );
      case MeetTotalSynergyHint.benchDominant:
        return l10n.coachToolsMeetTotalSynergyDominant(
          l10n.coachToolsLiftBench,
          benchPct,
        );
      case MeetTotalSynergyHint.deadliftDominant:
        return l10n.coachToolsMeetTotalSynergyDominant(
          l10n.coachToolsLiftDeadlift,
          deadPct,
        );
    }
  }

  static String _formatPercent(double percent) {
    if ((percent - percent.roundToDouble()).abs() < 0.05) {
      return percent.round().toString();
    }
    return percent.toStringAsFixed(1);
  }

  String _formatSignedGap(double gapKg) {
    final abs = formatCoachMassFromKg(gapKg.abs(), _unit);
    if (gapKg > 0) return '+$abs';
    if (gapKg < 0) return '-$abs';
    return abs;
  }

  Widget _shareBar({
    required ThemeData theme,
    required AppLocalizations l10n,
    required MeetTotalLiftShare share,
    required String unitLabel,
    required Color barColor,
  }) {
    final pct = share.percentOfTotal.clamp(0, 100) / 100.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _liftLabel(l10n, share.lift),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: StitchMobileColors.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              l10n.coachToolsMeetTotalShareLine(
                _formatPercent(share.percentOfTotal),
                formatCoachMassFromKg(share.loadKg, _unit),
                unitLabel,
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: StitchMobileColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 8,
            backgroundColor: StitchMobileColors.surfaceContainerHighest,
            color: barColor,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final unitLabel = coachMassUnitLabel(l10n, _unit);

    final squatKg = parseCoachMassToKg(_squatController.text, _unit);
    final benchKg = parseCoachMassToKg(_benchController.text, _unit);
    final deadKg = parseCoachMassToKg(_deadliftController.text, _unit);
    final goalKg = parseCoachMassToKg(_goalController.text, _unit);

    final squatEmpty = _squatController.text.trim().isEmpty;
    final benchEmpty = _benchController.text.trim().isEmpty;
    final deadEmpty = _deadliftController.text.trim().isEmpty;
    final goalEmpty = _goalController.text.trim().isEmpty;

    String? errorText;
    MeetTotalResult? result;

    if ((!squatEmpty && (squatKg == null || squatKg <= 0)) ||
        (!benchEmpty && (benchKg == null || benchKg <= 0)) ||
        (!deadEmpty && (deadKg == null || deadKg <= 0))) {
      errorText = l10n.coachToolsInvalidMeetTotalLift;
    } else if (!goalEmpty && (goalKg == null || goalKg <= 0)) {
      errorText = l10n.coachToolsInvalidMeetTotalGoal;
    } else if (squatKg != null && benchKg != null && deadKg != null) {
      final validation = validateMeetTotalInputs(
        squatKg: squatKg,
        benchKg: benchKg,
        deadliftKg: deadKg,
        goalTotalKg: goalEmpty ? null : goalKg,
      );
      if (validation == 'lift_out_of_range') {
        errorText = l10n.coachToolsInvalidMeetTotalLift;
      } else if (validation == 'goal_out_of_range') {
        errorText = l10n.coachToolsInvalidMeetTotalGoal;
      } else {
        result = calculateMeetTotal(
          squatKg: squatKg,
          benchKg: benchKg,
          deadliftKg: deadKg,
          goalTotalKg: goalEmpty ? null : goalKg,
        );
      }
    }

    final resolved = result;
    final gapText = resolved?.gapVsGoalKg == null
        ? null
        : l10n.coachToolsMeetTotalGapLine(
            _formatSignedGap(resolved!.gapVsGoalKg!),
            unitLabel,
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
              CoachToolNumericField(
                label: l10n.coachToolsLiftSquat,
                controller: _squatController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '200' : '440',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsLiftBench,
                controller: _benchController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '130' : '286',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsLiftDeadlift,
                controller: _deadliftController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '230' : '507',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsMeetTotalGoalLabel,
                controller: _goalController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '580' : '1280',
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultCard(
          label: l10n.coachToolsMeetTotalResultLabel,
          valueText: resolved == null
              ? null
              : '${formatCoachMassFromKg(resolved.totalKg, _unit)} $unitLabel',
          subtitle: gapText,
          errorText: errorText,
          hint: errorText == null ? l10n.coachToolsMeetTotalFormulaHint : null,
          footer: resolved == null
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _shareBar(
                      theme: theme,
                      l10n: l10n,
                      share: resolved.shareFor(MeetLift.squat),
                      unitLabel: unitLabel,
                      barColor: StitchM3Theme.accent,
                    ),
                    const SizedBox(height: 12),
                    _shareBar(
                      theme: theme,
                      l10n: l10n,
                      share: resolved.shareFor(MeetLift.bench),
                      unitLabel: unitLabel,
                      barColor: StitchMobileColors.primary
                          .withValues(alpha: 0.65),
                    ),
                    const SizedBox(height: 12),
                    _shareBar(
                      theme: theme,
                      l10n: l10n,
                      share: resolved.shareFor(MeetLift.deadlift),
                      unitLabel: unitLabel,
                      barColor: StitchMobileColors.primary,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _synergyText(l10n, resolved),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: StitchMobileColors.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 10),
                    CoachToolShareButton(
                      shareText: buildCoachToolShareText(
                        label: l10n.coachToolsMeetTotalResultLabel,
                        value:
                            '${formatCoachMassFromKg(resolved.totalKg, _unit)} $unitLabel',
                        subtitle: [
                          ?gapText,
                          for (final share in resolved.shares)
                            l10n.coachToolsMeetTotalShareLine(
                              _formatPercent(share.percentOfTotal),
                              formatCoachMassFromKg(share.loadKg, _unit),
                              unitLabel,
                            ),
                          _synergyText(l10n, resolved),
                        ].join('\n'),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}
