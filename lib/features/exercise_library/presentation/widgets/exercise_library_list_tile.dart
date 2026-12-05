import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../data/custom_exercise_item.dart';
import '../../domain/exercise_library_muscle_filter.dart';
import 'exercise_muscle_chips_row.dart';

class ExerciseLibraryListTile extends StatelessWidget {
  const ExerciseLibraryListTile({
    super.key,
    required this.item,
    required this.isPinned,
    required this.onEdit,
    required this.onDelete,
    required this.onAddVariant,
    required this.onTogglePin,
  });

  final CustomExerciseItem item;
  final bool Function(CustomExerciseItem item) isPinned;
  final void Function(CustomExerciseItem item) onEdit;
  final void Function(CustomExerciseItem item) onDelete;
  final void Function(CustomExerciseItem item) onAddVariant;
  final void Function(CustomExerciseItem item) onTogglePin;

  @override
  Widget build(BuildContext context) {
    final hasChildren = item.children.isNotEmpty;
    final pinned = isPinned(item);
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 4),
      child: ExpansionTile(
        // Keep ⋮ as trailing without stealing the expand chevron.
        controlAffinity: ListTileControlAffinity.leading,
        title: Row(
          children: [
            Icon(
              hasChildren
                  ? Icons.account_tree_outlined
                  : Icons.fitness_center_outlined,
              size: 20,
              color: cs.primary,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(item.name)),
            if (hasChildren) ...[
              const SizedBox(width: 8),
              Text(
                l10n.exerciseLibraryVariantCount(item.children.length),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
        subtitle: _buildSubtitle(context),
        trailing: PopupMenuButton<String>(
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'pin',
              child: Text(
                pinned ? l10n.exerciseLibraryUnpin : l10n.exerciseLibraryPin,
              ),
            ),
            PopupMenuItem(
              value: 'addVariant',
              child: Text(l10n.exerciseLibraryAddVariant),
            ),
            PopupMenuItem(
              value: 'edit',
              child: Text(l10n.exerciseLibraryEdit),
            ),
            PopupMenuItem(
              value: 'delete',
              child: Text(l10n.exerciseLibraryDelete),
            ),
          ],
          onSelected: (value) {
            if (value == 'pin') onTogglePin(item);
            if (value == 'addVariant') onAddVariant(item);
            if (value == 'edit') onEdit(item);
            if (value == 'delete') onDelete(item);
          },
        ),
        children: item.children
            .map(
              (child) => Padding(
                padding: const EdgeInsets.only(left: 24, right: 8, bottom: 4),
                child: ExerciseLibraryListTile(
                  item: child,
                  isPinned: isPinned,
                  onEdit: onEdit,
                  onDelete: onDelete,
                  onAddVariant: onAddVariant,
                  onTogglePin: onTogglePin,
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget? _buildSubtitle(BuildContext context) {
    final description = item.description?.trim();
    final hasDescription = description != null && description.isNotEmpty;
    final hasMuscle =
        parseExerciseMuscleGroup(item.primaryMuscleGroup) != null;

    if (!hasDescription && !hasMuscle) return null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasDescription)
          Text(
            description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        if (hasMuscle) ...[
          if (hasDescription) const SizedBox(height: 4),
          ExerciseMuscleChipsRow(
            primaryMuscleGroup: item.primaryMuscleGroup,
            secondaryMuscleGroups: item.secondaryMuscleGroups,
            maxSecondaryChips: 3,
          ),
        ],
      ],
    );
  }
}
