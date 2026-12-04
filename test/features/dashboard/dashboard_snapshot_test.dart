import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/data_quality/data_quality.dart';
import 'package:powercoach_studio/features/customers/data/models/customer.dart';
import 'package:powercoach_studio/features/dashboard/domain/dashboard_snapshot.dart';
import 'package:powercoach_studio/features/dashboard/domain/plan_calendar_event.dart';
import 'package:powercoach_studio/features/dashboard/presentation/screens/coach_dashboard_screen.dart';
import 'package:powercoach_studio/features/workouts/data/workout_plan_api_model.dart';
import 'package:powercoach_studio/features/workouts/data/workout_routine_model.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

Customer _customer({
  required String id,
  required String name,
  bool archived = false,
}) {
  final t = DateTime(2020, 1, 1);
  return Customer(
    id: id,
    userId: 'coach-1',
    name: name,
    createdAt: t,
    updatedAt: t,
    isArchived: archived,
  );
}

WorkoutPlanApiModel _plan({
  required String id,
  required String customerId,
  required String name,
  required DateTime updatedAt,
  required String planDataJson,
}) {
  final t = DateTime(2020, 1, 1);
  return WorkoutPlanApiModel(
    id: id,
    customerId: customerId,
    userId: 'coach-1',
    name: name,
    planData: planDataJson,
    createdAt: t,
    updatedAt: updatedAt,
  );
}

String _routineJsonWithStart(DateTime startDate) {
  final r = WorkoutRoutine.empty().copyWith(
    startDate: startDate,
    weeks: WorkoutRoutine.defaultWeeks(),
  );
  return jsonEncode(r.toJson());
}

