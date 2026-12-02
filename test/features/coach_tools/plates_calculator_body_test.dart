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

    // Target + bar + inventory caps for each enabled denomination.
    expect(find.byType(TextField), findsNWidgets(9));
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

  testWidgets('plates calculator shows nearest exact suggestions',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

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

    // Disable 1.25 so 103 kg cannot be exact.
    await tester.ensureVisible(find.text('1.25 kg'));
    await tester.tap(find.text('1.25 kg'));
    await tester.pump();

    await tester.enterText(find.byType(TextField).first, '103');
    await tester.pump();

    expect(find.textContaining('Remainder: 3 kg'), findsOneWidget);
    expect(find.textContaining('Nearest exact below: 100 kg'), findsOneWidget);
    expect(find.textContaining('Nearest exact above: 105 kg'), findsOneWidget);

    await tester.ensureVisible(find.text('Use').first);
    await tester.tap(find.text('Use').first);
    await tester.pump();

    final targetField = tester.widget<TextField>(find.byType(TextField).first);
    expect(targetField.controller!.text, '100');
    expect(find.textContaining('Loaded total: 100 kg'), findsOneWidget);
    expect(find.textContaining('Remainder:'), findsNothing);
  });
}
