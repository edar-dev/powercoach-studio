import 'package:flutter/material.dart';

import '../../../../core/theme/marketing_dark_colors.dart';
import '../../../../core/ui/breakpoints.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/custom_exercise_item.dart';
import '../../domain/exercise_library_hub_shortcuts.dart';
import '../../domain/exercise_library_muscle_filter.dart';
import '../../domain/exercise_library_tree_helpers.dart';
import 'exercise_library_card.dart';
import 'exercise_library_list_tile.dart';
import 'exercise_library_recents_pins_section.dart';
import 'exercise_library_toolbar.dart';

/// Initial visible root count and scroll batch size for library browse.
const int kExerciseLibraryPageSize = 24;

/// Pixels from the bottom that trigger loading the next batch.
const double kExerciseLibraryLoadMoreThreshold = 240;

class ExerciseLibraryTabView extends StatefulWidget {
  const ExerciseLibraryTabView({
    super.key,
    required this.isMobility,
    required this.loading,
    required this.error,
    required this.allItemsEmpty,
    required this.onRefresh,
    required this.onRestoreDefaultCatalog,
    required this.buildList,
    required this.searchQuery,
    required this.muscleFilter,
    required this.sortMode,
    required this.viewMode,
    required this.onEdit,
    required this.onDelete,
    required this.onAddVariant,
    required this.onTogglePin,
    required this.isPinned,
    this.pinnedIds = const <String>{},
    this.recentIds = const <String>[],
  });

  final bool isMobility;
  final bool loading;
  final String? error;
  final bool allItemsEmpty;

  final Future<void> Function() onRefresh;
  final VoidCallback onRestoreDefaultCatalog;
  final List<CustomExerciseItem> Function() buildList;

  final String searchQuery;
  final ExerciseLibraryMuscleGroup muscleFilter;
  final ExerciseLibrarySortMode sortMode;
  final ExerciseLibraryViewMode viewMode;

  final void Function(CustomExerciseItem item) onEdit;
  final void Function(CustomExerciseItem item) onDelete;
  final void Function(CustomExerciseItem item) onAddVariant;
  final void Function(CustomExerciseItem item) onTogglePin;
  final bool Function(CustomExerciseItem item) isPinned;

  /// Prefs-backed pin ids for hub shortcuts (and pin chip avatars).
  final Set<String> pinnedIds;

  /// Prefs-backed recent ids (most recent first) for hub shortcuts.
  final List<String> recentIds;

  @override
  State<ExerciseLibraryTabView> createState() => _ExerciseLibraryTabViewState();
}

class _ExerciseLibraryTabViewState extends State<ExerciseLibraryTabView> {
  int _visibleCount = kExerciseLibraryPageSize;

  @override
  void didUpdateWidget(covariant ExerciseLibraryTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Do not reset on loading flips — pull-to-refresh / reload should keep
    // the scrolled window (old page index also reset on loading; improve here).
    if (oldWidget.searchQuery != widget.searchQuery ||
        oldWidget.muscleFilter != widget.muscleFilter ||
        oldWidget.sortMode != widget.sortMode ||
        oldWidget.viewMode != widget.viewMode ||
        oldWidget.isMobility != widget.isMobility) {
      _visibleCount = kExerciseLibraryPageSize;
    }
  }

  List<CustomExerciseItem> _filteredRoots() {
    final roots = widget.buildList();
    final queried = filterExerciseTreeByQuery(roots, widget.searchQuery);
    final muscled = filterExerciseRootsByMuscle(queried, widget.muscleFilter);
    return sortExerciseTree(
      muscled,
      mode: widget.sortMode,
      isPinned: widget.isPinned,
    );
  }

  /// Picker-parity shortcuts: hide while searching so browse stays dense.
  ExerciseLibraryHubShortcuts? _hubShortcutsOrNull() {
    if (widget.searchQuery.trim().isNotEmpty) return null;
    final shortcuts = resolveExerciseLibraryHubShortcuts(
      roots: widget.buildList(),
      pinnedIds: widget.pinnedIds,
      recentIds: widget.recentIds,
      muscleFilter: widget.muscleFilter,
    );
    return shortcuts.isEmpty ? null : shortcuts;
  }

