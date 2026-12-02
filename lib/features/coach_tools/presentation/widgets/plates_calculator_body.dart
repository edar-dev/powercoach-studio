import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/plate_loading.dart';
import 'coach_tool_labeled_dropdown.dart';
import 'coach_tool_numeric_field.dart';

/// Live calculator: target load + bar → plates per side (kg/lb).
class PlatesCalculatorBody extends StatefulWidget {
  const PlatesCalculatorBody({super.key});

  @override
  State<PlatesCalculatorBody> createState() => _PlatesCalculatorBodyState();
}

class _PlatesCalculatorBodyState extends State<PlatesCalculatorBody> {
  final _targetController = TextEditingController();
  final _barController = TextEditingController(
    text: formatPlateWeight(kDefaultBarWeightKg),
  );

  PlateUnit _unit = PlateUnit.kg;
  late Set<double> _enabledPlates =
      Set<double>.from(kDefaultPlateDenominationsKg);

  @override
  void dispose() {
    _targetController.dispose();
    _barController.dispose();
    super.dispose();
  }

  List<double> get _catalog =>
      _unit == PlateUnit.kg
          ? kDefaultPlateDenominationsKg
          : kDefaultPlateDenominationsLb;

  void _onUnitChanged(PlateUnit? next) {
    if (next == null || next == _unit) return;
    setState(() {
      _unit = next;
      _enabledPlates = Set<double>.from(defaultPlateDenominations(next));
      _barController.text = formatPlateWeight(defaultBarWeight(next));
    });
  }

