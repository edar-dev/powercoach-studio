import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:powercoach_studio/core/routing/app_paths.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/screens/coach_tools_hub_screen.dart';
import 'package:powercoach_studio/features/coach_tools/presentation/widgets/coach_tool_public_cta_banner.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  testWidgets('public hub shows soft signup CTA', (tester) async {
    final router = GoRouter(
      initialLocation: AppPaths.tools,
      routes: [
        GoRoute(
          path: AppPaths.tools,
          builder: (context, state) => const CoachToolsHubScreen(),
        ),
        GoRoute(
          path: '/login',
          builder: (context, state) => const Scaffold(body: Text('LOGIN')),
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

    expect(find.byType(CoachToolPublicCtaBanner), findsOneWidget);
    expect(find.text('Sign in / create account'), findsOneWidget);
    expect(
      find.textContaining('Create a free coach account'),
      findsOneWidget,
    );
  });

  testWidgets('CTA banner hides when authenticated override is true',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        supportedLocales: const [Locale('it'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: CoachToolPublicCtaBanner(isAuthenticated: true),
        ),
      ),
    );

    expect(find.text('Sign in / create account'), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
  });
}
