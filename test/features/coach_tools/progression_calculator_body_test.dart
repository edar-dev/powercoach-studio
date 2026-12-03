import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/progression.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/progression_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('progression calculator shows next-week load for working set',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(child: ProgressionCalculatorBody()),
        ),
      ),
    );

    expect(find.text('RECOMMENDED LOAD NEXT WEEK'), findsOneWidget);

    // Load field is the first numeric field (after mass unit dropdown).
    await tester.enterText(find.byType(TextField).first, '100');
    await tester.pump(const Duration(milliseconds: 300));

    final result = calculateProgression(
      basis: ProgressionBasis.workingSet,
      currentLoadKg: 100,
      reps: 6,
      currentRpe: 8,
      targetRpe: 8,
      incrementPercent: 2.5,
    );

    expect(find.text('${formatProgressionNumber(result.nextLoadKg)} kg'),
        findsOneWidget);
    expect(find.textContaining('+2.5 kg'), findsOneWidget);
    expect(
      find.textContaining('Working set: estimate 1RM'),
      findsOneWidget,
    );
  });
}
