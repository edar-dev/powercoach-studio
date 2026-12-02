import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/tempo_density.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/tempo_density_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  testWidgets('tempo density calculator shows density and work:rest results',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(child: TempoDensityCalculatorBody()),
        ),
      ),
    );

    expect(find.text('DENSITY (WORK)'), findsOneWidget);
    expect(find.text('WORK : REST'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(5));

    // Prefills: sets=3, reps=8, rest=90, tempo=3-1-1-0 — enter load.
    await tester.enterText(find.byType(TextField).at(2), '100');
    // Numeric fields debounce setState (~250ms).
    await tester.pump(const Duration(milliseconds: 300));

    final result = calculateTempoDensity(
      sets: 3,
      reps: 8,
      loadKg: 100,
      restBetweenSetsSec: 90,
      mode: TempoDensityInputMode.tempo,
      tempoString: '3-1-1-0',
    );

    expect(
      find.text(
        '${formatTempoDensityNumber(result.workDensityKgPerMin)} kg/min',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        '1 : ${formatTempoDensityNumber(result.workRestRatioNormalized)}',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('tonnage 2400 kg'), findsOneWidget);
    expect(
      find.textContaining('Work density = tonnage'),
      findsOneWidget,
    );
  });
}
