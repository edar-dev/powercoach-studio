import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/exercise_library/data/custom_exercise_item.dart';
import 'package:powercoach_studio/features/exercise_library/domain/exercise_library_muscle_filter.dart';
import 'package:powercoach_studio/features/exercise_library/presentation/widgets/exercise_library_bulk_tag_sheet.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

CustomExerciseItem _item({
  required String id,
  required String name,
  bool isMobility = false,
}) {
  final now = DateTime(2026, 1, 1);
  return CustomExerciseItem(
    id: id,
    name: name,
    isMobility: isMobility,
    createdAt: now,
    updatedAt: now,
  );
}

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: StitchM3Theme.light,
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SingleChildScrollView(child: child),
    ),
  );
}

void main() {
  testWidgets('lists untagged customs and applies selected primary', (
    tester,
  ) async {
    ExerciseBulkTagSelections? applied;
    await tester.pumpWidget(
      _wrap(
        ExerciseLibraryBulkTagSheet(
          items: [
            _item(id: '1', name: 'Bench press custom'),
            _item(id: '2', name: 'Mystery move'),
          ],
          onConfirmSuggestion: ({
            required String exerciseName,
            required ExerciseLibraryMuscleGroup suggested,
          }) async =>
              true,
          onApply: (selections) async {
            applied = selections;
          },
          onCancel: () {},
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Bench press custom'), findsOneWidget);
    expect(find.text('Mystery move'), findsOneWidget);
    expect(find.text('Suggest'), findsWidgets);

    // Open first row dropdown and pick Chest.
    final dropdowns =
        find.byType(DropdownButtonFormField<ExerciseLibraryMuscleGroup?>);
    expect(dropdowns, findsNWidgets(2));
    await tester.tap(dropdowns.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chest').last);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Save 1 tags'));
    await tester.pumpAndSettle();

    expect(applied, isNotNull);
    expect(applied!.length, 1);
    expect(applied!['1'], ExerciseLibraryMuscleGroup.chest);
  });

  testWidgets('shows snackbar when apply pressed with no selections', (
    tester,
  ) async {
    var applied = false;
    await tester.pumpWidget(
      _wrap(
        ExerciseLibraryBulkTagSheet(
          items: [_item(id: '1', name: 'Mystery move')],
          onConfirmSuggestion: ({
            required String exerciseName,
            required ExerciseLibraryMuscleGroup suggested,
          }) async =>
              false,
          onApply: (_) async {
            applied = true;
          },
          onCancel: () {},
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.widgetWithText(FilledButton, 'Save tags'));
    await tester.pump();

    expect(applied, isFalse);
    expect(find.text('Select at least one primary muscle.'), findsOneWidget);
  });
}
