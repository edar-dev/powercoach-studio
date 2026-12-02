import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/data/coach_tools_prefs_store.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/meet_setup_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    CoachToolsPrefsStore.debugOverride = null;
    await CoachToolsPrefsStore.instance.load();
  });

  testWidgets('meet setup shows summary and persists', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: MeetSetupCalculatorBody(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('SETUP CARD'), findsOneWidget);

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(5));

    await tester.enterText(fields.at(0), '120');
    await tester.enterText(fields.at(2), 'index on ring');
    await tester.pumpAndSettle();

    expect(find.textContaining('Squat rack: 120 cm'), findsOneWidget);
    expect(find.textContaining('Squat grip: index on ring'), findsOneWidget);
    expect(find.textContaining('Saved locally'), findsOneWidget);

    expect(CoachToolsPrefsStore.instance.meetSetup.squatRackHeightCm, 120);
    expect(CoachToolsPrefsStore.instance.meetSetup.squatGrip, 'index on ring');
  });
}
