import 'package:flutter/material.dart';

import '../../../../core/routing/app_paths.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../customers/data/customer_maximal_repository.dart';
import '../../../customers/data/customer_measurement_repository.dart';
import '../../../customers/data/customer_repository.dart';
import '../../../workouts/domain/maximal_load_math.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/coach_mass_unit.dart';
import '../../domain/coach_tool_query_prefill.dart';
import '../../domain/rpe_percent_1rm.dart';
import 'coach_tool_mass_unit_dropdown.dart';
import 'coach_tool_maximal_prefill.dart';
import 'coach_tool_maximal_save_sheet.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_rpe_reps_fields.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';

/// Live calculator: weight × reps × RPE → estimated 1RM.
class OneRmCalculatorBody extends StatefulWidget {
  const OneRmCalculatorBody({
    super.key,
    this.isAuthenticated,
    this.customerRepository,
    this.measurementRepository,
    this.maximalRepository,
    this.queryPrefill,
  });

  /// Optional auth override for tests (`null` → Supabase session).
  final bool? isAuthenticated;
  final CustomerRepository? customerRepository;
  final CustomerMeasurementRepository? measurementRepository;
  final CustomerMaximalRepository? maximalRepository;

  /// Optional deep-link prefill (`w`, `reps`, `rpe`).
  final CoachToolQueryPrefill? queryPrefill;

  @override
  State<OneRmCalculatorBody> createState() => _OneRmCalculatorBodyState();
}

class _OneRmCalculatorBodyState extends State<OneRmCalculatorBody> {
  late final TextEditingController _weightController;
  int _reps = 5;
  double _rpe = 8.0;
  CoachMassUnit _unit = CoachMassUnit.kg;

  @override
  void initState() {
    super.initState();
    _unit = CoachToolsPrefsStore.current.massUnit;
    final prefill = widget.queryPrefill;
    final w = prefill?.weightKg;
    _weightController = TextEditingController(
      text: w != null ? formatCoachMassFromKg(w, _unit) : '',
    );
    if (prefill?.reps != null) _reps = prefill!.reps!;
    if (prefill?.rpe != null) _rpe = prefill!.rpe!;
  }

  @override
  void dispose() {
    _weightController.dispose();
    super.dispose();
  }

  Future<void> _onUnitChanged(CoachMassUnit next) async {
    if (next == _unit) return;
    rewriteCoachMassController(
      read: () => _weightController.text,
      write: (v) => _weightController.text = v,
      from: _unit,
      to: next,
    );
    setState(() => _unit = next);
    await CoachToolsPrefsStore.current.setMassUnit(next);
  }

  void _applyPrefill(CoachToolMaximalPrefillResult result) {
    _weightController.text = formatCoachMassFromKg(result.weightKg, _unit);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final unitLabel = coachMassUnitLabel(l10n, _unit);
    final weightKg = parseCoachMassToKg(_weightController.text, _unit);
    final validation = validateRpeRepsInputs(reps: _reps, rpe: _rpe);

    String? errorText;
    String? valueText;
    String? subtitle;
    double? estimatedOneRmKg;

    if (weightKg == null || weightKg <= 0) {
      if (_weightController.text.trim().isNotEmpty) {
        errorText = l10n.coachToolsInvalidWeight;
      }
    } else if (validation != null) {
      errorText = validation == 'reps_out_of_range'
          ? l10n.coachToolsInvalidReps
          : l10n.coachToolsInvalidRpe;
    } else {
      final oneRm = estimateOneRm(weight: weightKg, reps: _reps, rpe: _rpe);
      final rounded = roundToIncrement(oneRm, 0.5);
      estimatedOneRmKg = rounded;
      final pct = percentOfOneRm(reps: _reps, rpe: _rpe) * 100;
      valueText = l10n.coachToolsResultMass(
        formatCoachMassFromKg(rounded, _unit),
        unitLabel,
      );
      subtitle = l10n.coachToolsPercentOfOneRm(pct.toStringAsFixed(1));
    }

    final footerChildren = <Widget>[];
    if (estimatedOneRmKg != null) {
      footerChildren.add(
        CoachToolMaximalSaveButton(
          weightKg: estimatedOneRmKg,
          isAuthenticated: widget.isAuthenticated,
          customerRepository: widget.customerRepository,
          measurementRepository: widget.measurementRepository,
          maximalRepository: widget.maximalRepository,
        ),
      );
    }
    if (valueText != null && weightKg != null) {
      footerChildren.add(
        CoachToolShareButton(
          shareText: buildCoachToolShareText(
            label: l10n.coachToolsEstimatedOneRm,
            value: valueText,
            subtitle: subtitle,
            deepLink: buildCoachToolDeepLink(
              path: AppPaths.toolsOneRm,
              query: CoachToolQueryPrefill(
                weightKg: weightKg,
                reps: _reps,
                rpe: _rpe,
              ).toQuery(),
            ),
          ),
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
                label: l10n.coachToolsWeightLabel,
                controller: _weightController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '100' : '225',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              CoachToolRpeRepsFields(
                repsLabel: l10n.coachToolsRepsLabel,
                rpeLabel: l10n.coachToolsRpeLabel,
                reps: _reps,
                rpe: _rpe,
                onRepsChanged: (v) => setState(() => _reps = v),
                onRpeChanged: (v) => setState(() => _rpe = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultCard(
          label: l10n.coachToolsEstimatedOneRm,
          valueText: valueText,
          subtitle: subtitle,
          hint: l10n.coachToolsFormulaHint,
          errorText: errorText,
          footer: footerChildren.isEmpty
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < footerChildren.length; i++) ...[
                      if (i > 0) const SizedBox(height: 4),
                      footerChildren[i],
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}
