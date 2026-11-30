import '../../l10n/app_localizations.dart';
import '../settings/settings_prefs_keys.dart';
import '../sync/offline_models.dart';
import 'data_quality_finding.dart';
import 'data_quality_rule_ids.dart';
import 'data_quality_severity.dart';

/// Collapsed view of one or more identical [DataQualityFinding]s for dashboard
/// Attention previews (e.g. many children sharing orphan parent folders).
class DataQualityFindingSummary {
  const DataQualityFindingSummary({
    required this.representative,
    required this.count,
  });

  final DataQualityFinding representative;
  final int count;

  DataQualitySeverity get severity => representative.severity;

  /// Debug / fallback rollup of the raw scanner message (may include ids).
  /// Prefer [localizedPreviewMessage] in coach-facing UI.
  String get previewMessage {
    if (count <= 1) return representative.message;
    return '$count× ${representative.message}';
  }

  /// Coach-facing Italian/English copy without raw entity ids.
  String localizedPreviewMessage(AppLocalizations l10n) {
    final finding = representative;
    final details = finding.details;
    final fieldPath = details?['fieldPath']?.toString() ?? '';
    final source = details?['source']?.toString() ?? '';

    if (finding.ruleId == DataQualityRuleIds.orphanReference) {
      if (source == 'preferences' ||
          fieldPath == SettingsPrefsKeys.pinnedExerciseIdsJson ||
          fieldPath == SettingsPrefsKeys.recentExerciseIdsJson) {
        return l10n.dataQualityOrphanPinRecent(count);
      }
      if (fieldPath == 'parentId' &&
          finding.entityType == OfflineEntityType.customExercise) {
        return l10n.dataQualityOrphanParentFolder(count);
      }
      if (fieldPath.contains('customExerciseId')) {
        return l10n.dataQualityOrphanPlanExercise(count);
      }
      if (fieldPath == 'customerId' || fieldPath.contains('customer')) {
        return l10n.dataQualityOrphanCustomerLink(count);
      }
      return l10n.dataQualityOrphanGeneric(count);
    }

    switch (finding.ruleId) {
      case DataQualityRuleIds.planDataDecode:
        return l10n.dataQualityPlanDecodeIssue(count);
      case DataQualityRuleIds.planDataEmptyWeeks:
        return l10n.dataQualityPlanEmptyWeeks(count);
      case DataQualityRuleIds.emptyId:
        return l10n.dataQualityEmptyId(count);
      case DataQualityRuleIds.parentCycle:
        return l10n.dataQualityParentCycle(count);
      case DataQualityRuleIds.unknownType:
      case DataQualityRuleIds.backupTypeMismatch:
        return l10n.dataQualityUnknownType(count);
      case DataQualityRuleIds.preferencesDecode:
        return l10n.dataQualityPreferencesDecode(count);
      default:
        return l10n.dataQualityIssueGeneric(count);
    }
  }
}

/// Groups actionable findings for compact UI.
///
/// Soft-ref orphans collapse by **issue type** (rule + fieldPath + source),
/// not by raw target id, so coaches see one rolled-up line per problem class.
List<DataQualityFindingSummary> summarizeDataQualityFindings(
  Iterable<DataQualityFinding> findings,
) {
  final buckets = <String, _MutableFindingBucket>{};

  for (final finding in findings) {
    final key = _summaryGroupKey(finding);
    final existing = buckets[key];
    if (existing == null) {
      buckets[key] = _MutableFindingBucket(finding);
    } else {
      existing.count++;
      // Prefer error representative when severities differ in one bucket.
      if (finding.severity.index > existing.representative.severity.index) {
        existing.representative = finding;
      }
    }
  }

  final summaries = buckets.values
      .map(
        (b) => DataQualityFindingSummary(
          representative: b.representative,
          count: b.count,
        ),
      )
      .toList();

  summaries.sort((a, b) {
    final bySeverity =
        b.severity.index.compareTo(a.severity.index);
    if (bySeverity != 0) return bySeverity;
    return b.count.compareTo(a.count);
  });
  return summaries;
}

/// True when [findings] include auto-fixable orphan customExercise parentIds.
bool findingsHaveOrphanParentIds(Iterable<DataQualityFinding> findings) {
  for (final finding in findings) {
    if (finding.ruleId != DataQualityRuleIds.orphanReference) continue;
    if (finding.entityType != OfflineEntityType.customExercise) continue;
    final entityId = finding.entityId?.trim() ?? '';
    if (entityId.isEmpty) continue;
    final details = finding.details;
    if (details == null) continue;
    if (details['source'] == 'preferences') continue;
    if (details['fieldPath']?.toString() != 'parentId') continue;
    return true;
  }
  return false;
}

/// True when [findings] include auto-fixable orphan plan `customExerciseId`s.
bool findingsHaveOrphanPlanCustomExerciseIds(
  Iterable<DataQualityFinding> findings,
) {
  for (final finding in findings) {
    if (finding.ruleId != DataQualityRuleIds.orphanReference) continue;
    if (finding.entityType != OfflineEntityType.workoutPlan) continue;
    final entityId = finding.entityId?.trim() ?? '';
    if (entityId.isEmpty) continue;
    final details = finding.details;
    if (details == null) continue;
    if (details['source'] == 'preferences') continue;
    final fieldPath = details['fieldPath']?.toString() ?? '';
    if (!fieldPath.contains('customExerciseId')) continue;
    return true;
  }
  return false;
}

String _summaryGroupKey(DataQualityFinding finding) {
  final details = finding.details;
  final fieldPath = details?['fieldPath']?.toString() ?? '';
  final source = details?['source']?.toString() ?? '';
  if (fieldPath.isNotEmpty) {
    // Roll up by issue type — do not split on targetId (raw folder ids).
    return '${finding.ruleId}|$fieldPath|$source|${finding.severity.name}';
  }
  return '${finding.ruleId}|${finding.message}|${finding.severity.name}';
}

class _MutableFindingBucket {
  _MutableFindingBucket(this.representative) : count = 1;

  DataQualityFinding representative;
  int count;
}
