import 'package:flutter/material.dart';

import '../../../../core/theme/marketing_dark_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/custom_exercise_item.dart';
import '../../domain/exercise_library_muscle_filter.dart';
import 'exercise_muscle_chips_row.dart';

/// Grid card for a root exercise family (text-first, compact chrome).
///
/// Parents with children expand **in place** (chevron + tappable variant count)
/// so desktop grid users can browse variants without switching to list view.
class ExerciseLibraryCard extends StatefulWidget {
  const ExerciseLibraryCard({
    super.key,
    required this.item,
    required this.isPinned,
    required this.onDetails,
    required this.onAdd,
    required this.onDelete,
    required this.onTogglePin,
    this.onEdit,
    this.onChildDetails,
    this.initiallyExpanded = false,
  });

  final CustomExerciseItem item;
  final bool isPinned;
  final VoidCallback onDetails;
  final VoidCallback onAdd;
  final VoidCallback onDelete;
  final VoidCallback onTogglePin;

  /// Optional explicit edit; defaults to [onDetails] when null.
  final VoidCallback? onEdit;

  /// Opens a child (variant) for edit/details. Defaults to ignoring taps.
  final void Function(CustomExerciseItem child)? onChildDetails;

  final bool initiallyExpanded;

  @override
  State<ExerciseLibraryCard> createState() => _ExerciseLibraryCardState();
}

class _ExerciseLibraryCardState extends State<ExerciseLibraryCard> {
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
  }

  @override
  void didUpdateWidget(covariant ExerciseLibraryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget.initiallyExpanded != widget.initiallyExpanded) {
      _expanded = widget.initiallyExpanded;
    }
  }

  void _toggleExpanded() {
    setState(() => _expanded = !_expanded);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final item = widget.item;
    final hasChildren = item.children.isNotEmpty;
    final description = item.description?.trim();
    final hasDescription =
        description != null && description.isNotEmpty;
    final variantLabel = l10n.exerciseLibraryVariantCount(item.children.length);
    final addLabel = hasChildren
        ? l10n.exerciseLibraryAddVariant
        : '+ ${l10n.exerciseLibraryAddShort}';

    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          color: MarketingDarkColors.stitchCard,
          borderRadius: BorderRadius.circular(MarketingDarkColors.radiusXl),
          border: Border.all(color: MarketingDarkColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hasChildren)
                    IconButton(
                      key: ValueKey('exercise-card-expand-${item.id}'),
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 40,
                        minHeight: 40,
                      ),
                      padding: EdgeInsets.zero,
                      tooltip: _expanded
                          ? MaterialLocalizations.of(context)
                              .expandedIconTapHint
                          : MaterialLocalizations.of(context)
                              .collapsedIconTapHint,
                      onPressed: _toggleExpanded,
                      icon: Icon(
                        _expanded
                            ? Icons.expand_more
                            : Icons.chevron_right,
                        size: 22,
                        color: MarketingDarkColors.slate300,
                      ),
                    )
                  else
                    const Padding(
                      padding: EdgeInsets.only(top: 10, right: 8),
                      child: Icon(
                        Icons.fitness_center,
                        size: 20,
                        color: MarketingDarkColors.slate400,
                      ),
                    ),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(top: hasChildren ? 8 : 2),
                      child: Text(
                        item.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: MarketingDarkColors.text,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    icon: const Icon(
                      Icons.more_vert,
                      size: 18,
                      color: MarketingDarkColors.slate400,
                    ),
                    color: MarketingDarkColors.surface800,
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'pin',
                        child: Text(
                          widget.isPinned
                              ? l10n.exerciseLibraryUnpin
                              : l10n.exerciseLibraryPin,
                          style: const TextStyle(
                            color: MarketingDarkColors.text,
                          ),
                        ),
                      ),
                      if (hasChildren)
                        PopupMenuItem(
                          value: 'addVariant',
                          child: Text(
                            l10n.exerciseLibraryAddVariant,
                            style: const TextStyle(
                              color: MarketingDarkColors.text,
                            ),
                          ),
                        ),
                      PopupMenuItem(
                        value: 'edit',
                        child: Text(
                          l10n.exerciseLibraryEdit,
                          style: const TextStyle(
                            color: MarketingDarkColors.text,
                          ),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(
                          l10n.exerciseLibraryDelete,
                          style: const TextStyle(
                            color: MarketingDarkColors.text,
                          ),
                        ),
                      ),
                    ],
                    onSelected: (value) {
                      if (value == 'pin') widget.onTogglePin();
                      if (value == 'addVariant') widget.onAdd();
                      if (value == 'edit') {
                        (widget.onEdit ?? widget.onDetails)();
                      }
                      if (value == 'delete') widget.onDelete();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (hasChildren) ...[
                if (hasDescription)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: MarketingDarkColors.slate400,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    key: ValueKey('exercise-card-variants-${item.id}'),
                    onPressed: _toggleExpanded,
                    style: TextButton.styleFrom(
                      foregroundColor: MarketingDarkColors.brandLight,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      minimumSize: const Size(48, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _expanded
                              ? Icons.expand_less
                              : Icons.account_tree_outlined,
                          size: 14,
                        ),
                        const SizedBox(width: 4),
                        Text(variantLabel),
                      ],
                    ),
                  ),
                ),
              ] else if (hasDescription)
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: MarketingDarkColors.slate400,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              if (parseExerciseMuscleGroup(item.primaryMuscleGroup) !=
                  null) ...[
                const SizedBox(height: 6),
                ExerciseMuscleChipsRow(
                  primaryMuscleGroup: item.primaryMuscleGroup,
                  secondaryMuscleGroups: item.secondaryMuscleGroups,
                  maxSecondaryChips: 2,
                ),
              ],
              if (hasChildren && _expanded) ...[
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: MarketingDarkColors.surface900.withValues(
                      alpha: 0.55,
                    ),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: MarketingDarkColors.border),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < item.children.length; i++) ...[
                        if (i > 0)
                          const Divider(
                            height: 1,
                            color: MarketingDarkColors.border,
                          ),
                        _VariantChildRow(
                          child: item.children[i],
                          onTap: widget.onChildDetails == null
                              ? null
                              : () => widget.onChildDetails!(item.children[i]),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: widget.onDetails,
                    style: TextButton.styleFrom(
                      foregroundColor: MarketingDarkColors.slate300,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    icon: const Icon(Icons.visibility_outlined, size: 14),
                    label: Text(l10n.exerciseLibraryDetails),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: widget.onAdd,
                    style: FilledButton.styleFrom(
                      backgroundColor: MarketingDarkColors.brand,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: Text(addLabel),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VariantChildRow extends StatelessWidget {
  const _VariantChildRow({
    required this.child,
    required this.onTap,
  });

  final CustomExerciseItem child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final description = child.description?.trim();

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey('exercise-card-child-${child.id}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              const Icon(
                Icons.fitness_center_outlined,
                size: 16,
                color: MarketingDarkColors.slate400,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      child.name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: MarketingDarkColors.text,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (description != null && description.isNotEmpty)
                      Text(
                        description,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: MarketingDarkColors.slate400,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right,
                size: 18,
                color: MarketingDarkColors.slate400,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
