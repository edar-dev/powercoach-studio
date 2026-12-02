import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/attempt_planner.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/attempt_planner_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  testWidgets('attempt planner projects SBD day total and gap', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: AttemptPlannerCalculatorBody(),
          ),
        ),
      ),
    );

    expect(find.text('PROJECTED DAY TOTAL'), findsOneWidget);
    expect(find.text('Squat'), findsWidgets);
    expect(find.text('Bench'), findsWidgets);
    expect(find.text('Deadlift'), findsWidgets);

    // Goal field is the only TextField in the mode card before lift cards;
    // lift cards add opener/2nd/3rd each → 1 goal + 9 attempt fields.
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(10));

    // Goal
    await tester.enterText(fields.at(0), '560');
    // Squat 180 / 190 / 200
    await tester.enterText(fields.at(1), '180');
    await tester.enterText(fields.at(2), '190');
    await tester.enterText(fields.at(3), '200');
    // Bench 120 / 127.5 / 135
    await tester.enterText(fields.at(4), '120');
    await tester.enterText(fields.at(5), '127.5');
    await tester.enterText(fields.at(6), '135');
    // Deadlift 200 / 210 / 220
    await tester.enterText(fields.at(7), '200');
    await tester.enterText(fields.at(8), '210');
    await tester.enterText(fields.at(9), '220');
    await tester.pump();

    final result = buildAttemptPlannerResult(
      mode: AttemptPlannerMode.sbd,
      squat: const AttemptLiftInputs(
        openerKg: 180,
        secondKg: 190,
        thirdKg: 200,
      ),
      bench: const AttemptLiftInputs(
        openerKg: 120,
        secondKg: 127.5,
        thirdKg: 135,
      ),
      deadlift: const AttemptLiftInputs(
        openerKg: 200,
        secondKg: 210,
        thirdKg: 220,
      ),
      goalTotalKg: 560,
    );
    expect(result.dayTotalKg, 555);
    expect(find.textContaining('555'), findsWidgets);
    expect(find.textContaining('Gap vs goal'), findsOneWidget);
  });

  testWidgets('attempt planner flags descending sequence', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: AttemptPlannerCalculatorBody(),
          ),
        ),
      ),
    );

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), '200');
    await tester.enterText(fields.at(2), '190');
    await tester.pump();

    expect(
      find.textContaining('non-decreasing'),
      findsOneWidget,
    );
  });
}
