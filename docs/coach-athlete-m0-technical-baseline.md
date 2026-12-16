# Coach–Athlete M0 — Technical Baseline and Repository Reconnaissance

> **Status:** Initial reconnaissance completed from repository source; runtime/database validation not performed  
> **Inspected baseline:** `main`  
> **Related plan:** [Coach–Athlete Technical Implementation Plan](coach-athlete-technical-implementation-plan.md)  
> **Date:** 2026-12-16

## 1. Executive finding

The existing application is not purely local-only and Supabase is not used only for authentication. The README's architecture summary is incomplete/stale relative to the implementation and the more specific architecture documents.

The verified current model is:

- Supabase `public.coach_entities` is the cloud source of truth for Coach business entities.
- Drift/SQLite `LocalEntities` is a per-user local cache, replaced per entity type after cloud pulls.
- Writes to Coach entities are remote-first and require an authenticated online session; the local cache is updated only after the remote upsert succeeds.
- Supabase Auth supplies the user JWT; RLS on `coach_entities` scopes rows to `user_id = auth.uid()`.
- SharedPreferences remain local for settings, drafts, pins/recents and PDF brand metadata.
- Supabase Storage `user-backups` carries optional JSON disaster-recovery snapshots; it is not the live entity CRUD mechanism.

Evidence: `docs/sync-strategy.md`, `docs/data-catalog.md`, `lib/core/remote/coach_entities_remote.dart`, `lib/core/sync/offline_repository_support.dart`, `lib/core/remote/coach_entities_sync_coordinator.dart`, and `lib/core/backup/cloud_backup_repository.dart`.

**Consequence:** The Coach–Athlete design can build on an existing Supabase/PostgreSQL backend and existing per-user cloud entity model. It must not assume a generic shared access model for `coach_entities`; the current owner-only RLS boundary remains unchanged. The new relational domain is a separate, normalized collaboration model.

## 2. Verified architecture inventory

### 2.1 Application and dependencies

- Flutter application, Material 3.
- Dart SDK constraint: `^3.9.2`.
- Supabase Flutter dependency: `supabase_flutter ^2.5.0`.
- Drift/SQLite dependencies: `drift ^2.26.0`, `drift_flutter ^0.2.8`, `sqlite3_flutter_libs ^0.5.28`.
- Routing: `go_router ^17.1.0`.
- Repository layout documented as `lib/core/` and feature modules under `lib/features/<name>/`, generally split into `presentation/`, `data/`, and `domain/`.

### 2.2 Cloud entity persistence

Verified in `lib/core/remote/coach_entities_remote.dart`:

- Table: `public.coach_entities`.
- Row key: `(user_id, type, id)`.
- Fields include `scope_id`, JSONB `payload`, `updated_at`, and soft-delete flag `deleted`.
- The authenticated user ID is read from the Supabase Auth client; client code does not supply an arbitrary actor ID.
- Remote reads are paginated; writes use upsert; deletes are soft deletes.
- The repository adapter uses the user's JWT and anon key, not service-role credentials.

Verified in `lib/core/sync/offline_repository_support.dart`:

- Write sequence: validate authenticated user and online status → remote upsert/soft-delete → Drift cache write.
- Reads are from the Drift cache.
- `pullAndReplaceCache` replaces local rows per entity type with the cloud snapshot.
- The outbox `enqueue` method is intentionally a no-op; there is no offline write outbox for this domain.

Verified in `lib/core/remote/coach_entities_sync_coordinator.dart`:

- Pull is triggered after sign-in and app resume.
- A one-shot local-to-cloud migration can defer pulls while initial upload is incomplete, avoiding replacement from a partial remote snapshot.

### 2.3 Existing Supabase schema and security

Verified migration: `supabase/migrations/20261003200000_coach_entities.sql`.

- `coach_entities` is a JSONB document table, not a normalized Customer/Plan relational schema.
- Primary key is `(user_id, type, id)`.
- RLS is enabled.
- Authenticated CRUD policies require `user_id = auth.uid()`.
- `anon` privileges are revoked.
- The app write path uses soft delete; hard delete is not the normal application operation.

Verified extension migration: `supabase/migrations/20261020085353_coach_entities_customer_maximal.sql`, which extends the allowed entity type set.

The existing RLS rehearsal at `supabase/tests/coach_entities_rls.sql` is a manual SQL assertion script with commented setup/expected outcomes. It is not evidence that the tests have been executed or automated in CI.

### 2.4 Customer model and ownership

Verified in `lib/features/customers/data/customer_repository.dart` and `lib/features/customers/data/models/customer.dart`:

