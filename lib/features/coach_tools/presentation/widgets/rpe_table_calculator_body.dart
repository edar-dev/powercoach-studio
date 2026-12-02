import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_m3_theme.dart';
import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/coach_tool_query_prefill.dart';
import '../../domain/rpe_conversion_table.dart';
import '../../domain/rpe_percent_1rm.dart';
import 'coach_tool_labeled_dropdown.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_rpe_reps_fields.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';

/// Interactive %1RM ↔ RPE ↔ reps converter with a reference grid.
class RpeTableCalculatorBody extends StatefulWidget {
  const RpeTableCalculatorBody({
    super.key,
    this.queryPrefill,
  });

  /// Optional deep-link prefill (`reps`, `rpe`, `pct` / `percent`).
  final CoachToolQueryPrefill? queryPrefill;

  @override
  State<RpeTableCalculatorBody> createState() => _RpeTableCalculatorBodyState();
}

class _RpeTableCalculatorBodyState extends State<RpeTableCalculatorBody> {
  late final TextEditingController _percentController;

  RpeTableLookupMode _mode = RpeTableLookupMode.percentFromRpeReps;
  int _reps = 5;
  double _rpe = 8.0;
  late int _maxReps;

  @override
  void initState() {
    super.initState();
    _maxReps = CoachToolsPrefsStore.current.rpeTableMaxReps;
    final prefill = widget.queryPrefill;
    final pct = prefill?.percentOfOneRm;
    _percentController = TextEditingController(
      text: pct != null ? formatPercentOfOneRm(pct / 100.0) : '80',
    );
    if (prefill?.reps != null) _reps = prefill!.reps!;
    if (prefill?.rpe != null) _rpe = prefill!.rpe!;
    if (pct != null) {
      // pct+rpe (no reps) → find reps; otherwise default to nearest RPE.
      _mode = prefill?.rpe != null && prefill?.reps == null
          ? RpeTableLookupMode.repsFromPercentRpe
          : RpeTableLookupMode.rpeFromPercentReps;
    }
  }

