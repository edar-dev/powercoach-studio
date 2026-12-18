# Coach–Athlete — P2 Data Dictionary and Ownership Classification

**Status:** Design proposal; not an approved physical schema.  
**Authority:** `docs/coach-athlete-experience.md` R-01–R-233, D-01–D-10; P2 database/security design; P3 backend contracts.  
**Related review:** `docs/coach-athlete-sql-draft-cross-review.md`.  
**Scope:** Field-level design preparation only. No executable SQL, migrations, runtime validation or production changes.

## 1. Interpretation rules

This dictionary separates (a) fields already present in the SQL review draft, (b) domain attributes required by approved product behavior but not yet represented in SQL, and (c) technical metadata proposed to enforce lifecycle/security. It does not assert that every proposed field must be a physical column; normalized child tables, JSON snapshots and derived projections remain design alternatives.

Sensitivity labels:
- **S0 — Operational:** non-personal technical identifiers/state.
- **S1 — Personal:** ordinary account/profile or relationship metadata.
- **S2 — Sensitive personal:** workout execution, measurements, goals, private notes, private media references or detailed history.
- **S3 — Security secret:** raw invitation token, token hash, credentials, signing material or service secrets. S3 must never appear in general client projections or logs.

Ownership labels:
- **Athlete:** Athlete-owned personal information.
- **Coach:** Coach-owned private source information (including Customer record and source plan).
- **Relationship:** scoped to one Coach–Athlete relationship; access depends on current relationship state.
- **System:** server-generated operational/security metadata.
- **Recipient:** private notification/export artifact for its intended user.
- **Derived:** rebuildable projection, never canonical source of truth.

A former Coach must not retain access to Athlete-owned or relationship-scoped personal/execution data after revocation. Coach-owned source records remain Coach-owned. Audit and legally retained records require separate purpose/access rules and do not restore product access.

## 2. Existing SQL draft — field inventory and classification

The following lists the current draft columns, not a validation that their constraints or policies are sufficient.

### 2.1 Identity and mapping

| Relation / field | Meaning | Owner / sensitivity | Contract and review |
|---|---|---|---|
| `athlete_profiles.id` | Stable global AthleteProfile identifier | System / S0 | Never derive from Auth UUID or email |
| `athlete_profiles.user_id` | Optional linked Auth account | Athlete + System / S1 | Nullable before account linking; unique when present; client cannot set/change directly |
| `created_at`, `updated_at` | Profile lifecycle timestamps | System / S0 | Server-generated; update semantics must be consistent |
| `coach_customer_athlete_mappings.id` | Mapping identity | System / S0 | Coach-scoped mapping record |
| `coach_user_id` | Owning Coach Auth ID | Coach / S1 | Must equal authenticated Coach for management |
| `customer_id` | Existing Customer ID in owner-only `coach_entities` | Coach / S2 | RPC verifies owner, type=customer and not deleted; never exposed to Athlete |
| `athlete_profile_id` | Explicit global AthleteProfile link | Relationship / S1 | No email/name inference |
| `created_at`, `archived_at` | Mapping lifecycle | System / S0 | DB-01 must decide archive/reactivation generation semantics |

### 2.2 Invitations, relationships and blocks

| Relation / field | Meaning | Owner / sensitivity | Contract and review |
|---|---|---|---|
| `coach_athlete_invitations.id` | Invitation identity | System / S0 | Stable reference |
| `coach_user_id`, immutable Coach-owned Customer context, recipient email and normalized recipient (logical contract) | Pending invitation ownership and target | Relationship / S1–S2 | Pending invitation must not require mapping_id or athlete_profile_id; PD-UX-05 creates mapping only during verified acceptance. Exact FK and immutable Customer reference representation remain CA-03/CA-04 design work |
| `recipient_email`, `recipient_email_normalized` | Delivery/acceptance address and competing-invitation correlation key | Recipient + System / S2 | Immutable after issue; canonical comparison is case-insensitive `lower(trim(email))`; no alias folding; used to correlate Pending invitations only, never as permanent Athlete identity |
| `token_hash` | One-time token verifier | System / S3 | Never returned to client or logged; raw token exists only in controlled delivery flow |
| `status` | Pending/Accepted/Rejected/Revoked/Expired/Invalidated | System / S0 | Only transition RPC; terminal timestamp consistency DB-21 |
| `message` | Optional Coach invitation text | Coach / S2 | Length and content policy; never treat as authorization |
| `created_at`, `expires_at`, `responded_at`, `revoked_at`, `expired_at`, `invalidated_at` | Invitation lifecycle times | System / S1 | Server clock; mutually exclusive terminal timestamp combinations require checks |
| `coach_athlete_relationships.id` | Relationship generation | System / S0 | New relationship after revocation gets a new identity |
| `coach_user_id`, `athlete_profile_id`, `mapping_id`, `invitation_id` | Relationship parties and provenance | Relationship / S1–S2 | Immutable after creation; composite FKs bind the same parties |
| `status`, `activated_at`, `revoked_at`, `revoked_by` | Active/Revoked lifecycle | System / S1 | Revoked terminal; status/actor/time consistency |
| `athlete_coach_blocks.id`, `athlete_profile_id`, `coach_user_id`, `created_at`, `removed_at` | Athlete's block history | Athlete / S1 | Private to Athlete; blocks future invitations only; does not revoke active link |

### 2.3 Publications and media

