import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/data_quality/data_quality.dart';
import 'package:powercoach_studio/core/settings/settings_prefs_keys.dart';
import 'package:powercoach_studio/core/sync/offline_models.dart';
import 'package:powercoach_studio/features/exercise_library/data/custom_exercise_repository.dart';
import 'package:powercoach_studio/features/exercise_library/data/pinned_exercises_store.dart';
import 'package:powercoach_studio/features/exercise_library/data/recent_exercises_store.dart';
import 'package:powercoach_studio/features/settings/presentation/data_health_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeExerciseRepo extends CustomExerciseRepository {
  Set<String>? lastOnlyEntityIds;
  int clearResult = 0;

  @override
  Future<int> clearOrphanParentIds({Set<String>? onlyEntityIds}) async {
    lastOnlyEntityIds = onlyEntityIds;
    return clearResult;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('DataHealthController.preferenceOrphanTargetIds', () {
    test('collects unique prefs orphan target ids only', () {
      final report = DataQualityReport(
        scannedEntityCount: 0,
        generatedAt: DateTime.utc(2026, 1, 1),
        findings: [
          const DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.warning,
            message: 'prefs orphan a',
            details: <String, dynamic>{
              'source': 'preferences',
              'targetId': 'ghost-a',
              'fieldPath': SettingsPrefsKeys.pinnedExerciseIdsJson,
            },
          ),
          const DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.warning,
            message: 'prefs orphan a duplicate',
            details: <String, dynamic>{
              'source': 'preferences',
              'targetId': 'ghost-a',
              'fieldPath': SettingsPrefsKeys.recentExerciseIdsJson,
            },
          ),
          const DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.warning,
            message: 'entity fk orphan — must be ignored',
            entityId: 'plan-1',
            details: <String, dynamic>{
              'targetId': 'ghost-entity',
              'fieldPath': 'payload.exerciseId',
            },
          ),
          const DataQualityFinding(
            ruleId: DataQualityRuleIds.preferencesDecode,
            severity: DataQualitySeverity.info,
            message: 'decode issue',
            details: <String, dynamic>{
              'source': 'preferences',
              'fieldPath': SettingsPrefsKeys.pinnedExerciseIdsJson,
            },
          ),
          const DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.warning,
            message: 'prefs orphan b',
            details: <String, dynamic>{
              'source': 'preferences',
              'targetId': 'ghost-b',
            },
          ),
          const DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.warning,
            message: 'prefs orphan missing target',
            details: <String, dynamic>{
              'source': 'preferences',
            },
          ),
        ],
      );

      expect(
        DataHealthController.preferenceOrphanTargetIds(report),
        {'ghost-a', 'ghost-b'},
      );
      expect(DataHealthController.hasPreferenceOrphans(report), isTrue);
    });

    test('returns empty when no prefs orphans', () {
      final report = DataQualityReport(
        scannedEntityCount: 1,
        generatedAt: DateTime.utc(2026, 1, 1),
        findings: const [
          DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.warning,
            message: 'entity orphan',
            details: <String, dynamic>{
              'targetId': 'x',
              'fieldPath': 'payload.exerciseId',
            },
          ),
        ],
      );
      expect(DataHealthController.preferenceOrphanTargetIds(report), isEmpty);
      expect(DataHealthController.hasPreferenceOrphans(report), isFalse);
    });
  });

  group('DataHealthController.clearPreferencesOrphans', () {
    test('removes orphan ids from pin and recent stores only', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SettingsPrefsKeys.pinnedExerciseIdsJson:
            jsonEncode(['keep-pin', 'ghost-a', 'ghost-b']),
        SettingsPrefsKeys.recentExerciseIdsJson:
            jsonEncode(['ghost-a', 'keep-recent', 'ghost-c']),
      });

      final report = DataQualityReport(
        scannedEntityCount: 0,
        generatedAt: DateTime.utc(2026, 1, 1),
        findings: const [
          DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.warning,
            message: 'a',
            details: <String, dynamic>{
              'source': 'preferences',
              'targetId': 'ghost-a',
            },
          ),
          DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.warning,
            message: 'b',
            details: <String, dynamic>{
              'source': 'preferences',
              'targetId': 'ghost-b',
            },
          ),
          DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.warning,
            message: 'entity orphan ignored',
            details: <String, dynamic>{
              'targetId': 'keep-pin',
              'fieldPath': 'payload.x',
            },
          ),
        ],
      );

      final controller = DataHealthController();
      final cleared = await controller.clearPreferencesOrphans(report);

      expect(cleared, 2);
      expect(
        await PinnedExercisesStore.instance.getPinnedIds(),
        {'keep-pin'},
      );
      expect(
        await RecentExercisesStore.instance.getRecentIds(),
        ['keep-recent', 'ghost-c'],
      );
    });

    test('returns 0 and leaves stores untouched when no prefs orphans', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SettingsPrefsKeys.pinnedExerciseIdsJson: jsonEncode(['keep']),
        SettingsPrefsKeys.recentExerciseIdsJson: jsonEncode(['keep']),
      });

      final report = DataQualityReport(
        scannedEntityCount: 0,
        generatedAt: DateTime.utc(2026, 1, 1),
        findings: const [
          DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.warning,
            message: 'entity orphan',
            details: <String, dynamic>{
              'targetId': 'keep',
              'fieldPath': 'payload.exerciseId',
            },
          ),
        ],
      );

      final cleared =
          await DataHealthController().clearPreferencesOrphans(report);

      expect(cleared, 0);
      expect(await PinnedExercisesStore.instance.getPinnedIds(), {'keep'});
      expect(await RecentExercisesStore.instance.getRecentIds(), ['keep']);
      expect(DataHealthController.hasPreferenceOrphans(report), isFalse);
    });
  });

  group('DataHealthController.orphanParentIdEntityIds', () {
    test('collects customExercise parentId orphan entity ids only', () {
      final report = DataQualityReport(
        scannedEntityCount: 3,
        generatedAt: DateTime.utc(2026, 1, 1),
        findings: const [
          DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.error,
            entityType: OfflineEntityType.customExercise,
            entityId: 'child-a',
            message: 'Orphan parentId="gone" (no customExercise)',
            details: <String, dynamic>{
              'fieldPath': 'parentId',
              'targetCatalogId': 'customExercise',
              'targetId': 'gone',
            },
          ),
          DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.error,
            entityType: OfflineEntityType.customExercise,
            entityId: 'child-b',
            message: 'Orphan parentId="gone" (no customExercise)',
            details: <String, dynamic>{
              'fieldPath': 'parentId',
              'targetId': 'gone',
            },
          ),
          DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.warning,
            entityType: OfflineEntityType.workoutPlan,
            entityId: 'plan-1',
            message: 'plan orphan ignored',
            details: <String, dynamic>{
              'fieldPath': 'planData.exercises[].customExerciseId',
              'targetId': 'gone',
            },
          ),
          DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.warning,
            message: 'prefs orphan ignored',
            details: <String, dynamic>{
              'source': 'preferences',
              'fieldPath': SettingsPrefsKeys.pinnedExerciseIdsJson,
              'targetId': 'gone',
            },
          ),
        ],
      );

      expect(
        DataHealthController.orphanParentIdEntityIds(report),
        {'child-a', 'child-b'},
      );
      expect(DataHealthController.hasOrphanParentIds(report), isTrue);
    });
  });

  group('DataHealthController.clearOrphanParentIds', () {
    test('delegates entity ids to repository and returns update count',
        () async {
      final repo = _FakeExerciseRepo()..clearResult = 2;
      final report = DataQualityReport(
        scannedEntityCount: 2,
        generatedAt: DateTime.utc(2026, 1, 1),
        findings: const [
          DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.error,
            entityType: OfflineEntityType.customExercise,
            entityId: 'child-a',
            message: 'orphan',
            details: <String, dynamic>{
              'fieldPath': 'parentId',
              'targetId': 'gone',
            },
          ),
          DataQualityFinding(
            ruleId: DataQualityRuleIds.orphanReference,
            severity: DataQualitySeverity.error,
            entityType: OfflineEntityType.customExercise,
            entityId: 'child-b',
            message: 'orphan',
            details: <String, dynamic>{
              'fieldPath': 'parentId',
              'targetId': 'gone',
            },
          ),
        ],
      );

      final cleared = await DataHealthController(exerciseRepo: repo)
          .clearOrphanParentIds(report);

      expect(cleared, 2);
      expect(repo.lastOnlyEntityIds, {'child-a', 'child-b'});
    });

    test('returns 0 when no parentId orphans', () async {
      final repo = _FakeExerciseRepo()..clearResult = 99;
      final report = DataQualityReport(
        scannedEntityCount: 0,
        generatedAt: DateTime.utc(2026, 1, 1),
        findings: const [],
      );

      final cleared = await DataHealthController(exerciseRepo: repo)
          .clearOrphanParentIds(report);

      expect(cleared, 0);
      expect(repo.lastOnlyEntityIds, isNull);
    });
  });
}
