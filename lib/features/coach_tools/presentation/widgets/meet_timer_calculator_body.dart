import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../core/ui/haptics.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/coach_tools_prefs_store.dart';
import '../../domain/coach_tool_query_prefill.dart';
import '../../domain/meet_timer.dart';
import 'coach_tool_choice_chip.dart';
import 'coach_tool_field_decoration.dart';
import 'coach_tool_numeric_field.dart';
import 'coach_tool_result_card.dart';
import 'coach_tool_section_card.dart';
import 'coach_tool_share.dart';
import 'meet_timer_end_notification.dart';

/// Meet-day countdown: platform call window or between-attempts interval.
class MeetTimerCalculatorBody extends StatefulWidget {
  const MeetTimerCalculatorBody({
    super.key,
    this.clock,
    this.queryPrefill,
    this.scheduleEndNotification = MeetTimerEndNotification.scheduleEnd,
    this.cancelEndNotification = MeetTimerEndNotification.cancel,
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
  State<MeetTimerCalculatorBody> createState() =>
      _MeetTimerCalculatorBodyState();
}

class _MeetTimerCalculatorBodyState extends State<MeetTimerCalculatorBody>
    with WidgetsBindingObserver {
  late final TextEditingController _customSecController;

  static const _tickEvery = Duration(milliseconds: 200);

  MeetTimerMode _mode = MeetTimerMode.platformCall;
  late int _durationSec;
  int _elapsedMs = 0;
  bool _running = false;
  bool _completed = false;
  Timer? _ticker;
  int _elapsedBeforePauseMs = 0;
  DateTime? _startedAt;

  DateTime _now() => widget.clock?.call() ?? DateTime.now();

  int _prefDefaultFor(MeetTimerMode mode) {
    final store = CoachToolsPrefsStore.current;
    switch (mode) {
      case MeetTimerMode.platformCall:
        return store.meetTimerCallDefaultSec;
      case MeetTimerMode.attemptInterval:
        return store.meetTimerIntervalDefaultSec;
    }
  }

  Future<void> _persistDefault(int seconds) {
    switch (_mode) {
      case MeetTimerMode.platformCall:
        return CoachToolsPrefsStore.current
            .setMeetTimerCallDefaultSec(seconds);
      case MeetTimerMode.attemptInterval:
        return CoachToolsPrefsStore.current
            .setMeetTimerIntervalDefaultSec(seconds);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final prefillSec = widget.queryPrefill?.durationSec;
    if (prefillSec != null &&
        validateMeetTimerDurationSec(prefillSec) == null) {
      _durationSec = prefillSec;
    } else {
      _durationSec = _prefDefaultFor(_mode);
    }
    _customSecController = TextEditingController(text: '$_durationSec');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    unawaited(widget.cancelEndNotification());
    _customSecController.dispose();
    super.dispose();
  }

  Future<void> _scheduleEndNotification() async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    await widget.scheduleEndNotification(
      remainingSec: _remainingSec,
      title: l10n.coachToolsMeetTimerNotificationTitle,
      body: _completeLabel(l10n),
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

  int get _remainingSec => remainingMeetTimerSeconds(
        durationSec: _durationSec,
        elapsedMs: _elapsedMs,
      );

  String _modeLabel(AppLocalizations l10n, MeetTimerMode mode) {
    switch (mode) {
      case MeetTimerMode.platformCall:
        return l10n.coachToolsMeetTimerModeCall;
      case MeetTimerMode.attemptInterval:
        return l10n.coachToolsMeetTimerModeInterval;
    }
  }

  String _completeLabel(AppLocalizations l10n) {
    switch (_mode) {
      case MeetTimerMode.platformCall:
        return l10n.coachToolsMeetTimerCompleteCall;
      case MeetTimerMode.attemptInterval:
        return l10n.coachToolsMeetTimerCompleteInterval;
    }
  }

  void _recomputeElapsedFromWallClock() {
    final started = _startedAt;
    if (!_running || started == null) return;
    _elapsedMs =
        _elapsedBeforePauseMs + _now().difference(started).inMilliseconds;
    if (_elapsedMs < 0) _elapsedMs = 0;
    if (isMeetTimerComplete(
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

  void _onModeChanged(MeetTimerMode mode) {
    if (_running || mode == _mode) return;
    _ticker?.cancel();
    _ticker = null;
    unawaited(widget.cancelEndNotification());
    final nextDuration = _prefDefaultFor(mode);
    setState(() {
      _mode = mode;
      _durationSec = nextDuration;
      _elapsedMs = 0;
      _elapsedBeforePauseMs = 0;
      _startedAt = null;
      _completed = false;
      _customSecController.text = '$nextDuration';
    });
  }

  void _applyDuration(int seconds, {required bool fromPreset}) {
    final validation = validateMeetTimerDurationSec(seconds);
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
    unawaited(_persistDefault(seconds));
  }

  void _onCustomDurationChanged(String raw) {
    final n = parseCoachToolNumber(raw);
    if (n == null) return;
    if ((n - n.roundToDouble()).abs() > 1e-9) return;
    final seconds = n.round();
    if (validateMeetTimerDurationSec(seconds) != null) return;
    if (_running) return;
    setState(() {
      _durationSec = seconds;
      _elapsedMs = 0;
      _elapsedBeforePauseMs = 0;
      _startedAt = null;
      _completed = false;
    });
    unawaited(_persistDefault(seconds));
  }

  void _startOrResume() {
    if (_running) return;
    if (validateMeetTimerDurationSec(_durationSec) != null) return;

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

  String? _durationError(AppLocalizations l10n) {
    final raw = _customSecController.text.trim();
    if (raw.isEmpty) return l10n.coachToolsInvalidMeetTimerDuration;
    final n = parseCoachToolNumber(raw);
    if (n == null || (n - n.roundToDouble()).abs() > 1e-9) {
      return l10n.coachToolsInvalidMeetTimerDuration;
    }
    if (validateMeetTimerDurationSec(n.round()) != null) {
      return l10n.coachToolsInvalidMeetTimerDuration;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final durationError = _durationError(l10n);
    final remaining = _remainingSec;
    final statusSubtitle = _completed
        ? _completeLabel(l10n)
        : _running
            ? l10n.coachToolsMeetTimerRunning
            : _elapsedMs > 0
                ? l10n.coachToolsMeetTimerPaused
                : l10n.coachToolsMeetTimerReady;
    final presets = meetTimerPresetsFor(_mode);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CoachToolResultCard(
          label: l10n.coachToolsMeetTimerCountdownLabel,
          valueText: formatMeetTimerMmSs(remaining),
          subtitle: statusSubtitle,
          hint: l10n.coachToolsMeetTimerHint,
          footer: CoachToolShareButton(
            shareText: buildCoachToolShareText(
              label: l10n.coachToolsMeetTimerCountdownLabel,
              value: formatMeetTimerMmSs(remaining),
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
                l10n.coachToolsMeetTimerModeLabel.toUpperCase(),
                style: coachToolFieldLabelStyle(context),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final mode in MeetTimerMode.values)
                    CoachToolChoiceChip(
                      label: _modeLabel(l10n, mode),
                      selected: _mode == mode,
                      enabled: !_running,
                      onTap: () => _onModeChanged(mode),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                l10n.coachToolsMeetTimerPresetsLabel.toUpperCase(),
                style: coachToolFieldLabelStyle(context),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in presets)
                    CoachToolChoiceChip(
                      label: formatMeetTimerMmSs(preset),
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
                label: l10n.coachToolsMeetTimerCustomLabel,
                controller: _customSecController,
                suffixText: l10n.coachToolsUnitSec,
                hint: l10n.coachToolsMeetTimerCustomHint,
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
                            ? l10n.coachToolsMeetTimerPause
                            : (_elapsedMs > 0 && !_completed)
                                ? l10n.coachToolsMeetTimerResume
                                : l10n.coachToolsMeetTimerStart,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: (_elapsedMs == 0 && !_running && !_completed)
                          ? null
                          : _reset,
                      child: Text(l10n.coachToolsMeetTimerReset),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                l10n.coachToolsMeetTimerDisclaimer,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: StitchMobileColors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