| Relation / field | Meaning | Owner / sensitivity | Contract and review |
|---|---|---|---|
| `workout_publications.id` | Publication version identity | System / S0 | Immutable identity |
| `relationship_id`, `coach_user_id`, `athlete_profile_id` | Publication audience/ownership | Relationship / S1 | Exactly one Athlete; authorization rechecked |
| `source_plan_id` | Coach source-plan reference | Coach / S2 | Verify Coach owns source plan at publish time; not an Athlete-readable Customer/source key |
| `version` | Monotonic version per relationship/source plan | System / S0 | Allocated under serialization lock |
| `status`, `published_at`, `starts_on`, `ends_on`, `withdrawn_at`, `superseded_at`, `superseded_by_publication_id` | Publication lifecycle and validity | Relationship / S1 | Snapshot/version/ownership immutable; only approved lifecycle transition fields mutable |
| `snapshot`, `snapshot_schema_version` | Full immutable prescription and display context | Relationship / S2 | No dependency on mutable Coach source rows; schema-versioned; lossy decode/defaults reject publication |
| `workout_publication_media.id`, `publication_id` | Media association identity | System / S0 | Exact publication binding |
| `media_key`, `object_version`, `media_type`, `metadata` | Immutable private media object revision | Relationship / S2 | Non-reused object key, immutable version, private bucket, short-lived signed URL; metadata allowlist required |

### 2.4 Execution and corrections

| Relation / field | Meaning | Owner / sensitivity | Contract and review |
|---|---|---|---|
| `workout_executions.id` | Execution identity | System / S0 | Created only on explicit start |
| `publication_id`, `relationship_id`, `athlete_profile_id` | Exact publication and owner binding | Relationship / S2 | Immutable; composite FK prevents cross-publication linkage |
| `session_key` | Logical session occurrence key | Relationship / S1 | Stable within publication; key semantics align with snapshot |
| `status` | InProgress/Completed/Abandoned | System / S0 | Frozen is not a status |
| `started_at`, `completed_at`, `abandoned_at`, `frozen_at` | Lifecycle/freeze timestamps | System / S1 | Mutually exclusive completion/abandonment; frozen only InProgress; server-set |
| `row_version`, `created_at`, `updated_at` | Optimistic concurrency and timestamps | System / S0 | Increment on accepted mutation |
| `workout_execution_exercises.id`, `execution_id` | Execution child identity/parent | Athlete / S2 | Parent authorization and lock required |
| `publication_exercise_key`, `name_snapshot`, `position` | Prescribed exercise reference/display and ordering | Relationship / S2 | Historical display independent of mutable catalog |
| `status`, `is_extra`, `notes`, `created_at` | Exercise result and Athlete notes | Athlete / S2 | Completed/Skipped rules; extra exercise never mutates catalog |
| `workout_execution_sets.id`, `execution_exercise_id`, `position` | Performed set identity and ordering | Athlete / S2 | Performed rows only |
| `reps`, `load_value`, `load_unit`, `rpe`, `notes`, `performed_at`, `created_at` | Actual performance | Athlete / S2 | reps positive integer; load optional with kg/lb; RPE 0–10 half steps; missing != zero; no RIR |
| `workout_execution_revisions.id`, `execution_id`, `target_type`, `target_id`, `field_path` | Correction identity and target | Athlete / S2 | Target must belong to same execution; strict target/field allowlist |
| `old_value`, `new_value`, `author_user_id`, `reason`, `created_at`, `revision_sequence` | Append-only correction provenance | Athlete / S2 | Never update/delete; sequence serialized; values minimized in audit/logs |

### 2.5 Notifications and operational records

| Relation / field | Meaning | Owner / sensitivity | Contract and review |
|---|---|---|---|
| `user_notifications.id`, `recipient_user_id` | Private inbox item and recipient | Recipient / S1–S2 | Recipient-only read |
| `event_id`, `event_type`, `resource_type`, `resource_id` | Business event and target reference | System / S1 | Stable deduplication key; opening reauthorizes target |
| `payload` | Minimal display payload | Recipient / S2 | No workout sets/reps/load/RPE/notes; no secrets |
| `read_at`, `created_at` | Inbox state/timestamp | Recipient + System / S0 | Read state does not mutate business event |
| `coach_athlete_audit_events.id`, `event_id`, `actor_user_id`, `relationship_id` | Audit identity and actor context | System / S1–S2 | Restricted access; no broad client table access |
| `event_type`, `resource_type`, `resource_id`, `metadata`, `created_at` | Technical audit record | System / S1–S2 | Minimize personal values; separate from business event and product access |
| `operation_idempotency.actor_user_id`, `operation`, `idempotency_key` | Actor/operation retry identity | System / S1 | No client table access; key scope defined per command |
| `request_hash`, `response_payload`, `created_at`, `completed_at` | Retry integrity and receipt | System / S2 | Hash mismatch conflicts; resource-bearing replay must reauthorize |
| `notification_outbox.id`, `event_id`, `channel`, `recipient`, `payload` | Asynchronous delivery intent | System / S2 | Worker-only; recipient/payload minimized; raw invitation token only in controlled email delivery payload |
| `status`, `attempt_count`, `next_attempt_at`, `last_error_code`, `claimed_by`, `lease_token`, `lease_expires_at`, `created_at`, `sent_at` | Delivery/retry/lease state | System / S0–S2 | Bounded retries and lease fencing; terminal failure/redrive contract DB-09/26 |

## 3. Missing approved MVP aggregates — required field-level contracts

These are domain contracts to complete before adding physical tables. Names below are descriptive concepts, not approved SQL identifiers.

