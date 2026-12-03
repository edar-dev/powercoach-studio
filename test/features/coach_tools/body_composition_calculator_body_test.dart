import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/body_composition.dart';
import 'package:powercoach_studio/features/coach_tools/domain/coach_mass_unit.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/body_composition_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('body composition calculator shows BMI, FFMI, and band',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(child: BodyCompositionCalculatorBody()),
        ),
      ),
    );

    expect(find.text('BMI'), findsOneWidget);
    expect(find.text('FFMI'), findsOneWidget);
    expect(find.text('TANNER–MACDOUGALL-STYLE BAND'), findsOneWidget);
    expect(find.textContaining('Not medical advice'), findsOneWidget);

    // Switch method to measured BF% (default is Deurenberg).
    // Mass-unit dropdown is first; method dropdown is BodyFatEstimationMethod.
    await tester.tap(find.byType(DropdownButtonFormField<BodyFatEstimationMethod>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Measured BF%').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), '175');
    await tester.enterText(find.byType(TextField).at(1), '80');
    await tester.enterText(find.byType(TextField).at(2), '15');
    await tester.pump();

    final result = calculateBodyComposition(
      heightCm: 175,
      bodyweightKg: 80,
      division: StrengthDivision.male,
      bodyFatPercent: 15,
    );

    expect(
      find.text(formatBodyCompositionNumber(result.bmi)),
      findsOneWidget,
    );
    expect(
      find.text(
        '${formatBodyCompositionNumber(result.ffmi)} · norm ${formatBodyCompositionNumber(result.normalizedFfmi)}',
      ),
      findsOneWidget,
    );
    expect(find.text('Athletic lean (estimate)'), findsOneWidget);
    expect(find.textContaining('Not medical advice'), findsOneWidget);
  });

  testWidgets('body composition unit toggle keeps BMI math in kg',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(child: BodyCompositionCalculatorBody()),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField).at(0), '175');
    await tester.enterText(find.byType(TextField).at(1), '80');
    await tester.pump();

    final expectedBmi = calculateBodyCompositionBmiOnly(
      heightCm: 175,
      bodyweightKg: 80,
      division: StrengthDivision.male,
    ).bmi;

    expect(
      find.text(formatBodyCompositionNumber(expectedBmi)),
      findsOneWidget,
    );

    await tester.tap(find.byType(DropdownButtonFormField<CoachMassUnit>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('lb').last);
    await tester.pumpAndSettle();

    // 80 kg → ~176.4 lb display; BMI must stay identical (kg-canonical).
    expect(
      find.text(formatBodyCompositionNumber(expectedBmi)),
      findsOneWidget,
    );
  });
}
