import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/strength_points.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/points_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  testWidgets(
      'points calculator shows IPF GL / DOTS / Wilks classic+2020 for inputs',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(child: PointsCalculatorBody()),
        ),
      ),
    );

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));

    await tester.enterText(fields.at(0), '100');
    await tester.enterText(fields.at(1), '700');
    await tester.pump();

    final ipf = calculateIpfGlPoints(
      bodyweightKg: 100,
      totalKg: 700,
      division: StrengthDivision.male,
    );
    final dots = calculateDotsPoints(
      bodyweightKg: 100,
      totalKg: 700,
      division: StrengthDivision.male,
    );
    final wilksClassic = calculateWilksPoints(
      bodyweightKg: 100,
      totalKg: 700,
      division: StrengthDivision.male,
    );
    final wilks2020 = calculateWilks2020Points(
      bodyweightKg: 100,
      totalKg: 700,
      division: StrengthDivision.male,
    );

    expect(find.text(ipf.toStringAsFixed(2)), findsOneWidget);
    expect(find.text(dots.toStringAsFixed(2)), findsOneWidget);
    expect(find.text(wilksClassic.toStringAsFixed(2)), findsOneWidget);
    expect(find.text(wilks2020.toStringAsFixed(2)), findsOneWidget);
    expect(find.text('IPF GL POINTS'), findsOneWidget);
    expect(find.text('DOTS'), findsOneWidget);
    expect(find.text('WILKS (CLASSIC)'), findsOneWidget);
    expect(find.text('WILKS 2020'), findsOneWidget);
    expect(
      find.textContaining('Classic Wilks (~500 scale)'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Wilks Formula 2 (~600 scale)'),
      findsOneWidget,
    );
  });
}
