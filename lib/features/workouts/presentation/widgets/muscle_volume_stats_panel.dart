import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/ui/breakpoints.dart';
import '../../../../core/ui/haptics.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../exercise_library/data/custom_exercise_item.dart';
import '../../../exercise_library/data/custom_exercise_repository.dart';
import '../../../exercise_library/domain/exercise_library_muscle_filter.dart';
import '../../data/workout_routine_model.dart';
import '../../domain/muscle_volume_stats.dart';
import '../../domain/workout_diary_metrics.dart';

/// Stitch blue→grey palette for muscle buckets (rank order + other).
const List<Color> _kMuscleVolumePalette = [
  Color(0xFF0D59F2),
  Color(0xFF3B82F6),
  Color(0xFF60A5FA),
  Color(0xFF64748B),
  Color(0xFF94A3B8),
  Color(0xFF475569),
  Color(0xFF334155),
];

/// Prescribed volume-by-muscle panel (scope chips, secondary toggle, pie + legend).
///
/// Self-loads the exercise library when [libraryById] is omitted. Collapsible
/// mode suits the session editor hang; plan overview typically stays expanded.
class MuscleVolumeStatsPanel extends StatefulWidget {
  const MuscleVolumeStatsPanel({
    super.key,
    required this.routine,
    this.libraryById,
    this.globalWeekIndex,
    this.dayIndex,
    this.phaseIndex,
    this.initialScope = MuscleVolumeScope.day,
    this.collapsible = false,
    this.initiallyExpanded = true,
    this.compact = false,
  });

  final WorkoutRoutine routine;
  final Map<String, CustomExerciseItem>? libraryById;
  final int? globalWeekIndex;
  final int? dayIndex;
  final int? phaseIndex;
  final MuscleVolumeScope initialScope;
  final bool collapsible;
  final bool initiallyExpanded;

  /// Tighter padding / hide analysis subtitle (session hang).
  final bool compact;

  @override
  State<MuscleVolumeStatsPanel> createState() => _MuscleVolumeStatsPanelState();
}

class _MuscleVolumeStatsPanelState extends State<MuscleVolumeStatsPanel> {
  late MuscleVolumeScope _scope;
  var _includeSecondary = true;
  late bool _expanded;
  Map<String, CustomExerciseItem>? _libraryById;
  var _loadingLibrary = false;
  Object? _libraryError;

  @override
  void initState() {
    super.initState();
    _scope = widget.initialScope;
    _expanded = widget.initiallyExpanded;
    _libraryById = widget.libraryById;
    if (_libraryById == null) {
      _loadingLibrary = true;
      _loadLibrary();
    }
  }

  @override
  void didUpdateWidget(covariant MuscleVolumeStatsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.libraryById != null &&
        !identical(widget.libraryById, oldWidget.libraryById)) {
      _libraryById = widget.libraryById;
      _loadingLibrary = false;
      _libraryError = null;
    }
  }

  Future<void> _loadLibrary() async {
    try {
      final items = await CustomExerciseRepository().listFlat();
      if (!mounted) return;
      setState(() {
        _libraryById = {for (final item in items) item.id: item};
        _loadingLibrary = false;
        _libraryError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingLibrary = false;
        _libraryError = e;
        // Aggregate with empty map (name heuristics still apply).
        _libraryById = const {};
      });
    }
  }

  MuscleVolumeStats? _computeStats() {
    final library = _libraryById;
    if (library == null) return null;
    return MuscleVolumeAggregator.aggregate(
      routine: widget.routine,
      libraryById: library,
      scope: _scope,
      includeSecondary: _includeSecondary,
      globalWeekIndex: widget.globalWeekIndex,
      dayIndex: widget.dayIndex,
      phaseIndex: widget.phaseIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final l10n = AppLocalizations.of(context);
    final stats = _computeStats();

    final body = _loadingLibrary
        ? const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        : _PanelBody(
            theme: theme,
            cs: cs,
            l10n: l10n,
            stats: stats,
            scope: _scope,
            includeSecondary: _includeSecondary,
            compact: widget.compact,
            libraryError: _libraryError,
            globalWeekIndex: widget.globalWeekIndex,
            dayIndex: widget.dayIndex,
            phaseIndex: widget.phaseIndex,
            onScopeChanged: (scope) {
              AppHaptics.selection();
              setState(() => _scope = scope);
            },
            onIncludeSecondaryChanged: (value) {
              AppHaptics.selection();
              setState(() => _includeSecondary = value);
            },
          );

    if (!widget.collapsible) {
      return body;
    }

    return Material(
      color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () {
              AppHaptics.selection();
              setState(() => _expanded = !_expanded);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.pie_chart_outline_rounded,
                    size: 18,
                    color: cs.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l10n.muscleVolumeTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: cs.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: body,
            ),
        ],
      ),
    );
  }
}

