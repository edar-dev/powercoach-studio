import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/weekly_volume.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/weekly_volume_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('weekly volume calculator shows tonnage after loads entered',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(child: WeeklyVolumeCalculatorBody()),
        ),
      ),
    );

    expect(find.text('TOTAL WEEKLY TONNAGE'), findsOneWidget);
    expect(find.text('Add set'), findsOneWidget);

    // Prefill: 3 rows with reps 8/8/10; sessions=4. Enter loads on each row.
    // Fields order: sessions, then for each row reps+load.
    final fields = find.byType(TextField);
    // sessions (0), row0 reps(1) load(2), row1 reps(3) load(4), row2 reps(5) load(6)
    await tester.enterText(fields.at(2), '100');
    await tester.enterText(fields.at(4), '100');
    await tester.enterText(fields.at(6), '90');
    await tester.pump(const Duration(milliseconds: 300));

    final result = calculateWeeklyVolume(
      sets: const [
        WeeklyVolumeSet(reps: 8, loadKg: 100, isHardSet: true),
        WeeklyVolumeSet(reps: 8, loadKg: 100, isHardSet: true),
        WeeklyVolumeSet(reps: 10, loadKg: 90, isHardSet: true),
      ],
      sessionsPerWeek: 4,
    );

    expect(
      find.text('${formatWeeklyVolumeNumber(result.weeklyTonnageKg)} kg'),
      findsOneWidget,
    );
    expect(find.textContaining('Hard sets: 12'), findsOneWidget);
    expect(
      find.textContaining('Tonnage = Σ(reps × load)'),
      findsOneWidget,
    );
  });
}
