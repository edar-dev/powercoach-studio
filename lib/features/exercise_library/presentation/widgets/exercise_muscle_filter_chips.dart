import 'package:flutter/material.dart';

import '../../../../core/theme/marketing_dark_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/exercise_library_muscle_filter.dart';
import 'exercise_muscle_chips_row.dart';

/// Horizontal scrollable muscle filter chips (All + six buckets).
///
/// Shared by the exercise library toolbar and workout builder pickers.
class ExerciseMuscleFilterChips extends StatelessWidget {
  const ExerciseMuscleFilterChips({
    super.key,
    required this.selected,
    required this.onSelected,
    this.padding = EdgeInsets.zero,
  });

  final ExerciseLibraryMuscleGroup selected;
  final ValueChanged<ExerciseLibraryMuscleGroup> onSelected;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Padding(
      padding: padding,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final group in ExerciseLibraryMuscleGroup.values) ...[
              if (group != ExerciseLibraryMuscleGroup.all)
                const SizedBox(width: 8),
              _MuscleFilterChip(
                key: ValueKey('muscle-filter-chip-${group.name}'),
                label: localizedExerciseMuscleLabel(l10n, group),
                selected: selected == group,
                onSelected: () => onSelected(group),
                theme: theme,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MuscleFilterChip extends StatelessWidget {
  const _MuscleFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    required this.theme,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      labelStyle: theme.textTheme.labelMedium?.copyWith(
        color: selected ? Colors.white : MarketingDarkColors.slate300,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
      ),
      selectedColor: MarketingDarkColors.brand,
      backgroundColor: MarketingDarkColors.surface800,
      side: BorderSide(
        color: selected
            ? MarketingDarkColors.brand
            : MarketingDarkColors.border,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      padding: const EdgeInsets.symmetric(horizontal: 4),
    );
  }
}
