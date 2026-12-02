import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/coach_mass_unit.dart';
import 'package:powercoach_studio/features/coach_tools/domain/strength_points.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/points_target_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  testWidgets('points-target default mode shows required total for inputs',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(child: PointsTargetCalculatorBody()),
        ),
      ),
    );

    final fields = find.byType(TextField);
    // Bodyweight + target points in default "required total" mode.
    expect(fields, findsNWidgets(2));

    await tester.enterText(fields.at(0), '100');
    await tester.enterText(fields.at(1), '88.4303');
    await tester.pump();

    final required = requiredTotalForTargetPoints(
      bodyweightKg: 100,
      targetPoints: 88.4303,
      division: StrengthDivision.male,
      formula: StrengthPointsFormula.ipfGl,
    );

    expect(find.text('REQUIRED TOTAL'), findsOneWidget);
    expect(
      find.text('${formatCoachMassFromKg(required, CoachMassUnit.kg)} kg'),
      findsOneWidget,
    );
  });

  testWidgets('points-target bodyweight mode solves BW from total + points',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(child: PointsTargetCalculatorBody()),
        ),
      ),
    );

    // Open "Solve for" dropdown and pick bodyweight mode.
    await tester.tap(find.text('Required total (from BW + points)'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.text('Ideal bodyweight (from total + points)').last,
    );
    await tester.pumpAndSettle();

    // Formula: switch to DOTS for a rounder known pair.
    await tester.tap(find.text('IPF GL points'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DOTS').last);
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));

    const bw = 100.0;
    const total = 700.0;
    final target = calculateDotsPoints(
      bodyweightKg: bw,
      totalKg: total,
      division: StrengthDivision.male,
    );

    await tester.enterText(fields.at(0), total.toStringAsFixed(0));
    await tester.enterText(fields.at(1), target.toStringAsFixed(4));
    await tester.pump();

    expect(find.text('IDEAL BODYWEIGHT'), findsOneWidget);
    expect(
      find.text('${formatCoachMassFromKg(bw, CoachMassUnit.kg)} kg'),
      findsOneWidget,
    );
  });
}
