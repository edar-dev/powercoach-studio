import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/coach_mass_unit.dart';
import 'package:powercoach_studio/features/coach_tools/domain/warmup_ladder.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/warmup_calculator_body.dart';
import 'package:powercoach_studio/features/workouts/domain/maximal_load_math.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  testWidgets('warmup calculator shows ladder rows for a top set',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: WarmupCalculatorBody(isAuthenticated: false),
          ),
        ),
      ),
    );

    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('WARM-UP SETS'), findsOneWidget);
    expect(find.text('From customer maximal'), findsNothing);

    await tester.enterText(find.byType(TextField), '140');
    await tester.pump();

    final sets = buildWarmupLadder(targetKg: 140);
    expect(sets, hasLength(5));

    for (final set in sets) {
      final pct = set.percentOfTarget;
      final pctText = (pct - pct.roundToDouble()).abs() < 1e-9
          ? pct.round().toString()
          : pct.toStringAsFixed(1);
      final line =
          '$pctText% · ${formatMaximalDisplayKg(set.loadKg)} kg × ${set.reps}';
      expect(find.text(line), findsOneWidget);
    }

    expect(
      find.textContaining('40 / 55 / 70 / 80 / 90%'),
      findsOneWidget,
    );
  });

  testWidgets('warmup calculator shows dedicated empty-ladder message',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: WarmupCalculatorBody(isAuthenticated: false),
          ),
        ),
      ),
    );

    // Set count → 3
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3').last);
    await tester.pumpAndSettle();

    // Start % → 55
    await tester.tap(find.byType(DropdownButtonFormField<double>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('55%').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '2.5');
    await tester.pump();

    expect(buildWarmupLadder(targetKg: 2.5, setCount: 3, startPercent: 55),
        isEmpty);
    expect(
      find.textContaining('Target is too low for this warm-up scheme'),
      findsOneWidget,
    );
    expect(
      find.textContaining('leave room below the target'),
      findsNothing,
    );
  });

  testWidgets('warmup unit toggle converts the target field', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: WarmupCalculatorBody(isAuthenticated: false),
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '100');
    await tester.pump();

    await tester.tap(find.byType(DropdownButtonFormField<CoachMassUnit>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('lb').last);
    await tester.pumpAndSettle();

    expect(find.text('220.5'), findsOneWidget);
  });
}