### 3.1 Athlete profile and preferences (R-76–R-78, R-141–R-150; DB-13)

Required profile contract:
- Stable AthleteProfile identity and optional Auth linkage remain separate.
- Athlete-editable attributes must be selected from explicit MVP requirements; do not copy all Customer fields.
- Each attribute needs: canonical name, data type/format, required/optional rule, validation, sensitivity, owner, Coach visibility while Active, export behavior, deletion disposition, and whether it is snapshot-bound.
- Email is sourced/verified through Auth, not duplicated as an independently editable identity field.
- Profile edits must not rewrite Customer records or publication snapshots.

Required preference contract:
- Distinguish account-level settings from Coach/Athlete context-specific settings.
- Candidate preference groups already approved by R-145/R-146 include theme, relevant units and supported display/navigation preferences. Confirm exact enum/value sets against product baseline before schema commitment.
- Preferences are not historical performance facts and must not rewrite stored measurement/load units.

### 3.2 Goals and proposals (R-128–R-132; DB-14)

Goal canonical attributes:
- stable goal ID; relationship ID; author/creator; title; optional description; category; optional initial and target values; explicit unit when numeric; optional start/target dates; status; agreed notes; created/updated timestamps; status-transition provenance.
- Goal statuses: Active, Achieved, Cancelled, OnHold. Achievement is explicit; Achieved is immutable. OnHold reactivation is explicit.
- A proposal is a separate historical record: proposal ID, goal ID or proposed-new-goal reference, proposer, proposed change representation, status, submitted/decided timestamps, deciding Coach, optional response/reason, and idempotency/event references.
- Athlete proposal cannot mutate the agreed goal until accepted by Coach. Accept/reject decisions are serialized and auditable.
- Ownership/access is relationship-scoped; Coach access ends on revocation, Athlete retains own history.

### 3.3 Measurements and revisions (R-133–R-140; DB-15)

Measurement canonical attributes:
- stable measurement ID; AthleteProfile ID; optional relationship ID where recorded in Coach context; measurement type; numeric or explicitly typed value; explicit unit; measured_at; recorded_at; author identity; provenance (manual/import where supported); optional notes; status/void marker.
- Measurement type/unit compatibility must be explicit. No inferred units, values, missing-as-zero behavior or silent overwrite.
- Correction history is append-only: revision ID, measurement ID, sequence, old/new value and unit where changed, author, timestamp, optional reason.
- Logical voiding records actor/time/reason and excludes the measurement from current statistics without erasing its audit history.
- Athlete may record own measurements where supported; Coach writes require Active relationship. Visibility to Coach ends at revocation.

### 3.4 Calendar and personal schedule (R-118–R-127; DB-18)

Published schedule snapshot:
- publication ID and stable logical session key;
- optional planned date as a date-only value;
- source schedule ordering/identity required to render the publication;
- original planned date remains tied to the publication/execution history.

Athlete personal schedule:
- Athlete owner; publication/session reference where applicable; personal planned date/time representation; created/updated timestamps; optional user note only if explicitly in scope.
- Must be stored separately from Coach schedule and publication snapshot; it is not automatically visible to Coach.
- Date-only values are not UTC instants. Zoned date-times retain zone semantics. A planned/overdue date never creates an execution or auto-skips a session.

### 3.5 Export and deletion (R-79–R-82, R-173, R-199; DB-16)

Export job contract:
- job ID; requesting Athlete; requested/started/completed/failed timestamps; state; scope/schema version; artifact storage reference; artifact expiry; safe failure code; worker lease/retry metadata.
- Export includes only the requester's own profile, publications, executions, revisions, measurements and relationship history; excludes Coach-private Customer data and other Athletes.
- Download requires fresh authorization and short-lived access; artifact must not be public.

Deletion request/disposition contract:
- request ID; Athlete subject; requester; state Requested/UnderReview/Completed/Rejected; submitted/reviewed/completed timestamps; reviewer/decision metadata; category-level disposition; legal-hold reference/status where applicable; worker/retry status.
- Per-category disposition must distinguish delete, anonymize, retain under approved basis, inaccessible pending review, and not applicable. Exact enum and legal rationale require D-05 review.
- A durable deletion/anonymization ledger must be consulted during backup restore so deleted data/access is not resurrected.
- No retention duration or legal basis is selected in this document.

### 3.6 Statistics and derived data (R-83–R-90; DB-17)

Canonical source remains executions + append-only revisions + void markers and measurement events/revisions. Statistics are derived and rebuildable.
- Define each metric with formula, source event timestamp, unit, grouping key, inclusion/exclusion statuses, correction resolution and empty/missing semantics.
- Volume: performed reps × actual load only where both exist; group by explicit load unit. Missing load contributes no load-volume.
- Counts distinguish Completed, Abandoned, InProgress and frozen sessions. Frozen/InProgress/Abandoned are not completed.
- Time filters specify inclusive/exclusive boundaries and the event timestamp used (completion time or measured_at as applicable).
- No e1RM, normalization, clinical inference, automatic recommendations, cross-Athlete ranking or invalid exercise/unit comparisons.
- Any materialized projection requires source watermark/version, invalidation triggers and full rebuild procedure. It cannot block execution writes.

## 4. Cross-domain field invariants

