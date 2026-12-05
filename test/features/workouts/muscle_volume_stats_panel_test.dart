import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/exercise_library/data/custom_exercise_item.dart';
import 'package:powercoach_studio/features/exercise_library/domain/exercise_catalog_source.dart';
import 'package:powercoach_studio/features/workouts/data/workout_routine_model.dart';
import 'package:powercoach_studio/features/workouts/domain/muscle_volume_stats.dart';
import 'package:powercoach_studio/features/workouts/presentation/widgets/muscle_volume_stats_panel.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: StitchM3Theme.light,
    darkTheme: StitchM3Theme.dark,
    themeMode: ThemeMode.dark,
    locale: const Locale('it'),
    supportedLocales: const [Locale('it'), Locale('en')],
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: child,
      ),
    ),
  );
}

WorkoutRoutine _sampleRoutine() {
  return WorkoutRoutine.empty().copyWith(
    phases: [
      WorkoutRoutine.defaultPhase(
        weeks: const [
          Week(
            id: 'w1',
            name: 'Week 1',
            days: [
              Day(
                id: 'd1',
                name: 'Day 1',
                exercises: [
                  Exercise(
                    id: 'e1',
                    name: 'Back Squat',
                    sets: '3',
                    reps: '5',
                    rpe: '100kg',
                    customExerciseId: 'cex_squat',
                    setDetails: [
                      ExerciseSet(sets: '3', reps: '5', rpe: '100kg'),
                    ],
                  ),
                  Exercise(
                    id: 'e2',
                    name: 'Bench Press',
                    sets: '3',
                    reps: '8',
                    rpe: '60kg',
                    customExerciseId: 'cex_bench',
                    setDetails: [
                      ExerciseSet(sets: '3', reps: '8', rpe: '60kg'),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

Map<String, CustomExerciseItem> _sampleLibrary() {
  final now = DateTime(2024, 1, 1);
  return {
    'cex_squat': CustomExerciseItem(
      id: 'cex_squat',
      name: 'Back Squat',
      primaryMuscleGroup: 'legs',
      secondaryMuscleGroups: const ['core'],
      createdAt: now,
      updatedAt: now,
      catalogSource: ExerciseCatalogSource.manual,
    ),
    'cex_bench': CustomExerciseItem(
      id: 'cex_bench',
      name: 'Bench Press',
      primaryMuscleGroup: 'chest',
      secondaryMuscleGroups: const ['shoulders', 'arms'],
      createdAt: now,
      updatedAt: now,
      catalogSource: ExerciseCatalogSource.manual,
    ),
  };
}

void main() {
  testWidgets('MuscleVolumeStatsPanel shows KPIs, scopes, and muscle rows', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        MuscleVolumeStatsPanel(
          routine: _sampleRoutine(),
          libraryById: _sampleLibrary(),
          globalWeekIndex: 0,
          dayIndex: 0,
          phaseIndex: 0,
          initialScope: MuscleVolumeScope.day,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Volume per muscolo'), findsOneWidget);
    expect(find.text('Giorno'), findsOneWidget);
    expect(find.text('Settimana'), findsOneWidget);
    expect(find.text('Blocco'), findsOneWidget);
    expect(find.text('Scheda'), findsOneWidget);
    expect(find.text('Includi secondari'), findsOneWidget);
    expect(find.textContaining('kg'), findsWidgets);
    expect(find.text('Gambe'), findsWidgets);
    expect(find.text('Petto'), findsWidgets);

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(find.text('Solo primari'), findsOneWidget);
  });

  testWidgets('collapsible panel starts collapsed and expands on tap', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        MuscleVolumeStatsPanel(
          routine: _sampleRoutine(),
          libraryById: _sampleLibrary(),
          globalWeekIndex: 0,
          dayIndex: 0,
          collapsible: true,
          initiallyExpanded: false,
          compact: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Giorno'), findsNothing);
    await tester.tap(find.text('Volume per muscolo'));
    await tester.pumpAndSettle();
    expect(find.text('Giorno'), findsOneWidget);
  });

  testWidgets('empty day without current week explains what to do', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        MuscleVolumeStatsPanel(
          routine: WorkoutRoutine.empty(),
          libraryById: const {},
          initialScope: MuscleVolumeScope.day,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('settimana corrente'),
      findsWidgets,
    );
    expect(find.textContaining('Calcolo:'), findsOneWidget);
    expect(
      find.text('Nessun volume prescritto da mostrare per questo ambito.'),
      findsNothing,
    );
  });

  testWidgets('switching to Scheda shows plan scope hint', (tester) async {
    await tester.pumpWidget(
      _wrap(
        MuscleVolumeStatsPanel(
          routine: _sampleRoutine(),
          libraryById: _sampleLibrary(),
          globalWeekIndex: 0,
          dayIndex: 0,
          phaseIndex: 0,
          initialScope: MuscleVolumeScope.day,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Giorno 1'), findsOneWidget);
    await tester.tap(find.text('Scheda'));
    await tester.pumpAndSettle();
    expect(find.textContaining('tutta la routine'), findsOneWidget);
  });
}
