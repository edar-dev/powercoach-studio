import 'data_quality_finding.dart';
import 'data_quality_severity.dart';

/// Collapsed view of one or more identical [DataQualityFinding]s for dashboard
/// Attention previews (e.g. many children sharing the same orphan parentId).
class DataQualityFindingSummary {
  const DataQualityFindingSummary({
    required this.representative,
    required this.count,
  });

  final DataQualityFinding representative;
  final int count;

  DataQualitySeverity get severity => representative.severity;

  /// Prefixed count when [count] > 1 so coaches see a rollup instead of N
  /// identical raw scanner lines.
  String get previewMessage {
    if (count <= 1) return representative.message;
    return '$count× ${representative.message}';
  }
}

/// Groups actionable findings for compact UI.
///
/// Orphan soft-refs collapse by rule + fieldPath + targetId (many children →
/// one missing parent). Other findings collapse by rule + message.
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

String _summaryGroupKey(DataQualityFinding finding) {
  final details = finding.details;
  final fieldPath = details?['fieldPath']?.toString() ?? '';
  final targetId = details?['targetId']?.toString() ?? '';
  if (fieldPath.isNotEmpty && targetId.isNotEmpty) {
    return '${finding.ruleId}|$fieldPath|$targetId|${finding.severity.name}';
  }
  return '${finding.ruleId}|${finding.message}|${finding.severity.name}';
}

class _MutableFindingBucket {
  _MutableFindingBucket(this.representative) : count = 1;

  DataQualityFinding representative;
  int count;
}
