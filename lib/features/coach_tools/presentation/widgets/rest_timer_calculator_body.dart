import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../core/ui/haptics.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/coach_tool_query_prefill.dart';
import '../../domain/rest_timer.dart';
import 'coach_tool_choice_chip.dart';
import 'coach_tool_field_decoration.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';
import 'coach_tool_text_field.dart';
import 'rest_timer_end_notification.dart';

/// Live rest countdown with ephemeral (in-memory) set notes.
class RestTimerCalculatorBody extends StatefulWidget {
  const RestTimerCalculatorBody({
    super.key,
    this.clock,
    this.queryPrefill,
    this.scheduleEndNotification = RestTimerEndNotification.scheduleEnd,
    this.cancelEndNotification = RestTimerEndNotification.cancel,
  });

  /// Injectable wall clock for tests (`null` → [DateTime.now]).
  final DateTime Function()? clock;

  /// Optional deep-link prefill (`sec` / `duration`).
  final CoachToolQueryPrefill? queryPrefill;

  /// Injectable scheduler for tests (defaults to local notification helper).
  final Future<void> Function({
    required int remainingSec,
    required String title,
    required String body,
    DateTime Function()? clock,
  }) scheduleEndNotification;

  /// Injectable cancel for tests.
  final Future<void> Function() cancelEndNotification;

  @override
  State<RestTimerCalculatorBody> createState() =>
      _RestTimerCalculatorBodyState();
}

