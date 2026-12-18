# Coach–Athlete M1 Preparation — Repository Inventory and Migration Readiness

 > **Status:** Repository-side M1 preparation complete. Remote Supabase parity and runtime validation are explicit external gates before M1 implementation.  
> **Date:** 2026-12-16  
> **Branch:** `feature/coach-athlete-schema-draft`  
> **Purpose:** Complete the repository-side preparation required before authoring executable identity/mapping migrations.

## 1. Executive outcome

The repository-side inventory now confirms:

- 7 ordered SQL migrations under `supabase/migrations/`.
- 7 deployed-function source directories under `supabase/functions/`, plus shared helpers.
- One explicitly provisioned Storage bucket: private `user-backups`, with four owner-folder policies.
- The existing `coach_entities` table is a JSONB Coach-owned document store with owner-only RLS. Its current policy and grants must remain unchanged.
- The workout routine domain is richer than a flat exercise list: phases, weeks, days, exercises, multiple set prescriptions, supersets, custom-exercise references, maximal references, session overrides and legacy session execution maps are represented.
- No Coach–Athlete migration, table, RPC, Edge Function, Storage bucket or policy is present in the inspected repository baseline.

This is repository evidence only. It does not establish that the remote Supabase project has exactly this migration history, schema, policy set, Storage state, or function deployment.

## 2. Supabase migration inventory

The complete `supabase/migrations/` directory on this branch contains:

| Order | Migration | Responsibility | Security / compatibility observations |
|---|---|---|---|
| 1 | `20260709143000_billing_entitlements.sql` | Per-user billing entitlement | RLS enabled; authenticated user can select own row; writes revoked from client roles. |
| 2 | `20260716220000_billing_entitlements_billing_details.sql` | Billing detail extension | Must be reviewed with the first billing migration when reconstructing baseline. |
| 3 | `20260719220000_invite_promo_codes.sql` | Promo codes, redemptions, coupon requests | Client writes revoked; user-scoped reads for redemptions/requests; promo codes have no client access. |
| 4 | `20260808220000_user_backups_storage.sql` | Private backup bucket and object policies | Bucket `user-backups`; object path starts with `auth.uid()`; owner-only read/write/update/delete. |
| 5 | `20261003200000_coach_entities.sql` | Coach business entities | JSONB table; PK `(user_id,type,id)`; RLS owner-only; authenticated CRUD; anon revoked. |
| 6 | `20261012120000_access_waitlist.sql` | Public app-access waitlist | No client table grants or policies; inserts through service-role Edge Function. |
| 7 | `20261020085353_coach_entities_customer_maximal.sql` | Add `customerMaximal` entity type | Replaces entity-type CHECK constraint; no new relation or sharing behavior. |

### 2.1 Migration implications

1. New Coach–Athlete domain objects must use separate normalized tables and additive migrations.
2. Do not alter the `coach_entities` owner-only RLS policies or broaden its grants.
3. Identity and mapping migration must not backfill by matching email. A mapping row is created only after an explicit Coach action / approved mapping workflow.
4. Migration ordering must respect all existing auth, billing and Storage dependencies; the new identity/mapping migration must not modify unrelated billing or waitlist behavior.
5. The migration author must inspect the exact contents of migration 2 and the complete generated schema state before preparing the final baseline. The repository inventory alone is not a substitute for the deployed schema.

## 3. Supabase Storage inventory

The migration provisions one bucket:

- `user-backups` — private bucket for user backup snapshots.
- Object convention: `{auth.uid()}/backups/{isoTimestamp}.json`.
- Four policies on `storage.objects`: select, insert, update and delete.
- Every policy scopes to bucket `user-backups` and first folder segment equal to `auth.uid()::text`.
- No Coach–Athlete media bucket or media object policy exists in the inspected migration chain.

### 3.1 Implications for publication media

The approved Coach–Athlete media design requires private immutable object revisions, non-reused object keys and short-lived signed URLs. It must not reuse the backup bucket as a shared media surface. A dedicated bucket and narrowly scoped access path are required when media implementation begins. Exact authorization mechanism and object metadata contract must be validated in the M3 implementation design; no media bucket is created in this preparation step.

## 4. Edge Function inventory

The current `supabase/config.toml` declares these configured functions:

