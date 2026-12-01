import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/plate_loading.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/plates_calculator_body.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  testWidgets('plates calculator shows per-side rows for 100 kg',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: SingleChildScrollView(child: PlatesCalculatorBody()),
        ),
      ),
    );

    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('PLATES PER SIDE'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '100');
    await tester.pump();

    final result = calculatePlateLoading(
      targetTotal: 100,
      barWeight: 20,
      unit: PlateUnit.kg,
    );
    expect(result.exact, isTrue);

    for (final entry in result.platesPerSide) {
      final line =
          '${formatPlateWeight(entry.weight)} kg × ${entry.count}';
      expect(find.text(line), findsOneWidget);
    }

    expect(find.textContaining('Loaded total: 100 kg'), findsOneWidget);
    expect(
      find.textContaining('Default Olympic bar'),
      findsOneWidget,
    );
  });
}
