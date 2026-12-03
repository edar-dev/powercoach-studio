import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/auth/supabase_bootstrap.dart';
import '../../../../core/routing/app_navigation.dart';
import '../../../../core/routing/hub_chrome.dart';
import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../core/ui/widgets/stitch_app_bar.dart';
import '../../../../core/ui/widgets/stitch_secondary_app_bar.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/coach_tool_id.dart';
import '../widgets/coach_tool_list_tile.dart';
import '../widgets/coach_tool_public_cta_banner.dart';

/// Public (and authenticated) hub listing the coach calculators.
class CoachToolsHubScreen extends StatefulWidget {
  const CoachToolsHubScreen({super.key});

  @override
  State<CoachToolsHubScreen> createState() => _CoachToolsHubScreenState();
}

class _CoachToolsHubScreenState extends State<CoachToolsHubScreen> {
  String _query = '';

  void _leaveHub(BuildContext context) {
    HapticFeedback.mediumImpact();
    navigateBack(context, fallback: '/');
  }

  List<({CoachToolId id, IconData icon, String title, String body})> _tools(
    AppLocalizations l10n,
  ) {
    return [
      (
        id: CoachToolId.meetOpener,
        icon: Icons.flag_outlined,
        title: l10n.coachToolsMeetOpenerShortTitle,
        body: l10n.coachToolsMeetOpenerDescription,
      ),
      (
        id: CoachToolId.attemptPlanner,
        icon: Icons.checklist_outlined,
        title: l10n.coachToolsAttemptPlannerShortTitle,
        body: l10n.coachToolsAttemptPlannerDescription,
      ),
      (
        id: CoachToolId.meetTotal,
        icon: Icons.insights_outlined,
        title: l10n.coachToolsMeetTotalShortTitle,
        body: l10n.coachToolsMeetTotalDescription,
      ),
      (
        id: CoachToolId.pointsCompare,
        icon: Icons.compare_arrows_outlined,
        title: l10n.coachToolsPointsCompareShortTitle,
        body: l10n.coachToolsPointsCompareDescription,
      ),
      (
        id: CoachToolId.strengthStandards,
        icon: Icons.stacked_bar_chart_outlined,
        title: l10n.coachToolsStrengthStandardsShortTitle,
        body: l10n.coachToolsStrengthStandardsDescription,
      ),
      (
        id: CoachToolId.peaking,
        icon: Icons.trending_down_outlined,
        title: l10n.coachToolsPeakingShortTitle,
        body: l10n.coachToolsPeakingDescription,
      ),
      (
        id: CoachToolId.weightCut,
        icon: Icons.water_drop_outlined,
        title: l10n.coachToolsWeightCutShortTitle,
        body: l10n.coachToolsWeightCutDescription,
      ),
      (
        id: CoachToolId.meetSetup,
        icon: Icons.settings_suggest_outlined,
        title: l10n.coachToolsMeetSetupShortTitle,
        body: l10n.coachToolsMeetSetupDescription,
      ),
      (
        id: CoachToolId.equippedRaw,
        icon: Icons.swap_vert,
        title: l10n.coachToolsEquippedRawShortTitle,
        body: l10n.coachToolsEquippedRawDescription,
      ),
      (
        id: CoachToolId.meetTimer,
        icon: Icons.hourglass_top_outlined,
        title: l10n.coachToolsMeetTimerShortTitle,
        body: l10n.coachToolsMeetTimerDescription,
      ),
      (
        id: CoachToolId.progression,
        icon: Icons.trending_up_outlined,
        title: l10n.coachToolsProgressionShortTitle,
        body: l10n.coachToolsProgressionDescription,
      ),
      (
        id: CoachToolId.weeklyVolume,
        icon: Icons.bar_chart_outlined,
        title: l10n.coachToolsWeeklyVolumeShortTitle,
        body: l10n.coachToolsWeeklyVolumeDescription,
      ),
      (
        id: CoachToolId.oneRm,
        icon: Icons.fitness_center_outlined,
        title: l10n.coachToolsOneRmShortTitle,
        body: l10n.coachToolsOneRmDescription,
      ),
      (
        id: CoachToolId.oneRmFormulas,
        icon: Icons.functions,
        title: l10n.coachToolsOneRmFormulasShortTitle,
        body: l10n.coachToolsOneRmFormulasDescription,
      ),
      (
        id: CoachToolId.load,
        icon: Icons.monitor_weight_outlined,
        title: l10n.coachToolsLoadShortTitle,
        body: l10n.coachToolsLoadDescription,
      ),
      (
        id: CoachToolId.rpeTable,
        icon: Icons.grid_on_outlined,
        title: l10n.coachToolsRpeTableShortTitle,
        body: l10n.coachToolsRpeTableDescription,
      ),
      (
        id: CoachToolId.points,
        icon: Icons.emoji_events_outlined,
        title: l10n.coachToolsPointsShortTitle,
        body: l10n.coachToolsPointsDescription,
      ),
      (
        id: CoachToolId.pointsTarget,
        icon: Icons.track_changes_outlined,
        title: l10n.coachToolsPointsTargetShortTitle,
        body: l10n.coachToolsPointsTargetDescription,
      ),
      (
        id: CoachToolId.warmup,
        icon: Icons.local_fire_department_outlined,
        title: l10n.coachToolsWarmupShortTitle,
        body: l10n.coachToolsWarmupDescription,
      ),
      (
        id: CoachToolId.barConvert,
        icon: Icons.swap_horiz_outlined,
        title: l10n.coachToolsBarConvertShortTitle,
        body: l10n.coachToolsBarConvertDescription,
      ),
      (
        id: CoachToolId.plates,
        icon: Icons.donut_large_outlined,
        title: l10n.coachToolsPlatesShortTitle,
        body: l10n.coachToolsPlatesDescription,
      ),
      (
        id: CoachToolId.tempoDensity,
        icon: Icons.speed_outlined,
        title: l10n.coachToolsTempoDensityShortTitle,
        body: l10n.coachToolsTempoDensityDescription,
      ),
      (
        id: CoachToolId.bodyComposition,
        icon: Icons.accessibility_new_outlined,
        title: l10n.coachToolsBodyCompShortTitle,
        body: l10n.coachToolsBodyCompDescription,
      ),
      (
        id: CoachToolId.restTimer,
        icon: Icons.timer_outlined,
        title: l10n.coachToolsRestTimerShortTitle,
        body: l10n.coachToolsRestTimerDescription,
      ),
    ];
  }