| Function | JWT verification | Current responsibility |
|---|---:|---|
| `stripe-webhook` | false | Stripe webhook ingress |
| `get-entitlement` | true | Authenticated entitlement read |
| `create-checkout-session` | true | Checkout session creation |
| `create-portal-session` | true | Billing portal session |
| `request-access` | false | Public waitlist request; service role stays server-side |

The repository contains additional function directories not declared in the inspected config:

- `redeem-promo-code`
- `request-coupon`

Shared helpers are under `supabase/functions/_shared/` (billing, promo and Supabase admin helpers).

### 4.1 Configuration gap to preserve

The two function directories above are not represented in the inspected `config.toml`. This is a pre-existing configuration/deployment question, not a Coach–Athlete change request. Do not silently add or alter their JWT settings as part of M1.

No invitation email, publication notification, media authorization or Coach–Athlete worker function exists yet. Future server-side functions must use the established server-only secret pattern; service-role credentials must never enter Flutter.

## 5. Workout plan and snapshot source inventory

### 5.1 Confirmed model surface

The inspected model files show:

- `WorkoutPlanApiModel` is the plan persistence/API boundary.
- `WorkoutRoutine` is the in-memory routine model and uses a dedicated JSON codec.
- Routine structure includes phases, weeks and days; legacy flat-week data is normalized by the model.
- Exercise prescriptions include sets, reps, RPE/free-form lines, notes, short names and prescription scope.
- Optional per-exercise set details support multiple prescription blocks (e.g. top set/back-off).
- Superset group IDs are represented.
- Exercise links can include `customExerciseId` and `maximalRef`.
- Routine-level fields include mobility sections/items, schedule markers, session completion/skipped maps, session overrides and embedded `sessionExecutions`.
- Plan payloads accept legacy `planData` representations (string or map), as recorded in M0.

### 5.2 Snapshot mapper requirements

The codec declares `workoutRoutineJsonSchemaVersion = 1` and `workoutRoutineJsonFormat = powercoach-workout-routine`. It supports a versioned export envelope or raw planData object; it rejects a future envelope schema version but accepts missing/older version metadata. Decoding also has compatibility defaults (including a default phase when no phase/week structure is present in some model paths), so a successful decode alone is not proof that source data was complete. Snapshot creation must distinguish a valid intentional default from a lossy fallback.

The publication snapshot mapper must:

1. Decode through the production WorkoutPlan/Routine codec rather than reading arbitrary JSON keys independently.
2. Preserve phase/week/day order and stable identifiers.
3. Preserve exercise identifiers, names, short names, notes, prescription scope, set details and superset grouping.
4. Preserve custom-exercise references as references only; do not assume the Coach's private custom-exercise row becomes Athlete-readable.
5. Preserve maximal references only if their semantics and referenced values are fully captured in the snapshot; do not leave a runtime dependency on mutable Coach-only data.
6. Treat mobility content and schedule metadata according to the agreed publication scope; do not omit fields merely because the first UI does not render them.
7. Exclude legacy execution state from the prescription snapshot unless an explicit product rule says otherwise. Execution is a separate aggregate.
8. Add fixture-based round-trip and backward-compatibility tests for each supported legacy JSON shape before M3 is implemented.

### 5.3 Codec findings and test inventory

The canonical codec path is `lib/features/workouts/domain/workout_routine_json_codec.dart` (not `data/`). Repository tests include `test/features/workouts/workout_routine_json_codec_test.dart`, `workout_routine_plan_encoder_test.dart`, `session_execution_codec_test.dart`, `session_execution_service_test.dart`, and `workout_plan_repository_session_test.dart`. These are existing regression tests, not evidence that the suite was executed in this preparation. No standalone fixture directory was identified in the inspected paths. Snapshot implementation must extend these tests with explicit historical payload fixtures and assertions that reject lossy fallback/default behavior.

### 5.4 Custom exercise and media references

The inspected WorkoutPlanRepository imports the custom exercise repository from `lib/features/exercise_library/data/custom_exercise_repository.dart`. The routine codec persists `customExerciseId` references on both training exercises and mobility items, and `maximalRef` references. The repository includes cleanup operations that remove orphan custom-exercise references while retaining display names. This establishes that custom-exercise references are soft references, not relational ownership guarantees.