- Customer is stored as an `OfflineEntityType.customer` JSON payload in `coach_entities`, with Drift cache.
- The Customer model includes `id`, `userId`, name, email, phone, date of birth, height, weight, notes, goals, PDF header preferences, favorite/archive flags, timestamps and rowVersion.
- Customer IDs are strings and are generated with local temporary IDs by the repository.
- Customer identity is coach-scoped; the cloud table row owner is the authenticated Coach.
- There is no existing normalized global AthleteProfile or relationship link in this model.

Implication: Customer remains the Coach's private record. The AthleteProfile and relationship must be separate domain records; do not make Customer globally readable or turn the existing JSON row into a shared profile.

### 2.5 Workout plan model

Verified in `lib/features/workouts/data/workout_plan_repository.dart` and `lib/features/workouts/data/workout_plan_api_model.dart`:

- Workout plans are `OfflineEntityType.workoutPlan` rows in `coach_entities`, with Drift cache.
- Plan payload includes string `id`, `customerId`, `userId`, name, `planData`, schedule/lifecycle metadata, timestamps and rowVersion.
- `planData` is nested JSON. The DTO accepts a JSON string or Map and normalizes it.
- Schedule fields such as startDate, endDate and currentWeek are top-level payload fields; readers retain compatibility with legacy nested markers.
- Plan reads and writes are scoped by Customer ID.
- Existing plan repository operations include create/update/delete, duplication and plan-data patching.

Implication: Publication snapshot generation must be built against the real JSON codec/model, not a newly invented shape. Snapshot schema versioning is needed to decouple future rendering from mutable plan data.

### 2.6 Existing execution model

Verified in `lib/features/workouts/domain/session_execution_service.dart`, `session_execution.dart`, and `workout_routine_model.dart`:

- Session executions are embedded in `WorkoutRoutine.sessionExecutions`, inside workout plan `planData`.
- Logical session key is currently `weekIndex-dayIndex`.
- Current status enum is `planned`, `completed`, `skipped`; it does not implement the approved new lifecycle `InProgress/Completed/Abandoned`.
- `SessionExecution` stores sessionKey, weekIndex, dayIndex, sessionDate, status, completedAt, notes and executed exercises.
- `ExecutedExercise` stores exerciseId, name, optional customExerciseId, sets and a boolean `completed`.
- `ExecutedSet` stores reps and load as strings plus a boolean `completed`; there is no persisted RPE or explicit load unit in this model.
- The service writes execution changes by updating the parent WorkoutPlan's `planData`.

Implication: New Athlete execution must be a separate relational aggregate. Legacy execution conversion must be conservative and must not invent InProgress timestamps, RPE, load units or performed-set facts that are absent from source data.

### 2.7 Authentication and routing

Verified in `lib/core/auth/supabase_bootstrap.dart`, `lib/app.dart`, and `lib/core/routing/route_redirect.dart`:

- Supabase Auth initialization restores the current session and exposes `currentUser`.
- The router refreshes on Auth state changes.
- Protected app routes currently require only a signed-in user.
- There is no inspected evidence of Coach/Athlete capability-aware routing in the current route guard.
- Existing authenticated Coach surfaces include customers, dashboard, workouts, settings and exercise library.

Implication: The Athlete capability requires a distinct authorization-aware navigation/context layer. A logged-in user must not automatically be assumed to have access to Coach or Athlete resources.

### 2.8 CI and validation

Verified in `.github/workflows/flutter-ci.yml`:

- Flutter version pinned to 3.35.6.
- CI runs `flutter analyze` and sharded `flutter test test/`.
- Workflow ignores Markdown and `docs/**` changes for PR/push triggers.
- The inspected workflow does not define Supabase migration, PostgreSQL, RLS, pgTAP or concurrency test jobs.

The `supabase/tests/coach_entities_rls.sql` file describes a manual local-stack rehearsal. No database test execution result was found in the inspected sources or commit workflow runs for the current documentation-only PR head.

## 3. Compatibility map

| Existing component | Existing responsibility | Coach–Athlete impact |
|---|---|---|
| Supabase Auth | Auth identity/session | Reuse for identity; verified-email acceptance check required |
| `coach_entities` | Coach-owned JSONB cloud SoT | Keep owner-only; do not share Athlete execution data through it |
| Drift `LocalEntities` | Per-user cache | Existing Coach cache remains; new domain read/write cache behavior must be explicitly designed |
| `CustomerRepository` | Coach-owned Customer CRUD | Add explicit mapping flow; never equate Customer with global AthleteProfile |
| `WorkoutPlanRepository` | Coach prescription CRUD | Add publication command; source plan remains coach-owned |
| `planData` JSON | Plan structure and legacy embedded executions | Snapshot mapper must use current codecs; legacy execution remains separate migration concern |
| `SessionExecutionService` | Mutates execution embedded in planData | Do not reuse as the new Athlete execution persistence boundary |
| Router/Auth guard | Signed-in gate | Extend with server-derived capability/relationship authorization context |
| Supabase migrations | Existing JSONB entity schema and RLS | Add separate normalized domain migrations; preserve existing table/policies |
| Flutter CI | Analyze + unit/widget tests | Add independent database/RLS/concurrency validation pipeline |

