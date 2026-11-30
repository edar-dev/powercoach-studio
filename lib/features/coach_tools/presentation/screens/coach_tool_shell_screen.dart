import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/routing/app_navigation.dart';
import '../../../../core/routing/app_paths.dart';
import '../../../../core/theme/marketing_dark_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/coach_tool_id.dart';

/// Thin shell for an individual coach tool route.
///
/// Later PRs fill the body with calculator UI; this slice keeps the route
/// shareable and navigable from the hub.
class CoachToolShellScreen extends StatelessWidget {
  const CoachToolShellScreen({super.key, required this.toolId});

  final CoachToolId toolId;

  String _title(AppLocalizations l10n) {
    switch (toolId) {
      case CoachToolId.oneRm:
        return l10n.coachToolsOneRmTitle;
      case CoachToolId.load:
        return l10n.coachToolsLoadTitle;
      case CoachToolId.points:
        return l10n.coachToolsPointsTitle;
      case CoachToolId.warmup:
        return l10n.coachToolsWarmupTitle;
      case CoachToolId.barConvert:
        return l10n.coachToolsBarConvertTitle;
      case CoachToolId.plates:
        return l10n.coachToolsPlatesTitle;
    }
  }

  String _description(AppLocalizations l10n) {
    switch (toolId) {
      case CoachToolId.oneRm:
        return l10n.coachToolsOneRmDescription;
      case CoachToolId.load:
        return l10n.coachToolsLoadDescription;
      case CoachToolId.points:
        return l10n.coachToolsPointsDescription;
      case CoachToolId.warmup:
        return l10n.coachToolsWarmupDescription;
      case CoachToolId.barConvert:
        return l10n.coachToolsBarConvertDescription;
      case CoachToolId.plates:
        return l10n.coachToolsPlatesDescription;
    }
  }

  void _backToHub(BuildContext context) {
    HapticFeedback.mediumImpact();
    navigateTo(context, AppPaths.tools);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final title = _title(l10n);

    return Scaffold(
      backgroundColor: MarketingDarkColors.bg,
      appBar: AppBar(
        backgroundColor: MarketingDarkColors.bg,
        foregroundColor: MarketingDarkColors.slate300,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          onPressed: () => _backToHub(context),
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _description(l10n),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: MarketingDarkColors.textMuted,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 28),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: MarketingDarkColors.surfaceElevated
                          .withValues(alpha: 0.45),
                      borderRadius:
                          BorderRadius.circular(MarketingDarkColors.radius2xl),
                      border: Border.all(color: MarketingDarkColors.border),
                    ),
                    child: Text(
                      l10n.coachToolsShellPlaceholder,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: MarketingDarkColors.slate300,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
