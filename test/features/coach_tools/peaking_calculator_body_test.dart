import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/peaking.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/peaking_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('peaking shows week lines for training max', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: PeakingCalculatorBody(isAuthenticated: false),
          ),
        ),
      ),
    );

    expect(find.text('From customer maximal'), findsNothing);
    expect(find.text('PEAKING PLAN'), findsOneWidget);

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));

    await tester.enterText(fields.at(0), '200');
    await tester.pump();

    final plan = buildPeakingPlan(weeksToMeet: 4, trainingMaxKg: 200);
    expect(find.textContaining('Intensification'), findsOneWidget);
    expect(find.textContaining('Deload'), findsOneWidget);
    expect(find.textContaining('Taper'), findsWidgets);
    expect(find.textContaining('Meet week'), findsWidgets);
    expect(find.textContaining('Vol 95%'), findsOneWidget);

    final topLoad = peakingLoadKg(
      trainingMaxKg: 200,
      percentOfTm: plan.weeks.first.topSetPercentOfTm,
    );
    // formatCoachMassFromKg drops trailing .0 for whole kilograms.
    expect(find.textContaining('${topLoad.round()}'), findsWidgets);
  });
}
