import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../customers/data/customer_maximal_repository.dart';
import '../../../customers/data/customer_measurement_repository.dart';
import '../../../customers/data/customer_repository.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/coach_mass_unit.dart';
import '../../domain/peaking.dart';
import 'coach_tool_choice_chip.dart';
import 'coach_tool_mass_unit_dropdown.dart';
import 'coach_tool_maximal_prefill.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_list_card.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';

/// Live calculator: weeks-to-meet peaking / taper template from training max.
class PeakingCalculatorBody extends StatefulWidget {
  const PeakingCalculatorBody({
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
  State<PeakingCalculatorBody> createState() => _PeakingCalculatorBodyState();
}

class _PeakingCalculatorBodyState extends State<PeakingCalculatorBody> {
  final _tmController = TextEditingController();
  final _openerController = TextEditingController(
    text: kDefaultPeakingOpenerPercent.toStringAsFixed(0),
  );
  int _weeksToMeet = kDefaultPeakingWeeks;
  CoachMassUnit _unit = CoachMassUnit.kg;

  @override
  void initState() {
    super.initState();
    _unit = CoachToolsPrefsStore.current.massUnit;
  }

  @override
  void dispose() {
    _tmController.dispose();
    _openerController.dispose();
    super.dispose();
  }

  Future<void> _onUnitChanged(CoachMassUnit next) async {
    if (next == _unit) return;
    rewriteCoachMassController(
      read: () => _tmController.text,
      write: (v) => _tmController.text = v,
      from: _unit,
      to: next,
    );
    setState(() => _unit = next);
    await CoachToolsPrefsStore.current.setMassUnit(next);
  }

  void _applyPrefill(CoachToolMaximalPrefillResult result) {
    _tmController.text = formatCoachMassFromKg(result.weightKg, _unit);
    setState(() {});
  }

  String _phaseLabel(AppLocalizations l10n, PeakingPhase phase) {
    switch (phase) {
      case PeakingPhase.accumulation:
        return l10n.coachToolsPeakingPhaseAccumulation;
      case PeakingPhase.intensification:
        return l10n.coachToolsPeakingPhaseIntensification;
      case PeakingPhase.deload:
        return l10n.coachToolsPeakingPhaseDeload;
      case PeakingPhase.taper:
        return l10n.coachToolsPeakingPhaseTaper;
      case PeakingPhase.meetWeek:
        return l10n.coachToolsPeakingPhaseMeetWeek;
    }
  }

  String _weekOutLabel(AppLocalizations l10n, int weeksOut) {
    if (weeksOut == 0) return l10n.coachToolsPeakingMeetWeekLabel;
    return l10n.coachToolsPeakingWeekLabel('$weeksOut');
  }

  static String _formatPercent(double percent) {
    if ((percent - percent.roundToDouble()).abs() < 0.05) {
      return percent.round().toString();
    }
    return percent.toStringAsFixed(1);
  }

  String _weekLine({
    required AppLocalizations l10n,
    required PeakingWeek week,
    required double trainingMaxKg,
    required String unitLabel,
  }) {
    final topLoad = peakingLoadKg(
      trainingMaxKg: trainingMaxKg,
      percentOfTm: week.topSetPercentOfTm,
    );
    return l10n.coachToolsPeakingWeekLine(
      _weekOutLabel(l10n, week.weeksOut),
      _phaseLabel(l10n, week.phase),
      _formatPercent(week.relativeVolumePercent),
      _formatPercent(week.topSetPercentOfTm),
      formatCoachMassFromKg(topLoad, _unit),
      unitLabel,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final unitLabel = coachMassUnitLabel(l10n, _unit);

    final tmKg = parseCoachMassToKg(_tmController.text, _unit);
    final tmEmpty = _tmController.text.trim().isEmpty;
    final openerRaw = _openerController.text.trim().replaceAll(',', '.');
    final openerEmpty = openerRaw.isEmpty;
    final openerPercent = openerEmpty ? null : double.tryParse(openerRaw);

    String? errorText;
    PeakingPlan? plan;

    if (!tmEmpty && (tmKg == null || tmKg <= 0)) {
      errorText = l10n.coachToolsInvalidPeakingTm;
    } else if (!openerEmpty && openerPercent == null) {
      errorText = l10n.coachToolsInvalidPeakingOpener;
    } else if (tmKg != null) {
      final opener = openerPercent ?? kDefaultPeakingOpenerPercent;
      final validation = validatePeakingInputs(
        weeksToMeet: _weeksToMeet,
        trainingMaxKg: tmKg,
        openerPercent: opener,
      );
      if (validation == 'tm_out_of_range') {
        errorText = l10n.coachToolsInvalidPeakingTm;
      } else if (validation == 'weeks_out_of_range') {
        errorText = l10n.coachToolsInvalidPeakingWeeks;
      } else if (validation == 'opener_out_of_range') {
        errorText = l10n.coachToolsInvalidPeakingOpener;
      } else {
        plan = buildPeakingPlan(
          weeksToMeet: _weeksToMeet,
          trainingMaxKg: tmKg,
          openerPercent: opener,
        );
      }
    }

    final resolved = plan;
    final lines = resolved == null
        ? null
        : [
            for (final week in resolved.weeks)
              Text(
                _weekLine(
                  l10n: l10n,
                  week: week,
                  trainingMaxKg: resolved.trainingMaxKg,
                  unitLabel: unitLabel,
                ),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: StitchMobileColors.onSurface,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                ),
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
              CoachToolNumericField(
                label: l10n.coachToolsPeakingTmLabel,
                controller: _tmController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '200' : '440',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              Text(
                l10n.coachToolsPeakingWeeksLabel,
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
                  for (var w = kMinPeakingWeeks; w <= kMaxPeakingWeeks; w++)
                    CoachToolChoiceChip(
                      label: '$w',
                      selected: _weeksToMeet == w,
                      onTap: () => setState(() => _weeksToMeet = w),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsPeakingOpenerPercentLabel,
                controller: _openerController,
                suffixText: '%',
                hint: '91',
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultListCard(
          label: l10n.coachToolsPeakingResultLabel,
          lines: lines,
          errorText: errorText,
          hint: errorText == null ? l10n.coachToolsPeakingFormulaHint : null,
          footer: resolved == null
              ? null
              : CoachToolShareButton(
                  shareText: buildCoachToolShareText(
                    label: l10n.coachToolsPeakingResultLabel,
                    value: [
                      for (final week in resolved.weeks)
                        _weekLine(
                          l10n: l10n,
                          week: week,
                          trainingMaxKg: resolved.trainingMaxKg,
                          unitLabel: unitLabel,
                        ),
                    ].join('\n'),
                    subtitle: l10n.coachToolsPeakingFormulaHint,
                  ),
                ),
        ),
      ],
    );
  }
}
