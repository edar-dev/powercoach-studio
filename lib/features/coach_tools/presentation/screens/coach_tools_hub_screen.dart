import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_navigation.dart';
import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/coach_tool_id.dart';
import '../widgets/coach_tool_list_tile.dart';

/// Public (and authenticated) hub listing the coach calculators.
class CoachToolsHubScreen extends StatelessWidget {
  const CoachToolsHubScreen({super.key});

  void _leaveHub(BuildContext context) {
    HapticFeedback.mediumImpact();
    if (context.canPop()) {
      navigateBack(context, fallback: '/');
      return;
    }
    navigateTo(context, '/');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    final tools = <({CoachToolId id, IconData icon, String title, String body})>[
      (
        id: CoachToolId.oneRm,
        icon: Icons.fitness_center_outlined,
        title: l10n.coachToolsOneRmTitle,
        body: l10n.coachToolsOneRmDescription,
      ),
      (
        id: CoachToolId.load,
        icon: Icons.monitor_weight_outlined,
        title: l10n.coachToolsLoadTitle,
        body: l10n.coachToolsLoadDescription,
      ),
      (
        id: CoachToolId.rpeTable,
        icon: Icons.grid_on_outlined,
        title: l10n.coachToolsRpeTableTitle,
        body: l10n.coachToolsRpeTableDescription,
      ),
      (
        id: CoachToolId.points,
        icon: Icons.emoji_events_outlined,
        title: l10n.coachToolsPointsTitle,
        body: l10n.coachToolsPointsDescription,
      ),
      (
        id: CoachToolId.pointsTarget,
        icon: Icons.track_changes_outlined,
        title: l10n.coachToolsPointsTargetTitle,
        body: l10n.coachToolsPointsTargetDescription,
      ),
      (
        id: CoachToolId.warmup,
        icon: Icons.local_fire_department_outlined,
        title: l10n.coachToolsWarmupTitle,
        body: l10n.coachToolsWarmupDescription,
      ),
      (
        id: CoachToolId.barConvert,
        icon: Icons.swap_horiz_outlined,
        title: l10n.coachToolsBarConvertTitle,
        body: l10n.coachToolsBarConvertDescription,
      ),
      (
        id: CoachToolId.plates,
        icon: Icons.donut_large_outlined,
        title: l10n.coachToolsPlatesTitle,
        body: l10n.coachToolsPlatesDescription,
      ),
      (
        id: CoachToolId.tempoDensity,
        icon: Icons.speed_outlined,
        title: l10n.coachToolsTempoDensityTitle,
        body: l10n.coachToolsTempoDensityDescription,
      ),
      (
        id: CoachToolId.bodyComposition,
        icon: Icons.accessibility_new_outlined,
        title: l10n.coachToolsBodyCompTitle,
        body: l10n.coachToolsBodyCompDescription,
      ),
      (
        id: CoachToolId.restTimer,
        icon: Icons.timer_outlined,
        title: l10n.coachToolsRestTimerTitle,
        body: l10n.coachToolsRestTimerDescription,
      ),
    ];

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
                      tooltip:
                          MaterialLocalizations.of(context).backButtonTooltip,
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
                        const SizedBox(height: 24),
                        for (var i = 0; i < tools.length; i++) ...[
                          if (i > 0) const SizedBox(height: 8),
                          CoachToolListTile(
                            icon: tools[i].icon,
                            title: tools[i].title,
                            description: tools[i].body,
                            onTap: () => navigateTo(context, tools[i].id.path),
                          ),
                        ],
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
