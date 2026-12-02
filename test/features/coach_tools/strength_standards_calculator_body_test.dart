import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/strength_standards.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/strength_standards_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('strength standards shows levels and classification',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: StrengthStandardsCalculatorBody(),
          ),
        ),
      ),
    );

    expect(find.text('STRENGTH STANDARDS'), findsOneWidget);
    expect(
      find.textContaining('Strength Level'),
      findsOneWidget,
    );

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));

    await tester.enterText(fields.at(0), '90');
    await tester.enterText(fields.at(1), '210');
    await tester.pump();

    final result = lookupStrengthStandards(
      division: StrengthDivision.male,
      lift: StrengthStandardLift.squat,
      bodyweightKg: 90,
      liftKg: 210,
    );
    expect(find.text('Novice'), findsWidgets);
    expect(find.text('Elite'), findsWidgets);
    expect(
      find.textContaining('Estimated level: Advanced'),
      findsOneWidget,
    );
    expect(
      find.textContaining('${result.rows[2].loadKg.round()}'),
      findsWidgets,
    );
  });
}
