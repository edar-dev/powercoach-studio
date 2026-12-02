import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/weight_cut_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('weight cut shows estimate lines', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: WeightCutCalculatorBody(),
          ),
        ),
      ),
    );

    expect(find.text('CUT ESTIMATE'), findsOneWidget);

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(3));

    await tester.enterText(fields.at(0), '100');
    await tester.enterText(fields.at(1), '97');
    await tester.tap(find.text('3'));
    await tester.pump();

    expect(find.textContaining('Deficit:'), findsOneWidget);
    expect(find.textContaining('Pace band: Aggressive'), findsOneWidget);
    expect(find.textContaining('Days at moderate pace: 6'), findsOneWidget);
    expect(find.textContaining('Not medical advice'), findsOneWidget);
  });
}