1. Actor identity is derived from authenticated context or a narrowly scoped worker identity, never from a client-supplied actor field.
2. Foreign keys and RPC validation bind child rows to the same parent aggregate, relationship and Athlete.
3. Relationship revocation is checked at operation time for every Coach read/write and every signed media URL issuance.
4. Athlete history remains available to Athlete subject to deletion policy; former Coach access to personal/execution data and derived aggregates ends immediately after revocation.
5. Snapshot and completed execution content is immutable; corrections append history.
6. All time fields must state whether they are date-only, local zoned datetime or UTC instant. Database event timestamps use UTC; display uses local timezone.
7. Missing, zero, not applicable, voided and unknown are distinct states.
8. User-authored free text is private content; avoid copying it into audit, notification, email or analytics payloads.
9. Technical audit is not a business data source, not a notification channel and not a mechanism to restore access.
10. Deletion disposition and retention are governed by D-05; no automatic cascade may silently violate approved history/retention rules.

## 5. DB-01–DB-26 disposition register

Historical register wording: all DB items were initially Open. The current disposition is governed by §12 below. A design disposition is not runtime verification; media-specific DB-12/DB-24 are deferred from MVP.

| ID | Topic | Current disposition | Required evidence / closure artifact |
|---|---|---|---|
| DB-01 | Mapping lifecycle and uniqueness | Open | Decide archive/reactivate-in-place versus mapping generations; define history and active uniqueness |
| DB-02 | One active mapping per Coach/Athlete | Open | Constraint/index invariant across distinct Customer rows; duplicate resolution semantics |
| DB-03 | Profile/Auth identity lifecycle | Open | Account deletion/recreation/relinking behavior consistent with D-05; no email recovery identity |
| DB-04 | Composite FK/redundant uniqueness | Open | Constraint dependency map and PostgreSQL-valid FK/unique design |
| DB-05 | Frozen execution uniqueness | Open | Key semantics across relationship generations and historical frozen rows |
| DB-06 | Publication immutability | Open | Immutable-column matrix and narrowly allowed status transition mechanism |
| DB-07 | Execution child invariants | Open | Parent-locking validation for Pending/Skipped sets and active relationship |
| DB-08 | Revision target integrity | Open | Same-execution target validation and field-path allowlist |
| DB-09 | Outbox terminal/retry semantics | Open | Bounded retry policy, terminal Failed, dead-letter and authorized redrive |
| DB-10 | Privacy classification/deletion graph | Open | Approved category data map, access/retention/legal disposition; D-05 dependency |
| DB-11 | In-app notification scope | Open | R-71 event/recipient/payload matrix plus stale-resource reauthorization |
| DB-12 | Media source/attachment contract | Deferred — future scope (PD-UX-03) | Reopen only through approved scope change; no MVP media table, upload, resolution or Storage policy |
| DB-13 | Athlete profile persistence | Open | Attribute-level dictionary, visibility/edit/export/deletion policy |
| DB-14 | Goals/proposals | Open | Goal/proposal schema, transitions, immutable achieved state and decision concurrency |
| DB-15 | Measurements/revisions/voiding | Open | Value/unit/provenance model, correction sequence and effective-value query |
| DB-16 | Export/deletion workflows | Open | Job/request state machines, category ledger, artifact security and restore reapplication |
| DB-17 | Statistics/derived data | Open | Metric formula catalogue, query boundaries, authorization and rebuild/invalidation contract |
| DB-18 | Calendar/personal schedule | Open | Date/time types, publication snapshot and private Athlete schedule separation |
| DB-19 | Notification routing | Open | Complete event routing and atomic event creation across all approved events |
| DB-20 | Feature flags/migration compatibility | Open | Existing/new server-side source, default-deny API enforcement and legacy migration state |
| DB-21 | State/timestamp integrity | Open | Full status-to-timestamp truth tables and cross-row enforcement plan |
| DB-22 | Idempotency replay authorization | Open | Non-sensitive receipt or reauthorization strategy, payload-hash conflict and retention |
| DB-23 | Invitation email normalization | Partially resolved — product rule approved | Case-insensitive `lower(trim(email))`; no alias folding; immutable invitation recipient; same normalized email defines competing Pending invitations. Confirm pinned Supabase Auth behavior before implementation |
| DB-24 | Media asset contract | Deferred — future scope (PD-UX-03) | Reopen only through approved scope change; existing user-backup Storage remains unchanged |
| DB-25 | Post-revocation access | Open | Complete resource/channel/cache/export/media access matrix |
| DB-26 | Outbox delivery | Open | Lease fencing/renewal, retry bounds, dead-letter, redrive and delivery projection |

## 6. P2 closure sequence

1. Approve the field-level ownership and sensitivity model for each aggregate; mark each proposed field as canonical, derived, snapshot-only or operational.
2. Complete domain lifecycle truth tables for invitation, relationship, mapping, publication, execution, goals, proposals, measurements, export, deletion and outbox.
3. Complete constraints/indexes and cross-aggregate foreign-key strategy against the lifecycle truth tables.
4. Complete per-table RLS/grant intent and operation-level authorization matrix, including all resources after revocation.
5. Reconcile P3 RPC/query/event signatures, lock order, idempotency and error envelope against every aggregate.
6. Link each field/constraint/authorization rule to individual R-IDs and verification IDs.
7. Keep D-05/D-07/D-09/D-10 and remote runtime/parity as explicit external evidence gates. They are not marked passed by this design work.

## 7. P2 status

**P2 remains In progress.** This dictionary makes missing domain contracts explicit but does not close DB-01–DB-26, validate PostgreSQL semantics, certify RLS, or authorize implementation/migrations. PR #347 remains Draft and unmerged.


## 8. P2–P3–P4 reconciliation: profile, preferences, goals, measurements and calendar

