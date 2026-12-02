import 'package:flutter/material.dart';

import '../../../../core/ui/widgets/app_snackbar.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/bar_conversion.dart';
import '../../domain/coach_mass_unit.dart';
import 'coach_tool_labeled_dropdown.dart';
import 'coach_tool_mass_unit_dropdown.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';
import 'coach_tool_text_field.dart';

/// Live calculator: convert load between straight bar and specialty variants.
class BarConvertCalculatorBody extends StatefulWidget {
  const BarConvertCalculatorBody({super.key});

  @override
  State<BarConvertCalculatorBody> createState() =>
      _BarConvertCalculatorBodyState();
}

class _BarConvertCalculatorBodyState extends State<BarConvertCalculatorBody> {
  final _loadController = TextEditingController();
  final _sourceFactorController = TextEditingController();
  final _targetFactorController = TextEditingController();
  final _profileNameController = TextEditingController();

  BarVariant _source = BarVariant.straight;
  BarVariant _target = BarVariant.safetySquat;
  CoachMassUnit _unit = CoachMassUnit.kg;
  String? _selectedProfile;

  @override
  void initState() {
    super.initState();
    final store = CoachToolsPrefsStore.current;
    _unit = store.massUnit;
    final factors = store.barFactors;
    _sourceFactorController.text =
        formatBarFactor(factors[_source] ?? defaultBarFactor(_source));
    _targetFactorController.text =
        formatBarFactor(factors[_target] ?? defaultBarFactor(_target));
  }

  @override
  void dispose() {
    _loadController.dispose();
    _sourceFactorController.dispose();
    _targetFactorController.dispose();
    _profileNameController.dispose();
    super.dispose();
  }

  Map<BarVariant, double> _currentFactorsMap() {
    final store = CoachToolsPrefsStore.current;
    final map = Map<BarVariant, double>.of(store.barFactors);
    final src = parseCoachToolNumber(_sourceFactorController.text);
    final tgt = parseCoachToolNumber(_targetFactorController.text);
    if (src != null) map[_source] = src;
    if (tgt != null) map[_target] = tgt;
    return map;
  }

