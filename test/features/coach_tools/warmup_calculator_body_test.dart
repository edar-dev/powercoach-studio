import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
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
          body: SingleChildScrollView(child: WarmupCalculatorBody()),
        ),
      ),
    );

    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('WARM-UP SETS'), findsOneWidget);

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
}
