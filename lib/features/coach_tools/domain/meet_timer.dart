/// Meet-day timer helpers for the public coach tools surface.
///
/// Pure duration math reused from [rest_timer] — no Flutter, timers,
/// SharedPreferences, or cloud sync. The UI owns [Timer] lifecycle.
library;

import 'rest_timer.dart';

/// Meet timer modes: platform call window vs between-attempts interval.
enum MeetTimerMode {
  /// IPF-style platform call countdown (default 60s).
  platformCall,

  /// Interval between attempts (default 180s).
  attemptInterval,
}

/// Default platform-call duration (seconds).
const int kDefaultMeetCallSec = 60;

/// Default between-attempts interval (seconds).
const int kDefaultMeetIntervalSec = 180;

/// Quick-select presets for platform call (seconds).
const List<int> kMeetCallPresetSec = [30, 60, 90];

/// Quick-select presets for attempt interval (seconds).
const List<int> kMeetIntervalPresetSec = [60, 120, 180, 300];

/// Soft UI / validation bounds — same as rest timer.
const int kMinMeetTimerSec = kMinRestTimerSec;
const int kMaxMeetTimerSec = kMaxRestTimerSec;

/// Presets for the active [mode].
List<int> meetTimerPresetsFor(MeetTimerMode mode) {
  switch (mode) {
    case MeetTimerMode.platformCall:
      return kMeetCallPresetSec;
    case MeetTimerMode.attemptInterval:
      return kMeetIntervalPresetSec;
  }
}

/// Default duration for the active [mode].
int defaultMeetTimerSecFor(MeetTimerMode mode) {
  switch (mode) {
    case MeetTimerMode.platformCall:
      return kDefaultMeetCallSec;
    case MeetTimerMode.attemptInterval:
      return kDefaultMeetIntervalSec;
  }
}

/// Thin alias over [remainingRestTimerSeconds].
int remainingMeetTimerSeconds({
  required int durationSec,
  required int elapsedMs,
}) =>
    remainingRestTimerSeconds(
      durationSec: durationSec,
      elapsedMs: elapsedMs,
    );

/// Thin alias over [isRestTimerComplete].
bool isMeetTimerComplete({
  required int durationSec,
  required int elapsedMs,
}) =>
    isRestTimerComplete(
      durationSec: durationSec,
      elapsedMs: elapsedMs,
    );

/// Thin alias over [formatRestTimerMmSs].
String formatMeetTimerMmSs(int totalSeconds) =>
    formatRestTimerMmSs(totalSeconds);

/// Thin alias over [validateRestTimerDurationSec].
///
/// Error code: `duration_out_of_range`.
String? validateMeetTimerDurationSec(int durationSec) =>
    validateRestTimerDurationSec(durationSec);
