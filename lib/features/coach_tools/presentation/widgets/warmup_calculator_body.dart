import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../customers/data/customer_maximal_repository.dart';
import '../../../customers/data/customer_measurement_repository.dart';
import '../../../customers/data/customer_repository.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/coach_mass_unit.dart';
import '../../domain/coach_tool_query_prefill.dart';
import '../../domain/warmup_ladder.dart';
import 'coach_tool_labeled_dropdown.dart';
import 'coach_tool_mass_unit_dropdown.dart';
import 'coach_tool_maximal_prefill.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_list_card.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';

/// Live calculator: top set / 1RM → ordered warm-up ladder.
class WarmupCalculatorBody extends StatefulWidget {
  const WarmupCalculatorBody({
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

  /// Optional deep-link prefill (`w` as target kg).
  final CoachToolQueryPrefill? queryPrefill;

  @override
  State<WarmupCalculatorBody> createState() => _WarmupCalculatorBodyState();
}

class _WarmupCalculatorBodyState extends State<WarmupCalculatorBody> {
  late final TextEditingController _targetController;
  WarmupTargetBasis _basis = WarmupTargetBasis.topSet;
  int _setCount = kDefaultWarmupSetCount;
  double _startPercent = kDefaultWarmupStartPercent;
  CoachMassUnit _unit = CoachMassUnit.kg;

  @override
  void initState() {
    super.initState();
    _unit = CoachToolsPrefsStore.current.massUnit;
    final w = widget.queryPrefill?.weightKg;
    _targetController = TextEditingController(
      text: w != null ? formatCoachMassFromKg(w, _unit) : '',
    );
  }

  @override
  void dispose() {
    _targetController.dispose();
    super.dispose();
  }

  static String _formatWarmupPercent(double percent) {
    if ((percent - percent.roundToDouble()).abs() < 1e-9) {
      return percent.round().toString();
    }
    return percent.toStringAsFixed(1);
  }

  Future<void> _onUnitChanged(CoachMassUnit next) async {
    if (next == _unit) return;
    rewriteCoachMassController(
      read: () => _targetController.text,
      write: (v) => _targetController.text = v,
      from: _unit,
      to: next,
    );
    setState(() => _unit = next);
    await CoachToolsPrefsStore.current.setMassUnit(next);
  }

  void _applyPrefill(CoachToolMaximalPrefillResult result) {
    _targetController.text = formatCoachMassFromKg(result.weightKg, _unit);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final unitLabel = coachMassUnitLabel(l10n, _unit);
    final targetKg = parseCoachMassToKg(_targetController.text, _unit);
    final targetEmpty = _targetController.text.trim().isEmpty;

    String? errorText;
    List<WarmupSet>? sets;

    if (!targetEmpty && (targetKg == null || targetKg <= 0)) {
      errorText = l10n.coachToolsInvalidWarmupTarget;
    } else if (targetKg != null) {
      final validation = validateWarmupInputs(
        targetKg: targetKg,
        setCount: _setCount,
        startPercent: _startPercent,
      );
      if (validation == 'target_out_of_range') {
        errorText = l10n.coachToolsInvalidWarmupTarget;
      } else if (validation != null) {
        errorText = l10n.coachToolsInvalidWarmupScheme;
      } else {
        sets = buildWarmupLadder(
          targetKg: targetKg,
          setCount: _setCount,
          startPercent: _startPercent,
        );
        if (sets.isEmpty) {
          errorText = l10n.coachToolsWarmupEmptyLadder;
        }
      }
    }

    final targetLabel = _basis == WarmupTargetBasis.topSet
        ? l10n.coachToolsTopSetLabel
        : l10n.coachToolsOneRmInputLabel;

    final resolvedSets = sets;
    final List<Widget>? lines =
        resolvedSets == null || resolvedSets.isEmpty
            ? null
            : [
                for (var i = 0; i < resolvedSets.length; i++)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      SizedBox(
                        width: 28,
                        child: Text(
                          '${i + 1}.',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: StitchMobileColors.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          l10n.coachToolsWarmupSetLine(
                            _formatWarmupPercent(
                              resolvedSets[i].percentOfTarget,
                            ),
                            formatCoachMassFromKg(
                              resolvedSets[i].loadKg,
                              _unit,
                            ),
                            unitLabel,
                            '${resolvedSets[i].reps}',
                          ),
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: StitchMobileColors.onSurface,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            height: 1.2,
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
              CoachToolLabeledDropdown<WarmupTargetBasis>(
                label: l10n.coachToolsWarmupBasisLabel,
                value: _basis,
                items: [
                  DropdownMenuItem(
                    value: WarmupTargetBasis.topSet,
                    child: Text(l10n.coachToolsWarmupBasisTopSet),
                  ),
                  DropdownMenuItem(
                    value: WarmupTargetBasis.oneRm,
                    child: Text(l10n.coachToolsWarmupBasisOneRm),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _basis = v);
                },
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: targetLabel,
                controller: _targetController,
                suffixText: unitLabel,
                hint: _basis == WarmupTargetBasis.topSet
                    ? (_unit == CoachMassUnit.kg ? '140' : '308')
                    : (_unit == CoachMassUnit.kg ? '160' : '353'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: CoachToolLabeledDropdown<int>(
                      label: l10n.coachToolsWarmupSetCountLabel,
                      value: _setCount,
                      items: [
                        for (var n = kMinWarmupSetCount;
                            n <= kMaxWarmupSetCount;
                            n++)
                          DropdownMenuItem(value: n, child: Text('$n')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _setCount = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: CoachToolLabeledDropdown<double>(
                      label: l10n.coachToolsWarmupStartPercentLabel,
                      value: _startPercent,
                      items: [
                        for (final pct in kWarmupStartPercentOptions)
                          DropdownMenuItem(
                            value: pct,
                            child: Text('${pct.toStringAsFixed(0)}%'),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _startPercent = v);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultListCard(
          label: l10n.coachToolsWarmupResultLabel,
          lines: lines,
          errorText: errorText,
          hint: errorText == null ? l10n.coachToolsWarmupFormulaHint : null,
          footer: resolvedSets == null || resolvedSets.isEmpty
              ? null
              : CoachToolShareButton(
                  shareText: buildCoachToolShareText(
                    label: l10n.coachToolsWarmupResultLabel,
                    value: [
                      for (var i = 0; i < resolvedSets.length; i++)
                        '${i + 1}. ${l10n.coachToolsWarmupSetLine(
                          _formatWarmupPercent(
                            resolvedSets[i].percentOfTarget,
                          ),
                          formatCoachMassFromKg(
                            resolvedSets[i].loadKg,
                            _unit,
                          ),
                          unitLabel,
                          '${resolvedSets[i].reps}',
                        )}',
                    ].join('\n'),
                  ),
                ),
        ),
      ],
    );
  }
}
