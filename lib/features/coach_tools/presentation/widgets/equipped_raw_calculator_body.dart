import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/coach_mass_unit.dart';
import '../../domain/equipped_raw.dart';
import 'coach_tool_choice_chip.dart';
import 'coach_tool_mass_unit_dropdown.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';

/// Live calculator: rough equipped ↔ raw load conversion.
class EquippedRawCalculatorBody extends StatefulWidget {
  const EquippedRawCalculatorBody({super.key});

  @override
  State<EquippedRawCalculatorBody> createState() =>
      _EquippedRawCalculatorBodyState();
}

class _EquippedRawCalculatorBodyState extends State<EquippedRawCalculatorBody> {
  final _loadController = TextEditingController();
  final _boostController = TextEditingController(
    text: kDefaultEquippedBoostSquatPercent.toStringAsFixed(0),
  );
  CoachMassUnit _unit = CoachMassUnit.kg;
  EquippedRawDirection _direction = EquippedRawDirection.equippedToRaw;
  EquippedRawLift _lift = EquippedRawLift.squat;

  @override
  void initState() {
    super.initState();
    _unit = CoachToolsPrefsStore.current.massUnit;
  }

  @override
  void dispose() {
    _loadController.dispose();
    _boostController.dispose();
    super.dispose();
  }

  Future<void> _onUnitChanged(CoachMassUnit next) async {
    if (next == _unit) return;
    rewriteCoachMassController(
      read: () => _loadController.text,
      write: (v) => _loadController.text = v,
      from: _unit,
      to: next,
    );
    setState(() => _unit = next);
    await CoachToolsPrefsStore.current.setMassUnit(next);
  }

  void _onLiftChanged(EquippedRawLift lift) {
    setState(() {
      _lift = lift;
      _boostController.text =
          defaultEquippedBoostPercent(lift).toStringAsFixed(0);
    });
  }

  String _directionLabel(AppLocalizations l10n, EquippedRawDirection d) {
    switch (d) {
      case EquippedRawDirection.equippedToRaw:
        return l10n.coachToolsEquippedRawDirectionEquippedToRaw;
      case EquippedRawDirection.rawToEquipped:
        return l10n.coachToolsEquippedRawDirectionRawToEquipped;
    }
  }

  String _liftLabel(AppLocalizations l10n, EquippedRawLift lift) {
    switch (lift) {
      case EquippedRawLift.squat:
        return l10n.coachToolsLiftSquat;
      case EquippedRawLift.bench:
        return l10n.coachToolsLiftBench;
      case EquippedRawLift.deadlift:
        return l10n.coachToolsLiftDeadlift;
      case EquippedRawLift.total:
        return l10n.coachToolsEquippedRawLiftTotal;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final unitLabel = coachMassUnitLabel(l10n, _unit);

    final loadKg = parseCoachMassToKg(_loadController.text, _unit);
    final loadEmpty = _loadController.text.trim().isEmpty;
    final boostRaw = _boostController.text.trim().replaceAll(',', '.');
    final boostEmpty = boostRaw.isEmpty;
    final boostPercent = boostEmpty ? null : double.tryParse(boostRaw);

    String? errorText;
    EquippedRawConversion? conversion;

    if (!loadEmpty && (loadKg == null || loadKg <= 0)) {
      errorText = l10n.coachToolsInvalidEquippedRawLoad;
    } else if (!boostEmpty && boostPercent == null) {
      errorText = l10n.coachToolsInvalidEquippedRawBoost;
    } else if (loadKg != null) {
      final boost = boostPercent ?? defaultEquippedBoostPercent(_lift);
      final validation = validateEquippedRawInputs(
        loadKg: loadKg,
        boostPercent: boost,
      );
      if (validation == 'load_out_of_range') {
        errorText = l10n.coachToolsInvalidEquippedRawLoad;
      } else if (validation == 'boost_out_of_range') {
        errorText = l10n.coachToolsInvalidEquippedRawBoost;
      } else {
        conversion = convertEquippedRaw(
          direction: _direction,
          lift: _lift,
          loadKg: loadKg,
          boostPercent: boost,
        );
      }
    }

    final resolved = conversion;
    final valueText = resolved == null
        ? null
        : '${formatCoachMassFromKg(resolved.resultLoadKg, _unit)} $unitLabel';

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
              Text(
                l10n.coachToolsEquippedRawDirectionLabel,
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
                  for (final d in EquippedRawDirection.values)
                    CoachToolChoiceChip(
                      label: _directionLabel(l10n, d),
                      selected: _direction == d,
                      onTap: () => setState(() => _direction = d),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                l10n.coachToolsEquippedRawLiftLabel,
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
                  for (final lift in EquippedRawLift.values)
                    CoachToolChoiceChip(
                      label: _liftLabel(l10n, lift),
                      selected: _lift == lift,
                      onTap: () => _onLiftChanged(lift),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsEquippedRawLoadLabel,
                controller: _loadController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '200' : '440',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsEquippedRawBoostLabel,
                controller: _boostController,
                suffixText: '%',
                hint: '8',
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultCard(
          label: l10n.coachToolsEquippedRawResultLabel,
          valueText: errorText == null ? valueText : null,
          errorText: errorText,
          hint: errorText == null ? l10n.coachToolsEquippedRawFormulaHint : null,
          footer: resolved == null || errorText != null
              ? null
              : CoachToolShareButton(
                  shareText: buildCoachToolShareText(
                    label: l10n.coachToolsEquippedRawResultLabel,
                    value: valueText!,
                    subtitle: l10n.coachToolsEquippedRawFormulaHint,
                  ),
                ),
        ),
      ],
    );
  }
}
