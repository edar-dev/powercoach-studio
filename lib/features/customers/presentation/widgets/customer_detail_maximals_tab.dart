import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/marketing_dark_colors.dart';
import '../../../../core/ui/breakpoints.dart';
import '../../../../core/ui/widgets/app_sheet.dart';
import '../../../../core/ui/widgets/app_snackbar.dart';
import '../../../../core/ui/widgets/cloud_save_feedback.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workouts/domain/maximal_kg_resolver.dart';
import '../../../workouts/domain/maximal_load_math.dart';
import '../../../workouts/domain/maximal_ref.dart';
import '../../../workouts/presentation/widgets/maximal_custom_form_sheet.dart';
import '../../../workouts/presentation/widgets/maximal_measurement_1rm_sheet.dart';
import '../../data/customer_maximal_repository.dart';
import '../../data/customer_measurement_repository.dart';
import '../../data/models/customer_maximal.dart';
import '../../data/models/customer_measurement.dart';

/// Editable Massimali hub: SBD from measurements + coach-authored customs.
class CustomerDetailMaximalsTab extends StatefulWidget {
  const CustomerDetailMaximalsTab({
    super.key,
    required this.customerId,
    required this.measurements,
    required this.onReloadMeasurements,
    this.measurementRepository,
    this.repository,
  });

  final String customerId;
  final List<CustomerMeasurement> measurements;
  final VoidCallback onReloadMeasurements;
  final CustomerMeasurementRepository? measurementRepository;
  final CustomerMaximalRepository? repository;

  @override
  State<CustomerDetailMaximalsTab> createState() =>
      _CustomerDetailMaximalsTabState();
}

