import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/coach_mass_unit.dart';
import 'package:powercoach_studio/features/coach_tools/domain/coach_tool_query_prefill.dart';
import 'package:powercoach_studio/features/coach_tools/domain/rpe_percent_1rm.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/one_rm_calculator_body.dart';
import 'package:powercoach_studio/features/workouts/domain/maximal_load_math.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  testWidgets('one-rm query prefill seeds weight reps and rpe', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: OneRmCalculatorBody(
            isAuthenticated: false,
            queryPrefill: CoachToolQueryPrefill(
              weightKg: 100,
              reps: 5,
              rpe: 8,
            ),
          ),
        ),
      ),
    );

    final expected = roundToIncrement(
      estimateOneRm(weight: 100, reps: 5, rpe: 8),
      0.5,
    );
    expect(
      find.text('${formatMaximalDisplayKg(expected)} kg'),
      findsOneWidget,
    );
  });

  testWidgets('one-rm calculator shows rounded estimate for weight input',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: OneRmCalculatorBody(isAuthenticated: false),
        ),
      ),
    );

    expect(find.text('From customer maximal'), findsNothing);

    await tester.enterText(find.byType(TextField), '100');
    await tester.pump();

    // Defaults: 5 reps @ RPE 8 → e=7 → 100*(1+7/30) ≈ 123.333 → 123.5 kg
    final expected = roundToIncrement(
      estimateOneRm(weight: 100, reps: 5, rpe: 8),
      0.5,
    );
    expect(
      find.text('${formatMaximalDisplayKg(expected)} kg'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Continuous Epley+RIR model'),
      findsOneWidget,
    );
    expect(find.textContaining('not an RTS/Helms'), findsOneWidget);
  });

  testWidgets('one-rm unit toggle converts weight and keeps math in kg',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: OneRmCalculatorBody(isAuthenticated: false),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '100');
    await tester.pump();

    await tester.tap(
      find.byType(DropdownButtonFormField<CoachMassUnit>),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('lb').last);
    await tester.pumpAndSettle();

    final expectedKg = roundToIncrement(
      estimateOneRm(weight: 100, reps: 5, rpe: 8),
      0.5,
    );
    final expectedLb = formatCoachMassFromKg(expectedKg, CoachMassUnit.lb);
    expect(find.text('$expectedLb lb'), findsOneWidget);
  });
}
