  /// SharedPreferences keys used across settings and backup export/import.
abstract final class SettingsPrefsKeys {
  static const notificationsEnabled = 'settings_notifications_enabled';
  static const appLocaleCode = 'app_locale_code';

  /// Web analytics + session replay consent (`granted` / `denied`).
  /// Stored via SharedPreferences (maps to localStorage on Flutter web).
  static const analyticsConsent = 'analytics_consent_v1';


  /// JSON list of recently selected custom exercise IDs.
  static const recentExerciseIdsJson = 'recent_exercise_ids_json_v1';

  /// JSON list of pinned custom exercise IDs.
  static const pinnedExerciseIdsJson = 'pinned_exercise_ids_json_v1';

  /// ISO8601 timestamp of the last local pin/recent write (sync watermark).
  /// Device-local only — not part of the backup envelope preferences object.
  static const exerciseUsageUpdatedAt = 'exercise_usage_updated_at_v1';

  /// When true, skip auto-seeding the default PowerCoach catalog after an
  /// intentional library clear (until the user imports the default catalog).
  static const exerciseLibrarySkipAutoSeed =
      'exercise_library_skip_auto_seed_v1';

  /// One-shot soft-delete of duplicate PowerCoach catalog rows (picker dedupe
  /// keep rules). Set after a successful cleanup pass.
  static const exerciseLibraryPowercoachDedupeCleanupV1 =
      'exercise_library_powercoach_dedupe_cleanup_v1';

  /// One-shot nulling of live customExercise.parentId values that point at a
  /// missing / soft-deleted parent (leftover from catalog dedupe / import).
  static const exerciseLibraryOrphanParentIdRepairV1 =
      'exercise_library_orphan_parent_id_repair_v1';

  /// One-shot backfill of primary/secondary muscle groups on PowerCoach
  /// catalog rows seeded before those JSON fields existed.
  static const exerciseLibraryPowercoachMuscleGroupsV1 =
      'exercise_library_powercoach_muscle_groups_v1';

  /// When true, schedule reminders before planned calendar sessions.
  static const calendarRemindersEnabled = 'settings_calendar_reminders_enabled';

  /// Hours before a session when the calendar reminder fires (default 24).
  static const calendarReminderLeadHours =
      'settings_calendar_reminder_lead_hours';

  /// When true, always use compact exercise-add sheet; when false, use width-based auto.
  static const workoutBuilderCompactAdd = 'workout_builder_compact_add_v1';

  /// Default for new plans: include mobility tab in workout builder.
  static const workoutBuilderIncludeMobilityDefault =
      'workout_builder_include_mobility_default_v1';

  /// Coach-global kg rounding for %‑of‑maximal load math (`0.5` / `1` / `2.5`).
  static const maximalWeightRoundingKg =
      'settings_maximal_weight_rounding_kg_v1';

  /// ISO8601 timestamp of the last successful backup (file export or cloud upload).
  static const lastSuccessfulBackupAt = 'backup_last_successful_at_v1';

  /// ISO8601 timestamp until which the backup-age reminder stays snoozed.
  static const backupReminderSnoozeUntil = 'backup_reminder_snooze_until_v1';

  /// When true, debounced automatic cloud snapshots are enabled.
  static const autoCloudSnapshotEnabled = 'auto_cloud_snapshot_enabled_v1';

  /// Last automatic cloud snapshot error message (per user suffix).
  static const autoCloudSnapshotLastError = 'auto_cloud_snapshot_last_error_v1';

  /// ISO8601 timestamp of the last successful cloud snapshot upload
  /// (automatic scheduler or manual Settings upload).
  static const autoCloudSnapshotLastAt = 'auto_cloud_snapshot_last_at_v1';

  /// When true, the web storage-persist hint was dismissed in Settings.
  static const storagePersistedHintDismissed =
      'storage_persisted_hint_dismissed_v1';

  /// ISO8601 timestamp of the last successful sync-on-open cloud merge.
  static const lastCloudSyncAt = 'last_cloud_sync_at_v1';

  /// Prefix for per-user one-shot coach_entities local→remote migration flag.
  /// Full key: `coach_entities_migration_v1_<userId>`.
  static const coachEntitiesMigrationCompletePrefix =
      'coach_entities_migration_v1_';

  /// SharedPreferences key marking migration upload complete for [userId].
  static String coachEntitiesMigrationCompleteKey(String userId) =>
      '$coachEntitiesMigrationCompletePrefix$userId';

  /// Prefix for in-progress migration (set before first upsert; cleared on success).
  /// Full key: `coach_entities_migration_started_v1_<userId>`.
  static const coachEntitiesMigrationStartedPrefix =
      'coach_entities_migration_started_v1_';

  static String coachEntitiesMigrationStartedKey(String userId) =>
      '$coachEntitiesMigrationStartedPrefix$userId';

  /// Prefix for resumable migration progress (uploaded count so far).
  /// Full key: `coach_entities_migration_progress_v1_<userId>`.
  static const coachEntitiesMigrationProgressPrefix =
      'coach_entities_migration_progress_v1_';

  static String coachEntitiesMigrationProgressKey(String userId) =>
      '$coachEntitiesMigrationProgressPrefix$userId';

  /// Coach tools default mass unit (`kg` / `lb`).
  static const coachToolsMassUnit = 'coach_tools_mass_unit_v1';

  /// Coach tools bar-convert factor overrides (JSON map of variant → factor).
  static const coachToolsBarFactorsJson = 'coach_tools_bar_factors_json_v1';

  /// Coach tools named bar-convert profiles (JSON list).
  static const coachToolsBarProfilesJson = 'coach_tools_bar_profiles_json_v1';

  /// Coach tools rest timer default duration (seconds).
  static const coachToolsRestTimerDefaultSec =
      'coach_tools_rest_timer_default_sec_v1';

  /// Coach tools meet timer platform-call default duration (seconds).
  static const coachToolsMeetTimerCallDefaultSec =
      'coach_tools_meet_timer_call_default_sec_v1';

  /// Coach tools meet timer attempt-interval default duration (seconds).
  static const coachToolsMeetTimerIntervalDefaultSec =
      'coach_tools_meet_timer_interval_default_sec_v1';

  /// Coach tools RPE table max-reps filter.
  static const coachToolsRpeTableMaxReps = 'coach_tools_rpe_table_max_reps_v1';

  /// Coach tools plate inventory caps per side (JSON map weight → count).
  static const coachToolsPlateInventoryCapsJson =
      'coach_tools_plate_inventory_caps_json_v1';

  /// Coach tools last specialty bar preset weight (in active plate unit).
  static const coachToolsSpecialtyBarWeight =
      'coach_tools_specialty_bar_weight_v1';

  /// Coach tools meet rack / setup card (JSON [MeetSetupCard]).
  static const coachToolsMeetSetupJson = 'coach_tools_meet_setup_json_v1';

  /// Last customer id used for coach-tools maximal prefill (local only).
  static const coachToolsLastPrefillCustomerId =
      'coach_tools_last_prefill_customer_id_v1';
}
