import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/coach_tool_query_prefill.dart';
import 'package:powercoach_studio/features/coach_tools/domain/one_rm_formulas.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/one_rm_formulas_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows three formulas, average, and share for 100×5',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: OneRmFormulasCalculatorBody(isAuthenticated: false),
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '100');
    await tester.pump();

    final result = calculateOneRmFormulas(weightKg: 100, reps: 5);
    expect(find.text('EPLEY'), findsOneWidget);
    expect(find.text('BRZYCKI'), findsOneWidget);
    expect(find.text('LOMBARDI'), findsOneWidget);
    expect(find.text('Base'), findsOneWidget);
    expect(find.text('Conservative'), findsOneWidget);
    expect(find.text('Non-linear'), findsOneWidget);
    expect(
      find.text('${formatOneRmFormulaNumber(result.epley)} kg'),
      findsOneWidget,
    );
    expect(
      find.text('${formatOneRmFormulaNumber(result.brzycki)} kg'),
      findsOneWidget,
    );
    expect(
      find.text('${formatOneRmFormulaNumber(result.lombardi)} kg'),
      findsOneWidget,
    );
    expect(
      find.text('${formatOneRmFormulaNumber(result.average)} kg'),
      findsOneWidget,
    );
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Save to client maximal'), findsNothing);
    expect(
      find.textContaining('Epley = w'),
      findsOneWidget,
    );
  });

  testWidgets('query prefill seeds weight and reps', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: OneRmFormulasCalculatorBody(
              isAuthenticated: false,
              queryPrefill: CoachToolQueryPrefill(
                weightKg: 100,
                reps: 5,
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      find.byWidgetPredicate(
        (w) => w is TextField && (w.controller?.text ?? '') == '100',
      ),
      findsOneWidget,
    );
    final result = calculateOneRmFormulas(weightKg: 100, reps: 5);
    expect(
      find.text('${formatOneRmFormulaNumber(result.average)} kg'),
      findsOneWidget,
    );
  });
}
