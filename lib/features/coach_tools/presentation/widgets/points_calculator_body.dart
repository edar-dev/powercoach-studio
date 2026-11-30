import 'package:flutter/material.dart';

import '../../../../core/theme/marketing_dark_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/strength_points.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';

/// Live calculator: bodyweight + sex + total → IPF GL / DOTS / Wilks.
class PointsCalculatorBody extends StatefulWidget {
  const PointsCalculatorBody({super.key});

  @override
  State<PointsCalculatorBody> createState() => _PointsCalculatorBodyState();
}

class _PointsCalculatorBodyState extends State<PointsCalculatorBody> {
  final _bodyweightController = TextEditingController();
  final _totalController = TextEditingController();
  StrengthDivision _division = StrengthDivision.male;

  @override
  void dispose() {
    _bodyweightController.dispose();
    _totalController.dispose();
    super.dispose();
  }

  String _formatPoints(double value) {
    // Display to two decimals — common for meet sheets / coach tools.
    return value.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final bodyweight = parseCoachToolNumber(_bodyweightController.text);
    final total = parseCoachToolNumber(_totalController.text);

    String? errorText;
    String? ipfText;
    String? dotsText;
    String? wilksText;

    final bodyweightEmpty = _bodyweightController.text.trim().isEmpty;
    final totalEmpty = _totalController.text.trim().isEmpty;

    if (!bodyweightEmpty && (bodyweight == null || bodyweight <= 0)) {
      errorText = l10n.coachToolsInvalidBodyweight;
    } else if (!totalEmpty && (total == null || total <= 0)) {
      errorText = l10n.coachToolsInvalidTotal;
    } else if (bodyweight != null && total != null) {
      final validation = validateStrengthPointsInputs(
        bodyweightKg: bodyweight,
        totalKg: total,
      );
      if (validation == 'bodyweight_out_of_range') {
        errorText = l10n.coachToolsInvalidBodyweight;
      } else if (validation == 'total_out_of_range') {
        errorText = l10n.coachToolsInvalidTotal;
      } else {
        ipfText = _formatPoints(
          calculateIpfGlPoints(
            bodyweightKg: bodyweight,
            totalKg: total,
            division: _division,
          ),
        );
        dotsText = _formatPoints(
          calculateDotsPoints(
            bodyweightKg: bodyweight,
            totalKg: total,
            division: _division,
          ),
        );
        wilksText = _formatPoints(
          calculateWilksPoints(
            bodyweightKg: bodyweight,
            totalKg: total,
            division: _division,
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CoachToolNumericField(
          label: l10n.coachToolsBodyweightLabel,
          controller: _bodyweightController,
          suffixText: l10n.coachToolsUnitKg,
          hint: '90',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        CoachToolNumericField(
          label: l10n.coachToolsTotalLabel,
          controller: _totalController,
          suffixText: l10n.coachToolsUnitKg,
          hint: '600',
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        _DivisionDropdown(
          label: l10n.coachToolsDivisionLabel,
          value: _division,
          maleLabel: l10n.coachToolsDivisionMale,
          femaleLabel: l10n.coachToolsDivisionFemale,
          onChanged: (v) => setState(() => _division = v),
        ),
        const SizedBox(height: 20),
        CoachToolResultCard(
          label: l10n.coachToolsIpfGlResultLabel,
          valueText: ipfText,
          hint: errorText == null ? l10n.coachToolsPointsFormulaHint : null,
          errorText: errorText,
        ),
        const SizedBox(height: 12),
        CoachToolResultCard(
          label: l10n.coachToolsDotsResultLabel,
          valueText: dotsText,
        ),
        const SizedBox(height: 12),
        CoachToolResultCard(
          label: l10n.coachToolsWilksResultLabel,
          valueText: wilksText,
          subtitle: wilksText != null ? l10n.coachToolsWilksClassicNote : null,
        ),
      ],
    );
  }
}

class _DivisionDropdown extends StatelessWidget {
  const _DivisionDropdown({
    required this.label,
    required this.value,
    required this.maleLabel,
    required this.femaleLabel,
    required this.onChanged,
  });

  final String label;
  final StrengthDivision value;
  final String maleLabel;
  final String femaleLabel;
  final ValueChanged<StrengthDivision> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
            color: MarketingDarkColors.slate300,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<StrengthDivision>(
          initialValue: value,
          items: [
            DropdownMenuItem(
              value: StrengthDivision.male,
              child: Text(maleLabel),
            ),
            DropdownMenuItem(
              value: StrengthDivision.female,
              child: Text(femaleLabel),
            ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
          dropdownColor: MarketingDarkColors.surface800,
          style: const TextStyle(
            color: MarketingDarkColors.text,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          iconEnabledColor: MarketingDarkColors.slate400,
          decoration: InputDecoration(
            filled: true,
            fillColor: MarketingDarkColors.surfaceInput,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius:
                  BorderRadius.circular(MarketingDarkColors.radiusXl),
              borderSide:
                  const BorderSide(color: MarketingDarkColors.borderSubtle),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius:
                  BorderRadius.circular(MarketingDarkColors.radiusXl),
              borderSide:
                  const BorderSide(color: MarketingDarkColors.borderSubtle),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius:
                  BorderRadius.circular(MarketingDarkColors.radiusXl),
              borderSide: const BorderSide(
                color: MarketingDarkColors.brandMid,
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
