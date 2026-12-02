import 'package:flutter/material.dart';

import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/meet_setup.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_list_card.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';
import 'coach_tool_text_field.dart';

/// Live form: meet rack heights, grips, and equipment notes (device-local).
class MeetSetupCalculatorBody extends StatefulWidget {
  const MeetSetupCalculatorBody({super.key});

  @override
  State<MeetSetupCalculatorBody> createState() =>
      _MeetSetupCalculatorBodyState();
}

class _MeetSetupCalculatorBodyState extends State<MeetSetupCalculatorBody> {
  final _squatHeightController = TextEditingController();
  final _benchHeightController = TextEditingController();
  final _squatGripController = TextEditingController();
  final _benchGripController = TextEditingController();
  final _notesController = TextEditingController();
  bool _hydrated = false;

  @override
  void initState() {
    super.initState();
    _hydrateFromPrefs();
  }

  Future<void> _hydrateFromPrefs() async {
    final store = CoachToolsPrefsStore.current;
    if (!store.isLoaded) {
      await store.load();
    }
    if (!mounted) return;
    final card = store.meetSetup;
    _squatHeightController.text = card.squatRackHeightCm == null
        ? ''
        : _formatHeight(card.squatRackHeightCm!);
    _benchHeightController.text = card.benchRackHeightCm == null
        ? ''
        : _formatHeight(card.benchRackHeightCm!);
    _squatGripController.text = card.squatGrip;
    _benchGripController.text = card.benchGrip;
    _notesController.text = card.equipmentNotes;
    setState(() => _hydrated = true);
  }

  static String _formatHeight(double cm) {
    if ((cm - cm.roundToDouble()).abs() < 0.05) {
      return cm.round().toString();
    }
    return cm.toStringAsFixed(1);
  }

