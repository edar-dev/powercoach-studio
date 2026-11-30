import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/data_quality/data_quality.dart';
import '../../../../core/routing/app_navigation.dart';
import '../../../../core/routing/app_paths.dart';
import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/dashboard_snapshot.dart';
import 'dashboard_surface_card.dart';

/// Max DQ finding **groups** shown before "+N more" in Attention.
const int kDashboardAttentionFindingPreviewLimit = 3;

/// "Needs attention" section: data-health issues + local-first / backup hint.
///
/// When [actionableFindings] is non-empty, surfaces severe scanner results with
/// coach-facing rollup copy. Auto-fixable orphan parentIds and plan
/// customExerciseId refs get primary repair actions; [AppPaths.dataHealth]
/// stays secondary for the rest. Otherwise shows the all-clear card.
class DashboardAttentionSection extends StatelessWidget {
  const DashboardAttentionSection({
    super.key,
    required this.theme,
    required this.colorScheme,
    required this.l10n,
    this.actionableFindings = const [],
    this.isRepairing = false,
    this.onRepairOrphanParentIds,
    this.onRepairOrphanPlanExerciseIds,
  });

  final ThemeData theme;
  final ColorScheme colorScheme;
  final AppLocalizations l10n;
  final List<DataQualityFinding> actionableFindings;

  /// True while a dashboard one-tap orphan repair is in flight.
  final bool isRepairing;

  /// When non-null and orphan parentIds are present, shows primary repair CTA.
  /// Uses [DataHealthController.clearOrphanParentIds] (no prefs / picker gate).
  final Future<void> Function()? onRepairOrphanParentIds;

  /// When non-null and orphan plan customExerciseIds are present, shows a
  /// repair CTA that clears dead library links while keeping exercise names.
  final Future<void> Function()? onRepairOrphanPlanExerciseIds;

  @override
  Widget build(BuildContext context) {
    if (actionableFindings.isNotEmpty) {
      return _DataHealthAttentionCard(
        theme: theme,
        colorScheme: colorScheme,
        l10n: l10n,
        findings: actionableFindings,
        isRepairing: isRepairing,
        onRepairOrphanParentIds: onRepairOrphanParentIds,
        onRepairOrphanPlanExerciseIds: onRepairOrphanPlanExerciseIds,
      );
    }
    return _AllClearAttentionCard(
      theme: theme,
      colorScheme: colorScheme,
      l10n: l10n,
    );
  }
}

class _AllClearAttentionCard extends StatelessWidget {
  const _AllClearAttentionCard({
    required this.theme,
    required this.colorScheme,
    required this.l10n,
  });

  final ThemeData theme;
  final ColorScheme colorScheme;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return DashboardSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: StitchM3Theme.success.withValues(alpha: 0.12),
                  borderRadius:
                      BorderRadius.circular(StitchM3Theme.radiusXl),
                  border: Border.all(
                    color: StitchM3Theme.success.withValues(alpha: 0.22),
                  ),
                ),
                child: const Icon(
                  Icons.check_circle_outline,
                  size: 20,
                  color: StitchM3Theme.success,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.dashboardNoPending,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.dashboardAttentionLocalHint,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.dashboardBackupHint,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: () {
              HapticFeedback.mediumImpact();
              navigateTo(context, AppPaths.settings);
            },
            style: TextButton.styleFrom(
              foregroundColor: StitchM3Theme.accent,
              padding: EdgeInsets.zero,
              minimumSize: const Size(44, 40),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(l10n.dashboardOpenBackupSettings),
          ),
        ],
      ),
    );
  }
}

class _DataHealthAttentionCard extends StatelessWidget {
  const _DataHealthAttentionCard({
    required this.theme,
    required this.colorScheme,
    required this.l10n,
    required this.findings,
    required this.isRepairing,
    this.onRepairOrphanParentIds,
    this.onRepairOrphanPlanExerciseIds,
  });

  final ThemeData theme;
  final ColorScheme colorScheme;
  final AppLocalizations l10n;
  final List<DataQualityFinding> findings;
  final bool isRepairing;
  final Future<void> Function()? onRepairOrphanParentIds;
  final Future<void> Function()? onRepairOrphanPlanExerciseIds;