  void _togglePlate(double weight) {
    setState(() {
      if (_enabledPlates.contains(weight)) {
        if (_enabledPlates.length == 1) return;
        _enabledPlates = {..._enabledPlates}..remove(weight);
      } else {
        _enabledPlates = {..._enabledPlates, weight};
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final target = parseCoachToolNumber(_targetController.text);
    final bar = parseCoachToolNumber(_barController.text);
    final targetEmpty = _targetController.text.trim().isEmpty;
    final barEmpty = _barController.text.trim().isEmpty;

    String? errorText;
    PlateLoadingResult? result;

    if (!targetEmpty && (target == null || target <= 0)) {
      errorText = l10n.coachToolsInvalidPlatesTarget;
    } else if (!barEmpty && (bar == null || bar <= 0)) {
      errorText = l10n.coachToolsInvalidPlatesBar;
    } else if (target != null && bar != null) {
      final dens = _enabledPlates.toList();
      final validation = validatePlateLoadingInputs(
        targetTotal: target,
        barWeight: bar,
        denominations: dens,
      );
      switch (validation) {
        case 'target_out_of_range':
          errorText = l10n.coachToolsInvalidPlatesTarget;
        case 'bar_out_of_range':
          errorText = l10n.coachToolsInvalidPlatesBar;
        case 'target_below_bar':
          errorText = l10n.coachToolsInvalidPlatesTargetBelowBar;
        case 'no_denominations':
          errorText = l10n.coachToolsInvalidPlatesDenominations;
        case null:
          result = calculatePlateLoading(
            targetTotal: target,
            barWeight: bar,
            unit: _unit,
            denominations: dens,
          );
        default:
          errorText = l10n.coachToolsInvalidPlatesTarget;
      }
    }

    final unitLabel =
        _unit == PlateUnit.kg ? l10n.coachToolsUnitKg : l10n.coachToolsUnitLb;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CoachToolLabeledDropdown<PlateUnit>(
          label: l10n.coachToolsPlatesUnitLabel,
          value: _unit,
          items: [
            DropdownMenuItem(
              value: PlateUnit.kg,
              child: Text(l10n.coachToolsUnitKg),
            ),
            DropdownMenuItem(
              value: PlateUnit.lb,
              child: Text(l10n.coachToolsUnitLb),
            ),
          ],
          onChanged: _onUnitChanged,
        ),
        const SizedBox(height: 14),
        CoachToolNumericField(
          label: l10n.coachToolsPlatesTargetLabel,
          controller: _targetController,
          suffixText: unitLabel,
          hint: _unit == PlateUnit.kg ? '100' : '225',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        CoachToolNumericField(
          label: l10n.coachToolsPlatesBarLabel,
          controller: _barController,
          suffixText: unitLabel,
          hint: formatPlateWeight(defaultBarWeight(_unit)),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        Text(
          l10n.coachToolsPlatesAvailableLabel.toUpperCase(),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.9,
            color: StitchMobileColors.primary,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final weight in _catalog)
              FilterChip(
                label: Text('${formatPlateWeight(weight)} $unitLabel'),
                selected: _enabledPlates.contains(weight),
                onSelected: (_) => _togglePlate(weight),
                showCheckmark: false,
                selectedColor:
                    StitchM3Theme.accent.withValues(alpha: 0.35),
                backgroundColor:
                    StitchMobileColors.surfaceContainerLow,
                side: BorderSide(
                  color: _enabledPlates.contains(weight)
                      ? StitchM3Theme.accent.withValues(alpha: 0.55)
                      : StitchMobileColors.surfaceContainerHighest,
                ),
                labelStyle: TextStyle(
                  color: _enabledPlates.contains(weight)
                      ? Colors.white
                      : StitchMobileColors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
        _PlatesPerSideResult(
          label: l10n.coachToolsPlatesResultLabel,
          result: result,
          errorText: errorText,
          hint: errorText == null ? l10n.coachToolsPlatesFormulaHint : null,
          plateLine: (entry) => l10n.coachToolsPlatesSideLine(
            formatPlateWeight(entry.weight),
            unitLabel,
            '${entry.count}',
          ),
          emptyBarNote: l10n.coachToolsPlatesEmptyBarNote,
          remainderLine: result != null && !result.exact
              ? l10n.coachToolsPlatesRemainderLine(
                  formatPlateWeight(result.remainder),
                  unitLabel,
                )
              : null,
          achievedLine: result != null
              ? l10n.coachToolsPlatesAchievedLine(
                  formatPlateWeight(result.achievedTotal),
                  unitLabel,
                )
              : null,
        ),
      ],
    );
  }
}

/// Dominant result list for plates per side (mirrors warm-up result chrome).
class _PlatesPerSideResult extends StatelessWidget {
  const _PlatesPerSideResult({
    required this.label,
    required this.plateLine,
    required this.emptyBarNote,
    this.result,
    this.hint,
    this.errorText,
    this.remainderLine,
    this.achievedLine,
  });

  final String label;
  final PlateLoadingResult? result;
  final String Function(PlateSideEntry entry) plateLine;
  final String emptyBarNote;
  final String? hint;
  final String? errorText;
  final String? remainderLine;
  final String? achievedLine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasError = errorText != null && errorText!.isNotEmpty;
    final hasResult = result != null;
    final plates = result?.platesPerSide ?? const <PlateSideEntry>[];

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
          else if (hasResult && plates.isEmpty)
            Text(
              emptyBarNote,
              style: theme.textTheme.titleLarge?.copyWith(
                color: StitchMobileColors.onSurface,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                height: 1.2,
              ),
            )
          else if (hasResult)
            for (var i = 0; i < plates.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              Text(
                plateLine(plates[i]),
                style: theme.textTheme.titleLarge?.copyWith(
                  color: StitchMobileColors.onSurface,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  height: 1.2,
                ),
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
          if (!hasError && achievedLine != null) ...[
            const SizedBox(height: 14),
            Text(
              achievedLine!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: StitchMobileColors.onSurfaceVariant,
              ),
            ),
          ],
          if (!hasError && remainderLine != null) ...[
            const SizedBox(height: 6),
            Text(
              remainderLine!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: StitchM3Theme.warning,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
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