  Widget _hubShortcutsHeader(ExerciseLibraryHubShortcuts shortcuts) {
    return ExerciseLibraryRecentsPinsSection(
      shortcuts: shortcuts,
      pinnedIds: widget.pinnedIds,
      onSelect: widget.onEdit,
    );
  }

  void _onCardAdd(CustomExerciseItem item) {
    if (item.children.isNotEmpty) {
      widget.onAddVariant(item);
    } else {
      widget.onEdit(item);
    }
  }

  int _gridColumns(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= AppBreakpoints.desktop) return 3;
    if (width >= AppBreakpoints.tablet) return 2;
    return 1;
  }

  void _loadMoreIfNeeded(int total) {
    if (_visibleCount >= total) return;
    setState(() {
      _visibleCount = (_visibleCount + kExerciseLibraryPageSize).clamp(
        0,
        total,
      );
    });
  }

  bool _onScrollNotification(ScrollNotification notification, int total) {
    if (notification is! ScrollUpdateNotification &&
        notification is! OverscrollNotification &&
        notification is! ScrollEndNotification) {
      return false;
    }
    final metrics = notification.metrics;
    if (!metrics.hasPixels || !metrics.hasContentDimensions) return false;
    if (metrics.pixels >= metrics.maxScrollExtent - kExerciseLibraryLoadMoreThreshold) {
      _loadMoreIfNeeded(total);
    }
    return false;
  }

  List<CustomExerciseItem> _visibleItems(List<CustomExerciseItem> list) {
    final count = _visibleCount.clamp(0, list.length);
    return list.sublist(0, count);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      color: MarketingDarkColors.brandLight,
      backgroundColor: MarketingDarkColors.surface,
      child: widget.error != null
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 48),
                Text(
                  widget.error!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: FilledButton(
                    onPressed: widget.onRefresh,
                    child: Text(l10n.exerciseLibraryRetry),
                  ),
                ),
              ],
            )
          : widget.loading && widget.allItemsEmpty
              ? const Center(child: CircularProgressIndicator())
              : Builder(
                  builder: (context) {
                    final list = _filteredRoots();
                    if (list.isEmpty) {
                      final hasSearch = widget.searchQuery.trim().isNotEmpty;
                      final hasMuscleFilter = widget.muscleFilter !=
                          ExerciseLibraryMuscleGroup.all;
                      final hasFilter = hasSearch || hasMuscleFilter;
                      final emptyLabel = hasSearch
                          ? l10n.searchNoResults
                          : hasMuscleFilter
                              ? l10n.exerciseLibrarySearchEmpty
                              : (widget.isMobility
                                  ? l10n.exerciseLibraryEmptyMobility
                                  : l10n.exerciseLibraryEmpty);
                      return ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(32),
                        children: [
                          const SizedBox(height: 48),
                          Icon(
                            hasFilter
                                ? Icons.search_off_rounded
                                : Icons.fitness_center_outlined,
                            size: 64,
                            color: cs.outline,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            emptyLabel,
                            style: theme.textTheme.bodyLarge,
                            textAlign: TextAlign.center,
                          ),
                          if (!hasFilter) ...[
                            const SizedBox(height: 8),
                            Text(
                              widget.isMobility
                                  ? l10n.exerciseLibraryEmptyMobilityHint
                                  : l10n.exerciseLibraryEmptyHint,
                              style: theme.textTheme.bodySmall,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 20),
                            Center(
                              child: FilledButton.icon(
                                onPressed: widget.onRestoreDefaultCatalog,
                                icon: const Icon(
                                  Icons.restart_alt,
                                  size: 18,
                                ),
                                label: Text(
                                  l10n.exerciseLibraryRestorePowercoachCatalog,
                                ),
                              ),
                            ),
                          ],
                        ],
                      );
                    }

                    final visible = _visibleItems(list);
                    final shown = visible.length;
                    final shortcuts = _hubShortcutsOrNull();
                    final shortcutHeaderCount = shortcuts == null ? 0 : 1;

                    if (widget.viewMode == ExerciseLibraryViewMode.list) {
                      return NotificationListener<ScrollNotification>(
                        onNotification: (n) =>
                            _onScrollNotification(n, list.length),
                        child: ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ).copyWith(bottom: 112),
                          itemCount: visible.length + 1 + shortcutHeaderCount,
                          itemBuilder: (context, index) {
                            if (shortcuts != null && index == 0) {
                              return _hubShortcutsHeader(shortcuts);
                            }
                            final itemIndex = index - shortcutHeaderCount;
                            if (itemIndex == visible.length) {
                              return _BrowseStatusFooter(
                                from: shown == 0 ? 0 : 1,
                                to: shown,
                                total: list.length,
                              );
                            }
                            final it = visible[itemIndex];
                            if (itemIndex == visible.length - 1) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted) _loadMoreIfNeeded(list.length);
                              });
                            }
                            return ExerciseLibraryListTile(
                              item: it,
                              isPinned: widget.isPinned,
                              onEdit: widget.onEdit,
                              onDelete: widget.onDelete,
                              onAddVariant: widget.onAddVariant,
                              onTogglePin: widget.onTogglePin,
                            );
                          },
                        ),
                      );
                    }

                    final columns = _gridColumns(context);
                    // Variable-height rows so parent cards can expand in place
                    // (fixed childAspectRatio SliverGrid cannot grow).
                    final rowCount = (visible.length / columns).ceil();
                    return NotificationListener<ScrollNotification>(
                      onNotification: (n) =>
                          _onScrollNotification(n, list.length),
                      child: CustomScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          if (shortcuts != null)
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                              sliver: SliverToBoxAdapter(
                                child: _hubShortcutsHeader(shortcuts),
                              ),
                            ),
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                            sliver: SliverList(
                              delegate: SliverChildBuilderDelegate(
                                (context, rowIndex) {
                                  final start = rowIndex * columns;
                                  final end = (start + columns)
                                      .clamp(0, visible.length);
                                  final chunk = visible.sublist(start, end);
                                  if (end >= visible.length) {
                                    WidgetsBinding.instance
                                        .addPostFrameCallback((_) {
                                      if (mounted) {
                                        _loadMoreIfNeeded(list.length);
                                      }
                                    });
                                  }
                                  final searching =
                                      widget.searchQuery.trim().isNotEmpty;
                                  return Padding(
                                    padding: EdgeInsets.only(
                                      bottom: rowIndex == rowCount - 1 ? 0 : 12,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        for (var c = 0; c < columns; c++) ...[
                                          if (c > 0) const SizedBox(width: 12),
                                          Expanded(
                                            child: c < chunk.length
                                                ? ExerciseLibraryCard(
                                                    key: ValueKey(
                                                      'exercise-grid-${chunk[c].id}',
                                                    ),
                                                    item: chunk[c],
                                                    isPinned: widget
                                                        .isPinned(chunk[c]),
                                                    initiallyExpanded:
                                                        searching &&
                                                        chunk[c]
                                                            .children
                                                            .isNotEmpty,
                                                    onDetails: () => widget
                                                        .onEdit(chunk[c]),
                                                    onAdd: () =>
                                                        _onCardAdd(chunk[c]),
                                                    onDelete: () => widget
                                                        .onDelete(chunk[c]),
                                                    onTogglePin: () => widget
                                                        .onTogglePin(chunk[c]),
                                                    onEdit: () => widget
                                                        .onEdit(chunk[c]),
                                                    onChildDetails:
                                                        widget.onEdit,
                                                  )
                                                : const SizedBox.shrink(),
                                          ),
                                        ],
                                      ],
                                    ),
                                  );
                                },
                                childCount: rowCount,
                              ),
                            ),
                          ),
                          SliverToBoxAdapter(
                            child: Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 0, 16, 112),
                              child: _BrowseStatusFooter(
                                from: shown == 0 ? 0 : 1,
                                to: shown,
                                total: list.length,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}

class _BrowseStatusFooter extends StatelessWidget {
  const _BrowseStatusFooter({
    required this.from,
    required this.to,
    required this.total,
  });

  final int from;
  final int to;
  final int total;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: MarketingDarkColors.surface900.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: MarketingDarkColors.border),
        ),
        child: Text(
          l10n.exerciseLibraryPaginationRange(from, to, total),
          style: theme.textTheme.labelMedium?.copyWith(
            color: MarketingDarkColors.slate300,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
