import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../../../../core/auth/supabase_bootstrap.dart';
import '../../../../core/data_quality/data_quality.dart';
import '../../../../core/theme/marketing_dark_colors.dart';
import '../../../../core/ui/widgets/app_sheet.dart';
import '../../../../l10n/app_localizations.dart';
import '../data_health_controller.dart';
import '../widgets/settings_child_shell.dart';
import '../widgets/settings_hub_nav.dart';

/// Settings sub-page: local data quality scan + safe orphan repairs.
class DataHealthScreen extends StatefulWidget {
  const DataHealthScreen({super.key, this.controller});

  /// Optional inject for tests; defaults to live stores.
  final DataHealthController? controller;

  @override
  State<DataHealthScreen> createState() => _DataHealthScreenState();
}

class _DataHealthScreenState extends State<DataHealthScreen> {
  late final DataHealthController _controller =
      widget.controller ?? DataHealthController();

  bool _isScanning = true;
  bool _isRepairing = false;
  DataQualityReport? _report;
  String? _errorMessage;
  bool _notSignedIn = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _runScan();
    });
  }

  Future<void> _runScan() async {
    final user = SupabaseBootstrap.currentUser;
    if (user == null) {
      setState(() {
        _isScanning = false;
        _notSignedIn = true;
        _report = null;
        _errorMessage = null;
      });
      return;
    }

    setState(() {
      _isScanning = true;
      _notSignedIn = false;
      _errorMessage = null;
    });

    try {
      final report = await _controller.scan(user.id);
      if (!mounted) return;
      setState(() {
        _report = report;
        _isScanning = false;
      });
    } catch (e, stackTrace) {
      await Sentry.captureException(e, stackTrace: stackTrace);
      if (!mounted) return;
      setState(() {
        _isScanning = false;
        _report = null;
        _errorMessage = AppLocalizations.of(context).dataHealthScanFailed;
      });
    }
  }

  Future<void> _clearOrphanPrefs() async {
    final report = _report;
    if (report == null || !DataHealthController.hasPreferenceOrphans(report)) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: l10n.dataHealthClearOrphanPrefsConfirmTitle,
      message: l10n.dataHealthClearOrphanPrefsConfirmMessage,
      confirmLabel: l10n.dataHealthClearOrphanPrefs,
      cancelLabel: l10n.customerCancel,
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isRepairing = true);
    try {
      final count = await _controller.clearPreferencesOrphans(report);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.dataHealthClearedOrphansSnack(count)),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _runScan();
    } catch (e, stackTrace) {
      await Sentry.captureException(e, stackTrace: stackTrace);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.dataHealthRepairFailed),
          backgroundColor: Theme.of(context).colorScheme.errorContainer,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isRepairing = false);
    }
  }

  Future<void> _clearOrphanParentIds() async {
    final report = _report;
    if (report == null || !DataHealthController.hasOrphanParentIds(report)) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: l10n.dataHealthClearOrphanParentIdsConfirmTitle,
      message: l10n.dataHealthClearOrphanParentIdsConfirmMessage,
      confirmLabel: l10n.dataHealthClearOrphanParentIds,
      cancelLabel: l10n.customerCancel,
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isRepairing = true);
    try {
      final count = await _controller.clearOrphanParentIds(report);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.dataHealthClearedOrphanParentIdsSnack(count)),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _runScan();
    } catch (e, stackTrace) {
      await Sentry.captureException(e, stackTrace: stackTrace);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.dataHealthRepairFailed),
          backgroundColor: Theme.of(context).colorScheme.errorContainer,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isRepairing = false);
    }
  }

  Future<void> _clearOrphanPlanCustomExerciseIds() async {
    final report = _report;
    if (report == null ||
        !DataHealthController.hasOrphanPlanCustomExerciseIds(report)) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: l10n.dataHealthClearOrphanPlanExercisesConfirmTitle,
      message: l10n.dataHealthClearOrphanPlanExercisesConfirmMessage,
      confirmLabel: l10n.dataHealthClearOrphanPlanExercises,
      cancelLabel: l10n.customerCancel,
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isRepairing = true);
    try {
      final count =
          await _controller.clearOrphanPlanCustomExerciseIds(report);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.dataHealthClearedOrphanPlanExercisesSnack(count)),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _runScan();
    } catch (e, stackTrace) {
      await Sentry.captureException(e, stackTrace: stackTrace);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.dataHealthRepairFailed),
          backgroundColor: Theme.of(context).colorScheme.errorContainer,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isRepairing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final report = _report;
    final hasPrefsOrphans =
        report != null && DataHealthController.hasPreferenceOrphans(report);
    final hasOrphanParents =
        report != null && DataHealthController.hasOrphanParentIds(report);
    final hasOrphanPlanExercises = report != null &&
        DataHealthController.hasOrphanPlanCustomExerciseIds(report);

    return SettingsChildShell(
      activeSection: SettingsHubSection.dataHealth,
      title: l10n.dataHealthTitle,
      actions: [
        IconButton(
          tooltip: l10n.dataHealthRescanAction,
          onPressed: _isScanning || _isRepairing ? null : _runScan,
          icon: const Icon(Icons.refresh),
        ),
      ],
      body: SafeArea(
        child: _buildBody(
          context: context,
          l10n: l10n,
          theme: theme,
          hasPrefsOrphans: hasPrefsOrphans,
          hasOrphanParents: hasOrphanParents,
          hasOrphanPlanExercises: hasOrphanPlanExercises,
        ),
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required AppLocalizations l10n,
    required ThemeData theme,
    required bool hasPrefsOrphans,
    required bool hasOrphanParents,
    required bool hasOrphanPlanExercises,
  }) {
    if (_notSignedIn) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.dataHealthNotSignedIn,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: MarketingDarkColors.slate400,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => context.go('/login'),
                child: Text(l10n.headerLogin),
              ),
            ],
          ),
        ),
      );
    }

    if (_isScanning && _report == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final report = _report;
    final summaries = report == null
        ? const <DataQualityFindingSummary>[]
        : summarizeDataQualityFindings(report.findings);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.dataHealthSubtitle,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: MarketingDarkColors.slate400,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_errorMessage != null) ...[
                    Text(
                      _errorMessage!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _isScanning ? null : _runScan,
                      child: Text(l10n.dataHealthScanAction),
                    ),
                  ] else if (report != null) ...[
                    Text(
                      report.findings.isEmpty
                          ? l10n.dataHealthNoIssues
                          : l10n.dataHealthFindingsCount(report.findings.length),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: MarketingDarkColors.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.dataHealthScannedMeta(
                        report.scannedEntityCount,
                        report.generatedAt.toLocal().toString(),
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: MarketingDarkColors.slate500,
                      ),
                    ),
                    if (_isScanning) ...[
                      const SizedBox(height: 16),
                      const LinearProgressIndicator(),
                    ],
                    if (summaries.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      for (final summary in summaries) ...[
                        _FindingSummaryTile(summary: summary),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.icon(
                onPressed:
                    hasOrphanPlanExercises && !_isScanning && !_isRepairing
                        ? _clearOrphanPlanCustomExerciseIds
                        : null,
                icon: _isRepairing && hasOrphanPlanExercises
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.link_off_outlined, size: 18),
                label: Text(l10n.dataHealthClearOrphanPlanExercises),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: hasOrphanParents && !_isScanning && !_isRepairing
                    ? _clearOrphanParentIds
                    : null,
                icon: const Icon(Icons.account_tree_outlined, size: 18),
                label: Text(l10n.dataHealthClearOrphanParentIds),
              ),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: hasPrefsOrphans && !_isScanning && !_isRepairing
                    ? _clearOrphanPrefs
                    : null,
                icon: const Icon(Icons.cleaning_services_outlined, size: 18),
                label: Text(l10n.dataHealthClearOrphanPrefs),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FindingSummaryTile extends StatelessWidget {
  const _FindingSummaryTile({required this.summary});

  final DataQualityFindingSummary summary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final severityColor = _severityColor(summary.severity);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: MarketingDarkColors.stitchCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MarketingDarkColors.stitchBorderMuted),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: severityColor.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  _severityLabel(l10n, summary.severity),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: severityColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (summary.count > 1) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: MarketingDarkColors.slate500.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '×${summary.count}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: MarketingDarkColors.slate400,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            summary.localizedPreviewMessage(l10n),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: MarketingDarkColors.text,
            ),
          ),
        ],
      ),
    );
  }

  static String _severityLabel(
    AppLocalizations l10n,
    DataQualitySeverity severity,
  ) {
    switch (severity) {
      case DataQualitySeverity.error:
        return l10n.dataHealthSeverityError;
      case DataQualitySeverity.warning:
        return l10n.dataHealthSeverityWarning;
      case DataQualitySeverity.info:
        return l10n.dataHealthSeverityInfo;
    }
  }

  static Color _severityColor(DataQualitySeverity severity) {
    switch (severity) {
      case DataQualitySeverity.error:
        return const Color(0xFFF87171);
      case DataQualitySeverity.warning:
        return const Color(0xFFFBBF24);
      case DataQualitySeverity.info:
        return const Color(0xFF60A5FA);
    }
  }
}
