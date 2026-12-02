import 'package:flutter/material.dart';

import '../../../../core/auth/supabase_bootstrap.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../core/ui/widgets/app_sheet.dart';
import '../../../../core/ui/widgets/app_snackbar.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../customers/data/customer_maximal_repository.dart';
import '../../../customers/data/customer_measurement_repository.dart';
import '../../../customers/data/customer_repository.dart';
import '../../../customers/data/models/customer.dart';
import '../../../customers/data/models/customer_maximal.dart';
import '../../../workouts/domain/maximal_load_math.dart';
import '../../../workouts/domain/maximal_measurement_write.dart';
import '../../../workouts/domain/maximal_ref.dart';

/// Authenticated write-back: save a kg maximal onto a customer record.
class CoachToolMaximalSaveButton extends StatelessWidget {
  const CoachToolMaximalSaveButton({
    super.key,
    required this.weightKg,
    this.isAuthenticated,
    this.customerRepository,
    this.measurementRepository,
    this.maximalRepository,
  });

  /// Massimale to write (kg SoT).
  final double weightKg;

  /// Optional auth override for tests (`null` → [SupabaseBootstrap.currentUser]).
  final bool? isAuthenticated;
  final CustomerRepository? customerRepository;
  final CustomerMeasurementRepository? measurementRepository;
  final CustomerMaximalRepository? maximalRepository;

  bool get _loggedIn =>
      isAuthenticated ?? SupabaseBootstrap.currentUser != null;

  Future<void> _open(BuildContext context) async {
    final ok = await showCoachToolMaximalSaveSheet(
      context,
      weightKg: weightKg,
      isAuthenticated: isAuthenticated,
      customerRepository: customerRepository,
      measurementRepository: measurementRepository,
      maximalRepository: maximalRepository,
    );
    if (!context.mounted || ok != true) return;
    final l10n = AppLocalizations.of(context);
    showAppSnackBar(
      context,
      content: Text(l10n.coachToolsMaximalSaveSuccess),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_loggedIn || weightKg <= 0) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => _open(context),
        style: TextButton.styleFrom(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          foregroundColor: StitchMobileColors.primary,
        ),
        icon: const Icon(Icons.save_outlined, size: 18),
        label: Text(l10n.coachToolsMaximalSaveAction),
      ),
    );
  }
}

/// Opens the save-to-client maximal sheet. Returns `true` on success.
Future<bool?> showCoachToolMaximalSaveSheet(
  BuildContext context, {
  required double weightKg,
  bool? isAuthenticated,
  CustomerRepository? customerRepository,
  CustomerMeasurementRepository? measurementRepository,
  CustomerMaximalRepository? maximalRepository,
}) {
  final loggedIn =
      isAuthenticated ?? SupabaseBootstrap.currentUser != null;
  if (!loggedIn || weightKg <= 0) return Future<bool?>.value();

  final l10n = AppLocalizations.of(context);
  return showAppBottomSheet<bool>(
    context: context,
    title: l10n.coachToolsMaximalSaveTitle(
      formatMaximalDisplayKg(weightKg),
    ),
    wrapContent: false,
    scrollBody: false,
    maxHeightFraction: 0.88,
    bodyBuilder: (sheetContext) => _SaveFlowBody(
      weightKg: weightKg,
      customerRepository: customerRepository ?? CustomerRepository(),
      measurementRepository:
          measurementRepository ?? CustomerMeasurementRepository(),
      maximalRepository: maximalRepository ?? CustomerMaximalRepository(),
      onDone: (ok) => Navigator.of(sheetContext).pop(ok),
    ),
  );
}

enum _SaveStep { customer, destination }

class _SaveFlowBody extends StatefulWidget {
  const _SaveFlowBody({
    required this.weightKg,
    required this.customerRepository,
    required this.measurementRepository,
    required this.maximalRepository,
    required this.onDone,
  });

  final double weightKg;
  final CustomerRepository customerRepository;
  final CustomerMeasurementRepository measurementRepository;
  final CustomerMaximalRepository maximalRepository;
  final ValueChanged<bool> onDone;

  @override
  State<_SaveFlowBody> createState() => _SaveFlowBodyState();
}

class _SaveFlowBodyState extends State<_SaveFlowBody> {
  _SaveStep _step = _SaveStep.customer;
  final _searchController = TextEditingController();
  final _customLabelController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _loadFailed = false;
  List<Customer> _customers = const [];
  Customer? _selectedCustomer;
  List<CustomerMaximal> _customs = const [];

  @override
  void initState() {
    super.initState();
    _loadCustomers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _customLabelController.dispose();
    super.dispose();
  }