class _PanelBody extends StatelessWidget {
  const _PanelBody({
    required this.theme,
    required this.cs,
    required this.l10n,
    required this.stats,
    required this.scope,
    required this.includeSecondary,
    required this.compact,
    required this.onScopeChanged,
    required this.onIncludeSecondaryChanged,
    required this.globalWeekIndex,
    required this.dayIndex,
    required this.phaseIndex,
    this.libraryError,
  });

  final ThemeData theme;
  final ColorScheme cs;
  final AppLocalizations l10n;
  final MuscleVolumeStats? stats;
  final MuscleVolumeScope scope;
  final bool includeSecondary;
  final bool compact;
  final ValueChanged<MuscleVolumeScope> onScopeChanged;
  final ValueChanged<bool> onIncludeSecondaryChanged;
  final int? globalWeekIndex;
  final int? dayIndex;
  final int? phaseIndex;
  final Object? libraryError;

  @override
  Widget build(BuildContext context) {
    final wide = AppBreakpoints.isDesktop(context) && !compact;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: cs.surface.withValues(alpha: compact ? 0.0 : 1.0),
        borderRadius: BorderRadius.circular(StitchM3Theme.radiusLg),
        border: compact
            ? null
            : Border.all(color: cs.outline.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: EdgeInsets.all(compact ? 4 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!compact) ...[
              Text(
                l10n.muscleVolumeTitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.muscleVolumeAnalysisSubtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
            ],
            _ScopeChips(
              l10n: l10n,
              cs: cs,
              selected: scope,
              onChanged: onScopeChanged,
            ),
            const SizedBox(height: 8),
            Text(
              _scopeHint(
                l10n: l10n,
                scope: scope,
                globalWeekIndex: globalWeekIndex,
                dayIndex: dayIndex,
                phaseIndex: phaseIndex,
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 10),
            _SecondaryToggle(
              theme: theme,
              cs: cs,
              l10n: l10n,
              includeSecondary: includeSecondary,
              onChanged: onIncludeSecondaryChanged,
            ),
            const SizedBox(height: 8),
            Text(
              l10n.muscleVolumeCalcHelp,
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant.withValues(alpha: 0.9),
              ),
            ),
            if (libraryError != null) ...[
              const SizedBox(height: 8),
              Text(
                l10n.muscleVolumeLibraryUnavailable,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (stats == null)
              const SizedBox.shrink()
            else if (stats!.isEmpty)
              _EmptyState(
                theme: theme,
                cs: cs,
                l10n: l10n,
                stats: stats!,
                dayIndex: dayIndex,
              )
            else ...[
              _HeroKpi(
                theme: theme,
                cs: cs,
                l10n: l10n,
                stats: stats!,
              ),
              const SizedBox(height: 16),
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _DistributionCard(
                        theme: theme,
                        cs: cs,
                        l10n: l10n,
                        stats: stats!,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _DetailList(
                        theme: theme,
                        cs: cs,
                        l10n: l10n,
                        stats: stats!,
                        showProgress: true,
                      ),
                    ),
                  ],
                )
              else ...[
                _DistributionCard(
                  theme: theme,
                  cs: cs,
                  l10n: l10n,
                  stats: stats!,
                  showCompactLegend: true,
                ),
                const SizedBox(height: 12),
                _DetailList(
                  theme: theme,
                  cs: cs,
                  l10n: l10n,
                  stats: stats!,
                  showProgress: false,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _ScopeChips extends StatelessWidget {
  const _ScopeChips({
    required this.l10n,
    required this.cs,
    required this.selected,
    required this.onChanged,
  });

  final AppLocalizations l10n;
  final ColorScheme cs;
  final MuscleVolumeScope selected;
  final ValueChanged<MuscleVolumeScope> onChanged;

  @override
  Widget build(BuildContext context) {
    final entries = <(MuscleVolumeScope, String)>[
      (MuscleVolumeScope.day, l10n.muscleVolumeScopeDay),
      (MuscleVolumeScope.week, l10n.muscleVolumeScopeWeek),
      (MuscleVolumeScope.block, l10n.muscleVolumeScopeBlock),
      (MuscleVolumeScope.plan, l10n.muscleVolumeScopePlan),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            _ScopeChip(
              label: entries[i].$2,
              selected: selected == entries[i].$1,
              onTap: () => onChanged(entries[i].$1),
              cs: cs,
            ),
          ],
        ],
      ),
    );
  }
}

class _ScopeChip extends StatelessWidget {
  const _ScopeChip({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.cs,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final ColorScheme cs;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? cs.primary : cs.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(StitchM3Theme.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(StitchM3Theme.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected ? cs.onPrimary : cs.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _SecondaryToggle extends StatelessWidget {
  const _SecondaryToggle({
    required this.theme,
    required this.cs,
    required this.l10n,
    required this.includeSecondary,
    required this.onChanged,
  });

  final ThemeData theme;
  final ColorScheme cs;
  final AppLocalizations l10n;
  final bool includeSecondary;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.muscleVolumeIncludeSecondary,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                includeSecondary
                    ? l10n.muscleVolumeSecondaryWeightHelper
                    : l10n.muscleVolumePrimaryOnly,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Switch.adaptive(
          value: includeSecondary,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _HeroKpi extends StatelessWidget {
  const _HeroKpi({
    required this.theme,
    required this.cs,
    required this.l10n,
    required this.stats,
  });

  final ThemeData theme;
  final ColorScheme cs;
  final AppLocalizations l10n;
  final MuscleVolumeStats stats;

  @override
  Widget build(BuildContext context) {
    final useTonnage = stats.hasParsableTonnage;
    final label =
        useTonnage ? l10n.muscleVolumeTotalTonnage : l10n.muscleVolumeWorkingSets;
    final value = useTonnage
        ? l10n.muscleVolumeKgValue(formatVolumeKg(stats.totalTonnageKg))
        : l10n.muscleVolumeSetsCount(_formatCount(stats.totalSetCount));
    final badge = useTonnage
        ? l10n.muscleVolumeSetsCount(_formatCount(stats.totalSetCount))
        : null;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(StitchM3Theme.radiusLg),
        border: Border.all(color: cs.outline.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    label.toUpperCase(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      letterSpacing: 0.7,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
                if (badge != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badge,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
            if (stats.hasPartialParse) ...[
              const SizedBox(height: 8),
              Text(
                l10n.muscleVolumePartialParseHint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ] else if (!useTonnage) ...[
              const SizedBox(height: 8),
              Text(
                l10n.muscleVolumeSetsOnlyHint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DistributionCard extends StatelessWidget {
  const _DistributionCard({
    required this.theme,
    required this.cs,
    required this.l10n,
    required this.stats,
    this.showCompactLegend = false,
  });

  final ThemeData theme;
  final ColorScheme cs;
  final AppLocalizations l10n;
  final MuscleVolumeStats stats;
  final bool showCompactLegend;

  @override
  Widget build(BuildContext context) {
    final sections = <PieChartSectionData>[];
    for (var i = 0; i < stats.buckets.length; i++) {
      final bucket = stats.buckets[i];
      final value = stats.hasParsableTonnage
          ? bucket.tonnageKg
          : bucket.setCount;
      if (value <= 0) continue;
      sections.add(
        PieChartSectionData(
          color: _colorForIndex(i),
          value: value,
          title: '',
          radius: 46,
        ),
      );
    }

    final centerLabel = stats.hasParsableTonnage
        ? l10n.muscleVolumeChartCenterLabel
        : l10n.muscleVolumeChartCenterSetsLabel;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(StitchM3Theme.radiusLg),
        border: Border.all(color: cs.outline.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.muscleVolumeDistributionHeader,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 180,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  PieChart(
                    PieChartData(
                      sectionsSpace: 2,
                      centerSpaceRadius: 52,
                      sections: sections,
                      startDegreeOffset: -90,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Text(
                      centerLabel,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (showCompactLegend) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < stats.buckets.length; i++)
                    _LegendDot(
                      color: _colorForIndex(i),
                      label:
                          '${_bucketName(l10n, stats.buckets[i])} '
                          '${_percentLabel(stats.buckets[i].shareOfPrimary)}',
                      theme: theme,
                      cs: cs,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailList extends StatelessWidget {
  const _DetailList({
    required this.theme,
    required this.cs,
    required this.l10n,
    required this.stats,
    required this.showProgress,
  });

  final ThemeData theme;
  final ColorScheme cs;
  final AppLocalizations l10n;
  final MuscleVolumeStats stats;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(StitchM3Theme.radiusLg),
        border: Border.all(color: cs.outline.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.muscleVolumeDetailHeader,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < stats.buckets.length; i++) ...[
              _DetailRow(
                theme: theme,
                cs: cs,
                l10n: l10n,
                bucket: stats.buckets[i],
                color: _colorForIndex(i),
                useTonnage: stats.hasParsableTonnage,
                showProgress: showProgress,
              ),
              if (i < stats.buckets.length - 1)
                Divider(
                  height: 1,
                  color: cs.outlineVariant.withValues(alpha: 0.35),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.theme,
    required this.cs,
    required this.l10n,
    required this.bucket,
    required this.color,
    required this.useTonnage,
    required this.showProgress,
  });

  final ThemeData theme;
  final ColorScheme cs;
  final AppLocalizations l10n;
  final MuscleVolumeBucket bucket;
  final Color color;
  final bool useTonnage;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    final primaryValue = useTonnage
        ? l10n.muscleVolumeKgValue(formatVolumeKg(bucket.tonnageKg))
        : l10n.muscleVolumeSetsCount(_formatCount(bucket.setCount));
    final meta = l10n.muscleVolumePercentAndSets(
      _percentLabel(bucket.shareOfPrimary).replaceAll('%', ''),
      _formatCount(bucket.setCount),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _bucketName(l10n, bucket),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                primaryValue,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          if (showProgress) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: bucket.shareOfPrimary.clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: cs.surface.withValues(alpha: 0.5),
                color: color,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              meta,
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ] else ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                meta,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.label,
    required this.theme,
    required this.cs,
  });

  final Color color;
  final String label;
  final ThemeData theme;
  final ColorScheme cs;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: cs.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.theme,
    required this.cs,
    required this.l10n,
    required this.stats,
    required this.dayIndex,
  });

  final ThemeData theme;
  final ColorScheme cs;
  final AppLocalizations l10n;
  final MuscleVolumeStats stats;
  final int? dayIndex;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(
            Icons.insights_outlined,
            size: 28,
            color: cs.onSurfaceVariant.withValues(alpha: 0.85),
          ),
          const SizedBox(height: 10),
          Text(
            _emptyMessage(l10n, stats, dayIndex),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: cs.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

String _emptyMessage(
  AppLocalizations l10n,
  MuscleVolumeStats stats,
  int? dayIndex,
) {
  switch (stats.emptyReason) {
    case MuscleVolumeEmptyReason.missingWeek:
      return l10n.muscleVolumeEmptyMissingWeek;
    case MuscleVolumeEmptyReason.missingDay:
      return l10n.muscleVolumeEmptyMissingDay;
    case MuscleVolumeEmptyReason.missingPhase:
      return l10n.muscleVolumeEmptyMissingPhase;
    case MuscleVolumeEmptyReason.noTrainingExercises:
      if (stats.scope == MuscleVolumeScope.day && dayIndex != null) {
        return l10n.muscleVolumeEmptyDayNoExercises('${dayIndex + 1}');
      }
      return l10n.muscleVolumeEmptyNoExercises;
    case MuscleVolumeEmptyReason.none:
      return l10n.muscleVolumeEmpty;
  }
}

String _scopeHint({
  required AppLocalizations l10n,
  required MuscleVolumeScope scope,
  required int? globalWeekIndex,
  required int? dayIndex,
  required int? phaseIndex,
}) {
  final weekLabel =
      globalWeekIndex == null ? null : '${globalWeekIndex + 1}';
  final dayLabel = dayIndex == null ? null : '${dayIndex + 1}';

  switch (scope) {
    case MuscleVolumeScope.day:
      if (weekLabel == null || dayLabel == null) {
        return l10n.muscleVolumeScopeHintDayNeedsWeek;
      }
      return l10n.muscleVolumeScopeHintDay(dayLabel, weekLabel);
    case MuscleVolumeScope.week:
      if (weekLabel == null) return l10n.muscleVolumeScopeHintWeekNeedsWeek;
      return l10n.muscleVolumeScopeHintWeek(weekLabel);
    case MuscleVolumeScope.block:
      if (phaseIndex == null && globalWeekIndex == null) {
        return l10n.muscleVolumeScopeHintBlockNeedsPhase;
      }
      return l10n.muscleVolumeScopeHintBlock;
    case MuscleVolumeScope.plan:
      return l10n.muscleVolumeScopeHintPlan;
  }
}

Color _colorForIndex(int index) {
  if (index < 0) return _kMuscleVolumePalette.last;
  if (index >= _kMuscleVolumePalette.length) {
    return _kMuscleVolumePalette.last;
  }
  return _kMuscleVolumePalette[index];
}

String _bucketName(AppLocalizations l10n, MuscleVolumeBucket bucket) {
  final group = bucket.group;
  if (group == null) return l10n.muscleVolumeOther;
  return switch (group) {
    ExerciseLibraryMuscleGroup.all => l10n.muscleVolumeOther,
    ExerciseLibraryMuscleGroup.chest => l10n.exerciseLibraryMuscleChest,
    ExerciseLibraryMuscleGroup.back => l10n.exerciseLibraryMuscleBack,
    ExerciseLibraryMuscleGroup.legs => l10n.exerciseLibraryMuscleLegs,
    ExerciseLibraryMuscleGroup.shoulders => l10n.exerciseLibraryMuscleShoulders,
    ExerciseLibraryMuscleGroup.arms => l10n.exerciseLibraryMuscleArms,
    ExerciseLibraryMuscleGroup.core => l10n.exerciseLibraryMuscleCore,
  };
}

String _formatCount(double value) {
  if (value == value.roundToDouble()) {
    return value.round().toString();
  }
  final rounded = (value * 10).round() / 10;
  if (rounded == rounded.roundToDouble()) {
    return rounded.round().toString();
  }
  return rounded.toStringAsFixed(1);
}

String _percentLabel(double share) {
  final pct = (share * 100).round();
  return '$pct%';
}
