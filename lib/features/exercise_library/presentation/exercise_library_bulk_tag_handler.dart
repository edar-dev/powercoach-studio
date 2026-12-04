import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../core/remote/cloud_save_error_message.dart';
import '../../../core/ui/widgets/app_sheet.dart';
import '../../../core/ui/widgets/app_snackbar.dart';
import '../data/custom_exercise_repository.dart';
import '../domain/exercise_catalog_source.dart';
import '../domain/exercise_library_muscle_filter.dart';
import 'widgets/exercise_library_bulk_tag_sheet.dart';
import 'widgets/exercise_muscle_chips_row.dart';

/// UI orchestration for bulk-tagging untagged manual customs.
class ExerciseLibraryBulkTagHandler {
  ExerciseLibraryBulkTagHandler({
    required this.context,
    required this.exerciseRepo,
    required this.onReload,
  });

  final BuildContext context;
  final CustomExerciseRepository exerciseRepo;
  final VoidCallback onReload;

  Future<void> showTagUntagged() async {
    final l10n = AppLocalizations.of(context);
    try {
      final flat = await exerciseRepo.listFlat(
        catalogSource: ExerciseCatalogSource.manual,
      );
      if (!context.mounted) return;

      final untagged = filterUntaggedManualExercises(flat);
      if (untagged.isEmpty) {
        showAppSnackBar(
          context,
          content: Text(l10n.exerciseLibraryTagUntaggedEmpty),
        );
        return;
      }

      await showAppBottomSheet<void>(
        context: context,
        title: l10n.exerciseLibraryTagUntaggedTitle,
        fullScreen: true,
        scrollBody: true,
        bodyBuilder: (sheetContext) => ExerciseLibraryBulkTagSheet(
          items: untagged,
          onConfirmSuggestion: ({
            required String exerciseName,
            required ExerciseLibraryMuscleGroup suggested,
          }) {
            final muscleLabel =
                localizedExerciseMuscleLabel(l10n, suggested);
            return showAppConfirmDialog(
              context: sheetContext,
              title: l10n.exerciseLibraryTagUntaggedSuggest,
              message: l10n.exerciseLibraryTagUntaggedSuggestConfirm(
                muscleLabel,
                exerciseName,
              ),
              confirmLabel: l10n.exerciseLibrarySave,
              cancelLabel: l10n.exerciseLibraryCancel,
            );
          },
          onApply: (selections) async {
            var updated = 0;
            Object? firstError;
            for (final entry in selections.entries) {
              final item = untagged.firstWhere((e) => e.id == entry.key);
              try {
                await exerciseRepo.update(item.id, {
                  'primaryMuscleGroup': entry.value.name,
                  'expectedRowVersion': item.rowVersion,
                });
                updated++;
              } catch (e) {
                firstError ??= e;
              }
            }

            if (!sheetContext.mounted) return;
            Navigator.of(sheetContext).pop();
            onReload();

            if (!context.mounted) return;
            if (firstError != null && updated == 0) {
              final msg =
                  tryCloudSaveErrorMessage(firstError, l10n) ??
                  firstError.toString();
              showAppSnackBar(context, content: Text(msg));
              return;
            }
            final success =
                l10n.exerciseLibraryTagUntaggedSuccessCount(updated);
            if (firstError != null) {
              final failMsg =
                  tryCloudSaveErrorMessage(firstError, l10n) ??
                  firstError.toString();
              showAppSnackBar(
                context,
                content: Text('$success $failMsg'),
              );
              return;
            }
            showAppSnackBar(
              context,
              content: Text(success),
            );
          },
          onCancel: () => Navigator.of(sheetContext).pop(),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      final msg = tryCloudSaveErrorMessage(e, l10n) ?? e.toString();
      showAppSnackBar(context, content: Text(msg));
    }
  }
}
