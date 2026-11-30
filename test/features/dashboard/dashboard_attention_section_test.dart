import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:powercoach_studio/core/data_quality/data_quality.dart';
import 'package:powercoach_studio/core/routing/app_paths.dart';
import 'package:powercoach_studio/core/sync/offline_models.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/dashboard/presentation/widgets/dashboard_attention_section.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

Widget _wrapSection({
  required GoRouter router,
  Locale locale = const Locale('it'),
}) {
  return MaterialApp.router(
    theme: StitchM3Theme.dark,
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    routerConfig: router,
  );
}

GoRouter _routerWithSection(
  List<DataQualityFinding> findings, {
  Future<void> Function()? onRepair,
  Future<void> Function()? onRepairPlanExercises,
  bool isRepairing = false,
}) {
  return GoRouter(
    initialLocation: '/dashboard',
    routes: [
      GoRoute(
        path: '/dashboard',
        builder: (context, state) {
          final l10n = AppLocalizations.of(context);
          final theme = Theme.of(context);
          return Scaffold(
            body: DashboardAttentionSection(
              theme: theme,
              colorScheme: theme.colorScheme,
              l10n: l10n,
              actionableFindings: findings,
              isRepairing: isRepairing,
              onRepairOrphanParentIds: onRepair,
              onRepairOrphanPlanExerciseIds: onRepairPlanExercises,
            ),
          );
        },
      ),
      GoRoute(
        path: AppPaths.settings,
        builder: (context, state) =>
            const Scaffold(body: Text('settings-hub')),
      ),
      GoRoute(
        path: AppPaths.dataHealth,
        builder: (context, state) =>
            const Scaffold(body: Text('data-health-screen')),
      ),
    ],
  );
}

List<DataQualityFinding> _orphanParentFindings(int count) {
  return [
    for (var i = 0; i < count; i++)
      DataQualityFinding(
        ruleId: DataQualityRuleIds.orphanReference,
        severity: DataQualitySeverity.error,
        entityType: OfflineEntityType.customExercise,
        entityId: 'child-$i',
        message: 'Orphan parentId="local_cex_gone" (no customExercise)',
        details: const <String, dynamic>{
          'fieldPath': 'parentId',
          'targetId': 'local_cex_gone',
        },
      ),
  ];
}

List<DataQualityFinding> _orphanPlanExerciseFindings(int count) {
  return [
    for (var i = 0; i < count; i++)
      DataQualityFinding(
        ruleId: DataQualityRuleIds.orphanReference,
        severity: DataQualitySeverity.warning,
        entityType: OfflineEntityType.workoutPlan,
        entityId: 'plan-$i',
        message:
            'Orphan customExerciseId="local_cex_gone" in planData.mobilityItems[]',
        details: const <String, dynamic>{
          'fieldPath': 'planData.mobilityItems[].customExerciseId',
          'targetId': 'local_cex_gone',
        },
      ),
  ];
}

