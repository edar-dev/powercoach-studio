import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../l10n/app_localizations.dart';
import '../../data/custom_exercise_item.dart';
import '../../domain/exercise_library_hub_shortcuts.dart';

/// Compact pinned + recent chips for the exercise library hub.
///
/// Mirrors builder picker shortcuts without competing with muscle filter chips
/// or denser browse: hidden when empty (caller) and intended above the grid/list.
class ExerciseLibraryRecentsPinsSection extends StatelessWidget {
  const ExerciseLibraryRecentsPinsSection({
    super.key,
    required this.shortcuts,
    required this.pinnedIds,
    required this.onSelect,
  });

  final ExerciseLibraryHubShortcuts shortcuts;
  final Set<String> pinnedIds;
  final ValueChanged<CustomExerciseItem> onSelect;

  @override
  Widget build(BuildContext context) {
    if (shortcuts.isEmpty) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final chips = <CustomExerciseItem>[
      ...shortcuts.pinned,
      ...shortcuts.recent,
    ];

    return Padding(
      // Horizontal inset comes from the parent scroll view / sliver padding.
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.exerciseLibraryRecentsAndPins,
            style: theme.textTheme.labelMedium?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: chips
                .map(
                  (e) => ActionChip(
                    label: Text(e.name),
                    avatar: pinnedIds.contains(e.id)
                        ? const Icon(Icons.push_pin, size: 14)
                        : null,
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      onSelect(e);
                    },
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}