class _CustomerDetailMaximalsTabState extends State<CustomerDetailMaximalsTab> {
  late final CustomerMaximalRepository _repo =
      widget.repository ?? CustomerMaximalRepository();
  late final CustomerMeasurementRepository _measurementRepo =
      widget.measurementRepository ?? CustomerMeasurementRepository();
  List<CustomerMaximal> _maximals = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _repo.getByCustomerId(widget.customerId);
      if (!mounted) return;
      final sorted = List<CustomerMaximal>.from(list)
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      setState(() {
        _maximals = sorted;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'load';
      });
    }
  }

  List<CustomerMeasurement> get _sortedMeasurements {
    final sorted = List<CustomerMeasurement>.from(widget.measurements)
      ..sort((a, b) => b.measurementDate.compareTo(a.measurementDate));
    return sorted;
  }

  /// Same kg workouts use for % loads (historic max by default).
  double? _liftKg(MaximalLift lift) {
    return MaximalKgResolver.resolve(
      ref: MaximalRef.measurement(lift: lift),
      measurements: widget.measurements,
      mode: MaximalKgResolver.defaultMode,
    );
  }

  DateTime? _liftDate(MaximalLift lift) {
    for (final m in _sortedMeasurements) {
      final kg = _kgForLift(m, lift);
      if (kg != null && kg > 0) return m.measurementDate;
    }
    return null;
  }

  List<({DateTime date, double kg})> _liftHistory(MaximalLift lift) {
    final out = <({DateTime date, double kg})>[];
    for (final m in _sortedMeasurements) {
      final kg = _kgForLift(m, lift);
      if (kg == null || kg <= 0) continue;
      out.add((date: m.measurementDate, kg: kg));
      if (out.length >= 3) break;
    }
    return out;
  }

  static double? _kgForLift(CustomerMeasurement m, MaximalLift lift) {
    switch (lift) {
      case MaximalLift.squat:
        return m.squat1RM;
      case MaximalLift.bench:
        return m.benchPress1RM;
      case MaximalLift.deadlift:
        return m.deadlift1RM;
    }
  }

  String _liftLabel(AppLocalizations l10n, MaximalLift lift) {
    switch (lift) {
      case MaximalLift.squat:
        return l10n.measurementSquat;
      case MaximalLift.bench:
        return l10n.measurementBench;
      case MaximalLift.deadlift:
        return l10n.measurementDeadlift;
    }
  }

  Future<void> _editLift(MaximalLift lift) async {
    final l10n = AppLocalizations.of(context);
    final kg = await showMaximalMeasurement1RmSheet(
      context,
      customerId: widget.customerId,
      lift: lift,
      liftLabel: _liftLabel(l10n, lift),
      initialKg: _liftKg(lift),
      repository: _measurementRepo,
    );
    if (!mounted || kg == null) return;
    widget.onReloadMeasurements();
  }

  Future<void> _addOrEditCustom({CustomerMaximal? existing}) async {
    final saved = await showMaximalCustomFormSheet(
      context,
      customerId: widget.customerId,
      existing: existing,
      repository: _repo,
    );
    if (!mounted || saved == null) return;
    await _load();
  }

  Future<void> _deleteCustom(CustomerMaximal maximal) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: l10n.customerMaximalsDeleteCustomTitle,
      message: l10n.customerMaximalsDeleteCustomMessage(maximal.label),
      confirmLabel: l10n.customerDelete,
      cancelLabel: l10n.customerCancel,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _repo.delete(widget.customerId, maximal.id);
      if (!mounted) return;
      showAppSnackBar(
        context,
        content: Text(l10n.customerMaximalsDeleted),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      showCloudSaveErrorSnackBar(
        context,
        e,
        fallbackMessage: l10n.customerMaximalsDeleteError,
        onRetry: () => _deleteCustom(maximal),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locale = l10n.localeName;
    final dateFmt = DateFormat.yMMMd(locale);
    final isWide = Breakpoints.isTabletOrWider(context);

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.maximalLoadError,
                textAlign: TextAlign.center,
                style: const TextStyle(color: MarketingDarkColors.slate300),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _load,
                child: Text(l10n.customersRetry),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: () => _addOrEditCustom(),
            icon: const Icon(Icons.add, size: 18),
            label: Text(l10n.customerMaximalsAdd),
          ),
        ),
        const SizedBox(height: 16),
        _SectionHeader(
          title: l10n.customerMaximalsMainLiftsSection,
          badge: l10n.customerMaximalsFromMeasurementsBadge,
        ),
        const SizedBox(height: 10),
        if (isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final lift in MaximalLift.values) ...[
                if (lift != MaximalLift.squat) const SizedBox(width: 10),
                Expanded(
                  child: _SbdCard(
                    label: _liftLabel(l10n, lift),
                    kg: _liftKg(lift),
                    date: _liftDate(lift),
                    history: _liftHistory(lift),
                    dateFmt: dateFmt,
                    chipLabel: l10n.customerMaximalsFromMeasurementChip,
                    emptyKg: l10n.customerMaximalsEmptyKg,
                    noRecord: l10n.customerMaximalsNoRecord,
                    setCta: l10n.customerMaximalsSetFromMeasurements,
                    lastMeasurement: (d) =>
                        l10n.customerMaximalsLastMeasurement(dateFmt.format(d)),
                    onEdit: () => _editLift(lift),
                    showHistory: true,
                  ),
                ),
              ],
            ],
          )
        else
          for (final lift in MaximalLift.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _SbdCard(
                label: _liftLabel(l10n, lift),
                kg: _liftKg(lift),
                date: _liftDate(lift),
                history: const [],
                dateFmt: dateFmt,
                chipLabel: l10n.customerMaximalsFromMeasurementChip,
                emptyKg: l10n.customerMaximalsEmptyKg,
                noRecord: l10n.customerMaximalsNoRecord,
                setCta: l10n.customerMaximalsSetFromMeasurements,
                lastMeasurement: (d) =>
                    l10n.customerMaximalsLastMeasurement(dateFmt.format(d)),
                onEdit: () => _editLift(lift),
                showHistory: false,
              ),
            ),
        const SizedBox(height: 20),
        _SectionHeader(
          title: l10n.customerMaximalsCustomSectionTitle,
          action: TextButton.icon(
            onPressed: () => _addOrEditCustom(),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            icon: const Icon(Icons.add, size: 18),
            label: Text(l10n.customerMaximalsAddCustom),
          ),
        ),
        const SizedBox(height: 8),
        if (_maximals.isEmpty)
          _CustomEmptyState(
            title: l10n.customerMaximalsCustomEmptyTitle,
            hint: l10n.customerMaximalsCustomEmptyHint,
            cta: l10n.customerMaximalsAddCustom,
            onAdd: () => _addOrEditCustom(),
          )
        else
          for (final maximal in _maximals)
            _CustomRow(
              label: maximal.label,
              kg: maximal.weightKg,
              subtitle: l10n.customerMaximalsAddedOn(
                dateFmt.format(maximal.updatedAt),
              ),
              onEdit: () => _addOrEditCustom(existing: maximal),
              onDelete: () => _deleteCustom(maximal),
              editTooltip: l10n.maximalAssociateEditCustom,
              deleteTooltip: l10n.customerDelete,
            ),
        const SizedBox(height: 16),
        Text(
          l10n.customerMaximalsSourceHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: MarketingDarkColors.slate500,
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    this.badge,
    this.action,
  });

  final String title;
  final String? badge;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: MarketingDarkColors.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (badge != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: MarketingDarkColors.stitchCardElevated,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: MarketingDarkColors.stitchBorder),
                  ),
                  child: Text(
                    badge!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: MarketingDarkColors.slate300,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (action != null) action!,
      ],
    );
  }
}

