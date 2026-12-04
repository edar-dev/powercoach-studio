import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../data/custom_exercise_item.dart';
import '../../domain/exercise_library_muscle_filter.dart';
import 'exercise_muscle_chips_row.dart';

/// Result of a bulk muscle-tag pass: id → chosen primary muscle name.
typedef ExerciseBulkTagSelections
    = Map<String, ExerciseLibraryMuscleGroup>;

/// Lists untagged manual customs and lets the coach assign a primary muscle.
///
/// Optional per-row "Suggest" uses [guessMuscleGroupFromName] with confirm via
/// [onConfirmSuggestion].
class ExerciseLibraryBulkTagSheet extends StatefulWidget {
  const ExerciseLibraryBulkTagSheet({
    super.key,
    required this.items,
    required this.onConfirmSuggestion,
    required this.onApply,
    required this.onCancel,
  });

  final List<CustomExerciseItem> items;
  final Future<bool> Function({
    required String exerciseName,
    required ExerciseLibraryMuscleGroup suggested,
  }) onConfirmSuggestion;
  final Future<void> Function(ExerciseBulkTagSelections selections) onApply;
  final VoidCallback onCancel;

  @override
  State<ExerciseLibraryBulkTagSheet> createState() =>
      _ExerciseLibraryBulkTagSheetState();
}

class _ExerciseLibraryBulkTagSheetState
    extends State<ExerciseLibraryBulkTagSheet> {
  late final Map<String, ExerciseLibraryMuscleGroup?> _selections;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selections = {
      for (final item in widget.items) item.id: null,
    };
  }

  int get _selectedCount =>
      _selections.values.whereType<ExerciseLibraryMuscleGroup>().length;

  Future<void> _suggestFor(CustomExerciseItem item) async {
    final suggested = guessMuscleGroupFromName(item.name);
    if (suggested == null) return;
    final confirmed = await widget.onConfirmSuggestion(
      exerciseName: item.name,
      suggested: suggested,
    );
    if (!mounted || !confirmed) return;
    setState(() => _selections[item.id] = suggested);
  }

  Future<void> _apply() async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context);
    final selected = <String, ExerciseLibraryMuscleGroup>{
      for (final entry in _selections.entries)
        if (entry.value != null) entry.key: entry.value!,
    };
    if (selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.exerciseLibraryTagUntaggedNoneSelected),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.onApply(selected);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.exerciseLibraryTagUntaggedSubtitle,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        for (var i = 0; i < widget.items.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          _BulkTagRow(
            item: widget.items[i],
            selected: _selections[widget.items[i].id],
            enabled: !_saving,
            onChanged: (value) {
              setState(() => _selections[widget.items[i].id] = value);
            },
            onSuggest: guessMuscleGroupFromName(widget.items[i].name) == null
                ? null
                : () => _suggestFor(widget.items[i]),
          ),
        ],
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _saving ? null : widget.onCancel,
                child: Text(l10n.exerciseLibraryCancel),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: _saving ? null : _apply,
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        _selectedCount == 0
                            ? l10n.exerciseLibraryTagUntaggedApply
                            : l10n.exerciseLibraryTagUntaggedApplyCount(
                                _selectedCount,
                              ),
                      ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _BulkTagRow extends StatelessWidget {
  const _BulkTagRow({
    required this.item,
    required this.selected,
    required this.enabled,
    required this.onChanged,
    required this.onSuggest,
  });

  final CustomExerciseItem item;
  final ExerciseLibraryMuscleGroup? selected;
  final bool enabled;
  final ValueChanged<ExerciseLibraryMuscleGroup?> onChanged;
  final VoidCallback? onSuggest;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.name,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                if (item.isMobility)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text(
                      l10n.exerciseLibraryTabMobilityExercises,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<ExerciseLibraryMuscleGroup?>(
              initialValue: selected,
              // Rebuild when selection changes from Suggest / parent setState.
              key: ValueKey('${item.id}-${selected?.name ?? 'none'}'),
              decoration: InputDecoration(
                labelText: l10n.exerciseLibraryPrimaryMuscleLabel,
                isDense: true,
              ),
              items: [
                DropdownMenuItem<ExerciseLibraryMuscleGroup?>(
                  value: null,
                  child: Text(l10n.exerciseLibraryPrimaryMuscleNone),
                ),
                for (final group in selectableExerciseMuscleGroups)
                  DropdownMenuItem<ExerciseLibraryMuscleGroup?>(
                    value: group,
                    child: Text(localizedExerciseMuscleLabel(l10n, group)),
                  ),
              ],
              onChanged: enabled ? onChanged : null,
            ),
            if (onSuggest != null) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: enabled ? onSuggest : null,
                  icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                  label: Text(l10n.exerciseLibraryTagUntaggedSuggest),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