  @override
  void dispose() {
    _percentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final needsPercent = _mode != RpeTableLookupMode.percentFromRpeReps;
    final percentRaw = parseCoachToolNumber(_percentController.text);
    final percentEmpty = _percentController.text.trim().isEmpty;

    String? errorText;
    RpeTableLookupResult? lookup;

    if (needsPercent) {
      if (percentEmpty) {
        // Keep result empty until the coach types a percent.
      } else if (percentRaw == null) {
        errorText = l10n.coachToolsInvalidPercentOfOneRm;
      } else {
        final validation = validatePercentOfOneRmInput(percentRaw);
        if (validation != null) {
          errorText = l10n.coachToolsInvalidPercentOfOneRm;
        }
      }
    }

    if (errorText == null) {
      switch (_mode) {
        case RpeTableLookupMode.percentFromRpeReps:
          lookup = lookupPercentFromRpeReps(reps: _reps, rpe: _rpe);
        case RpeTableLookupMode.rpeFromPercentReps:
          if (percentRaw != null && !percentEmpty) {
            lookup = nearestRpeForPercent(
              reps: _reps,
              targetPercent: percentRaw,
            );
          }
        case RpeTableLookupMode.repsFromPercentRpe:
          if (percentRaw != null && !percentEmpty) {
            lookup = nearestRepsForPercent(
              rpe: _rpe,
              targetPercent: percentRaw,
              maxReps: kMaxReps,
            );
          }
      }
    }

    // Expand the grid when the lookup lands past the selected max-reps filter
    // so the highlighted cell stays visible.
    final tableMaxReps = () {
      final needed = lookup?.reps ?? _maxReps;
      return needed > _maxReps ? needed.clamp(kMinReps, kMaxReps) : _maxReps;
    }();
    final tableCells = buildRpePercentTable(maxReps: tableMaxReps);
    final highlightReps = lookup?.reps;
    final highlightRpe = lookup?.rpe;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CoachToolSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CoachToolLabeledDropdown<RpeTableLookupMode>(
                label: l10n.coachToolsRpeTableModeLabel,
                value: _mode,
                items: [
                  DropdownMenuItem(
                    value: RpeTableLookupMode.percentFromRpeReps,
                    child: Text(l10n.coachToolsRpeTableModePercent),
                  ),
                  DropdownMenuItem(
                    value: RpeTableLookupMode.rpeFromPercentReps,
                    child: Text(l10n.coachToolsRpeTableModeRpe),
                  ),
                  DropdownMenuItem(
                    value: RpeTableLookupMode.repsFromPercentRpe,
                    child: Text(l10n.coachToolsRpeTableModeReps),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _mode = v);
                },
              ),
              const SizedBox(height: 14),
              if (_mode == RpeTableLookupMode.percentFromRpeReps)
                CoachToolRpeRepsFields(
                  repsLabel: l10n.coachToolsRepsLabel,
                  rpeLabel: l10n.coachToolsRpeLabel,
                  reps: _reps,
                  rpe: _rpe,
                  onRepsChanged: (v) => setState(() => _reps = v),
                  onRpeChanged: (v) => setState(() => _rpe = v),
                )
              else if (_mode == RpeTableLookupMode.rpeFromPercentReps) ...[
                CoachToolNumericField(
                  label: l10n.coachToolsPercentOfOneRmLabel,
                  controller: _percentController,
                  suffixText: '%',
                  hint: '80',
                  debounce: kCoachToolNumericDebounce,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 14),
                CoachToolLabeledDropdown<int>(
                  label: l10n.coachToolsRepsLabel,
                  value: _reps,
                  items: [
                    for (var r = kMinReps; r <= kMaxReps; r++)
                      DropdownMenuItem(value: r, child: Text('$r')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _reps = v);
                  },
                ),
              ] else ...[
                CoachToolNumericField(
                  label: l10n.coachToolsPercentOfOneRmLabel,
                  controller: _percentController,
                  suffixText: '%',
                  hint: '80',
                  debounce: kCoachToolNumericDebounce,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 14),
                CoachToolLabeledDropdown<double>(
                  label: l10n.coachToolsRpeLabel,
                  value: _rpe,
                  items: [
                    for (final option in kRpeHalfStepOptions)
                      DropdownMenuItem(
                        value: option,
                        child: Text(formatRpeLabel(option)),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _rpe = v);
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultCard(
          label: _resultLabel(l10n),
          valueText: lookup == null
              ? null
              : _resultValueText(l10n, lookup),
          subtitle: lookup == null ? null : _resultSubtitle(l10n, lookup),
          errorText: errorText,
          hint: errorText == null ? l10n.coachToolsFormulaHint : null,
          footer: lookup == null
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_mode != RpeTableLookupMode.percentFromRpeReps &&
                        !lookup.matchedExactly)
                      _NearestMatchWarning(
                        text: l10n.coachToolsRpeTableNearestNote,
                        detail: l10n.coachToolsRpeTableNearestDetail(
                          formatPercentOfOneRm(lookup.fractionOfOneRm),
                        ),
                      ),
                    CoachToolShareButton(
                      shareText: buildCoachToolShareText(
                        label: _resultLabel(l10n),
                        value: _resultValueText(l10n, lookup),
                        subtitle: _resultSubtitle(l10n, lookup),
                      ),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 24),
        CoachToolLabeledDropdown<int>(
          label: l10n.coachToolsRpeTableMaxRepsLabel,
          value: _maxReps,
          items: [
            for (final n in kRpeTableMaxRepOptions)
              DropdownMenuItem(value: n, child: Text('$n')),
          ],
          onChanged: (v) {
            if (v == null) return;
            setState(() => _maxReps = v);
            CoachToolsPrefsStore.current.setRpeTableMaxReps(v);
          },
        ),
        const SizedBox(height: 14),
        _RpePercentReferenceTable(
          label: l10n.coachToolsRpeTableGridLabel,
          cells: tableCells,
          rpeColumns: kRpeHalfStepOptions,
          maxReps: tableMaxReps,
          highlightReps: highlightReps,
          highlightRpe: highlightRpe,
          repsHeader: l10n.coachToolsRepsLabel,
          hint: l10n.coachToolsRpeTableGridHint,
        ),
      ],
    );
  }

  String _resultLabel(AppLocalizations l10n) {
    switch (_mode) {
      case RpeTableLookupMode.percentFromRpeReps:
        return l10n.coachToolsPercentOfOneRmLabel;
      case RpeTableLookupMode.rpeFromPercentReps:
        return l10n.coachToolsRpeLabel;
      case RpeTableLookupMode.repsFromPercentRpe:
        return l10n.coachToolsRepsLabel;
    }
  }

  String _resultValueText(AppLocalizations l10n, RpeTableLookupResult lookup) {
    switch (_mode) {
      case RpeTableLookupMode.percentFromRpeReps:
        return l10n.coachToolsPercentValue(
          formatPercentOfOneRm(lookup.fractionOfOneRm),
        );
      case RpeTableLookupMode.rpeFromPercentReps:
        return formatRpeLabel(lookup.rpe);
      case RpeTableLookupMode.repsFromPercentRpe:
        return '${lookup.reps}';
    }
  }

  String _resultSubtitle(AppLocalizations l10n, RpeTableLookupResult lookup) {
    final pct = formatPercentOfOneRm(lookup.fractionOfOneRm);
    final rpe = formatRpeLabel(lookup.rpe);
    return l10n.coachToolsRpeTableMatchLine(
      '${lookup.reps}',
      rpe,
      pct,
    );
  }
}

class _NearestMatchWarning extends StatelessWidget {
  const _NearestMatchWarning({
    required this.text,
    required this.detail,
  });

