import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/data_quality/data_quality.dart';
import 'package:powercoach_studio/core/sync/offline_models.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';

void main() {
  group('summarizeDataQualityFindings', () {
    test('collapses orphan parentIds by issue type across different targets',
        () {
      final findings = [
        for (var i = 0; i < 63; i++)
          DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.error,
            entityType: OfflineEntityType.customExercise,
            entityId: 'child-$i',
            message:
                'Orphan parentId="local_cex_${i % 2}" (no customExercise)',
            details: <String, dynamic>{
              'fieldPath': 'parentId',
              'targetCatalogId': 'customExercise',
              // Two distinct deleted parents — still one issue-type rollup.
              'targetId': i.isEven ? 'local_cex_a' : 'local_cex_b',
            },
          ),
      ];

      final summaries = summarizeDataQualityFindings(findings);
      expect(summaries, hasLength(1));
      expect(summaries.single.count, 63);
      expect(findingsHaveOrphanParentIds(findings), isTrue);
      expect(findingsHaveOrphanPlanCustomExerciseIds(findings), isFalse);
    });

    test('detects plan customExerciseId orphans for one-tap repair', () {
      final findings = [
        const DataQualityFinding(
          ruleId: DataQualityRuleIds.orphanReference,
          severity: DataQualitySeverity.warning,
          entityType: OfflineEntityType.workoutPlan,
          entityId: 'plan-1',
          message:
              'Orphan customExerciseId="local_cex_gone" in planData.mobilityItems[]',
          details: <String, dynamic>{
            'fieldPath': 'planData.mobilityItems[].customExerciseId',
            'targetId': 'local_cex_gone',
          },
        ),
      ];
      expect(findingsHaveOrphanPlanCustomExerciseIds(findings), isTrue);
      expect(findingsHaveOrphanParentIds(findings), isFalse);
    });

    test('keeps prefs orphans separate from library parentId orphans', () {
      const parentOrphan = DataQualityFinding(
        ruleId: DataQualityRuleIds.orphanReference,
        severity: DataQualitySeverity.error,
        entityType: OfflineEntityType.customExercise,
        entityId: 'child-a',
        message: 'Orphan parentId="gone-a" (no customExercise)',
        details: <String, dynamic>{
          'fieldPath': 'parentId',
          'targetId': 'gone-a',
        },
      );
      const prefsOrphan = DataQualityFinding(
        ruleId: DataQualityRuleIds.orphanReference,
        severity: DataQualitySeverity.warning,
        message: 'Orphan customExercise id="gone-b" in preferences.pins',
        details: <String, dynamic>{
          'fieldPath': 'pinned_exercise_ids_json_v1',
          'targetId': 'gone-b',
          'source': 'preferences',
        },
      );

      final summaries =
          summarizeDataQualityFindings([parentOrphan, prefsOrphan, parentOrphan]);
      expect(summaries, hasLength(2));
      expect(summaries.first.count, 2);
      expect(summaries.first.severity, DataQualitySeverity.error);
      expect(summaries.last.count, 1);
    });

    test('sorts error groups before warnings and larger counts first', () {
      final findings = [
        const DataQualityFinding(
          ruleId: DataQualityRuleIds.orphanReference,
          severity: DataQualitySeverity.warning,
          message: 'warn many',
          details: <String, dynamic>{
            'fieldPath': 'planData.exercises[].customExerciseId',
            'targetId': 'x',
          },
        ),
        const DataQualityFinding(
          ruleId: DataQualityRuleIds.orphanReference,
          severity: DataQualitySeverity.warning,
          message: 'warn many',
          details: <String, dynamic>{
            'fieldPath': 'planData.exercises[].customExerciseId',
            'targetId': 'x',
          },
        ),
        const DataQualityFinding(
          ruleId: DataQualityRuleIds.orphanReference,
          severity: DataQualitySeverity.error,
          message: 'err once',
          details: <String, dynamic>{
            'fieldPath': 'parentId',
            'targetId': 'y',
          },
        ),
      ];

      final summaries = summarizeDataQualityFindings(findings);
      expect(summaries.first.severity, DataQualitySeverity.error);
      expect(summaries.last.count, 2);
    });
  });

  group('localizedPreviewMessage', () {
    late AppLocalizations it;
    late AppLocalizations en;

    setUpAll(() async {
      it = await AppLocalizations.delegate.load(const Locale('it'));
      en = await AppLocalizations.delegate.load(const Locale('en'));
    });

    test('orphan parent folder uses coach-facing Italian copy without ids', () {
      const summary = DataQualityFindingSummary(
        representative: DataQualityFinding(
          ruleId: DataQualityRuleIds.orphanReference,
          severity: DataQualitySeverity.error,
          entityType: OfflineEntityType.customExercise,
          entityId: 'child-1',
          message: 'Orphan parentId="local_cex_gone" (no customExercise)',
          details: <String, dynamic>{
            'fieldPath': 'parentId',
            'targetId': 'local_cex_gone',
          },
        ),
        count: 63,
      );

      final message = summary.localizedPreviewMessage(it);
      expect(message, '63 esercizi collegati a una cartella eliminata');
      expect(message.contains('local_cex'), isFalse);
      expect(message.toLowerCase().contains('orphan'), isFalse);
      expect(summary.localizedPreviewMessage(en),
          '63 exercises linked to a deleted folder');
    });

    test('prefs orphans and plan exercise orphans get distinct copy', () {
      const prefs = DataQualityFindingSummary(
        representative: DataQualityFinding(
          ruleId: DataQualityRuleIds.orphanReference,
          severity: DataQualitySeverity.warning,
          message: 'Orphan customExercise id="x" in preferences.pins',
          details: <String, dynamic>{
            'fieldPath': 'pinned_exercise_ids_json_v1',
            'source': 'preferences',
            'targetId': 'x',
          },
        ),
        count: 2,
      );
      const plan = DataQualityFindingSummary(
        representative: DataQualityFinding(
          ruleId: DataQualityRuleIds.orphanReference,
          severity: DataQualitySeverity.warning,
          message: 'Orphan customExerciseId="y" in planData.exercises[]',
          details: <String, dynamic>{
            'fieldPath': 'planData.exercises[].customExerciseId',
            'targetId': 'y',
          },
        ),
        count: 1,
      );

      expect(
        prefs.localizedPreviewMessage(it),
        '2 esercizi eliminati ancora nei pin o recenti',
      );
      expect(
        plan.localizedPreviewMessage(it),
        '1 esercizio eliminato ancora usato in una scheda',
      );
    });
  });
}