`CustomExerciseItem` contains ID, name, optional description, parent ID, sort order, mobility flag, catalog source, muscle-group metadata, timestamps and row version. It contains no media URL, Storage object key or media metadata. `CustomExerciseRepository` is documented as a local-only library but persists through the existing `OfflineRepositorySupport` / `coach_entities` mechanism, under the `library` scope and `customExercise` type; it supports create/update/soft-delete and tree relationships. There is no custom-exercise image/media field in the inspected model. The publication snapshot must therefore embed the display fields needed by Athlete clients and must not require access to the Coach's custom exercise row.

No media object key or media URL field exists in the inspected custom-exercise model or routine codec. The reviewed repository does not establish a custom-exercise asset upload/download path. Publication media is therefore a separate future capability and must not be inferred from custom exercise references. M3 must introduce an explicit media contract only if media is included in the publication scope.

## 6. Legacy execution compatibility

The inspected legacy execution model confirms:

- `SessionExecution` is embedded in `WorkoutRoutine.sessionExecutions`.
- Logical key is `weekIndex-dayIndex`.
- Status values are `planned`, `completed`, `skipped`.
- Session date is date-only normalized; completed timestamp is nullable.
- Exercise rows contain `exerciseId`, name, optional `customExerciseId`, sets and boolean `completed`.
- Set rows contain string `reps`, string `load` and boolean `completed`.
- Legacy parsing defaults missing session date to the current date and unknown status to `planned`; those parser defaults are not evidence of original historical facts.
- `SessionExecutionService` delegates persistence to `WorkoutPlanRepository` and mutates the plan JSON aggregate.

### 6.1 Migration constraints

- Do not use the legacy service as the new Athlete execution persistence boundary.
- Do not infer a real InProgress start timestamp from a planned/completed legacy row.
- Do not infer RPE, load unit, or performed-set facts when absent.
- Do not silently promote incomplete/ambiguous records to Completed.
- Keep non-migratable legacy records available through the existing legacy Coach read path until a separately approved retirement policy exists.
- Any migration preview must classify records as migratable, ambiguous or non-migratable and provide counts before writes.

### 6.1 Execution write-path findings

The inspected `WorkoutPlanRepository` exposes the main legacy mutation paths: `setSessionCompleted`, `setSessionOccurrenceOverride`, `removeSessionOccurrenceOverride`, `upsertSessionExecution` and `deleteSessionExecution`. `SessionExecutionService` delegates save/remove to the repository; `upsertStatusStub` can create completed/skipped status records and removes a row for planned status. These mutate the parent plan JSON. The repository-wide tree and test inventory confirms corresponding presentation/test surfaces including `builder_session_log_handler_test.dart`, `session_execution_service_test.dart`, `session_log_sheet_test.dart`, `workout_builder_session_controller_test.dart`, `workout_plan_repository_session_test.dart` and `workout_diary_*` tests. The call-site audit for all production callers remains a development task, but all persistence entry points and the relevant regression-test clusters have been identified for planning.

## 7. Identity and mapping migration checklist

The first executable identity/mapping migration is expected to be additive and limited to the approved foundation.

### 7.1 Schema review

- [ ] Finalize `athlete_profiles` identity columns and nullable `user_id` association.
- [ ] Define canonical email storage/normalization and uniqueness semantics without treating email as an automatic identity merge key.
- [ ] Define explicit Coach-owned Customer-to-AthleteProfile mapping table and owner scope.
- [ ] Add FK and uniqueness constraints for profile identity and mapping cardinality.
- [ ] Ensure a Coach cannot map another Coach's Customer row.
- [ ] Preserve legacy Customer IDs as text identifiers; do not coerce them to UUID.
- [ ] Define profile/user unlink behavior and FK deletion behavior.
- [ ] Confirm whether profile identity is retained after Auth account deletion; do not choose a cascade policy without product/privacy approval.
- [ ] Define audit fields required for explicit mapping creation and correction.

### 7.2 Security review

- [ ] Enable RLS on every new table in the same migration that creates it.
- [ ] Revoke broad table privileges from `anon` and `authenticated` by default.
- [ ] Grant only explicitly required reads; route mutations through narrow RPCs.
- [ ] Derive actor from `auth.uid()`; never accept caller-supplied actor identity.
- [ ] Ensure private Customer payload remains accessible only through existing `coach_entities` owner boundary.
- [ ] Ensure no Athlete profile enumeration by unrelated users.
- [ ] Review SECURITY DEFINER ownership, fixed `search_path`, execute grants and helper exposure.
- [ ] Add pgTAP cases for Coach owner, linked Athlete, unrelated user and unauthenticated caller.

