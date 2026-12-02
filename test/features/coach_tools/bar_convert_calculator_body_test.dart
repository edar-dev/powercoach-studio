import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/bar_conversion.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/bar_convert_calculator_body.dart';
import 'package:powercoach_studio/features/workouts/domain/maximal_load_math.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  testWidgets('bar convert shows equivalent load for straight → SSB',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(child: BarConvertCalculatorBody()),
        ),
      ),
    );

    expect(find.byType(TextField), findsNWidgets(4));
    expect(find.text('EQUIVALENT LOAD'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '100');
    await tester.pump();

    final result = convertBarLoad(
      sourceLoad: 100,
      sourceVariant: BarVariant.straight,
      targetVariant: BarVariant.safetySquat,
    );
    expect(
      find.text('${formatMaximalDisplayKg(result.targetLoad)} kg'),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        '≈ ${formatMaximalDisplayKg(result.straightEquivalent)} kg on a straight bar',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('Factors are adjustable coach estimates'),
      findsOneWidget,
    );
  });
}