  Future<void> _loadCustomers() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
      _step = _SaveStep.customer;
      _selectedCustomer = null;
    });
    try {
      final customers = await widget.customerRepository.getAll();
      if (!mounted) return;
      setState(() {
        _customers = customers.where((c) => !c.isArchived).toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
        _loading = false;
      });
    } catch (e, stack) {
      debugPrint('CoachToolMaximalSave customers failed: $e\n$stack');
      if (!mounted) return;
      setState(() {
        _customers = const [];
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  Future<void> _selectCustomer(Customer customer) async {
    setState(() {
      _loading = true;
      _loadFailed = false;
      _selectedCustomer = customer;
      _step = _SaveStep.destination;
      _customs = const [];
    });
    try {
      final customs =
          await widget.maximalRepository.getByCustomerId(customer.id);
      if (!mounted) return;
      setState(() {
        _customs = customs;
        _loading = false;
      });
    } catch (e, stack) {
      debugPrint('CoachToolMaximalSave maximals failed: $e\n$stack');
      if (!mounted) return;
      setState(() {
        _customs = const [];
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  void _backToCustomers() {
    setState(() {
      _step = _SaveStep.customer;
      _selectedCustomer = null;
      _loadFailed = false;
      _loading = false;
      _saving = false;
    });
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

  Future<void> _saveLift(MaximalLift lift) async {
    final customer = _selectedCustomer;
    if (customer == null || _saving) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _saving = true);
    try {
      await upsertMeasurementLift1Rm(
        repository: widget.measurementRepository,
        customerId: customer.id,
        lift: lift,
        weightKg: widget.weightKg,
      );
      if (!mounted) return;
      widget.onDone(true);
    } catch (e, stack) {
      debugPrint('CoachToolMaximalSave lift failed: $e\n$stack');
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnackBar(
        context,
        content: Text(l10n.coachToolsMaximalSaveError),
      );
    }
  }

  Future<void> _saveCustom({CustomerMaximal? existing}) async {
    final customer = _selectedCustomer;
    if (customer == null || _saving) return;
    final l10n = AppLocalizations.of(context);
    final label = existing?.label ?? _customLabelController.text.trim();
    if (label.isEmpty) {
      showAppSnackBar(
        context,
        content: Text(l10n.coachToolsMaximalSaveCustomLabelRequired),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      if (existing != null) {
        await widget.maximalRepository.update(customer.id, existing.id, {
          'label': label,
          'weightKg': widget.weightKg,
        });
      } else {
        await widget.maximalRepository.create(customer.id, {
          'label': label,
          'weightKg': widget.weightKg,
        });
      }
      if (!mounted) return;
      widget.onDone(true);
    } catch (e, stack) {
      debugPrint('CoachToolMaximalSave custom failed: $e\n$stack');
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnackBar(
        context,
        content: Text(l10n.coachToolsMaximalSaveError),
      );
    }
  }

  List<Customer> get _filteredCustomers {
    final q = _searchController.text.trim().toLowerCase();
    if (q.isEmpty) return _customers;
    return _customers
        .where((c) => c.name.toLowerCase().contains(q))
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    if (_loading || _saving) {
      return const Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    if (_loadFailed) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.coachToolsPrefillLoadError,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: StitchMobileColors.error,
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _step == _SaveStep.customer
                    ? _loadCustomers
                    : () {
                        final c = _selectedCustomer;
                        if (c != null) _selectCustomer(c);
                      },
                child: Text(l10n.cloudSaveRetryAction),
              ),
            ),
          ],
        ),
      );
    }

    if (_step == _SaveStep.customer) {
      final filtered = _filteredCustomers;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: l10n.customersSearchHint,
              prefixIcon: const Icon(Icons.search, size: 20),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          if (_customers.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                l10n.coachToolsPrefillCustomersEmpty,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: StitchMobileColors.onSurfaceVariant,
                ),
              ),
            )
          else if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                l10n.customersSearchNoResults,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: StitchMobileColors.onSurfaceVariant,
                ),
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                itemCount: filtered.length,
                separatorBuilder: (context, index) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final customer = filtered[index];
                  return ListTile(
                    dense: true,
                    title: Text(customer.name),
                    trailing: const Icon(Icons.chevron_right, size: 20),
                    onTap: () => _selectCustomer(customer),
                  );
                },
              ),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _backToCustomers,
            icon: const Icon(Icons.arrow_back, size: 18),
            label: Text(
              _selectedCustomer?.name ?? l10n.coachToolsPrefillPickCustomer,
            ),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
          ),
        ),
        Text(
          l10n.coachToolsMaximalSavePickDestination,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView(
            children: [
              Text(
                l10n.maximalAssociateMeasurementSection,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              for (final lift in MaximalLift.values)
                ListTile(
                  dense: true,
                  title: Text(_liftLabel(l10n, lift)),
                  subtitle: Text(
                    l10n.coachToolsMaximalSaveWriteKg(
                      formatMaximalDisplayKg(widget.weightKg),
                    ),
                  ),
                  onTap: () => _saveLift(lift),
                ),
              const SizedBox(height: 12),
              Text(
                l10n.maximalAssociateCustomSection,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              for (final custom in _customs)
                ListTile(
                  dense: true,
                  title: Text(custom.label),
                  subtitle: Text(
                    l10n.coachToolsMaximalSaveOverwriteKg(
                      formatMaximalDisplayKg(custom.weightKg),
                      formatMaximalDisplayKg(widget.weightKg),
                    ),
                  ),
                  onTap: () => _saveCustom(existing: custom),
                ),
              const SizedBox(height: 8),
              TextField(
                controller: _customLabelController,
                decoration: InputDecoration(
                  labelText: l10n.coachToolsMaximalSaveNewCustomLabel,
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonal(
                  onPressed: () => _saveCustom(),
                  child: Text(l10n.coachToolsMaximalSaveNewCustomAction),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
