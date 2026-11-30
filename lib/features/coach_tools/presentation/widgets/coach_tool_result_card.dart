import 'package:flutter/material.dart';

import '../../../../core/theme/marketing_dark_colors.dart';

/// Dominant result block for a coach calculator.
class CoachToolResultCard extends StatelessWidget {
  const CoachToolResultCard({
    super.key,
    required this.label,
    required this.valueText,
    this.subtitle,
    this.hint,
    this.errorText,
  });

  final String label;
  final String? valueText;
  final String? subtitle;
  final String? hint;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasError = errorText != null && errorText!.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: MarketingDarkColors.surfaceElevated.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(MarketingDarkColors.radius2xl),
        border: Border.all(
          color: hasError
              ? const Color(0xFFEF4444).withValues(alpha: 0.55)
              : MarketingDarkColors.brandMid.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: MarketingDarkColors.brandSoft,
            ),
          ),
          const SizedBox(height: 10),
          if (hasError)
            Text(
              errorText!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: const Color(0xFFFCA5A5),
                height: 1.4,
              ),
            )
          else if (valueText != null) ...[
            Text(
              valueText!,
              style: theme.textTheme.displaySmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.8,
                height: 1.05,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 8),
              Text(
                subtitle!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: MarketingDarkColors.slate300,
                ),
              ),
            ],
          ] else
            Text(
              '—',
              style: theme.textTheme.displaySmall?.copyWith(
                color: MarketingDarkColors.slate500,
                fontWeight: FontWeight.w700,
              ),
            ),
          if (hint != null && !hasError) ...[
            const SizedBox(height: 14),
            Text(
              hint!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: MarketingDarkColors.textDim,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
