import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/exercise_library/domain/exercise_library_muscle_filter.dart';
import 'package:powercoach_studio/features/exercise_library/presentation/widgets/exercise_muscle_filter_chips.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  testWidgets('renders Italian muscle filter labels', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('it'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ExerciseMuscleFilterChips(
            selected: ExerciseLibraryMuscleGroup.all,
            onSelected: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tutti'), findsOneWidget);
    expect(find.text('Petto'), findsOneWidget);
    expect(find.text('Schiena'), findsOneWidget);
    expect(find.text('Gambe'), findsOneWidget);
    expect(find.text('Spalle'), findsOneWidget);
    expect(find.text('Braccia'), findsOneWidget);
    expect(find.text('Core'), findsOneWidget);
  });

  testWidgets('reports selection when a chip is tapped', (tester) async {
    ExerciseLibraryMuscleGroup selected = ExerciseLibraryMuscleGroup.all;

    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return ExerciseMuscleFilterChips(
                selected: selected,
                onSelected: (group) => setState(() => selected = group),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('muscle-filter-chip-chest')));
    await tester.pumpAndSettle();

    expect(selected, ExerciseLibraryMuscleGroup.chest);
    final chip = tester.widget<FilterChip>(
      find.descendant(
        of: find.byKey(const ValueKey('muscle-filter-chip-chest')),
        matching: find.byType(FilterChip),
      ),
    );
    expect(chip.selected, isTrue);
  });
}
