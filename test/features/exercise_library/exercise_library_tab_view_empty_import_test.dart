import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/exercise_library/domain/exercise_library_muscle_filter.dart';
import 'package:powercoach_studio/features/exercise_library/domain/exercise_library_tree_helpers.dart';
import 'package:powercoach_studio/features/exercise_library/presentation/widgets/exercise_library_tab_view.dart';
import 'package:powercoach_studio/features/exercise_library/presentation/widgets/exercise_library_toolbar.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  testWidgets(
    'empty library shows one-tap Restore PowerCoach catalog CTA',
    (tester) async {
      var restored = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: StitchM3Theme.dark,
          locale: const Locale('it'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ExerciseLibraryTabView(
              isMobility: false,
              loading: false,
              error: null,
              allItemsEmpty: true,
              onRefresh: () async {},
              onRestoreDefaultCatalog: () => restored = true,
              buildList: () => const [],
              searchQuery: '',
              muscleFilter: ExerciseLibraryMuscleGroup.all,
              sortMode: ExerciseLibrarySortMode.alphabetical,
              viewMode: ExerciseLibraryViewMode.grid,
              onEdit: (_) {},
              onDelete: (_) {},
              onAddVariant: (_) {},
              onTogglePin: (_) {},
              isPinned: (_) => false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ripristina catalogo PowerCoach'), findsOneWidget);
      expect(find.text('Importa'), findsNothing);
      await tester.tap(find.text('Ripristina catalogo PowerCoach'));
      await tester.pump();
      expect(restored, isTrue);
    },
  );
}
