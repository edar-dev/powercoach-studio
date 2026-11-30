import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/data_quality/data_quality.dart';
import 'package:powercoach_studio/core/sync/offline_models.dart';

void main() {
  group('summarizeDataQualityFindings', () {
    test('collapses identical orphan parentId target into one rollup', () {
      final findings = [
        for (var i = 0; i < 63; i++)
          DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.error,
            entityType: OfflineEntityType.customExercise,
            entityId: 'child-$i',
            message:
                'Orphan parentId="local_cex_gone" (no customExercise)',
            details: const <String, dynamic>{
              'fieldPath': 'parentId',
              'targetCatalogId': 'customExercise',
              'targetId': 'local_cex_gone',
            },
          ),
      ];

      final summaries = summarizeDataQualityFindings(findings);
      expect(summaries, hasLength(1));
      expect(summaries.single.count, 63);
      expect(
        summaries.single.previewMessage,
        '63× Orphan parentId="local_cex_gone" (no customExercise)',
      );
    });

    test('keeps distinct target ids as separate groups', () {
      const a = DataQualityFinding(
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
      const b = DataQualityFinding(
        ruleId: DataQualityRuleIds.orphanReference,
        severity: DataQualitySeverity.error,
        entityType: OfflineEntityType.customExercise,
        entityId: 'child-b',
        message: 'Orphan parentId="gone-b" (no customExercise)',
        details: <String, dynamic>{
          'fieldPath': 'parentId',
          'targetId': 'gone-b',
        },
      );

      final summaries = summarizeDataQualityFindings([a, b, a]);
      expect(summaries, hasLength(2));
      expect(summaries.map((s) => s.count).toSet(), {2, 1});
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
}
