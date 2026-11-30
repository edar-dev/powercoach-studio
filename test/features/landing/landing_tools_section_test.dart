import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/landing/presentation/widgets/landing_tools_section.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  testWidgets('LandingToolsSection shows Strumenti coach CTA', (tester) async {
    var opened = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('it'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Builder(
              builder: (context) {
                return LandingToolsSection(
                  l10n: AppLocalizations.of(context),
                  onOpenTools: () => opened = true,
                );
              },
            ),
          ),
        ),
      ),
    );

    expect(find.text('Strumenti coach'), findsOneWidget);
    expect(find.text('Apri gli strumenti coach'), findsOneWidget);

    await tester.tap(find.text('Apri gli strumenti coach'));
    await tester.pump();
    expect(opened, isTrue);
  });
}
