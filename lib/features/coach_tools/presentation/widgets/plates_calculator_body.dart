import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/plate_loading.dart';
import 'coach_tool_choice_chip.dart';
import 'coach_tool_field_decoration.dart';
import 'coach_tool_labeled_dropdown.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_list_card.dart';
import 'coach_tool_section_card.dart';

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
    final theme = Theme.of(context);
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

    List<Widget>? lines;
    Widget? footer;
    if (result != null) {
      final plates = result.platesPerSide;
      if (plates.isEmpty) {
        lines = [
          Text(
            l10n.coachToolsPlatesEmptyBarNote,
            style: theme.textTheme.titleLarge?.copyWith(
              color: StitchMobileColors.onSurface,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              height: 1.2,
            ),
          ),
        ];
      } else {
        lines = [
          for (final entry in plates)
            Text(
              l10n.coachToolsPlatesSideLine(
                formatPlateWeight(entry.weight),
                unitLabel,
                '${entry.count}',
              ),
              style: theme.textTheme.titleLarge?.copyWith(
                color: StitchMobileColors.onSurface,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                height: 1.2,
              ),
            ),
        ];
      }

      final dens = _enabledPlates.toList();
      final resolvedTarget = result.achievedTotal + result.remainder;
      final nearest = !result.exact
          ? findNearestExactPlateTargets(
              targetTotal: resolvedTarget,
              barWeight: result.barWeight,
              unit: _unit,
              denominations: dens,
            )
          : const NearestExactPlateTargets();

      footer = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.coachToolsPlatesAchievedLine(
              formatPlateWeight(result.achievedTotal),
              unitLabel,
            ),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: StitchMobileColors.onSurfaceVariant,
            ),
          ),
          if (!result.exact) ...[
            const SizedBox(height: 6),
            Text(
              l10n.coachToolsPlatesRemainderLine(
                formatPlateWeight(result.remainder),
                unitLabel,
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: StitchM3Theme.warning,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (nearest.hasSuggestion) ...[
              const SizedBox(height: 10),
              if (nearest.below != null)
                _NearestExactSuggestion(
                  label: l10n.coachToolsPlatesNearestExactBelow(
                    formatPlateWeight(nearest.below!),
                    unitLabel,
                  ),
                  onApply: () {
                    _targetController.text =
                        formatPlateWeight(nearest.below!);
                    setState(() {});
                  },
                  applyLabel: l10n.coachToolsPlatesApplyNearestExact,
                ),
              if (nearest.above != null) ...[
                if (nearest.below != null) const SizedBox(height: 4),
                _NearestExactSuggestion(
                  label: l10n.coachToolsPlatesNearestExactAbove(
                    formatPlateWeight(nearest.above!),
                    unitLabel,
                  ),
                  onApply: () {
                    _targetController.text =
                        formatPlateWeight(nearest.above!);
                    setState(() {});
                  },
                  applyLabel: l10n.coachToolsPlatesApplyNearestExact,
                ),
              ],
            ],
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CoachToolSectionCard(
          child: Column(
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
                style: coachToolFieldLabelStyle(context),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final weight in _catalog)
                    CoachToolChoiceChip(
                      label: '${formatPlateWeight(weight)} $unitLabel',
                      selected: _enabledPlates.contains(weight),
                      onTap: () => _togglePlate(weight),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultListCard(
          label: l10n.coachToolsPlatesResultLabel,
          lines: lines,
          footer: footer,
          errorText: errorText,
          hint: errorText == null ? l10n.coachToolsPlatesFormulaHint : null,
        ),
      ],
    );
  }
}

class _NearestExactSuggestion extends StatelessWidget {
  const _NearestExactSuggestion({
    required this.label,
    required this.onApply,
    required this.applyLabel,
  });

  final String label;
  final VoidCallback onApply;
  final String applyLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: StitchMobileColors.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ),
        TextButton(
          onPressed: onApply,
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          child: Text(applyLabel),
        ),
      ],
    );
  }
}
