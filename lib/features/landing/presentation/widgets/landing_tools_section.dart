import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/routing/app_navigation.dart';
import '../../../../l10n/app_localizations.dart';
import '../landing_colors.dart';

/// Marketing section promoting the public coach tools hub (`/tools`).
class LandingToolsSection extends StatelessWidget {
  const LandingToolsSection({
    super.key,
    required this.l10n,
    this.onOpenTools,
  });

  final AppLocalizations l10n;
  final VoidCallback? onOpenTools;

  void _openTools(BuildContext context) {
    HapticFeedback.mediumImpact();
    if (onOpenTools != null) {
      onOpenTools!();
      return;
    }
    navigateToTools(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 56),
      decoration: BoxDecoration(
        color: LandingColors.bg,
        border: Border(
          top: BorderSide(color: LandingColors.border.withValues(alpha: 0.8)),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(LandingColors.radius3xl),
              border: Border.all(
                color: LandingColors.brandMid.withValues(alpha: 0.28),
              ),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF10192E), Color(0xFF0A0F1D)],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E3A8A).withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: const Color(0xFF1D4ED8).withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    l10n.landingToolsBadge.toUpperCase(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: LandingColors.brandSoft,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'monospace',
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.landingToolsTitle,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Text(
                    l10n.landingToolsBody,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: LandingColors.slate300,
                      height: 1.5,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => _openTools(context),
                  style: FilledButton.styleFrom(
                    backgroundColor: LandingColors.brand,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(LandingColors.radiusXl),
                    ),
                  ),
                  child: Text(l10n.landingToolsCta),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