Cross-review of R-118–R-150 found the following missing or underspecified contracts. This section does not approve unspecified physical fields or local preference persistence.

### 8.1 CoachProfile (R-141, R-143)
The dictionary previously described AthleteProfile but omitted CoachProfile. CoachProfile is a distinct aggregate linked to the authenticated Coach account; linkage is not client-editable. Only explicitly selected professional-profile attributes belong here. Each field requires type/format, required/optional status, validation, sensitivity, export/deletion classification and an explicit Athlete disclosure decision. Default Athlete projection is none. CoachProfile edits never mutate Customer, AthleteProfile or publication snapshots. No exact professional fields are invented; P3 requires own-profile read/update with allowlisted fields and owner authorization; P4 adds a dedicated Settings surface.

### 8.2 Preferences (R-145–R-150)
The bounded MVP catalogue is: shared theme; relevant display units; supported display preferences; context-specific navigation preferences and remembered last context; UI language with system fallback; and explicit synced-vs-local classification. Historical stored values retain original units. User-authored content is not automatically translated. No granular notification preferences exist in MVP (R-149). Preferences never grant authorization and must not be stored in `coach_entities` unless genuinely Coach business-domain data. Exact enums and local/synced classification require inventory of current app settings before physical persistence is chosen.

### 8.3 Goals (R-129–R-132)
Preserve quantitative and descriptive goals. Required fields include title, description, category, optional initial/target values, unit, dates, status and agreed notes. Numeric values and unit are optional together for descriptive goals; never infer them. Goal and proposal history remain separate; proposal acceptance is the only path that applies an Athlete-proposed change.

### 8.4 Measurements and statistics (R-133–R-140)
Measurement types cover weight, circumference, supported body-composition measures and custom types (R-134). The supported body-composition list, precision/range and unit compatibility catalogue remain open design inputs. Provenance includes manual/import (R-133), without implying external fitness-provider integration. Trends group by type, unit and time; missing dates remain missing; comparisons require compatible types/units or explicit valid conversion; differences are descriptive, not clinical (R-137/R-138). Statistics use corrected effective values and exclude voided records. Export includes measurement revisions, units, dates, author and void status (R-140), not only current measurement values.

### 8.5 Personal schedule (R-123)
R-123 permits a separate private Athlete personal schedule but does not define deletion, timed-entry granularity or free-text notes. Do not treat generic create/update/remove as an approved CRUD contract: deletion and timed-entry support remain decision-required. Personal entries never mutate Coach publication snapshots or create executions.

### 8.6 Cross-artifact action register
| Gap | Required alignment | Closure evidence |
|---|---|---|
| CoachProfile omitted | Add field allowlist, private-by-default projection, own read/update and UX surface | R-141/R-143 → dictionary, P3 contract, P4 acceptance |
| Preferences underspecified | R-145–R-150 ownership, scope, sync/local matrix; exclude notification preferences | Existing settings inventory and preference matrix |
| Goals | Quantitative/descriptive validation and separate proposal history | Field validation and lifecycle tests |
| Measurements | Type/unit/precision catalogue, custom types, provenance | Measurement catalogue and test vectors |
| Trends/comparisons | Type/unit/time grouping, missing dates, compatible comparison | Deterministic MEAS/STAT tests |
| Export | Include measurement revisions and provenance | Export manifest and EXP tests |
| Personal schedule | Do not assume delete or timed entries | R-123 action/field contract |

## 9. Existing preference and profile repository inventory

Static inspection of the current main branch settings/profile implementation adds the following evidence. This inventory does not imply that legacy Coach settings should be copied into Athlete preferences or into the new relational schema.

| Existing setting / field | Current source and persistence | Coach–Athlete disposition |
|---|---|---|
| UI locale | UserPreferencesRepository / SharedPreferences; included in backup preferences | Candidate account-level preference; preserve system fallback; reconcile backup sync semantics before remote persistence |
| notificationsEnabled | SharedPreferences; legacy global notification toggle | Must not suppress mandatory Coach–Athlete in-app notifications or invitation email under R-149. Existing legacy behavior must be isolated and regression-tested |
| calendarRemindersEnabled / calendarReminderLeadHours | SharedPreferences; legacy reminder controls | Exclude from Coach–Athlete MVP because R-127 excludes automatic reminders |
| workoutBuilderCompactAdd | SharedPreferences; Coach builder preference | Coach-context local preference; not an Athlete preference |
| workoutBuilderIncludeMobilityDefault | SharedPreferences; Coach builder default | Coach-context preference for new plans only; not part of Athlete account preferences |
| maximalWeightRoundingKg | SharedPreferences; Coach-global builder calculation preference | Coach-context preference; does not alter historical prescription/execution values |
| pinned/recent exercise IDs | Local stores; backup behavior exists | Coach catalog navigation state; do not expose or sync as Athlete preferences |
| analyticsConsent | SharedPreferences | Existing consent remains governed by current privacy implementation; no new Coach–Athlete product analytics events are approved |
| Coach local profile displayName/phone/bio/avatarUrl/website | LocalCoachProfileRepository; email from Supabase Auth; subscriptionPlan also present | Candidate CoachProfile attributes only. Email remains Auth-managed; subscriptionPlan is commercial/billing data and excluded from CoachProfile MVP. Do not silently change local persistence to remote or expose fields to Athlete |
| Coach tools settings | SharedPreferences keys under coachTools* | Coach-only local tool settings; excluded from Athlete preferences |

### 9.1 Preference decision matrix

