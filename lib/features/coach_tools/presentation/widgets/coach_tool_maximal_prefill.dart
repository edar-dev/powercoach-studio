import 'package:flutter/material.dart';

import '../../../../core/auth/supabase_bootstrap.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../core/ui/widgets/app_sheet.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../customers/data/customer_maximal_repository.dart';
import '../../../customers/data/customer_measurement_repository.dart';
import '../../../customers/data/customer_repository.dart';
import '../../../customers/data/models/customer.dart';
import '../../../customers/data/models/customer_maximal.dart';
import '../../../customers/data/models/customer_measurement.dart';
import '../../../workouts/domain/maximal_kg_resolver.dart';
import '../../../workouts/domain/maximal_load_math.dart';
import '../../../workouts/domain/maximal_ref.dart';
import '../../data/coach_tools_prefs_store.dart';

/// Selected customer maximal for coach-tool prefill (kg SoT).
class CoachToolMaximalPrefillResult {
  const CoachToolMaximalPrefillResult({
    required this.weightKg,
    required this.label,
    this.lift,
  });

  final double weightKg;
  final String label;

  /// Set when the pick came from a measurement SBD lift (not custom).
  final MaximalLift? lift;
}

/// Compact "From customer maximal" entry that opens a two-step pick sheet.
///
/// Hidden when the coach is signed out ([isAuthenticated] / Supabase).
class CoachToolMaximalPrefillButton extends StatelessWidget {
  const CoachToolMaximalPrefillButton({
    super.key,
    required this.onSelected,
    this.isAuthenticated,
    this.customerRepository,
    this.measurementRepository,
    this.maximalRepository,
  });

  /// Optional override for tests (`null` → [SupabaseBootstrap.currentUser]).
  final bool? isAuthenticated;

  final ValueChanged<CoachToolMaximalPrefillResult> onSelected;
  final CustomerRepository? customerRepository;
  final CustomerMeasurementRepository? measurementRepository;
  final CustomerMaximalRepository? maximalRepository;

  bool get _loggedIn =>
      isAuthenticated ?? SupabaseBootstrap.currentUser != null;

  Future<void> _open(BuildContext context) async {
    final result = await showCoachToolMaximalPrefillSheet(
      context,
      isAuthenticated: isAuthenticated,
      customerRepository: customerRepository,
      measurementRepository: measurementRepository,
      maximalRepository: maximalRepository,
    );
    if (result != null) onSelected(result);
  }

  @override
  Widget build(BuildContext context) {
    if (!_loggedIn) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => _open(context),
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            foregroundColor: StitchMobileColors.primary,
          ),
          icon: const Icon(Icons.person_search_outlined, size: 18),
          label: Text(l10n.coachToolsPrefillFromMaximal),
        ),
      ),
    );
  }
}

/// Opens the authenticated maximal prefill sheet (customer → maximal).
///
/// Returns `null` immediately when [isAuthenticated] is false (or when the
/// Supabase session is missing and no override is provided).
Future<CoachToolMaximalPrefillResult?> showCoachToolMaximalPrefillSheet(
  BuildContext context, {
  bool? isAuthenticated,
  CustomerRepository? customerRepository,
  CustomerMeasurementRepository? measurementRepository,
  CustomerMaximalRepository? maximalRepository,
}) {
  final loggedIn =
      isAuthenticated ?? SupabaseBootstrap.currentUser != null;
  if (!loggedIn) return Future<CoachToolMaximalPrefillResult?>.value();

  final l10n = AppLocalizations.of(context);
  return showAppBottomSheet<CoachToolMaximalPrefillResult>(
    context: context,
    title: l10n.coachToolsPrefillPickCustomer,
    wrapContent: false,
    scrollBody: false,
    maxHeightFraction: 0.88,
    bodyBuilder: (sheetContext) => _PrefillFlowBody(
      customerRepository: customerRepository ?? CustomerRepository(),
      measurementRepository:
          measurementRepository ?? CustomerMeasurementRepository(),
      maximalRepository: maximalRepository ?? CustomerMaximalRepository(),
      onResult: (result) => Navigator.of(sheetContext).pop(result),
    ),
  );
}

enum _PrefillStep { customer, maximal }

class _PrefillFlowBody extends StatefulWidget {
  const _PrefillFlowBody({
    required this.customerRepository,
    required this.measurementRepository,
    required this.maximalRepository,
    required this.onResult,
  });

  final CustomerRepository customerRepository;
  final CustomerMeasurementRepository measurementRepository;
  final CustomerMaximalRepository maximalRepository;
  final ValueChanged<CoachToolMaximalPrefillResult> onResult;

  @override
  State<_PrefillFlowBody> createState() => _PrefillFlowBodyState();
}

