import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../customers/data/customer_maximal_repository.dart';
import '../../../customers/data/customer_measurement_repository.dart';
import '../../../customers/data/customer_repository.dart';
import '../../../workouts/domain/maximal_ref.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/coach_mass_unit.dart';
import '../../domain/meet_opener.dart';
import 'coach_tool_choice_chip.dart';
import 'coach_tool_mass_unit_dropdown.dart';
import 'coach_tool_maximal_prefill.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_list_card.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';

/// Live calculator: 1RM / best → opener / 2nd / 3rd with buffer % + risk.
class MeetOpenerCalculatorBody extends StatefulWidget {
  const MeetOpenerCalculatorBody({
    super.key,
    this.isAuthenticated,
    this.customerRepository,
    this.measurementRepository,
    this.maximalRepository,
  });

  /// Optional auth override for tests (`null` → Supabase session).
  final bool? isAuthenticated;
  final CustomerRepository? customerRepository;
  final CustomerMeasurementRepository? measurementRepository;
  final CustomerMaximalRepository? maximalRepository;

  @override
  State<MeetOpenerCalculatorBody> createState() =>
      _MeetOpenerCalculatorBodyState();
}

class _MeetOpenerCalculatorBodyState extends State<MeetOpenerCalculatorBody> {
  final _maxController = TextEditingController();
  final _bufferController = TextEditingController(
    text: formatCoachMassValue(kDefaultMeetOpenerBufferPercent),
  );
  MeetLift _lift = MeetLift.squat;
  MeetOpenerRiskProfile _risk = MeetOpenerRiskProfile.balanced;
  CoachMassUnit _unit = CoachMassUnit.kg;

  @override
  void initState() {
    super.initState();
    _unit = CoachToolsPrefsStore.current.massUnit;
  }

  @override
  void dispose() {
    _maxController.dispose();
    _bufferController.dispose();
    super.dispose();
  }

  Future<void> _onUnitChanged(CoachMassUnit next) async {
    if (next == _unit) return;
    rewriteCoachMassController(
      read: () => _maxController.text,
      write: (v) => _maxController.text = v,
      from: _unit,
      to: next,
    );
    setState(() => _unit = next);
    await CoachToolsPrefsStore.current.setMassUnit(next);
  }

  void _applyPrefill(CoachToolMaximalPrefillResult result) {
    _maxController.text = formatCoachMassFromKg(result.weightKg, _unit);
    final lift = _meetLiftFromMaximal(result.lift);
    setState(() {
      if (lift != null) _lift = lift;
    });
  }