class _RestTimerCalculatorBodyState extends State<RestTimerCalculatorBody>
    with WidgetsBindingObserver {
  late final TextEditingController _customSecController;
  final _noteDraftController = TextEditingController();

  static const _tickEvery = Duration(milliseconds: 200);

  late int _durationSec;
  int _elapsedMs = 0;
  bool _running = false;
  bool _completed = false;
  Timer? _ticker;
  int _elapsedBeforePauseMs = 0;
  DateTime? _startedAt;

  /// Session-only notes — never written to prefs / coach_entities.
  final List<String> _setNotes = <String>[];

  DateTime _now() => widget.clock?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final prefillSec = widget.queryPrefill?.durationSec;
    if (prefillSec != null &&
        validateRestTimerDurationSec(prefillSec) == null) {
      _durationSec = prefillSec;
    } else {
      _durationSec = CoachToolsPrefsStore.current.restTimerDefaultSec;
    }
    _customSecController =
        TextEditingController(text: '$_durationSec');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    unawaited(widget.cancelEndNotification());
    _customSecController.dispose();
    _noteDraftController.dispose();
    super.dispose();
  }

  Future<void> _scheduleEndNotification() async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    await widget.scheduleEndNotification(
      remainingSec: _remainingSec,
      title: l10n.coachToolsRestTimerNotificationTitle,
      body: l10n.coachToolsRestTimerComplete,
      clock: widget.clock,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _running) {
      _recomputeElapsedFromWallClock();
      setState(() {});
    }
  }

  int get _remainingSec => remainingRestTimerSeconds(
        durationSec: _durationSec,
        elapsedMs: _elapsedMs,
      );

  void _recomputeElapsedFromWallClock() {
    final started = _startedAt;
    if (!_running || started == null) return;
    _elapsedMs =
        _elapsedBeforePauseMs + _now().difference(started).inMilliseconds;
    if (_elapsedMs < 0) _elapsedMs = 0;
    if (isRestTimerComplete(
      durationSec: _durationSec,
      elapsedMs: _elapsedMs,
    )) {
      _ticker?.cancel();
      _ticker = null;
      _running = false;
      _completed = true;
      _startedAt = null;
      _elapsedMs = _durationSec * 1000;
      unawaited(_signalComplete());
    }
  }

  void _onTick(Timer timer) {
    if (!mounted) return;
    // Wall-clock elapsed survives background suspension; the ticker only
    // refreshes the UI while the app is active.
    _recomputeElapsedFromWallClock();
    setState(() {});
  }

  Future<void> _signalComplete() async {
    unawaited(widget.cancelEndNotification());
    await AppHaptics.heavy();
    // Built-in system alert — silent on platforms that ignore it (e.g. web).
    try {
      await SystemSound.play(SystemSoundType.alert);
    } catch (_) {
      // Best-effort cue; countdown UI remains the source of truth.
    }
  }

  void _applyDuration(int seconds, {required bool fromPreset}) {
    final validation = validateRestTimerDurationSec(seconds);
    if (validation != null) return;

    _ticker?.cancel();
    _ticker = null;
    unawaited(widget.cancelEndNotification());
    setState(() {
      _durationSec = seconds;
      _elapsedMs = 0;
      _elapsedBeforePauseMs = 0;
      _startedAt = null;
      _running = false;
      _completed = false;
      if (fromPreset) {
        _customSecController.text = '$seconds';
      }
    });
    unawaited(CoachToolsPrefsStore.current.setRestTimerDefaultSec(seconds));
  }

  void _onCustomDurationChanged(String raw) {
    final n = parseCoachToolNumber(raw);
    if (n == null) return;
    if ((n - n.roundToDouble()).abs() > 1e-9) return;
    final seconds = n.round();
    if (validateRestTimerDurationSec(seconds) != null) return;
    if (_running) return;
    setState(() {
      _durationSec = seconds;
      _elapsedMs = 0;
      _elapsedBeforePauseMs = 0;
      _startedAt = null;
      _completed = false;
    });
    unawaited(CoachToolsPrefsStore.current.setRestTimerDefaultSec(seconds));
  }

  void _startOrResume() {
    if (_running) return;
    if (validateRestTimerDurationSec(_durationSec) != null) return;

    if (_completed || _remainingSec <= 0) {
      _elapsedMs = 0;
      _elapsedBeforePauseMs = 0;
      _completed = false;
    }

    _elapsedBeforePauseMs = _elapsedMs;
    _startedAt = _now();
    _running = true;
    _ticker?.cancel();
    _ticker = Timer.periodic(_tickEvery, _onTick);
    setState(() {});
    unawaited(AppHaptics.selection());
    unawaited(_scheduleEndNotification());
  }

  void _pause() {
    if (!_running) return;
    _recomputeElapsedFromWallClock();
    if (!_running) {
      // Timer completed while catching up wall-clock elapsed.
      setState(() {});
      return;
    }
    _ticker?.cancel();
    _ticker = null;
    _elapsedBeforePauseMs = _elapsedMs;
    _startedAt = null;
    _running = false;
    unawaited(widget.cancelEndNotification());
    setState(() {});
    unawaited(AppHaptics.selection());
  }

  void _reset() {
    _ticker?.cancel();
    _ticker = null;
    unawaited(widget.cancelEndNotification());
    setState(() {
      _elapsedMs = 0;
      _elapsedBeforePauseMs = 0;
      _startedAt = null;
      _running = false;
      _completed = false;
    });
    unawaited(AppHaptics.medium());
  }

  void _addNote() {
    final code = validateRestTimerSetNote(
      currentCount: _setNotes.length,
      raw: _noteDraftController.text,
    );
    if (code != null) {
      setState(() {});
      return;
    }
    final note = normalizeRestTimerSetNote(_noteDraftController.text);
    if (note == null) return;
    setState(() {
      _setNotes.add(note);
      _noteDraftController.clear();
    });
    unawaited(AppHaptics.selection());
  }

  void _removeNoteAt(int index) {
    if (index < 0 || index >= _setNotes.length) return;
    setState(() => _setNotes.removeAt(index));
    unawaited(AppHaptics.selection());
  }

  void _clearNotes() {
    if (_setNotes.isEmpty) return;
    setState(() => _setNotes.clear());
    unawaited(AppHaptics.medium());
  }

  String? _durationError(AppLocalizations l10n) {
    final raw = _customSecController.text.trim();
    if (raw.isEmpty) return l10n.coachToolsInvalidRestTimerDuration;
    final n = parseCoachToolNumber(raw);
    if (n == null || (n - n.roundToDouble()).abs() > 1e-9) {
      return l10n.coachToolsInvalidRestTimerDuration;
    }
    if (validateRestTimerDurationSec(n.round()) != null) {
      return l10n.coachToolsInvalidRestTimerDuration;
    }
    return null;
  }

  String? _noteError(AppLocalizations l10n) {
    final draft = _noteDraftController.text;
    if (draft.trim().isEmpty) return null;
    final code = validateRestTimerSetNote(
      currentCount: _setNotes.length,
      raw: draft,
    );
    if (code == 'notes_limit_reached') {
      return l10n.coachToolsRestTimerNotesLimit;
    }
    if (code == 'note_too_long') {
      return l10n.coachToolsInvalidRestTimerNote;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final durationError = _durationError(l10n);
    final noteError = _noteError(l10n);
    final remaining = _remainingSec;
    final statusSubtitle = _completed
        ? l10n.coachToolsRestTimerComplete
        : _running
            ? l10n.coachToolsRestTimerRunning
            : _elapsedMs > 0
                ? l10n.coachToolsRestTimerPaused
                : l10n.coachToolsRestTimerReady;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CoachToolResultCard(
          label: l10n.coachToolsRestTimerCountdownLabel,
          valueText: formatRestTimerMmSs(remaining),
          subtitle: statusSubtitle,
          hint: l10n.coachToolsRestTimerHint,
          footer: CoachToolShareButton(
            shareText: buildCoachToolShareText(
              label: l10n.coachToolsRestTimerCountdownLabel,
              value: formatRestTimerMmSs(remaining),
              subtitle: statusSubtitle,
            ),
          ),
        ),
        const SizedBox(height: 20),
        CoachToolSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.coachToolsRestTimerPresetsLabel.toUpperCase(),
                style: coachToolFieldLabelStyle(context),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in kRestTimerPresetSec)
                    CoachToolChoiceChip(
                      label: formatRestTimerMmSs(preset),
                      selected: !_running &&
                          durationError == null &&
                          _durationSec == preset &&
                          !_completed &&
                          _elapsedMs == 0,
                      enabled: !_running,
                      onTap: () => _applyDuration(preset, fromPreset: true),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              CoachToolNumericField(
                label: l10n.coachToolsRestTimerCustomLabel,
                controller: _customSecController,
                suffixText: l10n.coachToolsUnitSec,
                hint: l10n.coachToolsRestTimerCustomHint,
                onChanged: _running ? null : _onCustomDurationChanged,
                textInputAction: TextInputAction.done,
              ),
              if (durationError != null) ...[
                const SizedBox(height: 6),
                Text(
                  durationError,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: StitchMobileColors.error,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: durationError != null
                          ? null
                          : _running
                              ? _pause
                              : _startOrResume,
                      child: Text(
                        _running
                            ? l10n.coachToolsRestTimerPause
                            : (_elapsedMs > 0 && !_completed)
                                ? l10n.coachToolsRestTimerResume
                                : l10n.coachToolsRestTimerStart,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: (_elapsedMs == 0 && !_running && !_completed)
                          ? null
                          : _reset,
                      child: Text(l10n.coachToolsRestTimerReset),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        CoachToolSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.coachToolsRestTimerNotesTitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: StitchMobileColors.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l10n.coachToolsRestTimerNotesSupport,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: StitchMobileColors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              CoachToolTextField(
                label: l10n.coachToolsRestTimerNoteLabel,
                controller: _noteDraftController,
                hint: l10n.coachToolsRestTimerNoteHint,
                minLines: 2,
                maxLines: 4,
                maxLength: kMaxRestTimerSetNoteLength,
                hideCounter: true,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _addNote(),
              ),
              if (noteError != null) ...[
                const SizedBox(height: 6),
                Text(
                  noteError,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: StitchMobileColors.error,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: noteError != null ||
                              _noteDraftController.text.trim().isEmpty ||
                              _setNotes.length >= kMaxRestTimerSetNotes
                          ? null
                          : _addNote,
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(l10n.coachToolsRestTimerAddNote),
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton(
                    onPressed: _setNotes.isEmpty ? null : _clearNotes,
                    child: Text(l10n.coachToolsRestTimerClearNotes),
                  ),
                ],
              ),
              if (_setNotes.isNotEmpty) ...[
                const SizedBox(height: 16),
                for (var i = 0; i < _setNotes.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _SetNoteTile(
                    index: i + 1,
                    text: _setNotes[i],
                    onRemove: () => _removeNoteAt(i),
                    removeTooltip: l10n.coachToolsRestTimerRemoveNote,
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SetNoteTile extends StatelessWidget {
  const _SetNoteTile({
    required this.index,
    required this.text,
    required this.onRemove,
    required this.removeTooltip,
  });

  final int index;
  final String text;
  final VoidCallback onRemove;
  final String removeTooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
      decoration: BoxDecoration(
        color: StitchMobileColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(StitchMobileColors.radiusXl),
        border: Border.all(color: StitchMobileColors.surfaceContainerHighest),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$index.',
            style: theme.textTheme.labelLarge?.copyWith(
              color: StitchMobileColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: StitchMobileColors.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ),
          IconButton(
            tooltip: removeTooltip,
            onPressed: onRemove,
            icon: const Icon(Icons.close, size: 18),
            color: StitchMobileColors.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}