- **Account-level candidate:** UI language/locale. Existing code stores it locally and includes it in backup export; cross-device synchronization semantics must be verified before selecting a remote source of truth.
- **Coach-context local:** builder controls, maximal rounding, Coach tools, pinned/recent exercise navigation.
- **Excluded from Coach–Athlete MVP:** calendar reminders and notification opt-out. The existing legacy notification toggle cannot disable mandatory Coach–Athlete notification events.
- **Consent:** analytics consent is not a functional preference or authorization flag. No new product analytics is introduced by this feature.
- **Theme:** the product baseline allows a shared theme, but the inspected settings repository does not establish a canonical persisted theme field. Reuse the app's actual theme source only after inspecting its controller/provider; do not invent a duplicate key.

### 9.2 CoachProfile field disposition

The existing local Coach profile provides candidate attributes displayName, phone, bio, avatarUrl and website. The product baseline approves a Coach professional profile but does not individually approve these fields for server persistence or Athlete disclosure. Therefore:
- keep the candidate field list visible for product/privacy review;
- exclude Auth email from editable profile storage and exclude subscriptionPlan;
- default Athlete-facing CoachProfile projection to no fields;
- do not migrate local profile values automatically;
- define per-field visibility, validation, export and deletion only after approval.

## 10. Conceptual relational aggregate inventory for physical design

The following is a logical relation inventory to ensure every approved aggregate has a canonical persistence home. Names are conceptual and are not approved SQL identifiers or executable DDL.

| Aggregate / candidate relation | Identity and ownership | Integrity/history contract | Client access intent |
|---|---|---|---|
| CoachProfile | Auth user ID; Coach-owned | Field allowlist; no implicit Athlete projection; local profile migration not automatic | Own read/update through command |
| User preferences | Auth user + preference key + context scope | Key allowlist; explicit local/synced classification; no authorization effect | Own supported read/update |
| Goals | Goal ID + relationship ID | Goal status/version/history; Achieved immutable | Athlete read; Active Coach mutation |
| Goal proposals | Proposal ID + relationship ID; optional goal ID | Separate proposal snapshot/status/decision history; one decision winner | Athlete submit/read; Active Coach decide |
| Measurements | Measurement ID + AthleteProfile ID; optional relationship context | Explicit type/value/unit/provenance; measured vs recorded time; no silent overwrite | Athlete own; Active Coach where authorized |
| Measurement revisions | Revision ID + measurement ID + sequence | Append-only old/new/author/time/reason; void disposition auditable | Same visibility as source measurement |
| Athlete personal schedule | Entry ID + AthleteProfile ID | Private; distinct from publication snapshot; no execution side effect | Athlete only |
| Export jobs | Job ID + requesting Athlete | Scope version, state, expiry, artifact ref, retry/lease; source data unchanged | Requester only |
| Deletion requests | Request ID + Athlete subject | Requested/UnderReview/Completed/Rejected; category disposition and restore ledger | Requester status; reviewer/worker privileged |
| Deletion category ledger | Ledger ID + request/category/resource reference | Idempotent action outcome; restore reapplication; legal disposition D-05 | Restricted reviewer/worker |
| Statistics | No canonical write aggregate | Derived from immutable/current effective sources; cache only if rebuildable | Authorized read queries |
| Feature assignments | Environment + capability/feature + account targeting | Operator-managed, audited, default-deny; inspect existing flag service before adding relation | Server evaluation; no client mutation |
| Media asset revisions | Asset ID + owner/source + immutable object key/version | Private namespace, checksum, metadata allowlist, no key reuse | Server-mediated upload/resolve |
| Notifications/outbox/audit/idempotency | Existing draft foundation | Event atomicity, recipient dedup, restricted worker, lease fencing, replay authz | Narrow recipient/read or operator paths |

### 10.1 Candidate constraints and indexes (logical intent)

- Goals: index relationship + status + stable created/updated ordering; enforce goal relationship and Athlete ownership consistency.
- Proposals: index relationship + status + submitted time; unique terminal decision per proposal; target goal must belong to same relationship.
- Measurements: index AthleteProfile + measured_at + stable ID; validate unit/type compatibility through a controlled catalogue; revision sequence unique per measurement.
- Personal schedule: index AthleteProfile + date/time + stable ID; no Coach relationship FK required for private entries; any optional publication/session reference is informational and cannot mutate it.
- Export jobs: index requester + requested_at; artifact expiry and job state indexed for cleanup/worker processing.
- Deletion: index subject + state + submitted_at; category ledger unique by request + resource category + resource identity to make retry idempotent.
- Statistics: no canonical mutable aggregate table required for MVP; query-derived first, cache only after measured need.
- Feature assignments: environment + feature key + account scope uniqueness; deny if missing/disabled.
- Media: unique immutable object key and exact object revision reference; private bucket policy separate from backup storage.

No physical schema is approved until the exact PostgreSQL/Supabase baseline and migration ordering are validated.

## 11. Additional physical-design field constraints

These are logical constraints for the eventual schema review; no SQL names or types are approved.