  @override
  void dispose() {
    _squatHeightController.dispose();
    _benchHeightController.dispose();
    _squatGripController.dispose();
    _benchGripController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  double? _parseHeight(String raw) {
    final trimmed = raw.trim().replaceAll(',', '.');
    if (trimmed.isEmpty) return null;
    return double.tryParse(trimmed);
  }

  String _clipText(String raw) {
    final trimmed = raw.trim();
    if (trimmed.length <= kMaxMeetSetupTextLength) return trimmed;
    return trimmed.substring(0, kMaxMeetSetupTextLength);
  }

  MeetSetupCard _buildCard() {
    return MeetSetupCard(
      squatRackHeightCm: _parseHeight(_squatHeightController.text),
      benchRackHeightCm: _parseHeight(_benchHeightController.text),
      squatGrip: _clipText(_squatGripController.text),
      benchGrip: _clipText(_benchGripController.text),
      equipmentNotes: _clipText(_notesController.text),
    );
  }

  Future<void> _persist() async {
    final squatRaw = _squatHeightController.text.trim();
    final benchRaw = _benchHeightController.text.trim();
    final squatParsed =
        squatRaw.isEmpty ? null : _parseHeight(_squatHeightController.text);
    final benchParsed =
        benchRaw.isEmpty ? null : _parseHeight(_benchHeightController.text);

    // Skip persist while a height field has invalid (non-empty, unparsable
    // or out-of-range) content — keep prior saved card.
    if (squatRaw.isNotEmpty &&
        (squatParsed == null ||
            validateMeetSetupHeightCm(squatParsed) != null)) {
      setState(() {});
      return;
    }
    if (benchRaw.isNotEmpty &&
        (benchParsed == null ||
            validateMeetSetupHeightCm(benchParsed) != null)) {
      setState(() {});
      return;
    }

    final card = MeetSetupCard(
      squatRackHeightCm: squatParsed,
      benchRackHeightCm: benchParsed,
      squatGrip: _clipText(_squatGripController.text),
      benchGrip: _clipText(_benchGripController.text),
      equipmentNotes: _clipText(_notesController.text),
    );
    await CoachToolsPrefsStore.current.saveMeetSetup(card);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    final squatRaw = _squatHeightController.text.trim();
    final benchRaw = _benchHeightController.text.trim();
    final squatParsed =
        squatRaw.isEmpty ? null : _parseHeight(_squatHeightController.text);
    final benchParsed =
        benchRaw.isEmpty ? null : _parseHeight(_benchHeightController.text);

    String? errorText;
    if (squatRaw.isNotEmpty &&
        (squatParsed == null ||
            validateMeetSetupHeightCm(squatParsed) != null)) {
      errorText = l10n.coachToolsInvalidMeetSetupHeight;
    } else if (benchRaw.isNotEmpty &&
        (benchParsed == null ||
            validateMeetSetupHeightCm(benchParsed) != null)) {
      errorText = l10n.coachToolsInvalidMeetSetupHeight;
    }

    final card = _buildCard();
    final lineStyle = theme.textTheme.titleSmall?.copyWith(
      color: StitchMobileColors.onSurface,
      fontWeight: FontWeight.w700,
      height: 1.35,
    );

    List<Widget>? lines;
    if (errorText == null && _hydrated && !card.isEmpty) {
      lines = [
        if (card.squatRackHeightCm != null)
          Text(
            l10n.coachToolsMeetSetupSquatHeightSummary(
              _formatHeight(card.squatRackHeightCm!),
            ),
            style: lineStyle,
          ),
        if (card.benchRackHeightCm != null)
          Text(
            l10n.coachToolsMeetSetupBenchHeightSummary(
              _formatHeight(card.benchRackHeightCm!),
            ),
            style: lineStyle,
          ),
        if (card.squatGrip.isNotEmpty)
          Text(
            l10n.coachToolsMeetSetupSquatGripSummary(card.squatGrip),
            style: lineStyle,
          ),
        if (card.benchGrip.isNotEmpty)
          Text(
            l10n.coachToolsMeetSetupBenchGripSummary(card.benchGrip),
            style: lineStyle,
          ),
        if (card.equipmentNotes.isNotEmpty)
          Text(
            l10n.coachToolsMeetSetupNotesSummary(card.equipmentNotes),
            style: lineStyle,
          ),
      ];
    }

    final shareLines = <String>[
      if (card.squatRackHeightCm != null)
        l10n.coachToolsMeetSetupSquatHeightSummary(
          _formatHeight(card.squatRackHeightCm!),
        ),
      if (card.benchRackHeightCm != null)
        l10n.coachToolsMeetSetupBenchHeightSummary(
          _formatHeight(card.benchRackHeightCm!),
        ),
      if (card.squatGrip.isNotEmpty)
        l10n.coachToolsMeetSetupSquatGripSummary(card.squatGrip),
      if (card.benchGrip.isNotEmpty)
        l10n.coachToolsMeetSetupBenchGripSummary(card.benchGrip),
      if (card.equipmentNotes.isNotEmpty)
        l10n.coachToolsMeetSetupNotesSummary(card.equipmentNotes),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CoachToolSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CoachToolNumericField(
                label: l10n.coachToolsMeetSetupSquatHeightLabel,
                controller: _squatHeightController,
                suffixText: l10n.coachToolsUnitCm,
                hint: '120',
                onChanged: (_) => _persist(),
              ),
              const SizedBox(height: 14),
              CoachToolNumericField(
                label: l10n.coachToolsMeetSetupBenchHeightLabel,
                controller: _benchHeightController,
                suffixText: l10n.coachToolsUnitCm,
                hint: '45',
                onChanged: (_) => _persist(),
              ),
              const SizedBox(height: 14),
              CoachToolTextField(
                label: l10n.coachToolsMeetSetupSquatGripLabel,
                controller: _squatGripController,
                hint: l10n.coachToolsMeetSetupGripHint,
                maxLength: kMaxMeetSetupTextLength,
                hideCounter: true,
                onChanged: (_) => _persist(),
              ),
              const SizedBox(height: 14),
              CoachToolTextField(
                label: l10n.coachToolsMeetSetupBenchGripLabel,
                controller: _benchGripController,
                hint: l10n.coachToolsMeetSetupGripHint,
                maxLength: kMaxMeetSetupTextLength,
                hideCounter: true,
                onChanged: (_) => _persist(),
              ),
              const SizedBox(height: 14),
              CoachToolTextField(
                label: l10n.coachToolsMeetSetupNotesLabel,
                controller: _notesController,
                hint: l10n.coachToolsMeetSetupNotesHint,
                minLines: 2,
                maxLines: 4,
                maxLength: kMaxMeetSetupTextLength,
                hideCounter: true,
                onChanged: (_) => _persist(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolResultListCard(
          label: l10n.coachToolsMeetSetupResultLabel,
          lines: lines,
          errorText: errorText,
          hint: errorText == null ? l10n.coachToolsMeetSetupSavedHint : null,
          footer: errorText == null && shareLines.isNotEmpty
              ? CoachToolShareButton(
                  shareText: buildCoachToolShareText(
                    label: l10n.coachToolsMeetSetupResultLabel,
                    value: shareLines.join('\n'),
                    subtitle: l10n.coachToolsMeetSetupSavedHint,
                  ),
                )
              : null,
        ),
      ],
    );
  }
}
