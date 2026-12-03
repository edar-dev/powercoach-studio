import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/coach_tool_share.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/load_calculator_body.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/one_rm_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('buildCoachToolShareText joins label value subtitle', () {
    expect(
      buildCoachToolShareText(
        label: 'Estimated 1RM',
        value: '123.5 kg',
        subtitle: '81.1% of 1RM',
      ),
      'Estimated 1RM\n123.5 kg\n81.1% of 1RM',
    );
  });

  test('buildCoachToolDeepLink builds relative path with query', () {
    expect(
      buildCoachToolDeepLink(
        path: '/tools/one-rm',
        query: const {'w': '100', 'reps': '5', 'rpe': '8'},
      ),
      '/tools/one-rm?w=100&reps=5&rpe=8',
    );
  });

  test('buildCoachToolShareText appends deep link as last line', () {
    expect(
      buildCoachToolShareText(
        label: 'Estimated 1RM',
        value: '123.5 kg',
        subtitle: '81.1% of 1RM',
        deepLink: '/tools/one-rm?w=100&reps=5&rpe=8',
      ),
      'Estimated 1RM\n123.5 kg\n81.1% of 1RM\n/tools/one-rm?w=100&reps=5&rpe=8',
    );
  });

  testWidgets('share button appears on one-rm result', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: OneRmCalculatorBody(isAuthenticated: false),
          ),
        ),
      ),
    );

    expect(find.text('Share'), findsNothing);

    await tester.enterText(find.byType(TextField), '100');
    await tester.pump();

    expect(find.text('Share'), findsOneWidget);
    expect(find.byIcon(Icons.share_outlined), findsOneWidget);
    expect(find.text('Save to client maximal'), findsNothing);
  });

  testWidgets('save maximal button gated by auth on load calculator',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: LoadCalculatorBody(isAuthenticated: false),
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '140');
    await tester.pump();
    expect(find.text('Save to client maximal'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: LoadCalculatorBody(isAuthenticated: true),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '140');
    await tester.pump();
    expect(find.text('Save to client maximal'), findsOneWidget);
  });
}
