import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workouts/domain/maximal_load_math.dart';
import '../../domain/warmup_ladder.dart';
import 'coach_tool_labeled_dropdown.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_list_card.dart';
import 'coach_tool_section_card.dart';

/// Live calculator: top set / 1RM → ordered warm-up ladder.
class WarmupCalculatorBody extends StatefulWidget {
  const WarmupCalculatorBody({super.key});

  @override
  State<WarmupCalculatorBody> createState() => _WarmupCalculatorBodyState();
}

class _WarmupCalculatorBodyState extends State<WarmupCalculatorBody> {
  final _targetController = TextEditingController();
  WarmupTargetBasis _basis = WarmupTargetBasis.topSet;
  int _setCount = kDefaultWarmupSetCount;
  double _startPercent = kDefaultWarmupStartPercent;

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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final target = parseCoachToolNumber(_targetController.text);
    final targetEmpty = _targetController.text.trim().isEmpty;

    String? errorText;
    List<WarmupSet>? sets;

    if (!targetEmpty && (target == null || target <= 0)) {
      errorText = l10n.coachToolsInvalidWarmupTarget;
    } else if (target != null) {
      final validation = validateWarmupInputs(
        targetKg: target,
        setCount: _setCount,
        startPercent: _startPercent,
      );
      if (validation == 'target_out_of_range') {
        errorText = l10n.coachToolsInvalidWarmupTarget;
      } else if (validation != null) {
        errorText = l10n.coachToolsInvalidWarmupScheme;
      } else {
        sets = buildWarmupLadder(
          targetKg: target,
          setCount: _setCount,
          startPercent: _startPercent,
        );
        if (sets.isEmpty) {
          errorText = l10n.coachToolsInvalidWarmupScheme;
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
                            formatMaximalDisplayKg(resolvedSets[i].loadKg),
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
                suffixText: l10n.coachToolsUnitKg,
                hint: _basis == WarmupTargetBasis.topSet ? '140' : '160',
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
        ),
      ],
    );
  }
}
