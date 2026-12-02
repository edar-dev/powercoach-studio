import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../workouts/domain/maximal_load_math.dart';
import '../../domain/bar_conversion.dart';
import 'coach_tool_labeled_dropdown.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_section_card.dart';

/// Live calculator: convert load between straight bar and specialty variants.
class BarConvertCalculatorBody extends StatefulWidget {
  const BarConvertCalculatorBody({super.key});

  @override
  State<BarConvertCalculatorBody> createState() =>
      _BarConvertCalculatorBodyState();
}

class _BarConvertCalculatorBodyState extends State<BarConvertCalculatorBody> {
  final _loadController = TextEditingController();
  final _sourceFactorController = TextEditingController(
    text: formatBarFactor(defaultBarFactor(BarVariant.straight)),
  );
  final _targetFactorController = TextEditingController(
    text: formatBarFactor(defaultBarFactor(BarVariant.safetySquat)),
  );

  BarVariant _source = BarVariant.straight;
  BarVariant _target = BarVariant.safetySquat;

  @override
  void dispose() {
    _loadController.dispose();
    _sourceFactorController.dispose();
    _targetFactorController.dispose();
    super.dispose();
  }

  void _onSourceChanged(BarVariant? next) {
    if (next == null || next == _source) return;
    setState(() {
      _source = next;
      _sourceFactorController.text = formatBarFactor(defaultBarFactor(next));
    });
  }

  void _onTargetChanged(BarVariant? next) {
    if (next == null || next == _target) return;
    setState(() {
      _target = next;
      _targetFactorController.text = formatBarFactor(defaultBarFactor(next));
    });
  }

  String _variantLabel(AppLocalizations l10n, BarVariant variant) {
    switch (variant) {
      case BarVariant.straight:
        return l10n.coachToolsBarStraight;
      case BarVariant.safetySquat:
        return l10n.coachToolsBarSafetySquat;
      case BarVariant.trapHex:
        return l10n.coachToolsBarTrapHex;
      case BarVariant.cambered:
        return l10n.coachToolsBarCambered;
      case BarVariant.swissFootball:
        return l10n.coachToolsBarSwissFootball;
    }
  }

  List<DropdownMenuItem<BarVariant>> _variantItems(AppLocalizations l10n) {
    return [
      for (final variant in BarVariant.values)
        DropdownMenuItem(
          value: variant,
          child: Text(_variantLabel(l10n, variant)),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final load = parseCoachToolNumber(_loadController.text);
    final sourceFactor = parseCoachToolNumber(_sourceFactorController.text);
    final targetFactor = parseCoachToolNumber(_targetFactorController.text);
    final loadEmpty = _loadController.text.trim().isEmpty;
    final sourceFactorEmpty = _sourceFactorController.text.trim().isEmpty;
    final targetFactorEmpty = _targetFactorController.text.trim().isEmpty;

    String? errorText;
    String? valueText;
    String? subtitle;

    if (!loadEmpty && (load == null || load <= 0)) {
      errorText = l10n.coachToolsInvalidBarConvertLoad;
    } else if (!sourceFactorEmpty &&
        (sourceFactor == null || sourceFactor <= 0)) {
      errorText = l10n.coachToolsInvalidBarConvertFactor;
    } else if (!targetFactorEmpty &&
        (targetFactor == null || targetFactor <= 0)) {
      errorText = l10n.coachToolsInvalidBarConvertFactor;
    } else if (load != null && sourceFactor != null && targetFactor != null) {
      final validation = validateBarConversionInputs(
        sourceLoad: load,
        sourceFactor: sourceFactor,
        targetFactor: targetFactor,
      );
      switch (validation) {
        case 'load_out_of_range':
          errorText = l10n.coachToolsInvalidBarConvertLoad;
        case 'source_factor_out_of_range':
        case 'target_factor_out_of_range':
          errorText = l10n.coachToolsInvalidBarConvertFactor;
        case null:
          final result = convertBarLoad(
            sourceLoad: load,
            sourceVariant: _source,
            targetVariant: _target,
            sourceFactor: sourceFactor,
            targetFactor: targetFactor,
          );
          valueText =
              l10n.coachToolsResultKg(formatMaximalDisplayKg(result.targetLoad));
          subtitle = l10n.coachToolsBarConvertStraightEquiv(
            formatMaximalDisplayKg(result.straightEquivalent),
          );
        default:
          errorText = l10n.coachToolsInvalidBarConvertLoad;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CoachToolSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CoachToolNumericField(
                label: l10n.coachToolsBarConvertLoadLabel,
                controller: _loadController,
                suffixText: l10n.coachToolsUnitKg,
                hint: '100',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              CoachToolLabeledDropdown<BarVariant>(
                label: l10n.coachToolsBarConvertSourceLabel,
                value: _source,
                items: _variantItems(l10n),
                onChanged: _onSourceChanged,
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsBarConvertSourceFactorLabel,
                controller: _sourceFactorController,
                hint: formatBarFactor(defaultBarFactor(_source)),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              CoachToolLabeledDropdown<BarVariant>(
                label: l10n.coachToolsBarConvertTargetLabel,
                value: _target,
                items: _variantItems(l10n),
                onChanged: _onTargetChanged,
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsBarConvertTargetFactorLabel,
                controller: _targetFactorController,
                hint: formatBarFactor(defaultBarFactor(_target)),
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultCard(
          label: l10n.coachToolsBarConvertResultLabel,
          valueText: valueText,
          subtitle: subtitle,
          hint: l10n.coachToolsBarConvertFormulaHint,
          errorText: errorText,
        ),
      ],
    );
  }
}
