import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/exercise_library/data/custom_exercise_item.dart';
import 'package:powercoach_studio/features/exercise_library/presentation/widgets/exercise_library_list_tile.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

CustomExerciseItem _leaf({
  required String id,
  required String name,
  String? description,
  String? primaryMuscleGroup,
  List<String> secondaryMuscleGroups = const [],
}) {
  final now = DateTime(2026, 1, 1);
  return CustomExerciseItem(
    id: id,
    name: name,
    description: description,
    primaryMuscleGroup: primaryMuscleGroup,
    secondaryMuscleGroups: secondaryMuscleGroups,
    createdAt: now,
    updatedAt: now,
  );
}

CustomExerciseItem _folder({
  required String id,
  required String name,
  required List<CustomExerciseItem> children,
}) {
  final now = DateTime(2026, 1, 1);
  return CustomExerciseItem(
    id: id,
    name: name,
    createdAt: now,
    updatedAt: now,
    children: children,
  );
}

void main() {
  testWidgets('ExerciseLibraryListTile shows exercise name and menu', (
    tester,
  ) async {
    var edited = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ExerciseLibraryListTile(
            item: _leaf(id: '1', name: 'Back Squat'),
            isPinned: (_) => false,
            onEdit: (_) => edited = true,
            onDelete: (_) {},
            onAddVariant: (_) {},
            onTogglePin: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Back Squat'), findsOneWidget);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pump();
    expect(edited, isTrue);
  });

  testWidgets('parent tile shows chevron, variant count, and expands children', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ExerciseLibraryListTile(
            item: _folder(
              id: 'squat',
              name: 'Squat',
              children: [
                _leaf(id: 'low', name: 'Low bar'),
                _leaf(id: 'high', name: 'High bar'),
              ],
            ),
            isPinned: (_) => false,
            onEdit: (_) {},
            onDelete: (_) {},
            onAddVariant: (_) {},
            onTogglePin: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Squat'), findsOneWidget);
    expect(find.text('2 variants'), findsOneWidget);
    expect(find.byIcon(Icons.folder_outlined), findsNothing);
    expect(find.byIcon(Icons.account_tree_outlined), findsOneWidget);
    // Leading expand control remains visible alongside the menu.
    expect(find.byType(ExpansionTile), findsOneWidget);
    expect(find.text('Low bar'), findsNothing);

    await tester.tap(find.text('Squat'));
    await tester.pumpAndSettle();

    expect(find.text('Low bar'), findsOneWidget);
    expect(find.text('High bar'), findsOneWidget);
  });

  testWidgets('list tile shows muscle chips when primary is set', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ExerciseLibraryListTile(
            item: _leaf(
              id: '1',
              name: 'Back Squat',
              description: 'Compounds',
              primaryMuscleGroup: 'legs',
              secondaryMuscleGroups: const ['core'],
            ),
            isPinned: (_) => false,
            onEdit: (_) {},
            onDelete: (_) {},
            onAddVariant: (_) {},
            onTogglePin: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Compounds'), findsOneWidget);
    expect(find.byKey(const ValueKey('muscle-chip-primary-legs')), findsOneWidget);
    expect(find.byKey(const ValueKey('muscle-chip-secondary-core')), findsOneWidget);
    expect(find.text('Legs'), findsOneWidget);
    expect(find.text('Core'), findsOneWidget);
  });

  testWidgets('list tile omits muscle chips when unset', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ExerciseLibraryListTile(
            item: _leaf(id: '1', name: 'Mystery Move'),
            isPinned: (_) => false,
            onEdit: (_) {},
            onDelete: (_) {},
            onAddVariant: (_) {},
            onTogglePin: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('muscle-chip-primary-legs')), findsNothing);
    expect(find.text('Not set'), findsNothing);
  });
}
