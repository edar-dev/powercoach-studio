import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/data/coach_tools_prefs_store.dart';
import 'package:powercoach_studio/features/coach_tools/domain/meet_timer.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/meet_timer_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MutableClock {
  _MutableClock(this.now);
  DateTime now;
}

Future<void> _pumpMeetTimer(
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
          child: MeetTimerCalculatorBody(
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
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    CoachToolsPrefsStore.debugOverride = null;
    final store = CoachToolsPrefsStore.instance;
    await store.load();
    // load() only overwrites when keys exist; reset singleton defaults for isolation.
    await store.setMeetTimerCallDefaultSec(kDefaultMeetCallSec);
    await store.setMeetTimerIntervalDefaultSec(kDefaultMeetIntervalSec);
  });

  testWidgets('meet timer shows countdown, modes, and call presets',
      (tester) async {
    final clock = _MutableClock(DateTime(2026, 1, 1, 12, 0, 0));
    await _pumpMeetTimer(tester, clock: () => clock.now);

    expect(find.text('REMAINING'), findsOneWidget);
    expect(find.text(formatMeetTimerMmSs(kDefaultMeetCallSec)), findsWidgets);
    expect(find.text('MODE'), findsOneWidget);
    expect(find.text('Platform call'), findsOneWidget);
    expect(find.text('Between attempts'), findsOneWidget);
    expect(find.text('0:30'), findsOneWidget);
    expect(find.text('1:00'), findsWidgets);
    expect(find.text('1:30'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Reset'), findsOneWidget);
    expect(find.textContaining('Federation and meet rules vary'), findsOneWidget);
    expect(find.text('Set notes'), findsNothing);

    // Custom duration only (no notes field).
    expect(find.byType(TextField), findsOneWidget);

    await tester.ensureVisible(find.text('0:30'));
    await tester.tap(find.text('0:30'));
    await tester.pump();
    expect(find.text('0:30'), findsWidgets);

    await tester.ensureVisible(find.text('Start'));
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Running'), findsOneWidget);

    clock.now = clock.now.add(const Duration(milliseconds: 1200));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('0:29'), findsOneWidget);

    await tester.tap(find.text('Pause'));
    await tester.pump();
    expect(find.text('Resume'), findsOneWidget);
    expect(find.text('Paused'), findsOneWidget);

    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Ready'), findsOneWidget);
    expect(find.text('0:30'), findsWidgets);
  });

  testWidgets('mode switch when idle swaps presets', (tester) async {
    await _pumpMeetTimer(tester);

    expect(find.text('0:30'), findsOneWidget);
    expect(find.text('1:30'), findsOneWidget);
    expect(find.text('3:00'), findsNothing);
    expect(find.text('5:00'), findsNothing);

    await tester.tap(find.text('Between attempts'));
    await tester.pump();

    expect(
      find.text(formatMeetTimerMmSs(kDefaultMeetIntervalSec)),
      findsWidgets,
    );
    expect(find.text('0:30'), findsNothing);
    expect(find.text('1:30'), findsNothing);
    expect(find.text('1:00'), findsWidgets);
    expect(find.text('2:00'), findsOneWidget);
    expect(find.text('3:00'), findsWidgets);
    expect(find.text('5:00'), findsOneWidget);
  });

  testWidgets('custom duration updates countdown when idle', (tester) async {
    await _pumpMeetTimer(tester);

    await tester.enterText(find.byType(TextField), '45');
    await tester.pump();
    expect(find.text('0:45'), findsOneWidget);
  });

  testWidgets('wall clock advances elapsed across background gap',
      (tester) async {
    final clock = _MutableClock(DateTime(2026, 1, 1, 12, 0, 0));
    await _pumpMeetTimer(tester, clock: () => clock.now);

    await tester.tap(find.text('1:00').first);
    await tester.pump();
    await tester.tap(find.text('Start'));
    await tester.pump();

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

    await _pumpMeetTimer(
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
