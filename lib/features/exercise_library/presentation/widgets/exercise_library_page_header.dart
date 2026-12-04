import 'package:flutter/material.dart';

import '../../../../core/theme/marketing_dark_colors.dart';
import '../../../../l10n/app_localizations.dart';

/// Slim-hub page header for the Exercise Library (H1 + subtitle + actions).
///
/// Owns the single Libreria H1 on wide layouts — [StitchAppBar] omits its title
/// so the heading is not duplicated. Exposes a labeled Import CTA beside New
/// so catalog import is not buried in the overflow menu on desktop.
class ExerciseLibraryPageHeader extends StatelessWidget {
  const ExerciseLibraryPageHeader({
    super.key,
    required this.onNewExercise,
    required this.onImport,
  });

  final VoidCallback? onNewExercise;
  final VoidCallback? onImport;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked = constraints.maxWidth < 640;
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
        final importButton = OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: MarketingDarkColors.text,
            side: const BorderSide(color: MarketingDarkColors.borderMuted),
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 10,
            ),
          ),
          onPressed: onImport,
          icon: const Icon(Icons.upload_file_outlined, size: 16),
          label: Text(l10n.exerciseLibraryImport),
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
          children: [importButton, newButton],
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
            actions,
          ],
        );
      },
    );
  }
}
