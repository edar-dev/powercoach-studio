import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/coach_mass_unit.dart';
import 'package:powercoach_studio/features/coach_tools/domain/meet_opener.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/meet_opener_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('meet opener shows rounded attempt plan for 200 kg @ 91%',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: MeetOpenerCalculatorBody(isAuthenticated: false),
          ),
        ),
      ),
    );

    expect(find.text('ESTIMATED ATTEMPT PLAN'), findsOneWidget);

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));

    await tester.enterText(fields.at(0), '200');
    await tester.pump();

    final plan = buildMeetOpenerPlan(
      maxKg: 200,
      bufferPercent: 91,
      risk: MeetOpenerRiskProfile.balanced,
    );
    expect(
      find.textContaining(
        formatCoachMassFromKg(plan.opener.loadKg, CoachMassUnit.kg),
      ),
      findsWidgets,
    );
    expect(
      find.textContaining(
        formatCoachMassFromKg(plan.second.loadKg, CoachMassUnit.kg),
      ),
      findsWidgets,
    );
    expect(
      find.textContaining(
        formatCoachMassFromKg(plan.third.loadKg, CoachMassUnit.kg),
      ),
      findsWidgets,
    );
    expect(find.textContaining('Low risk'), findsOneWidget);
    expect(find.textContaining('Medium risk'), findsOneWidget);
    expect(find.textContaining('Max attempt'), findsOneWidget);
  });

  testWidgets('meet opener shows validation for empty-invalid buffer',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: MeetOpenerCalculatorBody(isAuthenticated: false),
          ),
        ),
      ),
    );

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '200');
    await tester.enterText(fields.at(1), '80');
    await tester.pump();

    expect(
      find.textContaining('opener buffer between 85% and 97%'),
      findsOneWidget,
    );
  });

  testWidgets('meet opener hides maximal prefill when signed out',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: MeetOpenerCalculatorBody(isAuthenticated: false),
          ),
        ),
      ),
    );

    expect(find.text('From customer maximal'), findsNothing);
  });

  testWidgets('meet opener shows maximal prefill when authenticated',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: MeetOpenerCalculatorBody(isAuthenticated: true),
          ),
        ),
      ),
    );

    expect(find.text('From customer maximal'), findsOneWidget);
  });
}
