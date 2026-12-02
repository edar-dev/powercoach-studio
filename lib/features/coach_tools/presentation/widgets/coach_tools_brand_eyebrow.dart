import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';

/// Public coach-tools brand row (PowerCoach + accent Studio).
class CoachToolsBrandEyebrow extends StatelessWidget {
  const CoachToolsBrandEyebrow({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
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
}