class _SbdCard extends StatelessWidget {
  const _SbdCard({
    required this.label,
    required this.kg,
    required this.date,
    required this.history,
    required this.dateFmt,
    required this.chipLabel,
    required this.emptyKg,
    required this.noRecord,
    required this.setCta,
    required this.lastMeasurement,
    required this.onEdit,
    required this.showHistory,
  });

  final String label;
  final double? kg;
  final DateTime? date;
  final List<({DateTime date, double kg})> history;
  final DateFormat dateFmt;
  final String chipLabel;
  final String emptyKg;
  final String noRecord;
  final String setCta;
  final String Function(DateTime date) lastMeasurement;
  final VoidCallback onEdit;
  final bool showHistory;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasKg = kg != null && kg! > 0;
    return Material(
      color: MarketingDarkColors.stitchCardElevated,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onEdit,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: MarketingDarkColors.stitchBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: MarketingDarkColors.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: MarketingDarkColors.bgAlt,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      chipLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: MarketingDarkColors.slate400,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                hasKg ? '${formatMaximalDisplayKg(kg!)} kg' : emptyKg,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: hasKg
                      ? MarketingDarkColors.cyanBright
                      : MarketingDarkColors.slate500,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                hasKg && date != null ? lastMeasurement(date!) : noRecord,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: MarketingDarkColors.slate500,
                ),
              ),
              if (showHistory && history.length > 1) ...[
                const SizedBox(height: 10),
                for (final entry in history.skip(1))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      '${dateFmt.format(entry.date)} · ${formatMaximalDisplayKg(entry.kg)} kg',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: MarketingDarkColors.slate500,
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 10),
              if (!hasKg)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: onEdit,
                    child: Text(setCta),
                  ),
                )
              else
                const Align(
                  alignment: Alignment.centerRight,
                  child: Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: MarketingDarkColors.slate400,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomEmptyState extends StatelessWidget {
  const _CustomEmptyState({
    required this.title,
    required this.hint,
    required this.cta,
    required this.onAdd,
  });

  final String title;
  final String hint;
  final String cta;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: MarketingDarkColors.stitchBorder,
          style: BorderStyle.solid,
        ),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.fitness_center_outlined,
            size: 36,
            color: MarketingDarkColors.slate500,
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(
              color: MarketingDarkColors.slate300,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            hint,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: MarketingDarkColors.slate500,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.tonalIcon(
            onPressed: onAdd,
            icon: const Icon(Icons.add, size: 18),
            label: Text(cta),
          ),
        ],
      ),
    );
  }
}

class _CustomRow extends StatelessWidget {
  const _CustomRow({
    required this.label,
    required this.kg,
    required this.subtitle,
    required this.onEdit,
    required this.onDelete,
    required this.editTooltip,
    required this.deleteTooltip,
  });

  final String label;
  final double kg;
  final String subtitle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final String editTooltip;
  final String deleteTooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: MarketingDarkColors.stitchCardElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MarketingDarkColors.stitchBorder),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onEdit,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: MarketingDarkColors.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: MarketingDarkColors.slate500,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${formatMaximalDisplayKg(kg)} kg',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: MarketingDarkColors.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                IconButton(
                  tooltip: editTooltip,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: onEdit,
                ),
                IconButton(
                  tooltip: deleteTooltip,
                  icon: const Icon(Icons.delete_outline, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