## 4. Risks and implementation constraints

### R1 — Existing legacy schema is document-oriented

`coach_entities` has no relational foreign keys from Customer to WorkoutPlan; the references are soft IDs in JSONB payloads. New domain relations need normalized FKs and must not assume that legacy ownership can be expressed through existing FK constraints.

### R2 — Customer is private and Coach-owned

The Customer payload includes personal data and is currently readable only by its owner through RLS. Athlete access must be mediated by AthleteProfile, publication and execution domain records, not by widening Customer RLS.

### R3 — Existing execution semantics differ materially

Legacy records are session completion logs, not the new in-progress execution aggregate. Mapping them to the new model requires a field-by-field reconstruction rule and a conservative fallback for incomplete/ambiguous records.

### R4 — Plan JSON is evolving and compatibility-sensitive

The repository explicitly preserves legacy nested schedule markers and accepts `planData` as String or Map. The publication snapshot mapper needs fixture-based tests from real supported plan JSON variants.

### R5 — New domain online/offline contract

The current Coach business data path is online-write-required with Drift cache and no offline outbox. The approved MVP excludes an offline outbox for the new collaboration flow. The implementation must preserve this constraint unless a separate product decision changes it.

### R6 — CI does not validate Supabase behavior

Flutter CI cannot prove RLS, PostgreSQL constraints, transactional locking or race guarantees. A separate local Supabase/PostgreSQL validation path is mandatory before implementing or releasing the relevant database increments.

### R7 — README architecture summary needs correction

The README currently says Supabase is used for authentication only and implies no remote business-data synchronization. This conflicts with `docs/sync-strategy.md`, `docs/data-catalog.md`, and the implementation. Treat the specific sync strategy/data catalog and code as the authoritative architecture evidence. README correction is a documentation hygiene task, not a product requirement.

## 5. Technical Planning consequences

1. **Do not redesign the entire data layer.** Reuse Supabase Auth, the existing Supabase project, migration system, and the established Coach entity boundary.
2. **Do not add Athlete fields to Customer.** Add separate AthleteProfile, mapping, relationship, invitation, publication and execution aggregates.
3. **Do not widen `coach_entities` RLS.** The new domain must have its own narrowly scoped policies and RPCs.
4. **Do not store Athlete executions in `workoutPlan.planData`.** Keep the existing legacy Coach execution path intact while the new normalized execution aggregate is introduced.
5. **Do not use the legacy SessionExecutionService as the new execution API.** Introduce a separate Athlete execution repository/service against the relational contract.
6. **Build publication snapshots from the actual WorkoutPlanApiModel and workout routine JSON codec.** Preserve plan version semantics independently from source-plan edits.
7. **Migration needs two distinct concerns:** (a) explicit Customer-to-AthleteProfile linking for new relationships; (b) optional conservative migration of historical embedded executions. They must not be conflated.
8. **Database validation must be added as a distinct CI/local test capability.** Flutter test success is not a substitute.

## 6. M0 completion assessment

**Completed for initial technical planning:** application/dependency baseline, cloud/local persistence architecture, Customer and WorkoutPlan models, execution model, Auth/routing baseline, existing Supabase table/RLS approach and Flutter CI coverage have been inspected from source files.

**Not completed / still requires deeper inspection before executable migration work:**
- Full directory-level inventory of all existing migrations, Storage policies and Edge Functions.
- Exact generated Drift schema/table definitions and DB migration history.
- Full plan JSON fixture inventory, including custom exercise/media references and legacy variants.
- Full Customer/WorkoutPlan repository behavior and all mutation paths.
- Current Supabase project migration state and deployed schema parity.
- Actual local Supabase/PostgreSQL test execution.

These are explicit technical validation tasks; this report does not claim database or application tests were run.

## 7. Recommended next step

Proceed to **M1 preparation**, not direct migration authoring:

1. Build an exhaustive inventory of the current Supabase migration chain and deployed schema state.
2. Inspect the remaining repository code for plan JSON codecs, custom exercise/media references and every execution write path.
3. Convert the schema proposal into a migration-by-migration review checklist.
4. Set up a disposable local Supabase test environment and independent Auth identities.
5. Only then author the first additive identity/mapping migration, with deny-by-default RLS/grants in the same migration and pgTAP coverage.

The first executable migration must not begin until the exact existing Supabase baseline and migration history are known.
