import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/exercise_library/presentation/widgets/exercise_library_page_header.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  testWidgets(
    'desktop header shows labeled Restore without opening overflow',
    (tester) async {
      var restored = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: StitchM3Theme.dark,
          locale: const Locale('it'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaQuery(
            data: const MediaQueryData(size: Size(1100, 800)),
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 1100,
                  child: ExerciseLibraryPageHeader(
                    onNewExercise: () {},
                    onRestoreDefaultCatalog: () => restored = true,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ripristina catalogo PowerCoach'), findsOneWidget);
      expect(find.text('Importa'), findsNothing);
      expect(find.text('Nuovo esercizio'), findsOneWidget);
      expect(find.byIcon(Icons.more_vert), findsNothing);

      await tester.tap(find.text('Ripristina catalogo PowerCoach'));
      await tester.pump();
      expect(restored, isTrue);
    },
  );

  testWidgets('empty-width header still exposes Restore label', (tester) async {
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
              onRestoreDefaultCatalog: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Restore PowerCoach catalog'), findsOneWidget);
    expect(find.text('New exercise'), findsOneWidget);
  });
}