- **Goal proposals:** proposed change is a typed allowlisted field-diff against a goal, or a proposed-new-goal payload. It cannot be arbitrary executable JSON or mutate the goal before acceptance. Acceptance applies the validated change in the same transaction as the terminal proposal decision.
- **Measurement revisions:** one monotonically increasing sequence per measurement; every revision stores changed field paths and explicit old/new values including null. Void is a terminal effective disposition and remains visible in history.
- **Personal schedule:** the entry is Athlete-owned, private, and has no implicit relationship authorization. Do not add a Coach foreign key or shared projection. Publication/session references, if present, are non-authoritative links only.
- **Export jobs:** job scope/schema version is fixed at request time; artifact reference is server-only; expiry and download authorization are checked on every download request.
- **Deletion ledger:** each category/resource disposition is idempotent and survives restore; a restored object remains inaccessible until the ledger has been reapplied and reconciliation completed.
- **Feature assignments:** environment and feature key are part of the uniqueness scope; missing assignment defaults disabled; no client DML; operator changes are audited.
- **Media assets:** object keys are server-generated and non-reused; immutable revision metadata is separate from the backup bucket; MIME/type/size limits are policy inputs still pending UX-03.

## 12. Consolidated DB-01–DB-26 disposition for MVP planning (2026-12-18)

This section supersedes the initial blanket Open wording in §5. It distinguishes adopted design direction, design work that remains to be made concrete in physical schema/RPC artifacts, external evidence gates and deferred scope. No row below claims PostgreSQL validity, remote parity, RLS correctness or test execution.

| ID | Current MVP disposition | Required planning treatment / closure evidence |
|---|---|---|
| DB-01 | Design direction adopted | Stable mapping identity; archive/reactivate same row; serialized reactivation and audit. Physical uniqueness and concurrency proof remain implementation validation. |
| DB-02 | Design direction adopted | At most one non-archived mapping per Coach/Athlete, even across multiple Customer rows. Physical constraint/RPC proof remains. |
| DB-03 | External lifecycle gate | No email-based relinking or automatic recreation. Auth deletion/recreation and legal retention consequences require D-05 policy and Platform review; no automatic identity recovery. |
| DB-04 | Design direction adopted | Retain only uniqueness/FK structures consumed by actual composite FKs; remove redundant uniqueness only after dependency inventory and PostgreSQL validation. |
| DB-05 | Design direction adopted | Frozen InProgress remains the unique InProgress execution for the same Athlete/publication/session key. Verify relationship-generation semantics against publication identity. |
| DB-06 | Design direction adopted | Published snapshot/recipient/source/version/validity are immutable; only narrow lifecycle transitions through authorized server command. |
| DB-07 | RPC contract baseline adopted | Parent-locking mutation contract; Pending/Skipped exercises cannot have performed sets; all child rows must belong to same execution. |
| DB-08 | Recommended field-path allowlist recorded | Use P2 §20 allowlist for execution exercise and performed-set corrections; preserve explicit null/void semantics; confirm against final domain model before physical approval. |
| DB-09 | Operational contract baseline adopted | Bounded configurable retry, lease fencing, terminal failure/dead-letter and audited authorized redrive; numeric retry/backoff policy requires operational input. |
| DB-10 | External D-05 gate | Category classification/deletion/retention/legal hold/backup restore policy requires Privacy/Legal approval; do not invent periods or destructive behavior. |
| DB-11 | Cross-document contract adopted | R-71 is the sole event routing source; event and in-app/outbox intent atomic; recipient dedup and target reauthorization required. |
| DB-12 | Deferred — future media scope | No Coach–Athlete media aggregate, upload, resolve, signed URL or Storage policy in MVP. Existing backup Storage unaffected. |
| DB-13 | Field contract constrained; exact allowlist pending | AthleteProfile identity shell is separate from Customer/CoachProfile; only approved Athlete-editable attributes may persist. No candidate-field inference. |
| DB-14 | Domain contract baseline adopted | Relationship-scoped goals/proposals; status transition table; Achieved immutable; proposal decision single-winner and atomic. |
| DB-15 | Domain contract baseline adopted with bounded ambiguity | Explicit type/value/unit/provenance and append-only revision/void. Same-author correction/void only until cross-author policy is explicitly approved. Type/unit/precision catalogue must be enumerated from R-134 before schema freeze. |
| DB-16 | Domain contract baseline adopted; D-05 gated | Export job is requester-scoped and excludes Customer/other-Athlete data. Deletion category actions/retention remain disabled until D-05 approval. |
| DB-17 | Query contract baseline adopted | Deterministic descriptive metrics from canonical/effective sources; missing distinct from zero; explicit units/time windows; cache only if rebuildable. Formula/query vectors require test specification. |
| DB-18 | Constrained by R-123 | Publication calendar and private Athlete personal schedule remain distinct. No personal-entry delete, timed entry or free-text notes without an approved requirement. |
| DB-19 | Cross-document contract adopted | R-71 event matrix is authoritative; atomic event intent, recipient resolution, stable dedup and revocation-safe target opening. |
| DB-20 | Design direction adopted; platform inventory pending | Environment-scoped, default-deny, server-evaluated feature assignment; never reuse billing entitlements. Platform must identify configuration source/operator controls. |
| DB-21 | Design baseline documented | Per-aggregate lifecycle truth tables and mutually consistent timestamps/actors; implement with constraints and transition commands, then test contradictory states. |
| DB-22 | Design baseline documented | Same actor/operation/key + canonical payload hash; changed payload conflicts; resource-bearing replay reauthorizes and returns current permitted projection. |
| DB-23 | Conservative normalization rule adopted; Auth evidence pending | Trim/case normalization only where confirmed consistent with Supabase Auth; preserve plus/dot aliases; recipient immutable after token issue. |
| DB-24 | Deferred — future media scope | No Coach–Athlete media asset contract in MVP. Existing backup Storage unaffected. |
| DB-25 | Authorization baseline adopted | Revocation denies former Coach access to all Athlete personal/derived projections, notification targets, exports and future media URLs; Coach-owned source records remain separately owned. |
| DB-26 | Operational contract baseline adopted | Lease fencing, bounded retry, terminal failure/dead-letter and authorized audited redrive; provider-specific numeric policy remains operational. |