void main() {
  group('buildDashboardSnapshot', () {
    final now = DateTime(2025, 6, 15, 12);

    test('empty inputs yield empty sections and zero counts', () {
      final s = buildDashboardSnapshot(
        customers: const [],
        plans: const [],
        now: now,
        unknownClientLabel: '?',
        untitledWorkoutLabel: 'Untitled',
      );
      expect(s.hasError, isFalse);
      expect(s.clientCount, 0);
      expect(s.activePrograms, 0);
      expect(s.todayItems, isEmpty);
      expect(s.stalePlans, isEmpty);
      expect(s.customersWithoutPlan, isEmpty);
      expect(s.recentPlanCustomerId, isNull);
      expect(s.recentPlanId, isNull);
    });

    test('lists today plans matching calendar day', () {
      final start = DateTime(2025, 6, 15);
      final plan = _plan(
        id: 'p1',
        customerId: 'c1',
        name: 'Summer',
        updatedAt: now,
        planDataJson: _routineJsonWithStart(start),
      );
      final s = buildDashboardSnapshot(
        customers: [_customer(id: 'c1', name: 'Anna')],
        plans: [plan],
        now: now,
        unknownClientLabel: '?',
        untitledWorkoutLabel: 'Untitled',
      );
      expect(s.todayItems, hasLength(1));
      expect(s.todayItems.single.planId, 'p1');
      expect(s.todayItems.single.clientName, 'Anna');
      expect(s.todayItems.single.status, PlanSessionStatus.planned);
      expect(s.recentPlanCustomerId, 'c1');
      expect(s.recentPlanId, 'p1');
    });

    test('flags stale plans by updatedAt day threshold', () {
      final oldUpdate = now.subtract(const Duration(days: 20));
      final plan = _plan(
        id: 'p1',
        customerId: 'c1',
        name: 'Old',
        updatedAt: oldUpdate,
        planDataJson: _routineJsonWithStart(DateTime(2025, 1, 1)),
      );
      final s = buildDashboardSnapshot(
        customers: [_customer(id: 'c1', name: 'Bob')],
        plans: [plan],
        now: now,
        unknownClientLabel: '?',
        untitledWorkoutLabel: 'Untitled',
        stalePlanDays: 14,
      );
      expect(s.stalePlans, hasLength(1));
      expect(s.stalePlans.single.planId, 'p1');
    });

    test('customers without active plan (non-archived)', () {
      final s = buildDashboardSnapshot(
        customers: [
          _customer(id: 'c1', name: 'NoPlan'),
          _customer(id: 'c2', name: 'HasPlan'),
        ],
        plans: [
          _plan(
            id: 'p1',
            customerId: 'c2',
            name: 'X',
            updatedAt: now,
            planDataJson: _routineJsonWithStart(DateTime(2025, 6, 1)),
          ),
        ],
        now: now,
        unknownClientLabel: '?',
        untitledWorkoutLabel: 'Untitled',
      );
      expect(s.customersWithoutPlan, hasLength(1));
      expect(s.customersWithoutPlan.single.customerId, 'c1');
    });
  });

  group('CoachDashboardScreen', () {
    testWidgets('shows section titles when snapshot has content', (tester) async {
      final now = DateTime(2025, 6, 15, 12);
      final snap = buildDashboardSnapshot(
        customers: [_customer(id: 'c1', name: 'Anna')],
        plans: [
          _plan(
            id: 'p1',
            customerId: 'c1',
            name: 'Today plan',
            updatedAt: now,
            planDataJson: _routineJsonWithStart(DateTime(2025, 6, 15)),
          ),
        ],
        now: now,
        unknownClientLabel: '?',
        untitledWorkoutLabel: 'Untitled',
      );
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: CoachDashboardScreen(
            loadSnapshot: (_) async => snap,
            loadDataHealth: () async => null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Default test surface is tablet-wide → slimHub uses appointments title.
      expect(
        find.text("Today's appointments and sessions"),
        findsOneWidget,
      );
      expect(find.text('Today'), findsNothing);
      expect(find.text('Needs attention'), findsOneWidget);
      expect(find.text('Clients without a program'), findsOneWidget);
      expect(find.text('Plans to refresh'), findsOneWidget);
      expect(find.text('Open data health'), findsNothing);
      // Tablet/desktop (slimHub): shortcuts remain so Exercise library is reachable.
      expect(find.text('Management shortcuts'), findsOneWidget);
      expect(find.text('Exercise library'), findsOneWidget);
    });

    testWidgets('surfaces actionable data-health findings in Attention',
        (tester) async {
      final now = DateTime(2025, 6, 15, 12);
      final snap = buildDashboardSnapshot(
        customers: [_customer(id: 'c1', name: 'Anna')],
        plans: [
          _plan(
            id: 'p1',
            customerId: 'c1',
            name: 'Today plan',
            updatedAt: now,
            planDataJson: _routineJsonWithStart(DateTime(2025, 6, 15)),
          ),
        ],
        now: now,
        unknownClientLabel: '?',
        untitledWorkoutLabel: 'Untitled',
      );
      final report = DataQualityReport(
        findings: const [
          DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.error,
            message: 'Plan orphan-plan references missing customer',
            details: <String, dynamic>{
              'fieldPath': 'customerId',
              'targetId': 'missing-customer',
            },
          ),
          DataQualityFinding(
            ruleId: DataQualityRuleIds.preferencesDecode,
            severity: DataQualitySeverity.info,
            message: 'info should be filtered',
          ),
        ],
        scannedEntityCount: 2,
        generatedAt: DateTime.utc(2026, 10, 9),
      );
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: CoachDashboardScreen(
            loadSnapshot: (_) async => snap,
            loadDataHealth: () async => report,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 data issues need review'), findsOneWidget);
      expect(find.text('Open data health'), findsOneWidget);
      expect(find.text('info should be filtered'), findsNothing);
      expect(
        find.text('1 plan linked to a deleted client'),
        findsOneWidget,
      );
      expect(find.textContaining('orphan-plan'), findsNothing);
      expect(find.text('Fix broken links'), findsNothing);
    });
  });
}
