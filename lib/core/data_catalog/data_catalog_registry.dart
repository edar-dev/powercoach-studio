import '../sync/offline_models.dart';
import 'coach_entity_row_contract.dart';
import 'data_storage_locus.dart';
import 'entity_catalog_entry.dart';
import 'soft_reference.dart';

/// In-repo registry of entity shapes, storage loci, and soft FKs.
///
/// Business entities: Supabase [CoachEntityRowContract.remoteTable] is the
/// cloud source of truth; Drift `LocalEntities` is a per-user cache.
/// SharedPreferences remain local-only (settings, drafts, pins, PDF brand).
///
/// OpenMetadata ingestion and data-quality scanners consume this registry;
/// they must not invent relationship rules outside of these entries.
abstract final class DataCatalogRegistry {
  static const String customer = 'customer';
  static const String workoutPlan = 'workoutPlan';
  static const String measurement = 'measurement';
  static const String customExercise = 'customExercise';
  static const String customerNote = 'customerNote';
  static const String customerMaximal = 'customerMaximal';
  static const String planData = 'planData';
  static const String userProfile = 'userProfile';
  static const String pdfBrand = 'pdfBrand';
  static const String userPreferences = 'userPreferences';
  static const String workoutDraft = 'workoutDraft';
  static const String cloudBackupMeta = 'cloudBackupMeta';

