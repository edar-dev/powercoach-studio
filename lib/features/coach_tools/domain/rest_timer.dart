/// Rest timer helpers for the public coach tools surface.
///
/// Pure duration math and ephemeral set-note helpers — no Flutter, timers,
/// SharedPreferences, or cloud sync. The UI owns [Timer] lifecycle and keeps
/// set notes in memory for the current screen session only.
library;

/// Soft UI / validation bounds for rest duration (seconds).
const int kMinRestTimerSec = 1;
const int kMaxRestTimerSec = 3600;

/// Default duration when the tool opens.
const int kDefaultRestTimerSec = 90;

/// Quick-select presets shown in the UI (seconds).
const List<int> kRestTimerPresetSec = [60, 90, 120, 180];

/// Soft cap for ephemeral set notes in a single screen session.
const int kMaxRestTimerSetNotes = 20;

/// Soft cap for characters per set note (UI + validation).
const int kMaxRestTimerSetNoteLength = 280;

/// Validates a rest duration in whole seconds.
///
/// Returns a stable error code or `null` when OK.
/// Codes: `duration_out_of_range`.
String? validateRestTimerDurationSec(int durationSec) {
  if (durationSec < kMinRestTimerSec || durationSec > kMaxRestTimerSec) {
    return 'duration_out_of_range';
  }
  return null;
}

/// Whole seconds remaining for a countdown, clamped to `[0, durationSec]`.
///
/// [elapsedMs] may be negative (treated as 0). Fractional remaining time
/// rounds **up** so the last second stays visible until the timer truly ends
/// (e.g. 1 ms left still displays as `0:01`).
int remainingRestTimerSeconds({
  required int durationSec,
  required int elapsedMs,
}) {
  final safeDuration = durationSec < 0 ? 0 : durationSec;
  final safeElapsedMs = elapsedMs < 0 ? 0 : elapsedMs;
  final remainingMs = (safeDuration * 1000) - safeElapsedMs;
  if (remainingMs <= 0) return 0;
  return (remainingMs + 999) ~/ 1000;
}

/// Whether the countdown has finished given [durationSec] and [elapsedMs].
bool isRestTimerComplete({
  required int durationSec,
  required int elapsedMs,
}) {
  final safeDuration = durationSec < 0 ? 0 : durationSec;
  final safeElapsedMs = elapsedMs < 0 ? 0 : elapsedMs;
  return safeElapsedMs >= safeDuration * 1000;
}

/// Formats whole seconds as `m:ss` (or `mm:ss` when ≥ 10 minutes).
///
/// Negative inputs are treated as zero.
String formatRestTimerMmSs(int totalSeconds) {
  final safe = totalSeconds < 0 ? 0 : totalSeconds;
  final minutes = safe ~/ 60;
  final seconds = safe % 60;
  final sec = seconds.toString().padLeft(2, '0');
  return '$minutes:$sec';
}

/// Trims and clamps a set-note draft. Empty after trim → `null` (discard).
String? normalizeRestTimerSetNote(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.length <= kMaxRestTimerSetNoteLength) return trimmed;
  return trimmed.substring(0, kMaxRestTimerSetNoteLength);
}

/// Validates whether another ephemeral note can be added.
///
/// Codes: `notes_limit_reached`, `note_empty`, `note_too_long`.
String? validateRestTimerSetNote({
  required int currentCount,
  required String? raw,
}) {
  if (currentCount >= kMaxRestTimerSetNotes) {
    return 'notes_limit_reached';
  }
  final trimmed = raw?.trim() ?? '';
  if (trimmed.isEmpty) {
    return 'note_empty';
  }
  if (trimmed.length > kMaxRestTimerSetNoteLength) {
    return 'note_too_long';
  }
  return null;
}
