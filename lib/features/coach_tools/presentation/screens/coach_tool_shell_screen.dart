import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/routing/app_navigation.dart';
import '../../../../core/routing/app_paths.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/coach_tool_id.dart';
import '../widgets/bar_convert_calculator_body.dart';
import '../widgets/body_composition_calculator_body.dart';
import '../widgets/load_calculator_body.dart';
import '../widgets/one_rm_calculator_body.dart';
import '../widgets/plates_calculator_body.dart';
import '../widgets/points_calculator_body.dart';
import '../widgets/points_target_calculator_body.dart';
import '../widgets/rest_timer_calculator_body.dart';
import '../widgets/rpe_table_calculator_body.dart';
import '../widgets/tempo_density_calculator_body.dart';
import '../widgets/warmup_calculator_body.dart';

/// Shell for an individual coach tool route (public + authenticated).
class CoachToolShellScreen extends StatelessWidget {
  const CoachToolShellScreen({super.key, required this.toolId});

  final CoachToolId toolId;

  String _title(AppLocalizations l10n) {
    switch (toolId) {
      case CoachToolId.oneRm:
        return l10n.coachToolsOneRmTitle;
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
      case CoachToolId.oneRm:
        return l10n.coachToolsOneRmDescription;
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

  Widget _body() {
    switch (toolId) {
      case CoachToolId.oneRm:
        return const OneRmCalculatorBody();
      case CoachToolId.load:
        return const LoadCalculatorBody();
      case CoachToolId.rpeTable:
        return const RpeTableCalculatorBody();
      case CoachToolId.points:
        return const PointsCalculatorBody();
      case CoachToolId.pointsTarget:
        return const PointsTargetCalculatorBody();
      case CoachToolId.warmup:
        return const WarmupCalculatorBody();
      case CoachToolId.plates:
        return const PlatesCalculatorBody();
      case CoachToolId.barConvert:
        return const BarConvertCalculatorBody();
      case CoachToolId.tempoDensity:
        return const TempoDensityCalculatorBody();
      case CoachToolId.bodyComposition:
        return const BodyCompositionCalculatorBody();
      case CoachToolId.restTimer:
        return const RestTimerCalculatorBody();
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
      backgroundColor: StitchMobileColors.surface,
      appBar: AppBar(
        backgroundColor: StitchMobileColors.surface,
        foregroundColor: StitchMobileColors.onSurfaceVariant,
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
            color: StitchMobileColors.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: toolId == CoachToolId.rpeTable ? 720 : 560,
            ),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
              children: [
                Text(
                  title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: StitchMobileColors.onSurface,
                    fontWeight: FontWeight.w800,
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
                const SizedBox(height: 24),
                _body(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
