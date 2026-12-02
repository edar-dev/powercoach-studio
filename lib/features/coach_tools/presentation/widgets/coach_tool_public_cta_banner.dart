import 'package:flutter/material.dart';

import '../../../../core/auth/supabase_bootstrap.dart';
import '../../../../core/routing/app_navigation.dart';
import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';

/// Soft signup banner for the public `/tools` surface.
///
/// Hidden when authenticated (or when [isAuthenticated] override is true).
class CoachToolPublicCtaBanner extends StatelessWidget {
  const CoachToolPublicCtaBanner({
    super.key,
    this.isAuthenticated,
  });

  /// Optional auth override for tests (`null` → [SupabaseBootstrap.currentUser]).
  final bool? isAuthenticated;

  bool get _loggedIn =>
      isAuthenticated ?? SupabaseBootstrap.currentUser != null;

  @override
  Widget build(BuildContext context) {
    if (_loggedIn) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: StitchMobileColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(StitchMobileColors.radiusXl),
        border: Border.all(
          color: StitchM3Theme.accent.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.coachToolsPublicCtaTitle,
            style: theme.textTheme.titleMedium?.copyWith(
              color: StitchMobileColors.onSurface,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l10n.coachToolsPublicCtaBody,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: StitchMobileColors.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: () => navigateTo(context, '/login'),
              child: Text(l10n.coachToolsPublicCtaAction),
            ),
          ),
        ],
      ),
    );
  }
}
