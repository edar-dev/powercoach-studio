import 'package:flutter/material.dart';

import '../../../../core/theme/marketing_dark_colors.dart';
import '../../../../l10n/app_localizations.dart';

/// Slim-hub page header for the Exercise Library (H1 + subtitle + actions).
///
/// Owns the single Libreria H1 on wide layouts — [StitchAppBar] omits its title
/// so the heading is not duplicated. Exposes a one-tap restore CTA beside New
/// so the default PowerCoach catalog is not buried in the overflow import sheet.
class ExerciseLibraryPageHeader extends StatelessWidget {
  const ExerciseLibraryPageHeader({
    super.key,
    required this.onNewExercise,
    required this.onRestoreDefaultCatalog,
  });

  final VoidCallback? onNewExercise;
  final VoidCallback? onRestoreDefaultCatalog;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        // Longer restore label needs more room than Import before stacking.
        final stacked = constraints.maxWidth < 900;
        final titleBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.exerciseLibraryTitle,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: MarketingDarkColors.text,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.exerciseLibrarySubtitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: MarketingDarkColors.slate400,
              ),
            ),
          ],
        );
        final restoreButton = OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: MarketingDarkColors.text,
            side: const BorderSide(color: MarketingDarkColors.borderMuted),
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 10,
            ),
          ),
          onPressed: onRestoreDefaultCatalog,
          icon: const Icon(Icons.restart_alt, size: 16),
          label: Text(l10n.exerciseLibraryRestorePowercoachCatalog),
        );
        final newButton = FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: MarketingDarkColors.brand,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 10,
            ),
          ),
          onPressed: onNewExercise,
          icon: const Icon(Icons.add, size: 16),
          label: Text(l10n.exerciseLibraryNewExercise),
        );
        final actions = Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [restoreButton, newButton],
        );
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              titleBlock,
              const SizedBox(height: 16),
              Align(alignment: Alignment.centerLeft, child: actions),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: titleBlock),
            const SizedBox(width: 16),
            Flexible(
              child: Align(
                alignment: Alignment.centerRight,
                child: actions,
              ),
            ),
          ],
        );
      },
    );
  }
}