  /// All catalogued buckets (cloud entities + prefs + nested JSON).
  static final List<EntityCatalogEntry> entries = List.unmodifiable(<EntityCatalogEntry>[
    EntityCatalogEntry.coachEntity(
      catalogId: customer,
      displayName: 'Customer',
      driftType: OfflineEntityType.customer,
      summary:
          'Coach client record. Cloud SoT in coach_entities; Drift cache. '
          'scope_id is the authenticated coach userId.',
      scopeIdPattern: 'userId',
      payloadFields: <String>[
        'id',
        'userId',
        'name',
        'email',
        'phone',
        'dateOfBirth',
        'heightCm',
        'weightKg',
        'notes',
        'goals',
        'pdfHeader',
        'useCustomPdfHeader',
        'isFavorite',
        'isArchived',
        'lastPlanUpdateDate',
        'createdAt',
        'updatedAt',
        'rowVersion',
      ],
      sourcePath: 'lib/features/customers/data/models/customer.dart',
    ),
    EntityCatalogEntry.coachEntity(
      catalogId: workoutPlan,
      displayName: 'Workout plan',
      driftType: OfflineEntityType.workoutPlan,
      summary:
          'Client workout plan. Cloud SoT in coach_entities; Drift cache. '
          'scope_id is customerId. Plan-level lifecycle/schedule markers are '
          'top-level payload fields; nested planData holds weeks/days/exercises '
          'and session diary.',
      scopeIdPattern: 'customerId',
      payloadFields: <String>[
        'id',
        'customerId',
        'userId',
        'name',
        'theme',
        'initialWeekNumber',
        'planData',
        'pdfHeader',
        'useCustomPdfHeader',
        'phase',
        'tags',
        'notes',
        'archivedAt',
        'completedAt',
        'startDate',
        'endDate',
        'currentWeek',
        'createdAt',
        'updatedAt',
        'rowVersion',
      ],
      references: <SoftReference>[
        const SoftReference(
          fieldPath: 'customerId',
          targetCatalogId: customer,
          optional: false,
          description: 'Owning customer id (also mirrored in scope_id).',
        ),
      ],
      sourcePath: 'lib/features/workouts/data/workout_plan_api_model.dart',
    ),
    EntityCatalogEntry.coachEntity(
      catalogId: measurement,
      displayName: 'Measurement',
      driftType: OfflineEntityType.measurement,
      summary:
          'Client body / strength measurement. Cloud SoT in coach_entities; '
          'Drift cache. scope_id is customerId.',
      scopeIdPattern: 'customerId',
      payloadFields: <String>[
        'id',
        'customerId',
        'userId',
        'measurementDate',
        'squat1RM',
        'benchPress1RM',
        'deadlift1RM',
        'bodyFatPercent',
        'muscleMassKg',
        'notes',
        'createdAt',
        'updatedAt',
        'rowVersion',
      ],
      references: <SoftReference>[
        const SoftReference(
          fieldPath: 'customerId',
          targetCatalogId: customer,
          optional: false,
          description: 'Owning customer id (also mirrored in scope_id).',
        ),
      ],
      sourcePath: 'lib/features/customers/data/models/customer_measurement.dart',
    ),
    EntityCatalogEntry.coachEntity(
      catalogId: customExercise,
      displayName: 'Custom exercise',
      driftType: OfflineEntityType.customExercise,
      summary:
          'Coach exercise library node. Cloud SoT in coach_entities; Drift '
          'cache. scope_id is the constant "library". Optional parentId builds '
          'a folder tree.',
      scopeIdPattern: 'library',
      payloadFields: <String>[
        'id',
        'userId',
        'name',
        'description',
        'parentId',
        'sortOrder',
        'isMobility',
        'catalogSource',
        'primaryMuscleGroup',
        'secondaryMuscleGroups',
        'createdAt',
        'updatedAt',
        'rowVersion',
      ],
      references: <SoftReference>[
        const SoftReference(
          fieldPath: 'parentId',
          targetCatalogId: customExercise,
          optional: true,
          description: 'Self-referential library parent (orphan / cycle checks).',
        ),
      ],
      sourcePath: 'lib/features/exercise_library/data/custom_exercise_item.dart',
    ),
    EntityCatalogEntry.coachEntity(
      catalogId: customerNote,
      displayName: 'Customer note',
      driftType: OfflineEntityType.customerNote,
      summary:
          'Per-message coaching note for a client. Cloud SoT in '
          'coach_entities; Drift cache. scope_id is customerId.',
      scopeIdPattern: 'customerId',
      payloadFields: <String>[
        'id',
        'customerId',
        'authorUserId',
        'body',
        'createdAt',
        'readAt',
        'attachmentRef',
      ],
      references: <SoftReference>[
        const SoftReference(
          fieldPath: 'customerId',
          targetCatalogId: customer,
          optional: false,
          description: 'Owning customer id (also mirrored in scope_id).',
        ),
      ],
      sourcePath: 'lib/features/customers/domain/models/client_note_message.dart',
    ),
    EntityCatalogEntry.coachEntity(
      catalogId: customerMaximal,
      displayName: 'Customer maximal',
      driftType: OfflineEntityType.customerMaximal,
      summary:
          'Coach-authored custom massimale (1RM-style load) for a client. '
          'Cloud SoT in coach_entities; Drift cache. scope_id is customerId. '
          'Not the removed exerciseRecord product surface.',
      scopeIdPattern: 'customerId',
      payloadFields: <String>[
        'id',
        'customerId',
        'label',
        'weightKg',
        'updatedAt',
        'linkedExerciseKey',
      ],
      references: <SoftReference>[
        const SoftReference(
          fieldPath: 'customerId',
          targetCatalogId: customer,
          optional: false,
          description: 'Owning customer id (also mirrored in scope_id).',
        ),
      ],
      sourcePath: 'lib/features/customers/data/models/customer_maximal.dart',
    ),
    const EntityCatalogEntry(
      catalogId: planData,
      displayName: 'Plan data (nested)',
      locus: DataStorageLocus.nestedJson,
      summary:
          'Nested JSON object (Map) written into workoutPlan.planData; legacy '
          'JSON strings remain readable. Holds phases/weeks/days/exercises, '
          'mobility (items may carry sets/reps/rpe/setDetails/prescriptionScope/'
          'maximalRef like training exercises), and sessionExecutions diary. '
          'Plan-level lifecycle/schedule markers are top-level on workoutPlan '
          '(legacy nested keys still readable until rewrite).',
      payloadFields: <String>[
        'name',
        'mobilitySections',
        'mobilityItems',
        'phases',
        'weeks',
        'includesMobilityTab',
        'sessionCompletionByKey',
        'sessionSkippedByKey',
        'sessionOverrides',
        'sessionExecutions',
      ],
      references: <SoftReference>[
        SoftReference(
          fieldPath: 'mobilityItems[].customExerciseId',
          targetCatalogId: customExercise,
          optional: true,
          description: 'Mobility item → library exercise.',
        ),
        SoftReference(
          fieldPath: 'mobilityItems[].maximalRef',
          targetCatalogId: customerMaximal,
          optional: true,
          description:
              'Mobility item optional massimale link (measurement lift or custom).',
        ),
        SoftReference(
          fieldPath: 'exercises[].customExerciseId',
          targetCatalogId: customExercise,
          optional: true,
          description: 'Training block exercise → library exercise.',
        ),
        SoftReference(
          fieldPath: 'sessionExecutions[].exercises[].customExerciseId',
          targetCatalogId: customExercise,
          optional: true,
          description: 'Executed log exercise → library exercise.',
        ),
      ],
      includedInBackup: true,
      backupKey: 'entities',
      sourcePath: 'lib/features/workouts/domain/workout_routine_json_codec.dart',
    ),
    const EntityCatalogEntry(
      catalogId: userProfile,
      displayName: 'Coach user profile',
      locus: DataStorageLocus.sharedPreferences,
      summary:
          'Local coach profile fields (SharedPreferences; not coach_entities '
          'and not Supabase profiles table CRUD).',
      payloadFields: <String>[
        'displayName',
        'phone',
        'bio',
        'avatarUrl',
        'website',
        'subscriptionPlan',
      ],
      includedInBackup: true,
      backupKey: 'localUserProfile',
      prefsKeyPattern: 'local_user_profile_v1:\$userId',
      sourcePath: 'lib/core/storage/local_user_profile_store.dart',
    ),
    const EntityCatalogEntry(
      catalogId: pdfBrand,
      displayName: 'PDF brand kit',
      locus: DataStorageLocus.sharedPreferences,
      summary:
          'PDF studio branding + logo path/bytes. SharedPreferences + files; '
          'exported under backup top-level `pdfBrand` (logo as base64, no '
          'device-local path). Not stored in Postgres/coach_entities.',
      payloadFields: <String>[
        'studioName',
        'accentColorArgb',
        'disclaimer',
        'hidePowerCoachBranding',
        'logoRelativePath',
        'logoBase64',
        'logoExtension',
      ],
      includedInBackup: true,
      backupKey: 'pdfBrand',
      prefsKeyPattern: 'pdf_brand_v1:\$userId',
      sourcePath: 'lib/core/pdf/pdf_brand_store.dart',
    ),
    const EntityCatalogEntry(
      catalogId: userPreferences,
      displayName: 'User preferences',
      locus: DataStorageLocus.sharedPreferences,
      summary:
          'Settings + pinned/recent exercise ids exported under backup '
          '`preferences` as native JSON arrays (legacy string-encoded lists '
          'still accepted on import). SharedPreferences only (not coach_entities).',
      payloadFields: <String>[
        'settings_notifications_enabled',
        'app_locale_code',
        'settings_calendar_reminders_enabled',
        'settings_calendar_reminder_lead_hours',
        'workout_builder_compact_add_v1',
        'workout_builder_include_mobility_default_v1',
        'settings_maximal_weight_rounding_kg_v1',
        'pinned_exercise_ids_json_v1',
        'recent_exercise_ids_json_v1',
      ],
      references: <SoftReference>[
        SoftReference(
          fieldPath: 'pinned_exercise_ids_json_v1[]',
          targetCatalogId: customExercise,
          optional: true,
          description:
              'Pinned library exercise ids (backup array; device prefs string).',
        ),
        SoftReference(
          fieldPath: 'recent_exercise_ids_json_v1[]',
          targetCatalogId: customExercise,
          optional: true,
          description:
              'Recent library exercise ids (backup array; device prefs string).',
        ),
      ],
      includedInBackup: true,
      backupKey: 'preferences',
      prefsKeyPattern: 'see SettingsPrefsKeys + pin/recent stores',
      sourcePath: 'lib/features/settings/data/user_preferences_repository.dart',
    ),
    const EntityCatalogEntry(
      catalogId: workoutDraft,
      displayName: 'Workout builder draft',
      locus: DataStorageLocus.sharedPreferences,
      summary: 'In-progress workout builder draft. Not part of backup export.',
      payloadFields: <String>['workout_routine_draft'],
      includedInBackup: false,
      prefsKeyPattern: 'workout_routine_draft',
      sourcePath: 'lib/features/workouts/data/workout_draft_store.dart',
    ),
    const EntityCatalogEntry(
      catalogId: cloudBackupMeta,
      displayName: 'Cloud backup metadata',
      locus: DataStorageLocus.sharedPreferences,
      summary:
          'Auto-snapshot / last-sync timestamps for cloud backup UX. Not part '
          'of the backup entity envelope.',
      payloadFields: <String>[
        'auto_cloud_snapshot_*',
        'last_cloud_sync_at_v1_\$userId',
        'backup_last_successful_at_v1_\$userId',
      ],
      includedInBackup: false,
      prefsKeyPattern: 'auto_cloud_snapshot_* / backup_last_successful_at_v1_*',
      sourcePath: 'lib/core/backup/auto_cloud_snapshot_store.dart',
    ),
  ]);

