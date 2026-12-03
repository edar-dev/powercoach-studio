import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/coach_mass_unit.dart';
import '../../domain/weekly_volume.dart';
import 'coach_tool_mass_unit_dropdown.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';

class _SetRow {
  _SetRow({
    required this.reps,
    required this.load,
    this.isHardSet = true,
  });

  final TextEditingController reps;
  final TextEditingController load;
  bool isHardSet;

  void dispose() {
    reps.dispose();
    load.dispose();
  }
}

/// Live calculator: sets × reps × load → session/weekly tonnage + hard sets.
class WeeklyVolumeCalculatorBody extends StatefulWidget {
  const WeeklyVolumeCalculatorBody({super.key});

  @override
  State<WeeklyVolumeCalculatorBody> createState() =>
      _WeeklyVolumeCalculatorBodyState();
}

class _WeeklyVolumeCalculatorBodyState
    extends State<WeeklyVolumeCalculatorBody> {
  final _sessionsController = TextEditingController(text: '4');
  final _rows = <_SetRow>[];
  bool _hardSetsOnly = false;
  CoachMassUnit _unit = CoachMassUnit.kg;

  @override
  void initState() {
    super.initState();
    _unit = CoachToolsPrefsStore.current.massUnit;
    _rows.addAll([
      _SetRow(
        reps: TextEditingController(text: '8'),
        load: TextEditingController(),
        isHardSet: true,
      ),
      _SetRow(
        reps: TextEditingController(text: '8'),
        load: TextEditingController(),
        isHardSet: true,
      ),
      _SetRow(
        reps: TextEditingController(text: '10'),
        load: TextEditingController(),
        isHardSet: true,
      ),
    ]);
  }

  @override
  void dispose() {
    _sessionsController.dispose();
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _onUnitChanged(CoachMassUnit next) async {
    if (next == _unit) return;
    for (final row in _rows) {
      rewriteCoachMassController(
        read: () => row.load.text,
        write: (v) => row.load.text = v,
        from: _unit,
        to: next,
      );
    }
    setState(() => _unit = next);
    await CoachToolsPrefsStore.current.setMassUnit(next);
  }

  void _addRow() {
    if (_rows.length >= kMaxWeeklyVolumeSets) return;
    setState(() {
      _rows.add(
        _SetRow(
          reps: TextEditingController(text: '8'),
          load: TextEditingController(),
          isHardSet: true,
        ),
      );
    });
  }

  void _removeRow(int index) {
    if (_rows.length <= 1) return;
    setState(() {
      _rows.removeAt(index).dispose();
    });
  }

  int? _parsePositiveInt(String raw) {
    final n = parseCoachToolNumber(raw);
    if (n == null) return null;
    if ((n - n.roundToDouble()).abs() > 1e-9) return null;
    return n.round();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final unitLabel = coachMassUnitLabel(l10n, _unit);
    final sessions = _parsePositiveInt(_sessionsController.text);

    final parsedSets = <WeeklyVolumeSet>[];
    var anyLoadEmpty = false;
    var anyRepsEmpty = false;
    String? parseError;

    for (final row in _rows) {
      final repsEmpty = row.reps.text.trim().isEmpty;
      final loadEmpty = row.load.text.trim().isEmpty;
      if (repsEmpty) anyRepsEmpty = true;
      if (loadEmpty) anyLoadEmpty = true;
      if (repsEmpty || loadEmpty) continue;

      final reps = _parsePositiveInt(row.reps.text);
      final loadKg = parseCoachMassToKg(row.load.text, _unit);
      if (reps == null) {
        parseError = l10n.coachToolsInvalidWeeklyVolumeReps;
        break;
      }
      if (loadKg == null || loadKg <= 0) {
        parseError = l10n.coachToolsInvalidWeeklyVolumeLoad;
        break;
      }
      parsedSets.add(
        WeeklyVolumeSet(
          reps: reps,
          loadKg: loadKg,
          isHardSet: row.isHardSet,
        ),
      );
    }

    String? errorText;
    WeeklyVolumeResult? result;
    final sessionsEmpty = _sessionsController.text.trim().isEmpty;
    final waiting =
        anyLoadEmpty || anyRepsEmpty || sessionsEmpty || parsedSets.isEmpty;

    if (parseError != null) {
      errorText = parseError;
    } else if (!waiting) {
      if (sessions == null) {
        errorText = l10n.coachToolsInvalidWeeklyVolumeSessions;
      } else {
        final validation = validateWeeklyVolumeInputs(
          sets: parsedSets,
          sessionsPerWeek: sessions,
          hardSetsOnly: _hardSetsOnly,
        );
        switch (validation) {
          case null:
            result = calculateWeeklyVolume(
              sets: parsedSets,
              sessionsPerWeek: sessions,
              hardSetsOnly: _hardSetsOnly,
            );
          case 'sessions_out_of_range':
            errorText = l10n.coachToolsInvalidWeeklyVolumeSessions;
          case 'reps_out_of_range':
            errorText = l10n.coachToolsInvalidWeeklyVolumeReps;
          case 'load_out_of_range':
            errorText = l10n.coachToolsInvalidWeeklyVolumeLoad;
          case 'no_counted_sets':
            errorText = l10n.coachToolsWeeklyVolumeNoHardSets;
          case 'sets_empty':
          case 'sets_out_of_range':
            errorText = l10n.coachToolsInvalidWeeklyVolumeSets;
          default:
            errorText = l10n.coachToolsInvalidWeeklyVolumeSets;
        }
      }
    }

    String formatMass(double kg) {
      final display = _unit == CoachMassUnit.kg ? kg : kgToLb(kg);
      return formatWeeklyVolumeNumber(display);
    }

    final valueText = result == null
        ? null
        : l10n.coachToolsResultMass(
            formatMass(result.weeklyTonnageKg),
            unitLabel,
          );
    final subtitle = result == null
        ? null
        : l10n.coachToolsWeeklyVolumeSubtitle(
            '${result.weeklyHardSets}',
            formatMass(result.sessionTonnageKg),
            unitLabel,
            formatMass(result.averageIntensityKg),
            unitLabel,
          );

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
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  l10n.coachToolsWeeklyVolumeHardSetsOnlyLabel,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: StitchMobileColors.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                value: _hardSetsOnly,
                onChanged: (v) => setState(() => _hardSetsOnly = v),
              ),
              const SizedBox(height: 8),
              CoachToolNumericField(
                label: l10n.coachToolsWeeklyVolumeSessionsLabel,
                controller: _sessionsController,
                hint: '4',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              Text(
                l10n.coachToolsWeeklyVolumeSetsHeading(_rows.length.toString()),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: StitchMobileColors.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < _rows.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                _buildSetRow(context, l10n, unitLabel, i),
              ],
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed:
                    _rows.length >= kMaxWeeklyVolumeSets ? null : _addRow,
                icon: const Icon(Icons.add),
                label: Text(l10n.coachToolsWeeklyVolumeAddSet),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultCard(
          label: l10n.coachToolsWeeklyVolumeResultLabel,
          valueText: valueText,
          subtitle: subtitle,
          hint: l10n.coachToolsWeeklyVolumeFormulaHint,
          errorText: errorText,
          footer: valueText == null
              ? null
              : CoachToolShareButton(
                  shareText: buildCoachToolShareText(
                    label: l10n.coachToolsWeeklyVolumeResultLabel,
                    value: valueText,
                    subtitle: subtitle,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildSetRow(
    BuildContext context,
    AppLocalizations l10n,
    String unitLabel,
    int index,
  ) {
    final row = _rows[index];
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: StitchMobileColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: StitchMobileColors.surfaceContainerHighest
              .withValues(alpha: 0.85),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                l10n.coachToolsWeeklyVolumeSetIndex('${index + 1}'),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: StitchMobileColors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: l10n.coachToolsWeeklyVolumeRemoveSet,
                onPressed: _rows.length <= 1 ? null : () => _removeRow(index),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: CoachToolNumericField(
                  label: l10n.coachToolsRepsLabel,
                  controller: row.reps,
                  hint: '8',
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: CoachToolNumericField(
                  label: l10n.coachToolsWeeklyVolumeLoadLabel,
                  controller: row.load,
                  suffixText: unitLabel,
                  hint: _unit == CoachMassUnit.kg ? '100' : '220',
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              l10n.coachToolsWeeklyVolumeHardSetLabel,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: StitchMobileColors.onSurface,
              ),
            ),
            value: row.isHardSet,
            onChanged: (v) => setState(() => row.isHardSet = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
          ),
        ],
      ),
    );
  }
}