  static MeetLift? _meetLiftFromMaximal(MaximalLift? lift) {
    if (lift == null) return null;
    switch (lift) {
      case MaximalLift.squat:
        return MeetLift.squat;
      case MaximalLift.bench:
        return MeetLift.bench;
      case MaximalLift.deadlift:
        return MeetLift.deadlift;
    }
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

  String _riskLabel(AppLocalizations l10n, MeetOpenerRiskProfile risk) {
    switch (risk) {
      case MeetOpenerRiskProfile.conservative:
        return l10n.coachToolsMeetOpenerRiskConservative;
      case MeetOpenerRiskProfile.balanced:
        return l10n.coachToolsMeetOpenerRiskBalanced;
      case MeetOpenerRiskProfile.aggressive:
        return l10n.coachToolsMeetOpenerRiskAggressive;
    }
  }

  String _attemptTitle(AppLocalizations l10n, int attemptNumber) {
    switch (attemptNumber) {
      case 1:
        return l10n.coachToolsMeetOpenerAttemptOpener;
      case 2:
        return l10n.coachToolsMeetOpenerAttemptSecond;
      default:
        return l10n.coachToolsMeetOpenerAttemptThird;
    }
  }

  String _bandLabel(
    AppLocalizations l10n,
    MeetAttempt attempt,
  ) {
    final pct = _formatPercent(attempt.percentOfMax);
    switch (attempt.riskBand) {
      case MeetAttemptRiskBand.low:
        return l10n.coachToolsMeetOpenerBandLow(pct);
      case MeetAttemptRiskBand.medium:
        return l10n.coachToolsMeetOpenerBandMedium(pct);
      case MeetAttemptRiskBand.high:
        return l10n.coachToolsMeetOpenerBandHigh(pct);
      case MeetAttemptRiskBand.maximal:
        return l10n.coachToolsMeetOpenerBandMaximal(pct);
    }
  }

  static String _formatPercent(double percent) {
    if ((percent - percent.roundToDouble()).abs() < 0.05) {
      return percent.round().toString();
    }
    return percent.toStringAsFixed(1);
  }

  Widget _chipRow<T>({
    required List<T> values,
    required T selected,
    required String Function(T) labelOf,
    required ValueChanged<T> onSelected,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final value in values)
          CoachToolChoiceChip(
            label: labelOf(value),
            selected: value == selected,
            onTap: () => onSelected(value),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final unitLabel = coachMassUnitLabel(l10n, _unit);
    final maxKg = parseCoachMassToKg(_maxController.text, _unit);
    final bufferRaw = _bufferController.text.trim().replaceAll(',', '.');
    final bufferPercent = double.tryParse(bufferRaw);
    final maxEmpty = _maxController.text.trim().isEmpty;
    final bufferEmpty = bufferRaw.isEmpty;

    String? errorText;
    MeetOpenerPlan? plan;

    if (!maxEmpty && (maxKg == null || maxKg <= 0)) {
      errorText = l10n.coachToolsInvalidMeetOpenerMax;
    } else if (!bufferEmpty &&
        (bufferPercent == null || bufferPercent <= 0)) {
      errorText = l10n.coachToolsInvalidMeetOpenerBuffer;
    } else if (maxKg != null && bufferPercent != null) {
      final validation = validateMeetOpenerInputs(
        maxKg: maxKg,
        bufferPercent: bufferPercent,
      );
      if (validation == 'max_out_of_range') {
        errorText = l10n.coachToolsInvalidMeetOpenerMax;
      } else if (validation == 'buffer_out_of_range') {
        errorText = l10n.coachToolsInvalidMeetOpenerBuffer;
      } else {
        plan = buildMeetOpenerPlan(
          maxKg: maxKg,
          bufferPercent: bufferPercent,
          risk: _risk,
        );
      }
    }

    final resolved = plan;
    final List<Widget>? lines = resolved == null
        ? null
        : [
            for (final attempt in resolved.attempts)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _attemptTitle(l10n, attempt.attemptNumber),
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: StitchMobileColors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${formatCoachMassFromKg(attempt.loadKg, _unit)} $unitLabel',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: StitchMobileColors.onSurface,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: StitchMobileColors.primary.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _bandLabel(l10n, attempt),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: StitchMobileColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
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
              CoachToolMaximalPrefillButton(
                isAuthenticated: widget.isAuthenticated,
                customerRepository: widget.customerRepository,
                measurementRepository: widget.measurementRepository,
                maximalRepository: widget.maximalRepository,
                onSelected: _applyPrefill,
              ),
              CoachToolMassUnitDropdown(
                value: _unit,
                onChanged: _onUnitChanged,
              ),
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
              _chipRow<MeetLift>(
                values: MeetLift.values,
                selected: _lift,
                labelOf: (lift) => _liftLabel(l10n, lift),
                onSelected: (lift) => setState(() => _lift = lift),
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsMeetOpenerMaxLabel,
                controller: _maxController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '200' : '440',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsMeetOpenerBufferLabel,
                controller: _bufferController,
                suffixText: '%',
                hint: '91',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              Text(
                l10n.coachToolsMeetOpenerRiskLabel.toUpperCase(),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: StitchMobileColors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 8),
              _chipRow<MeetOpenerRiskProfile>(
                values: MeetOpenerRiskProfile.values,
                selected: _risk,
                labelOf: (risk) => _riskLabel(l10n, risk),
                onSelected: (risk) => setState(() => _risk = risk),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultListCard(
          label: l10n.coachToolsMeetOpenerResultLabel,
          lines: lines,
          errorText: errorText,
          hint: errorText == null ? l10n.coachToolsMeetOpenerFormulaHint : null,
          footer: resolved == null
              ? null
              : CoachToolShareButton(
                  shareText: buildCoachToolShareText(
                    label:
                        '${l10n.coachToolsMeetOpenerResultLabel} · ${_liftLabel(l10n, _lift)}',
                    value: [
                      for (final attempt in resolved.attempts)
                        '${_attemptTitle(l10n, attempt.attemptNumber)}: '
                            '${formatCoachMassFromKg(attempt.loadKg, _unit)} '
                            '$unitLabel (${_bandLabel(l10n, attempt)})',
                    ].join('\n'),
                  ),
                ),
        ),
      ],
    );
  }
}
