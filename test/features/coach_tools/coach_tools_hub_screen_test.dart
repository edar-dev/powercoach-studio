import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:powercoach_studio/core/routing/app_paths.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/domain/coach_tool_id.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/screens/coach_tool_shell_screen.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/screens/coach_tools_hub_screen.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  testWidgets('hub lists twenty-one coach tools and opens meet opener',
      (tester) async {
    final router = GoRouter(
      initialLocation: AppPaths.tools,
      routes: [
        GoRoute(
          path: AppPaths.tools,
          builder: (context, state) => const CoachToolsHubScreen(),
          routes: [
            for (final tool in CoachToolId.values)
              GoRoute(
                path: tool.routeSegment,
                builder: (context, state) =>
                    CoachToolShellScreen(toolId: tool),
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        theme: StitchM3Theme.dark,
        locale: const Locale('it'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    );

    expect(find.text('Strumenti'), findsWidgets);
    expect(find.text('POWERLIFTING / GARA'), findsOneWidget);
    expect(find.text('FORZA'), findsOneWidget);
    expect(find.text('CARICHI'), findsOneWidget);
    expect(find.text('TIMER'), findsOneWidget);
    expect(find.text('BODY'), findsOneWidget);
    expect(find.text('Opener gara'), findsOneWidget);
    expect(find.text('Pianificazione tentativi'), findsOneWidget);
    expect(find.text('Totale gara'), findsOneWidget);
    expect(find.text('Confronto punti'), findsOneWidget);
    expect(find.text('Standard di forza'), findsOneWidget);
    expect(find.text('Peaking / taper'), findsOneWidget);
    expect(find.text('Taglio peso'), findsOneWidget);
    expect(find.text('Setup gara'), findsOneWidget);
    expect(find.text('Equipped ↔ raw'), findsOneWidget);
    expect(find.text('Timer gara'), findsOneWidget);
    expect(find.text('1RM'), findsOneWidget);
    expect(find.text('Carico'), findsOneWidget);
    expect(find.text('Tabella RPE'), findsOneWidget);
    expect(find.text('Punti forza'), findsOneWidget);
    expect(find.text('Target punti'), findsOneWidget);
    expect(find.text('Riscaldamento'), findsOneWidget);
    expect(find.text('Conversione bilanciere'), findsOneWidget);
    expect(find.text('Dischi'), findsOneWidget);
    expect(find.text('Tempo e densità'), findsOneWidget);
    expect(find.text('Composizione corporea'), findsOneWidget);
    expect(find.text('Timer riposo'), findsOneWidget);

    // Live tools must not advertise a coming-soon placeholder on the hub.
    expect(find.textContaining('arrivo'), findsNothing);
    expect(find.textContaining('Coming soon'), findsNothing);

    // Powerlifting tiles sit at the top of the hub (visible without scroll).
    await tester.tap(find.text('Opener gara'));
    await tester.pumpAndSettle();

    expect(router.state.uri.path, AppPaths.toolsMeetOpener);
    expect(
      find.text(
        'Gli input del calcolatore arriveranno in un aggiornamento successivo.',
      ),
      findsNothing,
    );
    // Public detail shell: back affordance, no auth breadcrumb.
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(find.text('Torna a Strumenti'), findsNothing);
    // Result card uppercases its label.
    expect(find.text('PIANO TENTATIVI STIMATO'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('public detail shell shows brand and back affordance',
      (tester) async {
    final router = GoRouter(
      initialLocation: AppPaths.toolsOneRm,
      routes: [
        GoRoute(
          path: AppPaths.tools,
          builder: (context, state) => const CoachToolsHubScreen(),
          routes: [
            for (final tool in CoachToolId.values)
              GoRoute(
                path: tool.routeSegment,
                builder: (context, state) =>
                    CoachToolShellScreen(toolId: tool),
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        theme: StitchM3Theme.dark,
        locale: const Locale('it'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    );

    expect(find.textContaining('PowerCoach'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(find.text('Torna a Strumenti'), findsNothing);
    expect(find.text('1RM STIMATO'), findsOneWidget);
  });

  testWidgets('hub search filters tools by title', (tester) async {
    final router = GoRouter(
      initialLocation: AppPaths.tools,
      routes: [
        GoRoute(
          path: AppPaths.tools,
          builder: (context, state) => const CoachToolsHubScreen(),
          routes: [
            for (final tool in CoachToolId.values)
              GoRoute(
                path: tool.routeSegment,
                builder: (context, state) =>
                    CoachToolShellScreen(toolId: tool),
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        theme: StitchM3Theme.dark,
        locale: const Locale('it'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    );

    expect(find.text('1RM'), findsOneWidget);
    expect(find.text('Dischi'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'dischi');
    await tester.pumpAndSettle();

    expect(find.text('Dischi'), findsOneWidget);
    expect(find.text('1RM'), findsNothing);
    expect(find.text('Carico'), findsNothing);
  });

  testWidgets('public hub shows brand and back affordance', (tester) async {
    final router = GoRouter(
      initialLocation: AppPaths.tools,
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: Text('Landing')),
        ),
        GoRoute(
          path: AppPaths.tools,
          builder: (context, state) => const CoachToolsHubScreen(),
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        theme: StitchM3Theme.dark,
        locale: const Locale('it'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    );

    expect(find.textContaining('PowerCoach'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(find.text('Strumenti'), findsWidgets);
  });

  testWidgets('load tool shows live calculator instead of placeholder',
      (tester) async {
    final router = GoRouter(
      initialLocation: AppPaths.toolsLoad,
      routes: [
        GoRoute(
          path: AppPaths.tools,
          builder: (context, state) => const CoachToolsHubScreen(),
          routes: [
            for (final tool in CoachToolId.values)
              GoRoute(
                path: tool.routeSegment,
                builder: (context, state) =>
                    CoachToolShellScreen(toolId: tool),
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    );

    expect(find.text('SUGGESTED LOAD'), findsOneWidget);
    expect(find.text('1RM'), findsWidgets);
    expect(find.byType(TextField), findsOneWidget);
    expect(
      find.text('Calculator inputs will appear here in a later update.'),
      findsNothing,
    );
  });

  testWidgets('points tool shows live calculator instead of placeholder',
      (tester) async {
    final router = GoRouter(
      initialLocation: AppPaths.toolsPoints,
      routes: [
        GoRoute(
          path: AppPaths.tools,
          builder: (context, state) => const CoachToolsHubScreen(),
          routes: [
            for (final tool in CoachToolId.values)
              GoRoute(
                path: tool.routeSegment,
                builder: (context, state) =>
                    CoachToolShellScreen(toolId: tool),
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    );

    expect(find.text('IPF GL POINTS'), findsOneWidget);
    expect(find.text('DOTS'), findsOneWidget);
    expect(find.text('WILKS (CLASSIC)'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(5));
    expect(
      find.text('Calculator inputs will appear here in a later update.'),
      findsNothing,
    );
  });

  testWidgets('warmup tool shows live calculator instead of placeholder',
      (tester) async {
    final router = GoRouter(
      initialLocation: AppPaths.toolsWarmup,
      routes: [
        GoRoute(
          path: AppPaths.tools,
          builder: (context, state) => const CoachToolsHubScreen(),
          routes: [
            for (final tool in CoachToolId.values)
              GoRoute(
                path: tool.routeSegment,
                builder: (context, state) =>
                    CoachToolShellScreen(toolId: tool),
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    );

    expect(find.text('WARM-UP SETS'), findsOneWidget);
    expect(find.text('TARGET'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(
      find.text('Calculator inputs will appear here in a later update.'),
      findsNothing,
    );
  });

  testWidgets('plates tool shows live calculator instead of placeholder',
      (tester) async {
    final router = GoRouter(
      initialLocation: AppPaths.toolsPlates,
      routes: [
        GoRoute(
          path: AppPaths.tools,
          builder: (context, state) => const CoachToolsHubScreen(),
          routes: [
            for (final tool in CoachToolId.values)
              GoRoute(
                path: tool.routeSegment,
                builder: (context, state) =>
                    CoachToolShellScreen(toolId: tool),
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    );

    expect(find.text('PLATES PER SIDE'), findsOneWidget);
    expect(find.text('TARGET LOAD'), findsOneWidget);
    expect(find.text('BAR'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(9));
    expect(
      find.text('Calculator inputs will appear here in a later update.'),
      findsNothing,
    );
  });

  testWidgets('bar convert tool shows live calculator instead of placeholder',
      (tester) async {
    final router = GoRouter(
      initialLocation: AppPaths.toolsBarConvert,
      routes: [
        GoRoute(
          path: AppPaths.tools,
          builder: (context, state) => const CoachToolsHubScreen(),
          routes: [
            for (final tool in CoachToolId.values)
              GoRoute(
                path: tool.routeSegment,
                builder: (context, state) =>
                    CoachToolShellScreen(toolId: tool),
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    );

    expect(find.text('EQUIVALENT LOAD'), findsOneWidget);
    expect(find.text('SOURCE LOAD'), findsOneWidget);
    expect(find.text('FROM BAR'), findsOneWidget);
    expect(find.text('TO BAR'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(4));
    expect(
      find.text('Calculator inputs will appear here in a later update.'),
      findsNothing,
    );
  });

  testWidgets('points-target tool shows live calculator instead of placeholder',
      (tester) async {
    final router = GoRouter(
      initialLocation: AppPaths.toolsPointsTarget,
      routes: [
        GoRoute(
          path: AppPaths.tools,
          builder: (context, state) => const CoachToolsHubScreen(),
          routes: [
            for (final tool in CoachToolId.values)
              GoRoute(
                path: tool.routeSegment,
                builder: (context, state) =>
                    CoachToolShellScreen(toolId: tool),
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    );

    expect(find.text('Points target / ideal BW'), findsWidgets);
    expect(find.text('REQUIRED TOTAL'), findsOneWidget);
    expect(find.text('TARGET POINTS'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(
      find.text('Calculator inputs will appear here in a later update.'),
      findsNothing,
    );
  });

  testWidgets('rpe table tool shows live converter instead of placeholder',
      (tester) async {
    final router = GoRouter(
      initialLocation: AppPaths.toolsRpeTable,
      routes: [
        GoRoute(
          path: AppPaths.tools,
          builder: (context, state) => const CoachToolsHubScreen(),
          routes: [
            for (final tool in CoachToolId.values)
              GoRoute(
                path: tool.routeSegment,
                builder: (context, state) =>
                    CoachToolShellScreen(toolId: tool),
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    );

    expect(find.text('%1RM ↔ RPE table'), findsWidgets);
    expect(find.text('% OF 1RM'), findsWidgets);
    expect(find.text('%1RM REFERENCE'), findsOneWidget);
    expect(
      find.text('Calculator inputs will appear here in a later update.'),
      findsNothing,
    );
  });

  testWidgets('tempo-density tool shows live calculator instead of placeholder',
      (tester) async {
    final router = GoRouter(
      initialLocation: AppPaths.toolsTempoDensity,
      routes: [
        GoRoute(
          path: AppPaths.tools,
          builder: (context, state) => const CoachToolsHubScreen(),
          routes: [
            for (final tool in CoachToolId.values)
              GoRoute(
                path: tool.routeSegment,
                builder: (context, state) =>
                    CoachToolShellScreen(toolId: tool),
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    );

    expect(find.text('Tempo / density'), findsWidgets);
    expect(find.text('DENSITY (WORK)'), findsOneWidget);
    expect(find.text('WORK : REST'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(5));
    expect(
      find.text('Calculator inputs will appear here in a later update.'),
      findsNothing,
    );
  });

  testWidgets('body-comp tool shows live calculator instead of placeholder',
      (tester) async {
    final router = GoRouter(
      initialLocation: AppPaths.toolsBodyComp,
      routes: [
        GoRoute(
          path: AppPaths.tools,
          builder: (context, state) => const CoachToolsHubScreen(),
          routes: [
            for (final tool in CoachToolId.values)
              GoRoute(
                path: tool.routeSegment,
                builder: (context, state) =>
                    CoachToolShellScreen(toolId: tool),
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    );

    expect(find.text('BMI / FFMI / body comp'), findsWidgets);
    expect(find.text('BMI'), findsOneWidget);
    expect(find.text('FFMI'), findsOneWidget);
    expect(find.text('TANNER–MACDOUGALL-STYLE BAND'), findsOneWidget);
    // Default Deurenberg method: height + weight + age.
    expect(find.byType(TextField), findsNWidgets(3));
    expect(find.textContaining('Not medical advice'), findsOneWidget);
    expect(
      find.text('Calculator inputs will appear here in a later update.'),
      findsNothing,
    );
  });

  testWidgets('meet-timer tool shows live countdown instead of placeholder',
      (tester) async {
    final router = GoRouter(
      initialLocation: AppPaths.toolsMeetTimer,
      routes: [
        GoRoute(
          path: AppPaths.tools,
          builder: (context, state) => const CoachToolsHubScreen(),
          routes: [
            for (final tool in CoachToolId.values)
              GoRoute(
                path: tool.routeSegment,
                builder: (context, state) =>
                    CoachToolShellScreen(toolId: tool),
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    );

    expect(find.text('Meet day timer'), findsWidgets);
    expect(find.text('REMAINING'), findsOneWidget);
    expect(find.text('Platform call'), findsOneWidget);
    expect(find.text('Between attempts'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Set notes'), findsNothing);
    expect(
      find.text('Calculator inputs will appear here in a later update.'),
      findsNothing,
    );
  });

  testWidgets('rest-timer tool shows live countdown instead of placeholder',
      (tester) async {
    final router = GoRouter(
      initialLocation: AppPaths.toolsRestTimer,
      routes: [
        GoRoute(
          path: AppPaths.tools,
          builder: (context, state) => const CoachToolsHubScreen(),
          routes: [
            for (final tool in CoachToolId.values)
              GoRoute(
                path: tool.routeSegment,
                builder: (context, state) =>
                    CoachToolShellScreen(toolId: tool),
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    );

    expect(find.text('Rest timer + set notes'), findsWidgets);
    expect(find.text('REMAINING'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Set notes'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(
      find.text('Calculator inputs will appear here in a later update.'),
      findsNothing,
    );
  });

  testWidgets('one-rm deep-link query prefills calculator fields',
      (tester) async {
    final router = GoRouter(
      initialLocation: '${AppPaths.toolsOneRm}?w=100&reps=5&rpe=8',
      routes: [
        GoRoute(
          path: AppPaths.tools,
          builder: (context, state) => const CoachToolsHubScreen(),
          routes: [
            for (final tool in CoachToolId.values)
              GoRoute(
                path: tool.routeSegment,
                builder: (context, state) =>
                    CoachToolShellScreen(toolId: tool),
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    );

    // Prefill seeds the weight field; result card shows rounded 1RM.
    expect(
      find.byWidgetPredicate(
        (w) => w is TextField && (w.controller?.text ?? '') == '100',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('123.5 kg'), findsOneWidget);
  });
}
