import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/export/export_artifact.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/exercise_library/data/custom_exercise_item.dart';
import 'package:powercoach_studio/features/exercise_library/data/custom_exercise_repository.dart';
import 'package:powercoach_studio/features/exercise_library/presentation/exercise_library_export_handler.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

class _FakeExerciseRepo extends CustomExerciseRepository {
  _FakeExerciseRepo(this.roots);

  final List<CustomExerciseItem> roots;

  @override
  Future<List<CustomExerciseItem>> getTree({
    bool? mobility,
    String? catalogSource,
  }) async {
    return roots
        .where((e) => mobility == null || e.isMobility == mobility)
        .toList();
  }
}

CustomExerciseItem _item({
  required String id,
  required String name,
  bool isMobility = false,
  String? parentId,
  String? primaryMuscleGroup,
  List<String> secondaryMuscleGroups = const [],
  List<CustomExerciseItem> children = const [],
}) {
  final now = DateTime(2026, 3, 4);
  return CustomExerciseItem(
    id: id,
    name: name,
    parentId: parentId,
    isMobility: isMobility,
    primaryMuscleGroup: primaryMuscleGroup,
    secondaryMuscleGroups: secondaryMuscleGroups,
    createdAt: now,
    updatedAt: now,
    children: children,
  );
}

void main() {
  group('buildExerciseLibraryExportArtifact', () {
    test('encodes flattened JSON with muscles and tab-scoped filename', () {
      final roots = [
        _item(
          id: 'squat',
          name: 'Squat',
          primaryMuscleGroup: 'legs',
          secondaryMuscleGroups: const ['core'],
          children: [
            _item(
              id: 'squat-lb',
              name: 'Squat low bar',
              parentId: 'squat',
              primaryMuscleGroup: 'legs',
            ),
          ],
        ),
      ];

      final artifact = buildExerciseLibraryExportArtifact(
        roots: roots,
        isMobility: false,
        now: DateTime(2026, 3, 4),
      );

      expect(artifact.mimeType, 'application/json');
      expect(artifact.filename, 'custom-exercises-standard-2026-03-04.json');

      final decoded = jsonDecode(utf8.decode(artifact.bytes)) as List<dynamic>;
      expect(decoded, hasLength(2));
      expect(decoded.first['id'], 'squat');
      expect(decoded.first['primaryMuscleGroup'], 'legs');
      expect(decoded.first['secondaryMuscleGroups'], ['core']);
      expect(decoded.last['id'], 'squat-lb');
      expect(decoded.last['parentId'], 'squat');
    });

    test('uses mobility slug in filename for mobility tab', () {
      final artifact = buildExerciseLibraryExportArtifact(
        roots: [_item(id: 'hip', name: 'Hip opener', isMobility: true)],
        isMobility: true,
        now: DateTime(2026, 3, 4),
      );
      expect(artifact.filename, 'custom-exercises-mobility-2026-03-04.json');
    });
  });

  group('ExerciseLibraryExportHandler', () {
    testWidgets('downloads artifact for current tab and shows success',
        (tester) async {
      ExportArtifact? downloaded;
      final repo = _FakeExerciseRepo([
        _item(id: 'bench', name: 'Bench', primaryMuscleGroup: 'chest'),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          theme: StitchM3Theme.dark,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: TextButton(
                  onPressed: () {
                    ExerciseLibraryExportHandler(
                      context: context,
                      exerciseRepo: repo,
                      download: (artifact) async {
                        downloaded = artifact;
                      },
                    ).export(isMobility: false);
                  },
                  child: const Text('export'),
                ),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('export'));
      await tester.pumpAndSettle();

      expect(downloaded, isNotNull);
      expect(downloaded!.filename, contains('custom-exercises-standard-'));
      expect(find.text('Export ready.'), findsOneWidget);
    });

    testWidgets('shows empty message when tab has no exercises', (tester) async {
      final repo = _FakeExerciseRepo(const []);
      var downloadCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: StitchM3Theme.dark,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: TextButton(
                  onPressed: () {
                    ExerciseLibraryExportHandler(
                      context: context,
                      exerciseRepo: repo,
                      download: (_) async {
                        downloadCalled = true;
                      },
                    ).export(isMobility: true);
                  },
                  child: const Text('export'),
                ),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('export'));
      await tester.pumpAndSettle();

      expect(downloadCalled, isFalse);
      expect(
        find.text('Nothing to export in this tab. Add exercises first.'),
        findsOneWidget,
      );
    });
  });
}
