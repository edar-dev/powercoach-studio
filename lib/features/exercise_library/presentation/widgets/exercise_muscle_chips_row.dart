import 'package:flutter/material.dart';

import '../../../../core/theme/marketing_dark_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/exercise_library_muscle_filter.dart';

/// Localized label for a muscle group (filter + browse chips).
String localizedExerciseMuscleLabel(
  AppLocalizations l10n,
  ExerciseLibraryMuscleGroup group,
) {
  return switch (group) {
    ExerciseLibraryMuscleGroup.all => l10n.exerciseLibraryMuscleAll,
    ExerciseLibraryMuscleGroup.chest => l10n.exerciseLibraryMuscleChest,
    ExerciseLibraryMuscleGroup.back => l10n.exerciseLibraryMuscleBack,
    ExerciseLibraryMuscleGroup.legs => l10n.exerciseLibraryMuscleLegs,
    ExerciseLibraryMuscleGroup.shoulders => l10n.exerciseLibraryMuscleShoulders,
    ExerciseLibraryMuscleGroup.arms => l10n.exerciseLibraryMuscleArms,
    ExerciseLibraryMuscleGroup.core => l10n.exerciseLibraryMuscleCore,
  };
}

/// Read-only primary (+ optional secondary) muscle chips for library browse.
///
/// Renders nothing when [primaryMuscleGroup] is unset or unknown — no fake
/// "untagged" chip. Secondaries are lighter/smaller and capped when crowded.
class ExerciseMuscleChipsRow extends StatelessWidget {
  const ExerciseMuscleChipsRow({
    super.key,
    required this.primaryMuscleGroup,
    this.secondaryMuscleGroups = const [],
    this.maxSecondaryChips = 2,
  });

  final String? primaryMuscleGroup;
  final List<String> secondaryMuscleGroups;

  /// Max secondary chips after primary (crowded cards/tiles).
  ///
  /// Grid cards typically use `2`; list tiles may use `3` (more horizontal room).
  final int maxSecondaryChips;

  @override
  Widget build(BuildContext context) {
    final primary = parseExerciseMuscleGroup(primaryMuscleGroup);
    if (primary == null) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final secondary = <ExerciseLibraryMuscleGroup>[];
    for (final raw in secondaryMuscleGroups) {
      final group = parseExerciseMuscleGroup(raw);
      if (group == null || group == primary) continue;
      if (secondary.contains(group)) continue;
      secondary.add(group);
      if (secondary.length >= maxSecondaryChips) break;
    }

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        _BrowseMuscleChip(
          key: ValueKey('muscle-chip-primary-${primary.name}'),
          label: localizedExerciseMuscleLabel(l10n, primary),
          prominence: _MuscleChipProminence.primary,
          theme: theme,
        ),
        for (final group in secondary)
          _BrowseMuscleChip(
            key: ValueKey('muscle-chip-secondary-${group.name}'),
            label: localizedExerciseMuscleLabel(l10n, group),
            prominence: _MuscleChipProminence.secondary,
            theme: theme,
          ),
      ],
    );
  }
}

enum _MuscleChipProminence { primary, secondary }

class _BrowseMuscleChip extends StatelessWidget {
  const _BrowseMuscleChip({
    super.key,
    required this.label,
    required this.prominence,
    required this.theme,
  });

  final String label;
  final _MuscleChipProminence prominence;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final isPrimary = prominence == _MuscleChipProminence.primary;
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: isPrimary
          ? MarketingDarkColors.slate300
          : MarketingDarkColors.slate500,
      fontWeight: isPrimary ? FontWeight.w600 : FontWeight.w500,
      fontSize: isPrimary ? 11 : 10,
      height: 1.1,
    );

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isPrimary ? 8 : 6,
        vertical: isPrimary ? 3 : 2,
      ),
      decoration: BoxDecoration(
        color: isPrimary
            ? MarketingDarkColors.brand.withValues(alpha: 0.18)
            : MarketingDarkColors.surface800.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isPrimary
              ? MarketingDarkColors.brand.withValues(alpha: 0.45)
              : MarketingDarkColors.border,
        ),
      ),
      child: Text(label, style: labelStyle),
    );
  }
}
