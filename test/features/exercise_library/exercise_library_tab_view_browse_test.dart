import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/exercise_library/data/custom_exercise_item.dart';
import 'package:powercoach_studio/features/exercise_library/domain/exercise_library_muscle_filter.dart';
import 'package:powercoach_studio/features/exercise_library/domain/exercise_library_tree_helpers.dart';
import 'package:powercoach_studio/features/exercise_library/presentation/widgets/exercise_library_tab_view.dart';
import 'package:powercoach_studio/features/exercise_library/presentation/widgets/exercise_library_toolbar.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

CustomExerciseItem _root(int index) {
  final now = DateTime(2026, 1, 1);
  return CustomExerciseItem(
    id: 'ex-$index',
    name: 'Exercise ${index.toString().padLeft(2, '0')}',
    createdAt: now,
    updatedAt: now,
  );
}

List<CustomExerciseItem> _roots(int count) =>
    List.generate(count, _root);

Widget _harness({
  required List<CustomExerciseItem> items,
  required ExerciseLibraryViewMode viewMode,
  String searchQuery = '',
  Size size = const Size(400, 720),
}) {
  return MaterialApp(
    theme: StitchM3Theme.dark,
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: MediaQuery(
      data: MediaQueryData(size: size),
      child: Scaffold(
        body: ExerciseLibraryTabView(
          isMobility: false,
          loading: false,
          error: null,
          allItemsEmpty: false,
          onRefresh: () async {},
          onRestoreDefaultCatalog: () {},
          buildList: () => items,
          searchQuery: searchQuery,
          muscleFilter: ExerciseLibraryMuscleGroup.all,
          sortMode: ExerciseLibrarySortMode.alphabetical,
          viewMode: viewMode,
          onEdit: (_) {},
          onDelete: (_) {},
          onAddVariant: (_) {},
          onTogglePin: (_) {},
          isPinned: (_) => false,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('list browse shows first batch then loads more on scroll', (
    tester,
  ) async {
    final items = _roots(kExerciseLibraryPageSize + 6);

    await tester.pumpWidget(
      _harness(items: items, viewMode: ExerciseLibraryViewMode.list),
    );
    await tester.pumpAndSettle();

    expect(find.text('Exercise 00'), findsOneWidget);
    // ListView.builder only builds on-screen children; batch boundary is
    // expressed via the footer and the first item of the next batch.
    expect(
      find.text(
        'Exercise ${kExerciseLibraryPageSize.toString().padLeft(2, '0')}',
      ),
      findsNothing,
    );

    await tester.scrollUntilVisible(
      find.text(
        'Exercise ${kExerciseLibraryPageSize.toString().padLeft(2, '0')}',
      ),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Exercise ${kExerciseLibraryPageSize.toString().padLeft(2, '0')}',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Showing 1–${items.length} of ${items.length} exercises'),
      findsOneWidget,
    );
  });

  testWidgets('filter change resets visible window to first batch', (
    tester,
  ) async {
    final items = _roots(kExerciseLibraryPageSize + 4);

    await tester.pumpWidget(
      _harness(items: items, viewMode: ExerciseLibraryViewMode.list),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Showing 1–${items.length} of ${items.length} exercises'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Showing 1–${items.length} of ${items.length} exercises'),
      findsOneWidget,
    );

    await tester.pumpWidget(
      _harness(
        items: items,
        viewMode: ExerciseLibraryViewMode.list,
        searchQuery: 'Exercise 00',
      ),
    );
    await tester.pumpAndSettle();

    // Narrow filter resets the visible window to the first batch of matches.
    expect(find.text('Exercise 00'), findsOneWidget);
    expect(find.text('Exercise 01'), findsNothing);
    expect(find.text('Showing 1–1 of 1 exercises'), findsOneWidget);
  });

  testWidgets('grid browse status footer has no prev/next chrome', (
    tester,
  ) async {
    final items = _roots(8);

    await tester.pumpWidget(
      _harness(
        items: items,
        viewMode: ExerciseLibraryViewMode.grid,
        size: const Size(900, 900),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Showing 1–8 of 8 exercises'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_left), findsNothing);
    expect(find.byIcon(Icons.chevron_right), findsNothing);
  });
}
