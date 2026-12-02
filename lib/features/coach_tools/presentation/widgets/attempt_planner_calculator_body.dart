import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/attempt_planner.dart';
import '../../domain/coach_mass_unit.dart';
import 'coach_tool_choice_chip.dart';
import 'coach_tool_mass_unit_dropdown.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';

/// Live calculator: SBD or single-lift attempt sequence + day total.
class AttemptPlannerCalculatorBody extends StatefulWidget {
  const AttemptPlannerCalculatorBody({super.key});

  @override
  State<AttemptPlannerCalculatorBody> createState() =>
      _AttemptPlannerCalculatorBodyState();
}

class _AttemptPlannerCalculatorBodyState
    extends State<AttemptPlannerCalculatorBody> {
  final _squat1 = TextEditingController();
  final _squat2 = TextEditingController();
  final _squat3 = TextEditingController();
  final _bench1 = TextEditingController();
  final _bench2 = TextEditingController();
  final _bench3 = TextEditingController();
  final _dead1 = TextEditingController();
  final _dead2 = TextEditingController();
  final _dead3 = TextEditingController();
  final _goalController = TextEditingController();

  AttemptPlannerMode _mode = AttemptPlannerMode.sbd;
  MeetLift _singleLift = MeetLift.squat;
  CoachMassUnit _unit = CoachMassUnit.kg;

  @override
  void initState() {
    super.initState();
    _unit = CoachToolsPrefsStore.current.massUnit;
  }

  @override
  void dispose() {
    for (final c in [
      _squat1,
      _squat2,
      _squat3,
      _bench1,
      _bench2,
      _bench3,
      _dead1,
      _dead2,
      _dead3,
      _goalController,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _onUnitChanged(CoachMassUnit next) async {
    if (next == _unit) return;
    for (final controller in [
      _squat1,
      _squat2,
      _squat3,
      _bench1,
      _bench2,
      _bench3,
      _dead1,
      _dead2,
      _dead3,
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

  AttemptLiftInputs _inputs(
    TextEditingController a,
    TextEditingController b,
    TextEditingController c,
  ) {
    return AttemptLiftInputs(
      openerKg: parseCoachMassToKg(a.text, _unit),
      secondKg: parseCoachMassToKg(b.text, _unit),
      thirdKg: parseCoachMassToKg(c.text, _unit),
    );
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

  String _formatSigned(double kg) {
    final abs = formatCoachMassFromKg(kg.abs(), _unit);
    if (kg > 0) return '+$abs';
    if (kg < 0) return '-$abs';
    return abs;
  }

  bool _hasParseError(TextEditingController controller) {
    final raw = controller.text.trim();
    if (raw.isEmpty) return false;
    final kg = parseCoachMassToKg(raw, _unit);
    return kg == null || kg <= 0;
  }

  Widget _liftCard({
    required AppLocalizations l10n,
    required ThemeData theme,
    required String unitLabel,
    required MeetLift lift,
    required TextEditingController opener,
    required TextEditingController second,
    required TextEditingController third,
  }) {
    final openerKg = parseCoachMassToKg(opener.text, _unit);
    final secondKg = parseCoachMassToKg(second.text, _unit);
    final thirdKg = parseCoachMassToKg(third.text, _unit);
    final openerBase = (openerKg != null && openerKg > 0) ? openerKg : 0.0;
    final best = [
      if (openerKg != null && openerKg > 0) openerKg,
      if (secondKg != null && secondKg > 0) secondKg,
      if (thirdKg != null && thirdKg > 0) thirdKg,
    ].fold<double>(0, (a, b) => a > b ? a : b);

    return CoachToolSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _liftLabel(l10n, lift),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: StitchMobileColors.onSurface,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (best > 0)
                Text(
                  l10n.coachToolsAttemptPlannerBestPredicted(
                    formatCoachMassFromKg(best, _unit),
                    unitLabel,
                  ),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: StitchMobileColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          CoachToolNumericField(
            label: l10n.coachToolsAttemptPlannerAttemptOpener,
            controller: opener,
            suffixText: unitLabel,
            hint: _unit == CoachMassUnit.kg ? '180' : '397',
            onChanged: (_) => setState(() {}),
          ),
          if (openerKg != null && openerKg > 0) ...[
            const SizedBox(height: 4),
            Text(
              l10n.coachToolsAttemptPlannerDeltaLine('0', unitLabel),
              style: theme.textTheme.bodySmall?.copyWith(
                color: StitchMobileColors.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 12),
          CoachToolNumericField(
            label: l10n.coachToolsAttemptPlannerAttemptSecond,
            controller: second,
            suffixText: unitLabel,
            hint: _unit == CoachMassUnit.kg ? '190' : '419',
            onChanged: (_) => setState(() {}),
          ),
          if (secondKg != null && secondKg > 0) ...[
            const SizedBox(height: 4),
            Text(
              l10n.coachToolsAttemptPlannerDeltaLine(
                _formatSigned(secondKg - openerBase),
                unitLabel,
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: StitchMobileColors.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 12),
          CoachToolNumericField(
            label: l10n.coachToolsAttemptPlannerAttemptThird,
            controller: third,
            suffixText: unitLabel,
            hint: _unit == CoachMassUnit.kg ? '200' : '440',
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
          ),
          if (thirdKg != null && thirdKg > 0) ...[
            const SizedBox(height: 4),
            Text(
              l10n.coachToolsAttemptPlannerDeltaLine(
                _formatSigned(thirdKg - openerBase),
                unitLabel,
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: StitchMobileColors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final unitLabel = coachMassUnitLabel(l10n, _unit);

    final squat = _inputs(_squat1, _squat2, _squat3);
    final bench = _inputs(_bench1, _bench2, _bench3);
    final dead = _inputs(_dead1, _dead2, _dead3);
    final goalKg = parseCoachMassToKg(_goalController.text, _unit);
    final goalEmpty = _goalController.text.trim().isEmpty;

    final controllers = [
      _squat1,
      _squat2,
      _squat3,
      _bench1,
      _bench2,
      _bench3,
      _dead1,
      _dead2,
      _dead3,
    ];

    String? errorText;
    AttemptPlannerResult? result;

    if (controllers.any(_hasParseError) ||
        (!goalEmpty && (goalKg == null || goalKg <= 0))) {
      if (controllers.any(_hasParseError)) {
        errorText = l10n.coachToolsInvalidAttemptPlannerLoad;
      } else {
        errorText = l10n.coachToolsInvalidAttemptPlannerGoal;
      }
    } else {
      final validation = validateAttemptPlannerInputs(
        mode: _mode,
        singleLift: _singleLift,
        squat: squat,
        bench: bench,
        deadlift: dead,
        goalTotalKg: goalEmpty ? null : goalKg,
      );
      if (validation == 'no_attempts') {
        errorText = null; // empty state, show —
      } else if (validation == 'load_out_of_range') {
        errorText = l10n.coachToolsInvalidAttemptPlannerLoad;
      } else if (validation == 'goal_out_of_range') {
        errorText = l10n.coachToolsInvalidAttemptPlannerGoal;
      } else if (validation == 'sequence_not_ascending') {
        errorText = l10n.coachToolsInvalidAttemptPlannerSequence;
      } else if (validation == 'opener_required') {
        errorText = l10n.coachToolsInvalidAttemptPlannerOpener;
      } else if (validation == null) {
        result = buildAttemptPlannerResult(
          mode: _mode,
          singleLift: _singleLift,
          squat: squat,
          bench: bench,
          deadlift: dead,
          goalTotalKg: goalEmpty ? null : goalKg,
        );
      }
    }

    final resolved = result;
    final gapText = resolved?.gapVsGoalKg == null
        ? null
        : l10n.coachToolsAttemptPlannerGapLine(
            _formatSigned(resolved!.gapVsGoalKg!),
            unitLabel,
          );

    final showSquat =
        _mode == AttemptPlannerMode.sbd || _singleLift == MeetLift.squat;
    final showBench =
        _mode == AttemptPlannerMode.sbd || _singleLift == MeetLift.bench;
    final showDead =
        _mode == AttemptPlannerMode.sbd || _singleLift == MeetLift.deadlift;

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
              Text(
                l10n.coachToolsAttemptPlannerModeLabel.toUpperCase(),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: StitchMobileColors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  CoachToolChoiceChip(
                    label: l10n.coachToolsAttemptPlannerModeSbd,
                    selected: _mode == AttemptPlannerMode.sbd,
                    onTap: () =>
                        setState(() => _mode = AttemptPlannerMode.sbd),
                  ),
                  CoachToolChoiceChip(
                    label: l10n.coachToolsAttemptPlannerModeSingle,
                    selected: _mode == AttemptPlannerMode.singleLift,
                    onTap: () => setState(
                      () => _mode = AttemptPlannerMode.singleLift,
                    ),
                  ),
                ],
              ),
              if (_mode == AttemptPlannerMode.singleLift) ...[
                const SizedBox(height: 14),
                Text(
                  l10n.coachToolsMeetOpenerLiftLabel.toUpperCase(),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: StitchMobileColors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final lift in MeetLift.values)
                      CoachToolChoiceChip(
                        label: _liftLabel(l10n, lift),
                        selected: _singleLift == lift,
                        onTap: () => setState(() => _singleLift = lift),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsAttemptPlannerGoalLabel,
                controller: _goalController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '560' : '1235',
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
        if (showSquat) ...[
          const SizedBox(height: 16),
          _liftCard(
            l10n: l10n,
            theme: theme,
            unitLabel: unitLabel,
            lift: MeetLift.squat,
            opener: _squat1,
            second: _squat2,
            third: _squat3,
          ),
        ],
        if (showBench) ...[
          const SizedBox(height: 16),
          _liftCard(
            l10n: l10n,
            theme: theme,
            unitLabel: unitLabel,
            lift: MeetLift.bench,
            opener: _bench1,
            second: _bench2,
            third: _bench3,
          ),
        ],
        if (showDead) ...[
          const SizedBox(height: 16),
          _liftCard(
            l10n: l10n,
            theme: theme,
            unitLabel: unitLabel,
            lift: MeetLift.deadlift,
            opener: _dead1,
            second: _dead2,
            third: _dead3,
          ),
        ],
        const SizedBox(height: 20),
        CoachToolResultCard(
          label: l10n.coachToolsAttemptPlannerResultLabel,
          valueText: resolved == null
              ? null
              : '${formatCoachMassFromKg(resolved.dayTotalKg, _unit)} $unitLabel',
          subtitle: gapText,
          errorText: errorText,
          hint: errorText == null
              ? l10n.coachToolsAttemptPlannerFormulaHint
              : null,
          footer: resolved == null
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final lift in resolved.lifts) ...[
                      Text(
                        l10n.coachToolsAttemptPlannerLiftBestLine(
                          _liftLabel(l10n, lift.lift),
                          formatCoachMassFromKg(
                            lift.bestPredictedKg,
                            _unit,
                          ),
                          unitLabel,
                        ),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: StitchMobileColors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    const SizedBox(height: 6),
                    CoachToolShareButton(
                      shareText: buildCoachToolShareText(
                        label: l10n.coachToolsAttemptPlannerResultLabel,
                        value:
                            '${formatCoachMassFromKg(resolved.dayTotalKg, _unit)} $unitLabel',
                        subtitle: [
                          ?gapText,
                          for (final lift in resolved.lifts) ...[
                            '${_liftLabel(l10n, lift.lift)}: ${formatCoachMassFromKg(lift.bestPredictedKg, _unit)} $unitLabel',
                            for (final slot in lift.slots)
                              '  ${slot.attemptNumber}°: ${formatCoachMassFromKg(slot.loadKg, _unit)} $unitLabel (${_formatSigned(slot.deltaFromOpenerKg)} $unitLabel)',
                          ],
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
