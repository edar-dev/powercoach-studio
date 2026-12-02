import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workouts/domain/maximal_load_math.dart';
import '../../domain/warmup_ladder.dart';
import 'coach_tool_labeled_dropdown.dart';
import 'coach_tool_numeric_field.dart';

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

    return Column(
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
                  for (var n = kMinWarmupSetCount; n <= kMaxWarmupSetCount; n++)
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
        const SizedBox(height: 20),
        _WarmupSetsResult(
          label: l10n.coachToolsWarmupResultLabel,
          sets: sets,
          errorText: errorText,
          hint: errorText == null ? l10n.coachToolsWarmupFormulaHint : null,
          setLine: (set) => l10n.coachToolsWarmupSetLine(
            _formatWarmupPercent(set.percentOfTarget),
            formatMaximalDisplayKg(set.loadKg),
            '${set.reps}',
          ),
        ),
      ],
    );
  }
}

/// Dominant result list for warm-up sets (mirrors [CoachToolResultCard] chrome).
class _WarmupSetsResult extends StatelessWidget {
  const _WarmupSetsResult({
    required this.label,
    required this.sets,
    required this.setLine,
    this.hint,
    this.errorText,
  });

  final String label;
  final List<WarmupSet>? sets;
  final String Function(WarmupSet set) setLine;
  final String? hint;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasError = errorText != null && errorText!.isNotEmpty;
    final hasSets = sets != null && sets!.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: StitchMobileColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(StitchMobileColors.radiusXl),
        border: Border.all(
          color: hasError
              ? StitchMobileColors.error.withValues(alpha: 0.55)
              : StitchM3Theme.accent.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: StitchMobileColors.primary,
            ),
          ),
          const SizedBox(height: 10),
          if (hasError)
            Text(
              errorText!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: StitchMobileColors.error,
                height: 1.4,
              ),
            )
          else if (hasSets)
            for (var i = 0; i < sets!.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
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
                      setLine(sets![i]),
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
            ]
          else
            Text(
              '—',
              style: theme.textTheme.displaySmall?.copyWith(
                color: StitchMobileColors.outline,
                fontWeight: FontWeight.w700,
              ),
            ),
          if (hint != null && !hasError) ...[
            const SizedBox(height: 14),
            Text(
              hint!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: StitchMobileColors.outline,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
