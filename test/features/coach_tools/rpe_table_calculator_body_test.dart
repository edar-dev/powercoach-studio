import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/rpe_conversion_table.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/rpe_table_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  testWidgets('rpe table shows %1RM result and reference grid', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(child: RpeTableCalculatorBody()),
        ),
      ),
    );

    expect(find.text('% OF 1RM'), findsWidgets);
    expect(find.text('%1RM REFERENCE'), findsOneWidget);

    final expected = lookupPercentFromRpeReps(reps: 5, rpe: 8);
    final pct = formatPercentOfOneRm(expected.fractionOfOneRm);
    expect(find.text('$pct%'), findsWidgets);
    expect(find.text('5 reps @ RPE 8 → $pct%'), findsOneWidget);

    // Default grid includes the highlighted cell value.
    expect(find.text(pct), findsWidgets);
    expect(
      find.textContaining('Rows = reps, columns = RPE from the Epley+RIR model'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Continuous Epley+RIR model'),
      findsOneWidget,
    );
  });

  testWidgets('rpe table reverse mode finds nearest RPE', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(child: RpeTableCalculatorBody()),
        ),
      ),
    );

    await tester.tap(find.byType(DropdownButtonFormField<RpeTableLookupMode>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('RPE from %1RM + reps').last);
    await tester.pumpAndSettle();

    expect(find.text('RPE'), findsWidgets);
    expect(find.byType(TextField), findsOneWidget);

    final nearest = nearestRpeForPercent(reps: 5, targetPercent: 80);
    expect(find.text(formatRpeLabel(nearest.rpe)), findsWidgets);
  });
}
