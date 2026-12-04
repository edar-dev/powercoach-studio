import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/export/export_artifact.dart';
import '../../../core/export/export_share.dart';
import '../../../core/remote/cloud_save_error_message.dart';
import '../../../core/ui/widgets/app_snackbar.dart';
import '../../../l10n/app_localizations.dart';
import '../data/custom_exercise_item.dart';
import '../data/custom_exercise_repository.dart';
import '../domain/exercise_library_tree_helpers.dart';

/// Builds a downloadable JSON artifact for the current library tab.
@visibleForTesting
ExportArtifact buildExerciseLibraryExportArtifact({
  required List<CustomExerciseItem> roots,
  required bool isMobility,
  DateTime? now,
}) {
  final data = flattenExerciseTree(roots)
      .map(
        (e) => <String, dynamic>{
          'id': e.id,
          'name': e.name,
          'description': e.description,
          'parentId': e.parentId,
          'sortOrder': e.sortOrder,
          'isMobility': e.isMobility,
          'primaryMuscleGroup': e.primaryMuscleGroup,
          'secondaryMuscleGroups': e.secondaryMuscleGroups,
        },
      )
      .toList();
  final json = const JsonEncoder.withIndent('  ').convert(data);
  final day = (now ?? DateTime.now()).toIso8601String().split('T').first;
  final name =
      'custom-exercises-${isMobility ? 'mobility' : 'standard'}-$day.json';
  return ExportArtifact(
    bytes: Uint8List.fromList(utf8.encode(json)),
    filename: name,
    mimeType: 'application/json',
  );
}

/// Export orchestration for the exercise library screen.
///
/// Uses [downloadExportArtifact]: browser download / Downloads folder on
/// desktop & web; system share sheet with a real `.json` file on mobile.
class ExerciseLibraryExportHandler {
  ExerciseLibraryExportHandler({
    required this.context,
    required this.exerciseRepo,
    Future<void> Function(ExportArtifact artifact)? download,
  }) : _download = download ?? downloadExportArtifact;

  final BuildContext context;
  final CustomExerciseRepository exerciseRepo;
  final Future<void> Function(ExportArtifact artifact) _download;

  Future<void> export({required bool isMobility}) async {
    try {
      final roots = await exerciseRepo.getTree(mobility: isMobility);
      if (!context.mounted) return;
      final l10n = AppLocalizations.of(context);
      if (flattenExerciseTree(roots).isEmpty) {
        showAppSnackBar(
          context,
          content: Text(l10n.exerciseLibraryExportEmpty),
        );
        return;
      }
      final artifact = buildExerciseLibraryExportArtifact(
        roots: roots,
        isMobility: isMobility,
      );
      await _download(artifact);
      if (!context.mounted) return;
      showAppSnackBar(
        context,
        content: Text(l10n.exerciseLibraryExportSuccess),
      );
    } catch (e) {
      if (!context.mounted) return;
      final l10n = AppLocalizations.of(context);
      final msg = tryCloudSaveErrorMessage(e, l10n) ?? e.toString();
      showAppSnackBar(context, content: Text(msg));
    }
  }
}
