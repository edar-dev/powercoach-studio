import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/auth/supabase_bootstrap.dart';
import '../../../../core/routing/app_navigation.dart';
import '../../../../core/routing/app_paths.dart';
import '../../../../core/routing/hub_chrome.dart';
import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../core/ui/widgets/stitch_secondary_app_bar.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/coach_tool_id.dart';
import '../../domain/coach_tool_query_prefill.dart';
import '../widgets/attempt_planner_calculator_body.dart';
import '../widgets/bar_convert_calculator_body.dart';
import '../widgets/body_composition_calculator_body.dart';
import '../widgets/coach_tool_public_cta_banner.dart';
import '../widgets/equipped_raw_calculator_body.dart';
import '../widgets/load_calculator_body.dart';
import '../widgets/meet_opener_calculator_body.dart';
import '../widgets/meet_setup_calculator_body.dart';
import '../widgets/meet_timer_calculator_body.dart';
import '../widgets/meet_total_calculator_body.dart';
import '../widgets/one_rm_calculator_body.dart';
import '../widgets/one_rm_formulas_calculator_body.dart';
import '../widgets/peaking_calculator_body.dart';
import '../widgets/plates_calculator_body.dart';
import '../widgets/points_calculator_body.dart';
import '../widgets/points_compare_calculator_body.dart';
import '../widgets/points_target_calculator_body.dart';
import '../widgets/progression_calculator_body.dart';
import '../widgets/rest_timer_calculator_body.dart';
import '../widgets/rpe_table_calculator_body.dart';
import '../widgets/strength_standards_calculator_body.dart';
import '../widgets/tempo_density_calculator_body.dart';
import '../widgets/warmup_calculator_body.dart';
import '../widgets/weekly_volume_calculator_body.dart';
import '../widgets/weight_cut_calculator_body.dart';

/// Shell for an individual coach tool route (public + authenticated).
class CoachToolShellScreen extends StatelessWidget {
  const CoachToolShellScreen({
    super.key,
    required this.toolId,
    this.queryPrefill,
  });

  final CoachToolId toolId;

  /// Optional override for tests; when null, reads [GoRouterState] query.
  final CoachToolQueryPrefill? queryPrefill;

  CoachToolQueryPrefill _resolvePrefill(BuildContext context) {
    if (queryPrefill != null) return queryPrefill!;
    final params = GoRouterState.of(context).uri.queryParameters;
    return CoachToolQueryPrefill.fromQuery(params);
  }

  String _title(AppLocalizations l10n) {
    switch (toolId) {
      case CoachToolId.meetOpener:
        return l10n.coachToolsMeetOpenerTitle;
      case CoachToolId.attemptPlanner:
        return l10n.coachToolsAttemptPlannerTitle;
      case CoachToolId.meetTotal:
        return l10n.coachToolsMeetTotalTitle;
      case CoachToolId.pointsCompare:
        return l10n.coachToolsPointsCompareTitle;
      case CoachToolId.strengthStandards:
        return l10n.coachToolsStrengthStandardsTitle;
      case CoachToolId.peaking:
        return l10n.coachToolsPeakingTitle;
      case CoachToolId.weightCut:
        return l10n.coachToolsWeightCutTitle;
      case CoachToolId.meetSetup:
        return l10n.coachToolsMeetSetupTitle;
      case CoachToolId.equippedRaw:
        return l10n.coachToolsEquippedRawTitle;
      case CoachToolId.meetTimer:
        return l10n.coachToolsMeetTimerTitle;
      case CoachToolId.progression:
        return l10n.coachToolsProgressionTitle;
      case CoachToolId.weeklyVolume:
        return l10n.coachToolsWeeklyVolumeTitle;
      case CoachToolId.oneRm:
        return l10n.coachToolsOneRmTitle;
      case CoachToolId.oneRmFormulas:
        return l10n.coachToolsOneRmFormulasTitle;
      case CoachToolId.load:
        return l10n.coachToolsLoadTitle;
      case CoachToolId.rpeTable:
        return l10n.coachToolsRpeTableTitle;
      case CoachToolId.points:
        return l10n.coachToolsPointsTitle;
      case CoachToolId.pointsTarget:
        return l10n.coachToolsPointsTargetTitle;
      case CoachToolId.warmup:
        return l10n.coachToolsWarmupTitle;
      case CoachToolId.barConvert:
        return l10n.coachToolsBarConvertTitle;
      case CoachToolId.plates:
        return l10n.coachToolsPlatesTitle;
      case CoachToolId.tempoDensity:
        return l10n.coachToolsTempoDensityTitle;
      case CoachToolId.bodyComposition:
        return l10n.coachToolsBodyCompTitle;
      case CoachToolId.restTimer:
        return l10n.coachToolsRestTimerTitle;
    }
  }

