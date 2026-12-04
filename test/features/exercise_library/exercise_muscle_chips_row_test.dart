import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/exercise_library/presentation/widgets/exercise_muscle_chips_row.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  Future<void> pumpRow(
    WidgetTester tester, {
    required Locale locale,
    String? primary,
    List<String> secondary = const [],
    int maxSecondaryChips = 2,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ExerciseMuscleChipsRow(
            primaryMuscleGroup: primary,
            secondaryMuscleGroups: secondary,
            maxSecondaryChips: maxSecondaryChips,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('renders Italian primary label', (tester) async {
    await pumpRow(tester, locale: const Locale('it'), primary: 'chest');
    expect(find.text('Petto'), findsOneWidget);
  });

  testWidgets('caps secondary chips and skips primary duplicates', (tester) async {
    await pumpRow(
      tester,
      locale: const Locale('en'),
      primary: 'chest',
      secondary: const ['chest', 'shoulders', 'arms', 'core'],
      maxSecondaryChips: 2,
    );

    expect(find.byKey(const ValueKey('muscle-chip-primary-chest')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('muscle-chip-secondary-shoulders')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('muscle-chip-secondary-arms')), findsOneWidget);
    expect(find.byKey(const ValueKey('muscle-chip-secondary-core')), findsNothing);
  });

  testWidgets('unknown or empty primary renders nothing', (tester) async {
    await pumpRow(tester, locale: const Locale('en'), primary: 'all');
    expect(find.byType(Text), findsNothing);

    await pumpRow(tester, locale: const Locale('en'));
    expect(find.byType(Text), findsNothing);
  });
}
