import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/exercise_library/presentation/widgets/exercise_library_page_header.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  testWidgets('desktop header shows labeled Import without opening overflow', (
    tester,
  ) async {
    var imported = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('it'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 960,
              child: ExerciseLibraryPageHeader(
                onNewExercise: () {},
                onImport: () => imported = true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Importa'), findsOneWidget);
    expect(find.text('Nuovo esercizio'), findsOneWidget);
    expect(find.byIcon(Icons.more_vert), findsNothing);

    await tester.tap(find.text('Importa'));
    await tester.pump();
    expect(imported, isTrue);
  });

  testWidgets('empty-width header still exposes Import label', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: ExerciseLibraryPageHeader(
              onNewExercise: () {},
              onImport: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Import'), findsOneWidget);
    expect(find.text('New exercise'), findsOneWidget);
  });
}
