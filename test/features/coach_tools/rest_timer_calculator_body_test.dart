import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/rest_timer.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/rest_timer_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

Future<void> _pumpRestTimer(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(800, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    MaterialApp(
      theme: StitchM3Theme.dark,
      locale: const Locale('en'),
      supportedLocales: const [Locale('it'), Locale('en')],
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: const Scaffold(
        body: SingleChildScrollView(child: RestTimerCalculatorBody()),
      ),
    ),
  );
}

void main() {
  testWidgets('rest timer shows countdown, presets, and ephemeral notes',
      (tester) async {
    await _pumpRestTimer(tester);

    expect(find.text('REMAINING'), findsOneWidget);
    expect(find.text(formatRestTimerMmSs(kDefaultRestTimerSec)), findsWidgets);
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Reset'), findsOneWidget);
    expect(find.text('Set notes'), findsOneWidget);
    expect(find.textContaining('not saved to the cloud'), findsOneWidget);

    // Default custom field + note draft field.
    expect(find.byType(TextField), findsNWidgets(2));

    await tester.enterText(
      find.byType(TextField).last,
      'bar felt heavy',
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Add note'));
    await tester.tap(find.text('Add note'));
    await tester.pump();

    expect(find.text('bar felt heavy'), findsOneWidget);
    expect(find.text('1.'), findsOneWidget);

    await tester.ensureVisible(find.text('1:00').first);
    await tester.tap(find.text('1:00').first);
    await tester.pump();
    expect(find.text('1:00'), findsWidgets);

    await tester.ensureVisible(find.text('Start'));
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Running'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.text('Pause'), findsOneWidget);

    await tester.tap(find.text('Pause'));
    await tester.pump();
    expect(find.text('Resume'), findsOneWidget);
    expect(find.text('Paused'), findsOneWidget);

    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Ready'), findsOneWidget);
    expect(find.text('1:00'), findsWidgets);

    // Notes stay in memory across timer reset (same screen session).
    expect(find.text('bar felt heavy'), findsOneWidget);

    await tester.ensureVisible(find.text('Clear'));
    await tester.tap(find.text('Clear'));
    await tester.pump();
    expect(find.text('bar felt heavy'), findsNothing);
  });

  testWidgets('custom duration updates countdown when idle', (tester) async {
    await _pumpRestTimer(tester);

    await tester.enterText(find.byType(TextField).first, '45');
    await tester.pump();
    expect(find.text('0:45'), findsOneWidget);
  });
}