void main() {
  testWidgets('all-clear shows backup CTA and navigates to settings',
      (tester) async {
    final router = _routerWithSection(const []);
    await tester.pumpWidget(_wrapSection(router: router));
    await tester.pumpAndSettle();

    expect(
      find.text('Al momento non c\'è nulla che richieda attenzione.'),
      findsOneWidget,
    );
    expect(find.text('Apri backup'), findsOneWidget);
    expect(find.text('Apri salute dati'), findsNothing);
    expect(find.text('Ripara collegamenti'), findsNothing);

    await tester.tap(find.text('Apri backup'));
    await tester.pumpAndSettle();
    expect(find.text('settings-hub'), findsOneWidget);
  });

  testWidgets('actionable findings show localized preview and open data health',
      (tester) async {
    final findings = [
      const DataQualityFinding(
        ruleId: DataQualityRuleIds.orphanReference,
        severity: DataQualitySeverity.error,
        message: 'Plan plan-1 references missing customer cust-x',
        details: <String, dynamic>{
          'fieldPath': 'customerId',
          'targetId': 'cust-x',
        },
      ),
      const DataQualityFinding(
        ruleId: DataQualityRuleIds.orphanReference,
        severity: DataQualitySeverity.warning,
        message: 'Pinned exercise missing-ex is orphan',
        details: <String, dynamic>{
          'fieldPath': 'pinned_exercise_ids_json_v1',
          'source': 'preferences',
          'targetId': 'missing-ex',
        },
      ),
      const DataQualityFinding(
        ruleId: DataQualityRuleIds.planDataDecode,
        severity: DataQualitySeverity.error,
        message: 'planData decode failed for plan-2',
      ),
      const DataQualityFinding(
        ruleId: DataQualityRuleIds.emptyId,
        severity: DataQualitySeverity.error,
        message: 'Entity has empty id',
      ),
    ];
    final router = _routerWithSection(findings);
    await tester.pumpWidget(_wrapSection(router: router));
    await tester.pumpAndSettle();

    expect(find.text('4 problemi dati da controllare'), findsOneWidget);
    expect(find.text('Apri salute dati'), findsOneWidget);
    expect(find.text('Ripara collegamenti'), findsNothing);
    expect(find.text('Apri backup'), findsNothing);
    expect(
      find.text('1 scheda collegata a un cliente eliminato'),
      findsOneWidget,
    );
    expect(find.textContaining('cust-x'), findsNothing);
    expect(find.textContaining('Orphan'), findsNothing);
    expect(find.text('+1 altri'), findsOneWidget);

    await tester.tap(find.text('Apri salute dati'));
    await tester.pumpAndSettle();
    expect(find.text('data-health-screen'), findsOneWidget);
    expect(router.state.uri.path, AppPaths.dataHealth);
  });

  testWidgets(
      'orphan parentIds roll up to coach copy and expose one-tap repair',
      (tester) async {
    var repaired = false;
    final findings = _orphanParentFindings(63);
    final router = _routerWithSection(
      findings,
      onRepair: () async {
        repaired = true;
      },
    );
    await tester.pumpWidget(_wrapSection(router: router));
    await tester.pumpAndSettle();

    expect(find.text('63 problemi dati da controllare'), findsOneWidget);
    expect(
      find.text('63 esercizi collegati a una cartella eliminata'),
      findsOneWidget,
    );
    expect(find.textContaining('local_cex'), findsNothing);
    expect(find.textContaining('Orphan parentId'), findsNothing);
    expect(find.text('+60 altri'), findsNothing);
    expect(find.text('Ripara collegamenti'), findsOneWidget);
    expect(find.text('Apri salute dati'), findsOneWidget);

    await tester.tap(find.text('Ripara collegamenti'));
    await tester.pumpAndSettle();
    expect(repaired, isTrue);
  });

  testWidgets('repairing state disables actions and shows progress',
      (tester) async {
    var repairCalls = 0;
    final findings = _orphanParentFindings(3);
    final router = _routerWithSection(
      findings,
      onRepair: () async {
        repairCalls++;
      },
      isRepairing: true,
    );
    await tester.pumpWidget(_wrapSection(router: router));
    await tester.pump();

    expect(find.text('Riparazione in corso…'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    expect(find.text('Ripara collegamenti'), findsOneWidget);

    await tester.tap(find.text('Ripara collegamenti'));
    await tester.tap(find.text('Apri salute dati'));
    await tester.pump();
    expect(repairCalls, 0);
    expect(find.text('data-health-screen'), findsNothing);
  });

  testWidgets('EN locale uses English data-health Attention copy',
      (tester) async {
    final findings = _orphanParentFindings(1);
    final router = _routerWithSection(
      findings,
      onRepair: () async {},
    );
    await tester.pumpWidget(
      _wrapSection(router: router, locale: const Locale('en')),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 data issues need review'), findsOneWidget);
    expect(
      find.text('1 exercise linked to a deleted folder'),
      findsOneWidget,
    );
    expect(find.text('Fix broken links'), findsOneWidget);
    expect(find.text('Open data health'), findsOneWidget);
  });

  testWidgets(
      'orphan plan exercise refs show one-tap repair without raw ids',
      (tester) async {
    var repaired = false;
    final findings = _orphanPlanExerciseFindings(2);
    final router = _routerWithSection(
      findings,
      onRepairPlanExercises: () async {
        repaired = true;
      },
    );
    await tester.pumpWidget(_wrapSection(router: router));
    await tester.pumpAndSettle();

    expect(
      find.text('2 esercizi eliminati ancora usati nelle schede'),
      findsOneWidget,
    );
    expect(find.textContaining('local_cex'), findsNothing);
    expect(find.textContaining('Orphan customExerciseId'), findsNothing);
    expect(find.text('Ripara riferimenti esercizi'), findsOneWidget);
    expect(find.text('Ripara collegamenti'), findsNothing);

    await tester.tap(find.text('Ripara riferimenti esercizi'));
    await tester.pumpAndSettle();
    expect(repaired, isTrue);
  });

  testWidgets('shows both repair buttons when parent and plan orphans exist',
      (tester) async {
    var parentRepaired = false;
    var planRepaired = false;
    final findings = [
      ..._orphanParentFindings(1),
      ..._orphanPlanExerciseFindings(1),
    ];
    final router = _routerWithSection(
      findings,
      onRepair: () async {
        parentRepaired = true;
      },
      onRepairPlanExercises: () async {
        planRepaired = true;
      },
    );
    await tester.pumpWidget(_wrapSection(router: router));
    await tester.pumpAndSettle();

    expect(find.text('Ripara riferimenti esercizi'), findsOneWidget);
    expect(find.text('Ripara collegamenti'), findsOneWidget);

    await tester.tap(find.text('Ripara riferimenti esercizi'));
    await tester.pumpAndSettle();
    expect(planRepaired, isTrue);
    expect(parentRepaired, isFalse);
  });
}