class _PrefillFlowBodyState extends State<_PrefillFlowBody> {
  _PrefillStep _step = _PrefillStep.customer;
  final _searchController = TextEditingController();

  bool _loading = true;
  bool _loadFailed = false;
  List<Customer> _customers = const [];
  Customer? _selectedCustomer;

  List<CustomerMeasurement> _measurements = const [];
  List<CustomerMaximal> _customs = const [];

  @override
  void initState() {
    super.initState();
    _loadCustomers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCustomers() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
      _step = _PrefillStep.customer;
      _selectedCustomer = null;
    });
    try {
      final customers = await widget.customerRepository.getAll();
      if (!mounted) return;
      final lastId = CoachToolsPrefsStore.current.lastPrefillCustomerId;
      final active = customers.where((c) => !c.isArchived).toList()
        ..sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      if (lastId != null) {
        final lastIndex = active.indexWhere((c) => c.id == lastId);
        if (lastIndex > 0) {
          final last = active.removeAt(lastIndex);
          active.insert(0, last);
        }
      }
      setState(() {
        _customers = active;
        _loading = false;
      });
    } catch (e, stack) {
      debugPrint('CoachToolMaximalPrefill customers failed: $e\n$stack');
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
      _step = _PrefillStep.maximal;
      _measurements = const [];
      _customs = const [];
    });
    // Persist last pick locally (no cloud write of calculator state).
    await CoachToolsPrefsStore.current.setLastPrefillCustomerId(customer.id);
    try {
      final measurements =
          await widget.measurementRepository.getByCustomerId(customer.id);
      final customs =
          await widget.maximalRepository.getByCustomerId(customer.id);
      if (!mounted) return;
      setState(() {
        _measurements = measurements;
        _customs = customs;
        _loading = false;
      });
    } catch (e, stack) {
      debugPrint('CoachToolMaximalPrefill maximals failed: $e\n$stack');
      if (!mounted) return;
      setState(() {
        _measurements = const [];
        _customs = const [];
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  void _backToCustomers() {
    setState(() {
      _step = _PrefillStep.customer;
      _selectedCustomer = null;
      _loadFailed = false;
      _loading = false;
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

  double? _liftKg(MaximalLift lift) {
    return MaximalKgResolver.resolve(
      ref: MaximalRef.measurement(lift: lift),
      measurements: _measurements,
      mode: MaximalKgResolver.defaultMode,
    );
  }

  void _pick({
    required double weightKg,
    required String label,
    MaximalLift? lift,
  }) {
    if (weightKg <= 0) return;
    widget.onResult(
      CoachToolMaximalPrefillResult(
        weightKg: weightKg,
        label: label,
        lift: lift,
      ),
    );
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

    if (_loading) {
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
                onPressed: _step == _PrefillStep.customer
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

    if (_step == _PrefillStep.customer) {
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

    // Maximal step (read-only).
    final liftOptions = <(MaximalLift, double)>[];
    for (final lift in MaximalLift.values) {
      final kg = _liftKg(lift);
      if (kg != null && kg > 0) liftOptions.add((lift, kg));
    }
    final hasAny = liftOptions.isNotEmpty || _customs.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _backToCustomers,
            icon: const Icon(Icons.arrow_back, size: 18),
            label: Text(_selectedCustomer?.name ?? l10n.coachToolsPrefillPickCustomer),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
          ),
        ),
        Text(
          l10n.coachToolsPrefillPickMaximal,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (!hasAny)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              l10n.coachToolsPrefillNoMaximals,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: StitchMobileColors.onSurfaceVariant,
              ),
            ),
          )
        else
          Expanded(
            child: ListView(
              children: [
                if (liftOptions.isNotEmpty) ...[
                  Text(
                    l10n.maximalAssociateMeasurementSection,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final entry in liftOptions)
                    ListTile(
                      dense: true,
                      title: Text(
                        l10n.maximalAssociateLiftWithKg(
                          _liftLabel(l10n, entry.$1),
                          formatMaximalDisplayKg(entry.$2),
                        ),
                      ),
                      onTap: () => _pick(
                        weightKg: entry.$2,
                        label: _liftLabel(l10n, entry.$1),
                        lift: entry.$1,
                      ),
                    ),
                ],
                if (_customs.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n.maximalAssociateCustomSection,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final custom in _customs)
                    if (custom.weightKg > 0)
                      ListTile(
                        dense: true,
                        title: Text(
                          l10n.maximalAssociateLiftWithKg(
                            custom.label,
                            formatMaximalDisplayKg(custom.weightKg),
                          ),
                        ),
                        onTap: () => _pick(
                          weightKg: custom.weightKg,
                          label: custom.label,
                        ),
                      ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