  final String text;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: StitchM3Theme.warning.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: StitchM3Theme.warning.withValues(alpha: 0.55),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            size: 18,
            color: StitchM3Theme.warning,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: StitchM3Theme.warning,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: StitchMobileColors.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Horizontally scrollable %1RM grid (rows = reps, columns = RPE).
class _RpePercentReferenceTable extends StatelessWidget {
  const _RpePercentReferenceTable({
    required this.label,
    required this.cells,
    required this.rpeColumns,
    required this.maxReps,
    required this.repsHeader,
    required this.hint,
    this.highlightReps,
    this.highlightRpe,
  });

  final String label;
  final List<RpePercentTableCell> cells;
  final List<double> rpeColumns;
  final int maxReps;
  final String repsHeader;
  final String hint;
  final int? highlightReps;
  final double? highlightRpe;

  static const double _cornerWidth = 44;
  static const double _cellWidth = 52;
  static const double _rowHeight = 36;
  static const int _maxViewportRows = 10;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final byKey = <String, RpePercentTableCell>{
      for (final cell in cells) _key(cell.reps, cell.rpe): cell,
    };
    final rowCount = maxReps - kMinReps + 1;
    final tableWidth = _cornerWidth + rpeColumns.length * _cellWidth;
    final viewportHeight =
        (rowCount.clamp(1, _maxViewportRows) * _rowHeight).toDouble();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: StitchMobileColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(StitchMobileColors.radiusXl),
        border: Border.all(
          color: StitchM3Theme.accent.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: StitchMobileColors.primary,
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: tableWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: _cornerWidth,
                        child: Text(
                          repsHeader.toUpperCase(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: StitchMobileColors.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                      for (final rpe in rpeColumns)
                        SizedBox(
                          width: _cellWidth,
                          child: Text(
                            formatRpeLabel(rpe),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: _isHighlightedRpe(rpe)
                                  ? StitchMobileColors.primary
                                  : StitchMobileColors.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: viewportHeight,
                    width: tableWidth,
                    child: ListView.builder(
                      primary: false,
                      itemExtent: _rowHeight,
                      itemCount: rowCount,
                      // Nested under shell ListView — own vertical scroll when
                      // the grid exceeds [_maxViewportRows].
                      physics: rowCount > _maxViewportRows
                          ? const ClampingScrollPhysics()
                          : const NeverScrollableScrollPhysics(),
                      itemBuilder: (context, index) {
                        final reps = kMinReps + index;
                        return RepaintBoundary(
                          child: SizedBox(
                            height: _rowHeight,
                            child: Row(
                              children: [
                                SizedBox(
                                  width: _cornerWidth,
                                  child: Text(
                                    '$reps',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      color: _isHighlightedReps(reps)
                                          ? Colors.white
                                          : StitchMobileColors.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                for (final rpe in rpeColumns)
                                  _PercentCell(
                                    width: _cellWidth,
                                    text: formatPercentOfOneRm(
                                      byKey[_key(reps, rpe)]!.fractionOfOneRm,
                                    ),
                                    highlighted: _isHighlightedCell(reps, rpe),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            hint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: StitchMobileColors.outline,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  String _key(int reps, double rpe) => '$reps@${rpe.toStringAsFixed(1)}';

  bool _isHighlightedReps(int reps) =>
      highlightReps != null && highlightReps == reps;

  bool _isHighlightedRpe(double rpe) =>
      highlightRpe != null && (highlightRpe! - rpe).abs() < 1e-9;

  bool _isHighlightedCell(int reps, double rpe) =>
      _isHighlightedReps(reps) && _isHighlightedRpe(rpe);
}

class _PercentCell extends StatelessWidget {
  const _PercentCell({
    required this.width,
    required this.text,
    required this.highlighted,
  });

  final double width;
  final String text;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: width,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        alignment: Alignment.center,
        decoration: highlighted
            ? BoxDecoration(
                color: StitchM3Theme.accent.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: StitchMobileColors.primary.withValues(alpha: 0.7),
                ),
              )
            : null,
        child: Text(
          text,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: highlighted ? Colors.white : StitchMobileColors.onSurfaceVariant,
            fontWeight: highlighted ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