  Future<void> _persistCurrentFactors() async {
    await CoachToolsPrefsStore.current.setBarFactors(_currentFactorsMap());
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

  void _onSourceChanged(BarVariant? next) {
    if (next == null || next == _source) return;
    final factors = CoachToolsPrefsStore.current.barFactors;
    setState(() {
      _source = next;
      _sourceFactorController.text =
          formatBarFactor(factors[next] ?? defaultBarFactor(next));
    });
  }

  void _onTargetChanged(BarVariant? next) {
    if (next == null || next == _target) return;
    final factors = CoachToolsPrefsStore.current.barFactors;
    setState(() {
      _target = next;
      _targetFactorController.text =
          formatBarFactor(factors[next] ?? defaultBarFactor(next));
    });
  }

  Future<void> _saveFactors() async {
    await _persistCurrentFactors();
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    showAppSnackBar(
      context,
      content: Text(l10n.coachToolsBarConvertFactorsSaved),
    );
    setState(() {});
  }

  Future<void> _resetFactors() async {
    await CoachToolsPrefsStore.current.resetBarFactorsToDefaults();
    final factors = CoachToolsPrefsStore.current.barFactors;
    setState(() {
      _sourceFactorController.text =
          formatBarFactor(factors[_source] ?? defaultBarFactor(_source));
      _targetFactorController.text =
          formatBarFactor(factors[_target] ?? defaultBarFactor(_target));
    });
  }

  Future<void> _saveProfile() async {
    final name = _profileNameController.text.trim();
    if (name.isEmpty) return;
    await _persistCurrentFactors();
    await CoachToolsPrefsStore.current.saveBarProfile(name);
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    showAppSnackBar(
      context,
      content: Text(l10n.coachToolsBarConvertProfileSaved),
    );
    setState(() {
      _selectedProfile = name;
      _profileNameController.clear();
    });
  }

  Future<void> _loadProfile(String? name) async {
    if (name == null) return;
    await CoachToolsPrefsStore.current.loadBarProfile(name);
    final factors = CoachToolsPrefsStore.current.barFactors;
    setState(() {
      _selectedProfile = name;
      _sourceFactorController.text =
          formatBarFactor(factors[_source] ?? defaultBarFactor(_source));
      _targetFactorController.text =
          formatBarFactor(factors[_target] ?? defaultBarFactor(_target));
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
    final unitLabel = coachMassUnitLabel(l10n, _unit);
    final loadKg = parseCoachMassToKg(_loadController.text, _unit);
    final sourceFactor = parseCoachToolNumber(_sourceFactorController.text);
    final targetFactor = parseCoachToolNumber(_targetFactorController.text);
    final loadEmpty = _loadController.text.trim().isEmpty;
    final sourceFactorEmpty = _sourceFactorController.text.trim().isEmpty;
    final targetFactorEmpty = _targetFactorController.text.trim().isEmpty;
    final profiles = CoachToolsPrefsStore.current.barProfiles;

    String? errorText;
    String? valueText;
    String? subtitle;

    if (!loadEmpty && (loadKg == null || loadKg <= 0)) {
      errorText = l10n.coachToolsInvalidBarConvertLoad;
    } else if (!sourceFactorEmpty &&
        (sourceFactor == null || sourceFactor <= 0)) {
      errorText = l10n.coachToolsInvalidBarConvertFactor;
    } else if (!targetFactorEmpty &&
        (targetFactor == null || targetFactor <= 0)) {
      errorText = l10n.coachToolsInvalidBarConvertFactor;
    } else if (loadKg != null && sourceFactor != null && targetFactor != null) {
      final validation = validateBarConversionInputs(
        sourceLoad: loadKg,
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
            sourceLoad: loadKg,
            sourceVariant: _source,
            targetVariant: _target,
            sourceFactor: sourceFactor,
            targetFactor: targetFactor,
          );
          valueText = l10n.coachToolsResultMass(
            formatCoachMassFromKg(result.targetLoad, _unit),
            unitLabel,
          );
          subtitle = l10n.coachToolsBarConvertStraightEquiv(
            formatCoachMassFromKg(result.straightEquivalent, _unit),
            unitLabel,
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
              CoachToolMassUnitDropdown(
                value: _unit,
                onChanged: _onUnitChanged,
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsBarConvertLoadLabel,
                controller: _loadController,
                suffixText: unitLabel,
                hint: _unit == CoachMassUnit.kg ? '100' : '225',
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
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: _saveFactors,
                    child: Text(l10n.coachToolsBarConvertSaveFactors),
                  ),
                  TextButton(
                    onPressed: _resetFactors,
                    child: Text(l10n.coachToolsBarConvertResetFactors),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              CoachToolTextField(
                label: l10n.coachToolsBarConvertSaveProfile,
                controller: _profileNameController,
                hint: l10n.coachToolsBarConvertProfileNameHint,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonal(
                  onPressed: _profileNameController.text.trim().isEmpty
                      ? null
                      : _saveProfile,
                  child: Text(l10n.coachToolsBarConvertSaveProfile),
                ),
              ),
              if (profiles.isNotEmpty) ...[
                const SizedBox(height: 12),
                CoachToolLabeledDropdown<String>(
                  label: l10n.coachToolsBarConvertLoadProfile,
                  value: () {
                    final selected = _selectedProfile;
                    if (selected != null &&
                        profiles.any((p) => p.name == selected)) {
                      return selected;
                    }
                    return profiles.first.name;
                  }(),
                  items: [
                    for (final profile in profiles)
                      DropdownMenuItem(
                        value: profile.name,
                        child: Text(profile.name),
                      ),
                  ],
                  onChanged: _loadProfile,
                ),
              ],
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
          footer: valueText == null
              ? null
              : CoachToolShareButton(
                  shareText: buildCoachToolShareText(
                    label: l10n.coachToolsBarConvertResultLabel,
                    value: valueText,
                    subtitle: subtitle,
                  ),
                ),
        ),
      ],
    );
  }
}
