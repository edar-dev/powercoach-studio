import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:powercoach_studio/core/routing/auth_route_loading.dart';
import 'package:powercoach_studio/core/theme/marketing_dark_colors.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

import '../../../../core/remote/coach_entities_sync_coordinator.dart';
import '../../../../core/routing/app_navigation.dart';
import '../../../../core/routing/app_paths.dart';
import '../../../../core/routing/hub_chrome.dart';
import '../../../../core/ui/haptics.dart';
import '../../../../core/ui/widgets/list_skeleton.dart';
import '../../../../core/ui/widgets/shell_utility_actions.dart';
import '../../../../core/ui/widgets/stitch_app_bar.dart';
import '../../data/customer_repository.dart';
import '../../data/models/customer.dart';
import '../customer_list_contacts_import.dart';
import '../customer_list_filter.dart';
import '../customer_list_metrics.dart';
import '../widgets/customer_list_upgrade_banner.dart';
import '../widgets/customer_list_empty_body.dart';
import '../widgets/customer_list_error_body.dart';
import '../widgets/customer_list_metrics_bar.dart';
import '../widgets/customer_list_page_header.dart';
import '../widgets/customer_list_populated_body.dart';
import '../widgets/customer_list_toolbar.dart';

/// Customer list – empty state (Stitch empty dark) or populated list.
class CustomerListScreen extends StatefulWidget {
  const CustomerListScreen({super.key});

  @override
  State<CustomerListScreen> createState() => _CustomerListScreenState();
}

class _CustomerListScreenState extends State<CustomerListScreen> {
  final CustomerRepository _repo = CustomerRepository();
  List<Customer> _customers = [];
  bool _loading = true;
  String? _error;
  String _searchQuery = '';
  String? _lastRouteSearchQ;
  CustomerListStatusFilter _statusFilter = CustomerListStatusFilter.all;
  CustomerListSort _sort = CustomerListSort.recent;
  bool _didAutoCloudRefresh = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      // Empty Drift cache after a truncated wipe: pull once from cloud SoT.
      if (!_didAutoCloudRefresh &&
          _customers.isEmpty &&
          _error == null) {
        _didAutoCloudRefresh = true;
        await _refreshFromCloud();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Shell global search seeds the local filter via `?q=` (no backend index).
    final q = GoRouterState.of(context).uri.queryParameters['q'] ?? '';
    if (q == _lastRouteSearchQ) return;
    _lastRouteSearchQ = q;
    if (q != _searchQuery) {
      _searchQuery = q;
    }
  }

  Future<void> _refreshFromCloud() async {
    await CoachEntitiesSyncCoordinator.instance.pullIfSignedIn();
    if (!mounted) return;
    await _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final customers = await _repo.getAll();
      if (mounted) {
        setState(() {
          _customers = customers;
          _loading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          // Keep cached clients on refresh failure (no white flash / wipe).
          if (_customers.isEmpty) {
            _error = e.toString();
            _customers = [];
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authLoading = authRouteLoadingOrNull();
    if (authLoading != null) return authLoading;

    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final activeCount = _customers.where((c) => !c.isArchived).length;
    // Keep chrome/list visible while refreshing existing data (no skeleton flash).
    final showSkeleton = _loading && _customers.isEmpty;
    final showToolbar = !showSkeleton && _error == null;
    final showMetrics = showToolbar && _customers.isNotEmpty;
    final metrics =
        showMetrics ? computeCustomerListMetrics(_customers) : null;

    final slimHub = primaryShellUsesRail(context);

    return Scaffold(
      backgroundColor: hubPageBackground(context),
      appBar: StitchAppBar(
        title: l10n.customersTitle,
        showLogo: !slimHub,
        showTitle: !slimHub,
        actions: slimHub
            ? null
            : phoneHubUtilityActions(includeSettings: true),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CustomerListUpgradeBanner(activeCustomerCount: activeCount),
          if (slimHub)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: CustomerListPageHeader(
                onNewCustomer: () {
                  AppHaptics.medium();
                  navigateTo(context, AppPaths.customersNew);
                },
              ),
            ),
          if (metrics != null) CustomerListMetricsBar(metrics: metrics),
          if (showToolbar)
            CustomerListToolbar(
              customers: _customers,
              searchQuery: _searchQuery,
              statusFilter: _statusFilter,
              sort: _sort,
              onSearchChanged: (v) => setState(() => _searchQuery = v),
              onStatusFilterSelected: (f) =>
                  setState(() => _statusFilter = f),
              onSortChanged: (s) => setState(() => _sort = s),
              showNewCustomerButton: !slimHub,
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refreshFromCloud,
              color: Theme.of(context).colorScheme.primary,
              backgroundColor: MarketingDarkColors.surface,
              child: showSkeleton
                  ? const ListSkeleton()
                  : _error != null
                      ? CustomerListErrorBody(
                          l10n: l10n,
                          error: _error,
                          onRetry: _refreshFromCloud,
                        )
                      : _customers.isEmpty
                          ? CustomerListEmptyBody(
                              l10n: l10n,
                              onImportFromContacts: () =>
                                  importCustomerFromContacts(context),
                            )
                          : CustomerListPopulatedBody(
                              theme: theme,
                              colorScheme: colorScheme,
                              customers: _customers,
                              searchQuery: _searchQuery,
                              statusFilter: _statusFilter,
                              sort: _sort,
                            ),
            ),
          ),
        ],
      ),
    );
  }
}