  String _description(AppLocalizations l10n) {
    switch (toolId) {
      case CoachToolId.meetOpener:
        return l10n.coachToolsMeetOpenerDescription;
      case CoachToolId.attemptPlanner:
        return l10n.coachToolsAttemptPlannerDescription;
      case CoachToolId.meetTotal:
        return l10n.coachToolsMeetTotalDescription;
      case CoachToolId.pointsCompare:
        return l10n.coachToolsPointsCompareDescription;
      case CoachToolId.strengthStandards:
        return l10n.coachToolsStrengthStandardsDescription;
      case CoachToolId.peaking:
        return l10n.coachToolsPeakingDescription;
      case CoachToolId.weightCut:
        return l10n.coachToolsWeightCutDescription;
      case CoachToolId.meetSetup:
        return l10n.coachToolsMeetSetupDescription;
      case CoachToolId.equippedRaw:
        return l10n.coachToolsEquippedRawDescription;
      case CoachToolId.meetTimer:
        return l10n.coachToolsMeetTimerDescription;
      case CoachToolId.progression:
        return l10n.coachToolsProgressionDescription;
      case CoachToolId.weeklyVolume:
        return l10n.coachToolsWeeklyVolumeDescription;
      case CoachToolId.oneRm:
        return l10n.coachToolsOneRmDescription;
      case CoachToolId.oneRmFormulas:
        return l10n.coachToolsOneRmFormulasDescription;
      case CoachToolId.load:
        return l10n.coachToolsLoadDescription;
      case CoachToolId.rpeTable:
        return l10n.coachToolsRpeTableDescription;
      case CoachToolId.points:
        return l10n.coachToolsPointsDescription;
      case CoachToolId.pointsTarget:
        return l10n.coachToolsPointsTargetDescription;
      case CoachToolId.warmup:
        return l10n.coachToolsWarmupDescription;
      case CoachToolId.barConvert:
        return l10n.coachToolsBarConvertDescription;
      case CoachToolId.plates:
        return l10n.coachToolsPlatesDescription;
      case CoachToolId.tempoDensity:
        return l10n.coachToolsTempoDensityDescription;
      case CoachToolId.bodyComposition:
        return l10n.coachToolsBodyCompDescription;
      case CoachToolId.restTimer:
        return l10n.coachToolsRestTimerDescription;
    }
  }

  Widget _body(CoachToolQueryPrefill prefill) {
    final hasPrefill = !prefill.isEmpty;
    switch (toolId) {
      case CoachToolId.meetOpener:
        return const MeetOpenerCalculatorBody();
      case CoachToolId.attemptPlanner:
        return const AttemptPlannerCalculatorBody();
      case CoachToolId.meetTotal:
        return const MeetTotalCalculatorBody();
      case CoachToolId.pointsCompare:
        return const PointsCompareCalculatorBody();
      case CoachToolId.strengthStandards:
        return const StrengthStandardsCalculatorBody();
      case CoachToolId.peaking:
        return const PeakingCalculatorBody();
      case CoachToolId.weightCut:
        return const WeightCutCalculatorBody();
      case CoachToolId.meetSetup:
        return const MeetSetupCalculatorBody();
      case CoachToolId.equippedRaw:
        return const EquippedRawCalculatorBody();
      case CoachToolId.meetTimer:
        return MeetTimerCalculatorBody(
          queryPrefill: hasPrefill ? prefill : null,
        );
      case CoachToolId.progression:
        return const ProgressionCalculatorBody();
      case CoachToolId.weeklyVolume:
        return const WeeklyVolumeCalculatorBody();
      case CoachToolId.oneRm:
        return OneRmCalculatorBody(
          queryPrefill: hasPrefill ? prefill : null,
        );
      case CoachToolId.oneRmFormulas:
        return OneRmFormulasCalculatorBody(
          queryPrefill: hasPrefill ? prefill : null,
        );
      case CoachToolId.load:
        return LoadCalculatorBody(
          queryPrefill: hasPrefill ? prefill : null,
        );
      case CoachToolId.rpeTable:
        return RpeTableCalculatorBody(
          queryPrefill: hasPrefill ? prefill : null,
        );
      case CoachToolId.points:
        return const PointsCalculatorBody();
      case CoachToolId.pointsTarget:
        return const PointsTargetCalculatorBody();
      case CoachToolId.warmup:
        return WarmupCalculatorBody(
          queryPrefill: hasPrefill ? prefill : null,
        );
      case CoachToolId.plates:
        return const PlatesCalculatorBody();
      case CoachToolId.barConvert:
        return const BarConvertCalculatorBody();
      case CoachToolId.tempoDensity:
        return const TempoDensityCalculatorBody();
      case CoachToolId.bodyComposition:
        return const BodyCompositionCalculatorBody();
      case CoachToolId.restTimer:
        return RestTimerCalculatorBody(
          queryPrefill: hasPrefill ? prefill : null,
        );
    }
  }

