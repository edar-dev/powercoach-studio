import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/exercise_library/presentation/widgets/exercise_library_import_source_sheet.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  testWidgets('import sheet keeps default catalog and custom JSON options', (
    tester,
  ) async {
    var defaultTapped = false;
    var customTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('it'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ExerciseLibraryImportSourceSheet(
            onImportDefault: () => defaultTapped = true,
            onImportCustomFile: () => customTapped = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Importa catalogo predefinito'), findsOneWidget);
    expect(find.text('Importa JSON personalizzato'), findsOneWidget);

    await tester.tap(find.text('Importa JSON personalizzato'));
    await tester.pump();
    expect(customTapped, isTrue);
    expect(defaultTapped, isFalse);

    await tester.tap(find.text('Importa catalogo predefinito'));
    await tester.pump();
    expect(defaultTapped, isTrue);
  });
}
