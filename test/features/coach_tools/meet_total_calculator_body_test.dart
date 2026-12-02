import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/meet_total.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/meet_total_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  testWidgets('meet total shows SBD sum, shares, and gap', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: MeetTotalCalculatorBody(),
          ),
        ),
      ),
    );

    expect(find.text('MEET TOTAL'), findsOneWidget);

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(4));

    await tester.enterText(fields.at(0), '200');
    await tester.enterText(fields.at(1), '130');
    await tester.enterText(fields.at(2), '230');
    await tester.enterText(fields.at(3), '580');
    await tester.pump();

    final result = calculateMeetTotal(
      squatKg: 200,
      benchKg: 130,
      deadliftKg: 230,
      goalTotalKg: 580,
    );
    expect(find.textContaining('${result.totalKg.round()}'), findsWidgets);
    expect(find.textContaining('Gap vs goal'), findsOneWidget);
    expect(find.textContaining('Deadlift dominant'), findsOneWidget);
  });
}
