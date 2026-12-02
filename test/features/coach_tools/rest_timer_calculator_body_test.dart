import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/rest_timer.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/rest_timer_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

class _MutableClock {
  _MutableClock(this.now);
  DateTime now;
}

Future<void> _pumpRestTimer(
  WidgetTester tester, {
  DateTime Function()? clock,
  Future<void> Function({
    required int remainingSec,
    required String title,
    required String body,
    DateTime Function()? clock,
  })? scheduleEndNotification,
  Future<void> Function()? cancelEndNotification,
}) async {
  await tester.binding.setSurfaceSize(const Size(800, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    MaterialApp(
      theme: StitchM3Theme.dark,
      locale: const Locale('en'),
      supportedLocales: const [Locale('it'), Locale('en')],
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: SingleChildScrollView(
          child: RestTimerCalculatorBody(
            clock: clock,
            scheduleEndNotification: scheduleEndNotification ??
                ({
                  required int remainingSec,
                  required String title,
                  required String body,
                  DateTime Function()? clock,
                }) async {},
            cancelEndNotification: cancelEndNotification ?? () async {},
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('rest timer shows countdown, presets, and ephemeral notes',
      (tester) async {
    final clock = _MutableClock(DateTime(2026, 1, 1, 12, 0, 0));
    await _pumpRestTimer(tester, clock: () => clock.now);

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

    clock.now = clock.now.add(const Duration(milliseconds: 1200));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('0:59'), findsOneWidget);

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

  testWidgets('wall clock advances elapsed across background gap',
      (tester) async {
    final clock = _MutableClock(DateTime(2026, 1, 1, 12, 0, 0));
    await _pumpRestTimer(tester, clock: () => clock.now);

    await tester.tap(find.text('1:00').first);
    await tester.pump();
    await tester.tap(find.text('Start'));
    await tester.pump();

    // Simulate app suspended for 10s without ticker fires, then resume tick.
    clock.now = clock.now.add(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('0:50'), findsOneWidget);
    expect(find.text('Running'), findsOneWidget);
  });

  testWidgets('start schedules end notification; pause cancels it',
      (tester) async {
    final clock = _MutableClock(DateTime(2026, 1, 1, 12, 0, 0));
    var scheduledRemaining = 0;
    var cancelCount = 0;

    await _pumpRestTimer(
      tester,
      clock: () => clock.now,
      scheduleEndNotification: ({
        required int remainingSec,
        required String title,
        required String body,
        DateTime Function()? clock,
      }) async {
        scheduledRemaining = remainingSec;
      },
      cancelEndNotification: () async {
        cancelCount++;
      },
    );

    await tester.tap(find.text('1:00').first);
    await tester.pump();
    await tester.tap(find.text('Start'));
    await tester.pump();

    expect(scheduledRemaining, 60);

    await tester.tap(find.text('Pause'));
    await tester.pump();
    expect(cancelCount, greaterThan(0));
  });
}