### 12.1 Readiness interpretation
- **Design direction sufficiently established for planning:** DB-01/02/04/05/06/07/08/09/11/14/17/19/21/22/25/26.
- **Constrained field/domain details still required in the implementation design pack:** DB-13/15/18/23. Their conservative behavior is specified above; unsupported operations/values must fail closed.
- **External or platform evidence gates:** DB-03/10/16/20/23. D-05 and Supabase Auth semantics must not be inferred.
- **Deferred from MVP:** DB-12/24 under PD-UX-03.
- **Resolved by runtime evidence:** none. No DB item is represented as PostgreSQL/Supabase/RLS/concurrency verified.

P2 is complete for **implementation planning** only when the physical-design task breakdown preserves these dispositions, identifies the named technical owners, and carries the explicit proof obligations into engineering. The current SQL draft remains non-executable review material.


### 12.2 Invite-first identity-binding compatibility blocker

The current draft field inventory for `coach_customer_athlete_mappings` and `coach_athlete_invitations` assumes that `athlete_profile_id` is available before invitation creation. PD-UX-01 makes that assumption invalid for first-time invitees. The final physical model must support a Pending invitation bound to an owned Customer context without forcing Coach-driven profile discovery or pre-acceptance profile creation. The relationship/mapping profile identity is resolved or created during verified acceptance. **Project Owner decision (2026-12-18):** Pending invitations with the same `lower(trim(recipient_email))` value are competing invitations; a successful acceptance invalidates the other Pending invitations in that same normalized-email group atomically. Email is only an invitation-correlation key, not a permanent Athlete identity or profile lookup key. Invitation recipient fields are immutable after issue; an Auth email change before acceptance requires revoking/resending to the new address, while later email changes do not alter an established Auth-user/profile link. Alias folding is prohibited. PD-UX-05 now approves mapping creation only during verified acceptance; unbound/provisional mapping at invitation time is rejected. Exact pending-invitation fields, mapping archive/reactivation/cardinality, active-relationship conflict behavior and lock order remain open under CA-03/CA-04. This is a design blocker, not a request to simply make the existing columns nullable.


### PD-UX-06 — Customer unavailable or no longer Coach-owned at acceptance

**Status:** Approved by the Project Owner on 2026-12-18.

If the Customer referenced by a Pending invitation has been deleted or is no longer owned by the inviting Coach when acceptance is attempted, acceptance must fail closed. The invitation must transition to `Invalidated` atomically. The failed attempt must create or link no AthleteProfile, create no Customer–Athlete mapping, activate no Coach–Athlete relationship, and leave no partial side effects. This rule applies even when the recipient's Auth email is verified and matches the immutable normalized invitation recipient.

The ownership/state check is performed as part of the authoritative acceptance transaction. No profile resolution/linking or mapping creation may occur before this check succeeds. This is a product lifecycle decision; physical schema, transaction implementation, lock ordering and runtime verification remain technical work.

**Data/constraint implication:** The Pending invitation must retain enough immutable Customer-context identity to perform the acceptance-time existence and ownership check without requiring a pre-acceptance AthleteProfile or Customer–Athlete mapping.


### PD-UX-07 — Existing active relationship blocks acceptance and invalidates same-email pending invitations

**Status:** Approved by the Project Owner on 2026-12-18.

If verified invitation acceptance resolves to an Athlete identity that already has an Active Coach–Athlete relationship, acceptance must be rejected. The existing Active relationship remains unchanged. No new AthleteProfile is created or linked, no Customer–Athlete mapping is created, and no new relationship is activated. As part of the same atomic outcome, every other Pending invitation in the same normalized-recipient-email group, including the attempted invitation, transitions to `Invalidated`.

This rule applies only after the accepting Auth user has been authoritatively resolved to the Athlete identity; email matching alone must not be used to discover or claim an unlinked AthleteProfile. The competing-invitation group is determined using the approved `lower(trim(email))` comparison. The rejection and group invalidation must be concurrency-safe and leave no partial side effects. Physical schema, transaction/lock ordering and runtime proof remain technical work.

**Data invariant:** The existing active relationship is authoritative; the attempted acceptance must not create another mapping or relationship. All Pending invitations in the same normalized-email group are invalidated in the same transaction.



## 13. CA-03/CA-04 identity and invitation contract — authoritative addendum

Use **docs/coach-athlete-ca03-ca04-implementation-contract.md** as the normative logical contract for AthleteProfile/Auth identity, Pending invitation fields, Customer–Athlete mapping lifecycle, relationship cardinality, acceptance state transitions and concurrency. It supersedes the remaining-open wording in §12.2 and older field/constraint assumptions where inconsistent.

The approved logical mapping lifecycle is: stable mapping identity; exact tuple reuse; in-place reactivation of an archived exact tuple; immutable Coach/Customer/Profile association; one non-archived mapping per Coach/Athlete across Customer rows; no silent Customer rebinding. Pending invitations have immutable Coach + Customer context and recipient, but no AthleteProfile or mapping FK. Mapping is created/reactivated only during verified acceptance.

PD-UX-06/07 outcomes, including same-email group invalidation on rejected acceptance, are normative. CA-01/CA-02 remain external evidence gates. This addendum is not PostgreSQL validation, executable DDL approval or runtime verification.
