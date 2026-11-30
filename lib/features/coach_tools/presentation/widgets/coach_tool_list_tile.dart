import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/marketing_dark_colors.dart';

/// Tappable row for one calculator on the public tools hub.
class CoachToolListTile extends StatelessWidget {
  const CoachToolListTile({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: MarketingDarkColors.surfaceElevated.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(MarketingDarkColors.radius2xl),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(MarketingDarkColors.radius2xl),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MarketingDarkColors.radius2xl),
            border: Border.all(
              color: MarketingDarkColors.border.withValues(alpha: 0.9),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: MarketingDarkColors.brand.withValues(alpha: 0.18),
                    borderRadius:
                        BorderRadius.circular(MarketingDarkColors.radiusXl),
                    border: Border.all(
                      color:
                          MarketingDarkColors.brandMid.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Icon(
                    icon,
                    color: MarketingDarkColors.brandLight,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: MarketingDarkColors.textMuted,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right,
                  color: MarketingDarkColors.slate300.withValues(alpha: 0.7),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