  List<({CoachToolId id, IconData icon, String title, String body})> _filtered(
    List<({CoachToolId id, IconData icon, String title, String body})> tools,
  ) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return tools;
    return tools
        .where(
          (t) =>
              t.title.toLowerCase().contains(q) ||
              t.body.toLowerCase().contains(q),
        )
        .toList();
  }

  Widget _searchField(AppLocalizations l10n, ThemeData theme) {
    return TextField(
      onChanged: (value) => setState(() => _query = value),
      textInputAction: TextInputAction.search,
      style: theme.textTheme.bodyLarge?.copyWith(
        color: StitchMobileColors.onSurface,
      ),
      decoration: InputDecoration(
        hintText: l10n.coachToolsHubSearchHint,
        prefixIcon: const Icon(
          Icons.search,
          color: StitchMobileColors.onSurfaceVariant,
        ),
        filled: true,
        fillColor: StitchMobileColors.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(StitchMobileColors.radiusXl),
          borderSide: BorderSide(
            color: StitchMobileColors.surfaceContainerHighest
                .withValues(alpha: 0.85),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(StitchMobileColors.radiusXl),
          borderSide: BorderSide(
            color: StitchMobileColors.surfaceContainerHighest
                .withValues(alpha: 0.85),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(StitchMobileColors.radiusXl),
          borderSide: const BorderSide(color: StitchM3Theme.accent),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
    );
  }

  String _categoryLabel(AppLocalizations l10n, CoachToolCategory category) {
    switch (category) {
      case CoachToolCategory.powerlifting:
        return l10n.coachToolsHubCategoryPowerlifting;
      case CoachToolCategory.programming:
        return l10n.coachToolsHubCategoryProgramming;
      case CoachToolCategory.strength:
        return l10n.coachToolsHubCategoryStrength;
      case CoachToolCategory.loads:
        return l10n.coachToolsHubCategoryLoads;
      case CoachToolCategory.timer:
        return l10n.coachToolsHubCategoryTimer;
      case CoachToolCategory.body:
        return l10n.coachToolsHubCategoryBody;
    }
  }

  Widget _categorizedToolList(
    BuildContext context,
    AppLocalizations l10n,
    List<({CoachToolId id, IconData icon, String title, String body})> tools,
  ) {
    final theme = Theme.of(context);
    final sections = <CoachToolCategory, List<({CoachToolId id, IconData icon, String title, String body})>>{};
    for (final category in CoachToolCategory.values) {
      final inCategory = tools.where((t) => t.id.category == category).toList();
      if (inCategory.isNotEmpty) {
        sections[category] = inCategory;
      }
    }

    final entries = sections.entries.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var s = 0; s < entries.length; s++) ...[
          if (s > 0) const SizedBox(height: 20),
          Text(
            _categoryLabel(l10n, entries[s].key).toUpperCase(),
            style: theme.textTheme.labelLarge?.copyWith(
              color: StitchMobileColors.primary,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < entries[s].value.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            CoachToolListTile(
              icon: entries[s].value[i].icon,
              title: entries[s].value[i].title,
              description: entries[s].value[i].body,
              onTap: () => navigateTo(context, entries[s].value[i].id.path),
            ),
          ],
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final loggedIn = SupabaseBootstrap.currentUser != null;
    final tools = _filtered(_tools(l10n));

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
                        onPressed: () => _leaveHub(context),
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
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: l10n.landingBrandPowerCoach,
                                  style:
                                      theme.textTheme.headlineMedium?.copyWith(
                                    color: StitchMobileColors.onSurface,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.6,
                                  ),
                                ),
                                TextSpan(
                                  text: ' ${l10n.landingBrandStudio}',
                                  style:
                                      theme.textTheme.headlineMedium?.copyWith(
                                    color: StitchM3Theme.accent,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            l10n.coachToolsHubTitle,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: StitchMobileColors.onSurface,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            l10n.coachToolsHubSupport,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: StitchMobileColors.onSurfaceVariant,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 16),
                          const CoachToolPublicCtaBanner(),
                          const SizedBox(height: 20),
                          _searchField(l10n, theme),
                          const SizedBox(height: 16),
                          _categorizedToolList(context, l10n, tools),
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

    final slimHub = primaryShellUsesRail(context);
    return Scaffold(
      backgroundColor: hubPageBackground(context),
      appBar: slimHub
          ? StitchAppBar(
              title: l10n.coachToolsHubTitle,
              showLogo: false,
              showTitle: false,
            )
          : StitchSecondaryAppBar(title: l10n.coachToolsHubTitle),
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          l10n.coachToolsHubTitle,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: StitchMobileColors.onSurface,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l10n.coachToolsHubSupport,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: StitchMobileColors.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 20),
                        _searchField(l10n, theme),
                        const SizedBox(height: 16),
                        _categorizedToolList(context, l10n, tools),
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
}
