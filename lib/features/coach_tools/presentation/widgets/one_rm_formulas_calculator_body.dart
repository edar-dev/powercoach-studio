import 'package:flutter/material.dart';

import '../../../../core/routing/app_paths.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../core/ui/breakpoints.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../customers/data/customer_maximal_repository.dart';
import '../../../customers/data/customer_measurement_repository.dart';
import '../../../customers/data/customer_repository.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/coach_mass_unit.dart';
import '../../domain/coach_tool_query_prefill.dart';
import '../../domain/one_rm_formulas.dart';
import 'coach_tool_labeled_dropdown.dart';
import 'coach_tool_mass_unit_dropdown.dart';
import 'coach_tool_maximal_save_sheet.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';

/// Live calculator: weight × reps → Epley / Brzycki / Lombardi + average 1RM.
class OneRmFormulasCalculatorBody extends StatefulWidget {
  const OneRmFormulasCalculatorBody({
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

  /// Optional deep-link prefill (`w`, `reps`).
  final CoachToolQueryPrefill? queryPrefill;

  @override
  State<OneRmFormulasCalculatorBody> createState() =>
      _OneRmFormulasCalculatorBodyState();
}

class _OneRmFormulasCalculatorBodyState
    extends State<OneRmFormulasCalculatorBody> {
  late final TextEditingController _weightController;
  int _reps = 5;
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
    final reps = prefill?.reps;
    if (reps != null &&
        reps >= kMinOneRmFormulaReps &&
        reps <= kMaxOneRmFormulaReps) {
      _reps = reps;
    }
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

  String _signedDelta(double deltaKg) {
    final abs = formatOneRmFormulaNumber(
      convertCoachMass(value: deltaKg.abs(), from: CoachMassUnit.kg, to: _unit),
    );
    if (deltaKg > 0) return '+$abs';
    if (deltaKg < 0) return '-$abs';
    return abs;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final unitLabel = coachMassUnitLabel(l10n, _unit);
    final weightKg = parseCoachMassToKg(_weightController.text, _unit);

    String? errorText;
    OneRmFormulasResult? result;

    if (weightKg == null || weightKg <= 0) {
      if (_weightController.text.trim().isNotEmpty) {
        errorText = l10n.coachToolsInvalidWeight;
      }
    } else {
      final validation = validateOneRmFormulaInputs(
        weightKg: weightKg,
        reps: _reps,
      );
      if (validation != null) {
        errorText = validation == 'reps_out_of_range'
            ? l10n.coachToolsInvalidReps
            : l10n.coachToolsInvalidWeight;
      } else {
        result = calculateOneRmFormulas(weightKg: weightKg, reps: _reps);
      }
    }

    final valueText = result == null
        ? null
        : l10n.coachToolsResultMass(
            formatOneRmFormulaNumber(
              convertCoachMass(
                value: result.average,
                from: CoachMassUnit.kg,
                to: _unit,
              ),
            ),
            unitLabel,
          );
    final subtitle = result == null
        ? null
        : l10n.coachToolsOneRmFormulasDeltaLine(
            _signedDelta(result.deltaKg),
            unitLabel,
            formatOneRmFormulaNumber(result.percentOfAverage),
          );

    final deepLink = result == null
        ? null
        : buildCoachToolDeepLink(
            path: AppPaths.toolsOneRmFormulas,
            query: CoachToolQueryPrefill(
              weightKg: weightKg,
              reps: _reps,
            ).toQuery(),
          );

    final footerChildren = <Widget>[];
    if (result != null) {
      footerChildren.add(
        CoachToolMaximalSaveButton(
          weightKg: result.average,
          isAuthenticated: widget.isAuthenticated,
          customerRepository: widget.customerRepository,
          measurementRepository: widget.measurementRepository,
          maximalRepository: widget.maximalRepository,
        ),
      );
    }
    if (valueText != null) {
      footerChildren.add(
        CoachToolShareButton(
          shareText: buildCoachToolShareText(
            label: l10n.coachToolsOneRmFormulasAverageLabel,
            value: valueText,
            subtitle: subtitle,
            deepLink: deepLink,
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
              CoachToolLabeledDropdown<int>(
                label: l10n.coachToolsOneRmFormulasRepsLabel,
                value: _reps.clamp(
                  kMinOneRmFormulaReps,
                  kMaxOneRmFormulaReps,
                ),
                items: [
                  for (var r = kMinOneRmFormulaReps;
                      r <= kMaxOneRmFormulaReps;
                      r++)
                    DropdownMenuItem(value: r, child: Text('$r')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _reps = v);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (result != null) ...[
          _FormulaCardsRow(
            children: [
              _FormulaEstimateCard(
                name: l10n.coachToolsOneRmFormulasEpleyName,
                badge: l10n.coachToolsOneRmFormulasEpleyBadge,
                valueText: l10n.coachToolsResultMass(
                  formatOneRmFormulaNumber(
                    convertCoachMass(
                      value: result.epley,
                      from: CoachMassUnit.kg,
                      to: _unit,
                    ),
                  ),
                  unitLabel,
                ),
                blurb: l10n.coachToolsOneRmFormulasEpleyBlurb,
              ),
              _FormulaEstimateCard(
                name: l10n.coachToolsOneRmFormulasBrzyckiName,
                badge: l10n.coachToolsOneRmFormulasBrzyckiBadge,
                valueText: l10n.coachToolsResultMass(
                  formatOneRmFormulaNumber(
                    convertCoachMass(
                      value: result.brzycki,
                      from: CoachMassUnit.kg,
                      to: _unit,
                    ),
                  ),
                  unitLabel,
                ),
                blurb: l10n.coachToolsOneRmFormulasBrzyckiBlurb,
              ),
              _FormulaEstimateCard(
                name: l10n.coachToolsOneRmFormulasLombardiName,
                badge: l10n.coachToolsOneRmFormulasLombardiBadge,
                valueText: l10n.coachToolsResultMass(
                  formatOneRmFormulaNumber(
                    convertCoachMass(
                      value: result.lombardi,
                      from: CoachMassUnit.kg,
                      to: _unit,
                    ),
                  ),
                  unitLabel,
                ),
                blurb: l10n.coachToolsOneRmFormulasLombardiBlurb,
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        CoachToolResultCard(
          label: l10n.coachToolsOneRmFormulasAverageLabel,
          valueText: valueText,
          subtitle: subtitle,
          badge: result == null
              ? null
              : l10n.coachToolsOneRmFormulasReliabilityLabel,
          hint: l10n.coachToolsOneRmFormulasFormulaHint,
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

class _FormulaCardsRow extends StatelessWidget {
  const _FormulaCardsRow({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= Breakpoints.tablet ||
            Breakpoints.isTabletOrWider(context);
        if (!wide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                children[i],
              ],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(child: children[i]),
            ],
          ],
        );
      },
    );
  }
}

class _FormulaEstimateCard extends StatelessWidget {
  const _FormulaEstimateCard({
    required this.name,
    required this.badge,
    required this.valueText,
    required this.blurb,
  });

  final String name;
  final String badge;
  final String valueText;
  final String blurb;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: StitchMobileColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(StitchMobileColors.radiusXl),
        border: Border.all(color: StitchMobileColors.surfaceContainerHighest),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  name.toUpperCase(),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: StitchMobileColors.onSurface,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: StitchMobileColors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  badge,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: StitchMobileColors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            valueText,
            style: theme.textTheme.headlineSmall?.copyWith(
              color: StitchMobileColors.onSurface,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            blurb,
            style: theme.textTheme.bodySmall?.copyWith(
              color: StitchMobileColors.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}
