import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/exercise_library/data/custom_exercise_item.dart';
import 'package:powercoach_studio/features/exercise_library/domain/exercise_library_muscle_filter.dart';
import 'package:powercoach_studio/features/exercise_library/domain/exercise_library_tree_helpers.dart';
import 'package:powercoach_studio/features/exercise_library/presentation/widgets/exercise_library_tab_view.dart';
import 'package:powercoach_studio/features/exercise_library/presentation/widgets/exercise_library_toolbar.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

CustomExerciseItem _item(String id, String name) {
  final now = DateTime(2026, 1, 1);
  return CustomExerciseItem(
    id: id,
    name: name,
    createdAt: now,
    updatedAt: now,
  );
}

Widget _harness({
  required List<CustomExerciseItem> roots,
  required Set<String> pinnedIds,
  required List<String> recentIds,
  String searchQuery = '',
}) {
  return MaterialApp(
    theme: StitchM3Theme.dark,
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: ExerciseLibraryTabView(
        isMobility: false,
        loading: false,
        error: null,
        allItemsEmpty: false,
        onRefresh: () async {},
        onRestoreDefaultCatalog: () {},
        buildList: () => roots,
        searchQuery: searchQuery,
        muscleFilter: ExerciseLibraryMuscleGroup.all,
        sortMode: ExerciseLibrarySortMode.alphabetical,
        viewMode: ExerciseLibraryViewMode.list,
        onEdit: (_) {},
        onDelete: (_) {},
        onAddVariant: (_) {},
        onTogglePin: (_) {},
        isPinned: (item) => pinnedIds.contains(item.id),
        pinnedIds: pinnedIds,
        recentIds: recentIds,
      ),
    ),
  );
}

void main() {
  testWidgets('shows recents and pinned chips on browse hub', (tester) async {
    final roots = [
      _item('sq', 'Squat'),
      _item('bp', 'Bench Press'),
      _item('dl', 'Deadlift'),
    ];

    await tester.pumpWidget(
      _harness(
        roots: roots,
        pinnedIds: {'sq'},
        recentIds: const ['bp', 'dl'],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Recent & pinned'), findsOneWidget);
    // Labels also appear in list tiles; scope to shortcut chips.
    expect(find.widgetWithText(ActionChip, 'Squat'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Bench Press'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Deadlift'), findsOneWidget);
    expect(find.byIcon(Icons.push_pin), findsWidgets);
  });

  testWidgets('hides recents and pinned section while searching', (tester) async {
    final roots = [_item('sq', 'Squat')];

    await tester.pumpWidget(
      _harness(
        roots: roots,
        pinnedIds: {'sq'},
        recentIds: const ['sq'],
        searchQuery: 'squat',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Recent & pinned'), findsNothing);
  });
}
