import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/points_compare.dart';
import 'package:powercoach_studio/features/coach_tools/domain/strength_points.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/points_compare_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('points compare shows single-athlete formula rows',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: PointsCompareCalculatorBody(),
          ),
        ),
      ),
    );

    expect(find.text('POINTS COMPARE'), findsOneWidget);

    final fields = find.byType(TextField);
    // Mass unit is a dropdown; athlete A/B each have BW + total.
    expect(fields, findsNWidgets(4));

    await tester.enterText(fields.at(0), '100');
    await tester.enterText(fields.at(1), '700');
    await tester.pump();

    final result = compareStrengthPoints(
      athleteA: const PointsCompareAthlete(
        bodyweightKg: 100,
        totalKg: 700,
        division: StrengthDivision.male,
      ),
    );
    expect(
      find.textContaining(result.rows.first.pointsA.toStringAsFixed(2)),
      findsWidgets,
    );
    expect(find.textContaining('IPF GL'), findsWidgets);
    expect(find.textContaining('Wilks (classic)'), findsWidgets);
    expect(find.textContaining('Wilks 2020'), findsWidgets);
    final wilks2020 = result.rows.firstWhere(
      (r) => r.formula == StrengthPointsFormula.wilks2020,
    );
    expect(
      find.textContaining(wilks2020.pointsA.toStringAsFixed(2)),
      findsWidgets,
    );
  });

  testWidgets('points compare shows delta when athlete B is filled',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: PointsCompareCalculatorBody(),
          ),
        ),
      ),
    );

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '90');
    await tester.enterText(fields.at(1), '650');
    await tester.enterText(fields.at(2), '90');
    await tester.enterText(fields.at(3), '600');
    await tester.pump();

    expect(find.textContaining('vs'), findsWidgets);
    expect(find.textContaining('Δ'), findsWidgets);
  });
}