### 7.3 Migration and operations

- [ ] Fresh-apply the full existing migration chain to a disposable Supabase baseline.
- [ ] Compare resulting schema, grants, RLS policies, functions and Storage state to the remote project.
- [ ] Run migration against PostgreSQL/Supabase semantics; static inspection alone is insufficient.
- [ ] Verify existing Coach customer/plan workflows remain unchanged.
- [ ] Add reconciliation query/report for explicit mappings; default result is unmapped.
- [ ] Document forward repair and rollback constraints. Avoid destructive rollback after user data exists.
- [ ] Capture pre/post row counts and verify no changes to `coach_entities` data or policies.

## 8. Environment and validation gate

The repository contains Supabase configuration and SQL tests, but repository access does not prove that a Docker daemon, Supabase CLI, disposable database or remote project administration connection is available in the current execution environment.

Required validation environment:

1. Supabase CLI version pinned/documented.
2. Docker-compatible local runtime.
3. Disposable local Supabase stack initialized from the complete migration chain.
4. Independent Auth users for Coach, Athlete and unrelated-user security tests.
5. pgTAP enabled and test command documented.
6. CI job separate from Flutter analyze/unit tests, running migrations and database/RLS tests.
7. Sanitized fixture data only; no production personal data in local rehearsal.

**Gate status:** Not verified in this repository-only preparation. No migration has been applied; no PostgreSQL, RLS, pgTAP or concurrency test has been executed. Do not claim M1 implementation readiness until this gate has evidence.

## 9. Remaining open items and risk register

| Item | Status | Required evidence / owner |
|---|---|---|
| Exact remote migration history and schema parity | Open | Supabase project migration list and schema/policy snapshot |
| Local Supabase/Docker runtime availability | Open | Successful local stack start and health check |
| Codec and regression-test inventory | Complete for preparation | Codec structure and existing targeted tests identified; implementation must add historical fixtures and run the suite |
| Execution persistence and test surface | Complete for preparation | Repository mutation methods and test clusters identified; implementation must update all discovered callers |
| Custom exercise lifecycle and media representation | Complete for preparation | Coach-owned soft references, fields, CRUD and absence of media fields/path verified |
| Existing Edge Function deployment parity | Open | Remote function list and config comparison |
| Numeric SLO/RPO/RTO | Deferred to D-07 | Workload and infrastructure evidence |
| Privacy/retention policy | External D-05 | Accountable legal/privacy approval |

## 10. M1 preparation exit assessment

**Repository-side M1 preparation is complete.** The following preparation deliverables now have repository evidence: Supabase migration inventory, Storage policy inventory, Edge Function/config inventory, custom-exercise model/repository boundary, workout codec contract, legacy execution persistence entry points and the relevant regression-test clusters. The findings are recorded in this report and linked from the technical implementation plan.

The following are not repository-preparation tasks that can be closed by inspecting source alone; they remain hard gates before M1 database implementation:

1. Remote Supabase migration/schema/policy/Storage/function parity cannot be proven without authorized project metadata access.
2. A disposable local Supabase/PostgreSQL runtime has not been started or validated. GitHub repository access cannot establish Docker daemon or local CLI availability.
3. No migration, pgTAP, RLS or concurrency test has been executed. The existing `coach_entities_rls.sql` is a commented manual assertion script, not an executable test suite.
4. Legal/privacy D-05, provider configuration D-09 and workload/SLO D-07/D-10 remain external release/operational decisions, not blockers to repository inventory closure.

Therefore this closes **M1 Preparation**, not **M1 Database Foundation and Identity Mapping implementation**. No executable migration is authorized or claimed by this report.

## 11. Explicit non-claims

This report does not claim:
- that the remote Supabase project has the same migration chain as this branch;
- that every listed Edge Function is deployed or correctly configured;
- that the only Storage bucket in the remote project is `user-backups`;
- that all plan JSON variants have been enumerated;
- that any database test, migration rehearsal or Flutter test has been run;
- that any executable Coach–Athlete schema or application code exists.

## 12. Recommended next technical step

Proceed to M1 implementation planning only after the external database validation environment and remote schema baseline are available. Review the proposed `athlete_profiles` and mapping schema line-by-line against PostgreSQL constraints and the security checklist above, then author the first additive identity/mapping migration and executable database tests. The repository-side discovery work is complete; do not treat the absence of a local test runtime as a passed technical gate.
