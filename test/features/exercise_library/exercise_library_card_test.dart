import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/exercise_library/data/custom_exercise_item.dart';
import 'package:powercoach_studio/features/exercise_library/presentation/widgets/exercise_library_card.dart';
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
    description: description ?? 'A solid compound lift.',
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
  testWidgets('ExerciseLibraryCard shows title, details and add actions', (
    tester,
  ) async {
    var details = false;
    var added = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SizedBox(
            width: 320,
            height: 280,
            child: ExerciseLibraryCard(
              item: _leaf(id: '1', name: 'Bench Press'),
              isPinned: false,
              onDetails: () => details = true,
              onAdd: () => added = true,
              onDelete: () {},
              onTogglePin: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bench Press'), findsOneWidget);
    expect(find.text('A solid compound lift.'), findsOneWidget);
    expect(find.byIcon(Icons.fitness_center), findsOneWidget);

    await tester.tap(find.text('Details'));
    await tester.pump();
    expect(details, isTrue);

    await tester.tap(find.textContaining('Add'));
    await tester.pump();
    expect(added, isTrue);
  });

  testWidgets('parent card shows variant CTA and expands children in place', (
    tester,
  ) async {
    CustomExerciseItem? openedChild;

    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 360,
              child: ExerciseLibraryCard(
                item: _folder(
                  id: 'squat',
                  name: 'Squat',
                  children: [
                    _leaf(id: 'low', name: 'Low bar'),
                    _leaf(id: 'high', name: 'High bar'),
                  ],
                ),
                isPinned: false,
                onDetails: () {},
                onAdd: () {},
                onDelete: () {},
                onTogglePin: () {},
                onChildDetails: (child) => openedChild = child,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Squat'), findsOneWidget);
    expect(find.text('2 variants'), findsOneWidget);
    expect(find.byIcon(Icons.folder_outlined), findsNothing);
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    expect(find.text('Low bar'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('exercise-card-variants-squat')));
    await tester.pumpAndSettle();

    expect(find.text('Low bar'), findsOneWidget);
    expect(find.text('High bar'), findsOneWidget);
    expect(find.byIcon(Icons.expand_more), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('exercise-card-child-low')));
    await tester.pump();
    expect(openedChild?.id, 'low');
  });

  testWidgets('parent card primary CTA is Add variant', (tester) async {
    var added = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 360,
              child: ExerciseLibraryCard(
                item: _folder(
                  id: 'squat',
                  name: 'Squat',
                  children: [_leaf(id: 'low', name: 'Low bar')],
                ),
                isPinned: false,
                onDetails: () {},
                onAdd: () => added = true,
                onDelete: () {},
                onTogglePin: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add variant'), findsWidgets);
    await tester.tap(find.text('Add variant').last);
    await tester.pump();
    expect(added, isTrue);
  });

  testWidgets('card shows primary and secondary muscle chips when set', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SizedBox(
            width: 320,
            height: 280,
            child: ExerciseLibraryCard(
              item: _leaf(
                id: '1',
                name: 'Bench Press',
                primaryMuscleGroup: 'chest',
                secondaryMuscleGroups: const ['shoulders', 'arms'],
              ),
              isPinned: false,
              onDetails: () {},
              onAdd: () {},
              onDelete: () {},
              onTogglePin: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('muscle-chip-primary-chest')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('muscle-chip-secondary-shoulders')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('muscle-chip-secondary-arms')), findsOneWidget);
    expect(find.text('Chest'), findsOneWidget);
    expect(find.text('Shoulders'), findsOneWidget);
    expect(find.text('Arms'), findsOneWidget);
  });

  testWidgets('card omits muscle chips when primary is unset', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SizedBox(
            width: 320,
            height: 280,
            child: ExerciseLibraryCard(
              item: _leaf(id: '1', name: 'Custom Move'),
              isPinned: false,
              onDetails: () {},
              onAdd: () {},
              onDelete: () {},
              onTogglePin: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('muscle-chip-primary-chest')), findsNothing);
    expect(find.text('Chest'), findsNothing);
    expect(find.text('Not set'), findsNothing);
  });
}