  @override
  Widget build(BuildContext context) {
    final summaries = summarizeDataQualityFindings(findings);
    final hasError =
        findings.any((f) => f.severity == DataQualitySeverity.error);
    final tone = hasError ? colorScheme.error : colorScheme.tertiary;
    final previewLimit = kDashboardAttentionFindingPreviewLimit
        .clamp(0, kDashboardSectionRowLimit);
    final preview = summaries.take(previewLimit).toList();
    final remainingGroups = summaries.length - preview.length;
    final previewFindingCount =
        preview.fold<int>(0, (sum, s) => sum + s.count);
    final remainingFindings = findings.length - previewFindingCount;
    final canRepairParents = onRepairOrphanParentIds != null &&
        findingsHaveOrphanParentIds(findings);
    final canRepairPlanExercises = onRepairOrphanPlanExerciseIds != null &&
        findingsHaveOrphanPlanCustomExerciseIds(findings);

    return DashboardSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isRepairing) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(StitchM3Theme.radiusMd),
              child: const LinearProgressIndicator(minHeight: 3),
            ),
            const SizedBox(height: 10),
            Text(
              l10n.dashboardRepairingDataHealth,
              style: theme.textTheme.labelMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tone.withValues(alpha: 0.12),
                  borderRadius:
                      BorderRadius.circular(StitchM3Theme.radiusXl),
                  border: Border.all(
                    color: tone.withValues(alpha: 0.28),
                  ),
                ),
                child: Icon(
                  hasError
                      ? Icons.error_outline
                      : Icons.warning_amber_outlined,
                  size: 20,
                  color: tone,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.dashboardDataHealthIssuesTitle(findings.length),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.dashboardDataHealthIssuesHint,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final summary in preview) ...[
            _FindingPreviewRow(
              theme: theme,
              colorScheme: colorScheme,
              l10n: l10n,
              summary: summary,
            ),
            const SizedBox(height: 6),
          ],
          if (remainingFindings > 0) ...[
            Text(
              remainingGroups > 1
                  ? l10n.dashboardDataHealthMoreGroups(
                      remainingFindings,
                      remainingGroups,
                    )
                  : l10n.dashboardDataHealthMoreCount(remainingFindings),
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
          ],
          if (canRepairPlanExercises) ...[
            const SizedBox(height: 4),
            FilledButton.icon(
              onPressed: isRepairing
                  ? null
                  : () {
                      HapticFeedback.mediumImpact();
                      unawaited(onRepairOrphanPlanExerciseIds!());
                    },
              icon: isRepairing
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colorScheme.onPrimary,
                      ),
                    )
                  : const Icon(Icons.link_off_outlined, size: 18),
              label: Text(l10n.dashboardRepairOrphanPlanExercises),
              style: FilledButton.styleFrom(
                minimumSize: const Size(44, 40),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            const SizedBox(height: 4),
          ],
          if (canRepairParents) ...[
            const SizedBox(height: 4),
            FilledButton.icon(
              onPressed: isRepairing
                  ? null
                  : () {
                      HapticFeedback.mediumImpact();
                      unawaited(onRepairOrphanParentIds!());
                    },
              icon: isRepairing && !canRepairPlanExercises
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colorScheme.onPrimary,
                      ),
                    )
                  : const Icon(Icons.build_circle_outlined, size: 18),
              label: Text(l10n.dashboardRepairOrphanParentIds),
              style: FilledButton.styleFrom(
                minimumSize: const Size(44, 40),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            const SizedBox(height: 4),
          ],
          TextButton(
            onPressed: isRepairing
                ? null
                : () {
                    HapticFeedback.mediumImpact();
                    navigateTo(context, AppPaths.dataHealth);
                  },
            style: TextButton.styleFrom(
              foregroundColor: StitchM3Theme.accent,
              padding: EdgeInsets.zero,
              minimumSize: const Size(44, 40),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(l10n.dashboardOpenDataHealth),
          ),
        ],
      ),
    );
  }
}

class _FindingPreviewRow extends StatelessWidget {
  const _FindingPreviewRow({
    required this.theme,
    required this.colorScheme,
    required this.l10n,
    required this.summary,
  });

  final ThemeData theme;
  final ColorScheme colorScheme;
  final AppLocalizations l10n;
  final DataQualityFindingSummary summary;

  String _severityLabel() {
    switch (summary.severity) {
      case DataQualitySeverity.error:
        return l10n.dataHealthSeverityError;
      case DataQualitySeverity.warning:
        return l10n.dataHealthSeverityWarning;
      case DataQualitySeverity.info:
        return l10n.dataHealthSeverityInfo;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isError = summary.severity == DataQualitySeverity.error;
    final badgeColor = isError ? colorScheme.error : colorScheme.tertiary;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: badgeColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(StitchM3Theme.radiusMd),
          ),
          child: Text(
            _severityLabel(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: badgeColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            summary.localizedPreviewMessage(l10n),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}