  void _backToHub(BuildContext context) {
    HapticFeedback.mediumImpact();
    navigateTo(context, AppPaths.tools);
  }

  double get _maxContentWidth {
    switch (toolId) {
      case CoachToolId.rpeTable:
      case CoachToolId.attemptPlanner:
      case CoachToolId.pointsCompare:
      case CoachToolId.strengthStandards:
      case CoachToolId.weeklyVolume:
      case CoachToolId.oneRmFormulas:
        return 720;
      default:
        return 560;
    }
  }

  Widget _titleBlock(
    BuildContext context, {
    required AppLocalizations l10n,
    required ThemeData theme,
    required String title,
    required bool showBreadcrumb,
    required bool showPublicCta,
    required CoachToolQueryPrefill prefill,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showBreadcrumb) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _backToHub(context),
              style: TextButton.styleFrom(
                foregroundColor: StitchMobileColors.primary,
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.arrow_back, size: 16),
              label: Text(l10n.coachToolsBackToHub),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Text(
          title,
          style: theme.textTheme.headlineSmall?.copyWith(
            color: StitchMobileColors.onSurface,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _description(l10n),
          style: theme.textTheme.bodyLarge?.copyWith(
            color: StitchMobileColors.onSurfaceVariant,
            height: 1.45,
          ),
        ),
        if (showPublicCta) ...[
          const SizedBox(height: 16),
          const CoachToolPublicCtaBanner(),
        ],
        const SizedBox(height: 24),
        _body(prefill),
      ],
    );
  }

  Widget _brandEyebrow(AppLocalizations l10n, ThemeData theme) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: l10n.landingBrandPowerCoach,
            style: theme.textTheme.headlineMedium?.copyWith(
              color: StitchMobileColors.onSurface,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.6,
            ),
          ),
          TextSpan(
            text: ' ${l10n.landingBrandStudio}',
            style: theme.textTheme.headlineMedium?.copyWith(
              color: StitchM3Theme.accent,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final title = _title(l10n);
    final loggedIn = SupabaseBootstrap.currentUser != null;
    final prefill = _resolvePrefill(context);

    if (!loggedIn) {
      return Scaffold(
        backgroundColor: StitchMobileColors.surface,
        body: SafeArea(
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: MaterialLocalizations.of(context)
                            .backButtonTooltip,
                        onPressed: () => _backToHub(context),
                        icon: const Icon(Icons.arrow_back),
                        color: StitchMobileColors.onSurfaceVariant,
                      ),
                      const Spacer(),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
                sliver: SliverToBoxAdapter(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: _maxContentWidth),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _brandEyebrow(l10n, theme),
                          const SizedBox(height: 16),
                          _titleBlock(
                            context,
                            l10n: l10n,
                            theme: theme,
                            title: title,
                            showBreadcrumb: false,
                            showPublicCta: true,
                            prefill: prefill,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Overlay route (`parentNavigatorKey: appRootNavigatorKey`) — always use
    // secondary app bar with back chrome (same as SettingsChildShell). Do not
    // reuse slim in-shell StitchAppBar: there is no rail in this stack.
    return Scaffold(
      backgroundColor: hubPageBackground(context),
      appBar: StitchSecondaryAppBar(
        title: title,
        onBack: () => _backToHub(context),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: _maxContentWidth),
                child: _titleBlock(
                  context,
                  l10n: l10n,
                  theme: theme,
                  title: title,
                  showBreadcrumb: true,
                  showPublicCta: false,
                  prefill: prefill,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