  /// Coach-entity entries (one per [OfflineEntityType]; cloud SoT + Drift cache).
  static Iterable<EntityCatalogEntry> get driftEntries =>
      entries.where((e) => e.driftType != null);

  /// Alias: cloud SoT coach entity entries (same set as [driftEntries]).
  static Iterable<EntityCatalogEntry> get coachEntityEntries => driftEntries;

  /// Lookup by [EntityCatalogEntry.catalogId].
  static EntityCatalogEntry? byCatalogId(String catalogId) {
    for (final entry in entries) {
      if (entry.catalogId == catalogId) return entry;
    }
    return null;
  }

  /// Lookup by Drift / remote [OfflineEntityType].
  static EntityCatalogEntry? byDriftType(OfflineEntityType type) {
    for (final entry in entries) {
      if (entry.driftType == type) return entry;
    }
    return null;
  }

  /// Soft references whose [SoftReference.targetCatalogId] matches [catalogId],
  /// or all references when [catalogId] is null.
  static List<SoftReference> softReferences({String? fromCatalogId}) {
    final out = <SoftReference>[];
    for (final entry in entries) {
      if (fromCatalogId != null && entry.catalogId != fromCatalogId) continue;
      out.addAll(entry.references);
    }
    return List.unmodifiable(out);
  }

  /// JSON document for OpenMetadata / tooling ingestion.
  static Map<String, dynamic> toJsonDocument() => <String, dynamic>{
        'schemaVersion': 2,
        'exportFormat': 'powercoach_data_catalog_v2',
        'coachEntities': <String, dynamic>{
          'remoteTable': CoachEntityRowContract.remoteTable,
          'remoteRowFields': CoachEntityRowContract.remoteRowFields,
          'softDeleteColumn': CoachEntityRowContract.softDeleteColumn,
          'rlsNote': CoachEntityRowContract.rlsNote,
          'softFkNote': CoachEntityRowContract.softFkNote,
          'typeCheckValues': CoachEntityRowContract.typeCheckValues,
        },
        'entries': entries.map((e) => e.toJson()).toList(growable: false),
      };
}
