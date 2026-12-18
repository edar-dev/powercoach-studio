# Coach–Athlete Experience

> **Status:** Product baseline and technical design refinement consolidated; implementation validation pending  
> **Repository:** `edar-dev/powercoach-studio`  
> **Last updated:** 2026-12-16

## 1. Purpose

This document records the approved product decisions and requirements for extending PowerCoach Studio with an Athlete experience connected to the existing Coach experience.

It is the product baseline for subsequent technical design and implementation. It does not claim that the functionality has already been implemented.

### 1.1 Problem

PowerCoach Studio currently supports coach-owned customer records and workout-plan authoring. The product needs a controlled way to connect an athlete's authenticated account to an existing customer record, make coach-published plans available to that athlete, capture actual workout execution, and let the coach review progress.

### 1.2 Product goals

- Allow an authenticated account to have both Coach and Athlete capabilities.
- Allow an athlete to have at most one active coach relationship at a time.
- Let a coach invite an existing customer by email and link the accepted invitation to that existing athlete profile.
- Separate coach-authored workout prescriptions from athlete execution data.
- Publish immutable, athlete-specific snapshots of workout plans.
- Preserve personal workout history and relationship audit information when a relationship ends.
- Enforce authorization on the backend, not only in the user interface.

### 1.3 Out of scope for this baseline

- Shared/group publications addressed to multiple athletes.
- Multiple simultaneous active coaches for one athlete.
- Direct coach editing of completed athlete executions.
- Offline write outbox for the new collaboration flows.
- Replacing the existing coach-owned `coach_entities` data model with a generally shared data store.
- Any unapproved chat, notification, team-coach, or social features.

## 2. Actors and capabilities

An account can hold both capabilities at the same time. Coach and Athlete are not mutually exclusive global roles.

| Actor/capability | Allowed product activities |
|---|---|
| Coach | Manage own customer records, author plans, publish plans for linked athletes, inspect executions while authorized |
| Athlete | Accept an invitation, view accessible publications, record own executions, view own history, revoke own coach relationship |

Possessing a capability does not itself grant access to another user's data. Access also depends on the specific relationship and resource authorization.

A user cannot establish a Coach–Athlete relationship with themselves.

## 3. Relationship rules

### 3.1 Single active coach

An athlete may have no more than one active coach relationship at any point in time. This does not prevent the athlete from having historical relationships or joining another coach after revocation.

### 3.2 Relationship and invitation lifecycles

Relationship and invitation are separate aggregates with separate state machines.

- Relationship: `Active` or `Revoked`.
- Invitation: `Pending`, `Accepted`, `Rejected`, `Revoked`, `Expired` or `Invalidated`.

An invitation in `Pending` does not itself constitute a relationship. Expiration, rejection, revocation and invalidation are invitation terminal states; they must never be represented as relationship states.

### 3.3 Approved relationship decisions

- At most one active relationship may exist per athlete.
- Multiple Pending invitations may coexist while no relationship is Active. Invitations with the same normalized recipient email are the competing group; the first successful acceptance invalidates every other Pending invitation in that group atomically. Different-address invitations are not presumed to belong to the same person.
- The same Coach may have at most one Pending invitation for the same owned Customer context, even though no AthleteProfile mapping exists before acceptance.
- An Active relationship or Athlete block prevents a new relationship from being established. At invitation creation, enforce these checks only when an exact existing Coach/Customer mapping identifies the target AthleteProfile. Never discover an AthleteProfile by recipient email; acceptance is the authoritative identity-resolution gate.
- Self-relations are prohibited.
- Either the coach or athlete can revoke an active relationship.
- A revoked relationship is historical and cannot be reactivated using its old invitation.
- A new relationship requires a new invitation and token.
- Revocation does not automatically delete historical records.

## 4. Invitations

### 4.1 Invitation flow

1. The coach selects an existing customer record.
2. The coach supplies or confirms the athlete's email address.
3. The system checks for incompatible active relationships or pending invitations.
4. The system creates an invitation bound to the coach and existing athlete profile.
5. The athlete opens the invitation and authenticates or registers.
6. The system validates the invitation and authenticated identity.
7. The system links the authenticated account to the existing athlete profile and activates the relationship atomically.

The flow must not create a duplicate athlete/customer record when the invitation is accepted.

### 4.2 Email identity verification — approved

An invitation can be accepted only by an authenticated account whose email address:

- Is verified by the authentication provider.
- Matches the invitation recipient email, using a case-insensitive comparison.
- Has not been substituted or edited as part of the acceptance flow.

An unverified email or a non-matching email causes acceptance to be rejected. The remaining invitation and relationship validations must also pass.

### 4.3 Expiration — approved

- An invitation is valid for **7 days from creation**.
- Expiration is calculated and enforced server-side.
- After expiration, the invitation is unusable and has state `Expired`.
- A replacement invitation is a new record with a new token.
- The previous invitation remains in history.

### 4.4 Coach cancellation — approved

The coach can cancel any invitation that is still pending.

- The invitation becomes `Revoked`.
- Its token is invalidated immediately.
- It cannot subsequently be accepted.
- The cancellation is retained in the invitation history.
- The coach may create a new invitation.
- Cancelling an invitation does not revoke an already active relationship.

### 4.5 Token security and atomicity

- Store a token hash rather than the raw token.
- Tokens must be unguessable, single-use, and time-limited.
- Acceptance must be atomic: identity validation, invitation consumption, profile linking, and relationship activation must not partially succeed.
- Concurrent attempts to create incompatible active relationships for one athlete must result in at most one success.
- The client must not be trusted to choose arbitrary coach or athlete identifiers.

## 5. Workout plans and publications

### 5.1 Prescription versus publication

The existing workout plan remains the coach-authored prescription. A publication is a specific version made available to one athlete.

A plan can produce multiple publications over time. Each publication is a distinct, immutable version.

### 5.2 Approved publication rules

- Publication is an explicit coach action.
- Changes to a draft or source plan are not visible to the athlete until published.
- Every publication creates a new version; it does not overwrite a prior publication.
- Each publication has exactly one athlete recipient.
- The same source plan may be reused to create separate publications for multiple athletes.
- A publication for one athlete is independent of publications for other athletes.
- A revoked relationship prevents new access to operational publications through that relationship.
- Archiving a plan prevents new sessions from being started from it, but does not rewrite sessions already started.

### 5.3 Snapshot contents — approved

A publication stores a complete, immutable snapshot of the prescription, including the information required to render and interpret it later:

- Source plan identifier and publication identifier.
- Version number.
- Plan name and description.
- Workout structure, days, sessions, exercises, and their ordering.
- Prescribed sets, repetitions, loads, rest periods, target RPE, and other prescription fields that exist in the source model.
- Exercise identity and the descriptive information needed to display the exercise correctly.
- Coach-authored notes and instructions intended for the athlete.
- Publication timestamp and coach/athlete ownership context.

The snapshot must not depend on mutable source-plan or custom-exercise records for its historical meaning. Subsequent edits to the source plan or custom exercise must not change an existing publication.

### 5.4 Media references — approved

Do not duplicate binary media files as part of each snapshot. Store stable references to media resources, but ensure those references resolve to the intended historical media even if the source media is edited or deleted.

A plain URL to an overwritable object is insufficient to guarantee this. The technical design must provide immutable/versioned media objects or an equivalent retention mechanism.

### 5.5 Version binding

- Every execution is bound to the exact publication snapshot from which it was started.
- When a new publication is created, new sessions use the new version.
- Sessions already started remain bound to the prior version.
- Completed executions are never rewritten when a plan is republished.

## 6. Workout execution

### 6.1 Prescription and execution are separate

The prescription describes what the coach assigned. The execution describes what the athlete actually did. Recording execution data must never mutate the prescription or publication snapshot.

Examples:

| Prescription | Execution |
|---|---|
| Planned sets | Sets actually performed |
| Planned repetitions | Repetitions actually performed |
| Planned load | Load actually used |
| Target RPE, if specified | Actual RPE |
| Coach instructions | Athlete notes |

### 6.2 Execution lifecycle

The product baseline includes:

- `InProgress`: an execution has started and is not completed.
- `Completed`: the athlete has completed the session.
- `Abandoned`: the athlete has explicitly abandoned the session.

A saved but unfinished session remains `InProgress`; saving is not equivalent to abandoning.

### 6.3 One incomplete execution — approved

For a given athlete, publication, and logical workout-session key, at most one execution may be `InProgress`.

- The athlete resumes the existing incomplete execution.
- A second execution for the same logical session cannot be started while one is in progress.
- A new execution may be started after the previous execution is completed or abandoned.
- Completed executions remain in history.
- The logical session key must be scoped to the publication/version; matching only by display name is insufficient.
- The constraint must be enforced server-side/database-side to prevent concurrent duplicate creation.

### 6.4 Execution data and completion validation — approved

The athlete can record actual set/repetition/load/RPE/note data.

To complete a session:

- Every exercise must have an explicit state: `Completed` or `Skipped`.
- Repetitions are required for each set recorded as actually performed.
- Actual load is optional.
- Actual RPE is optional.
- Notes are optional.
- Sets not performed must not be represented as performed.
- Missing values must not be replaced with artificial defaults.
- An athlete may complete a session even if one or more exercises were skipped or execution data is partial.

The precise field schema and validation for exercises that are partially performed must be detailed in the technical design without weakening these approved rules.

### 6.5 Saving and resuming

- An athlete can save an `InProgress` execution.
- Reopening it restores previously saved execution data.
- Save operations must be safe to retry and must not create duplicate sets or executions.
- The athlete can complete the session when the completion validation rules are satisfied.

## 7. Completed executions and corrections

### 7.1 Immutability — approved

A completed execution is not directly editable. The athlete may correct their own recorded data by creating a separate, auditable revision.

The coach has read-only access while authorized and cannot directly edit or correct the athlete's execution.

### 7.2 Revision history — approved

Each correction must preserve at least:

- The affected field or data path.
- The original value.
- The corrected value.
- The author of the correction.
- The timestamp.
- An optional reason.

Revision history must be append-only: a correction must not erase or overwrite the historical record of previous values. The effective current view may apply the revisions, while the original completion and all revisions remain auditable.

After relationship revocation, the former coach cannot access execution revisions through that relationship.

## 8. Revocation and post-relationship access

### 8.1 Revocation behavior — approved

Either party can revoke an active relationship. Revocation must be atomic and immediately prevent further relationship-authorized operations.

After revocation:

- No new execution can be started through the relationship.
- Existing `InProgress` executions are frozen.
- Frozen executions cannot be edited or completed.
- Already recorded execution data is retained.
- The athlete can view their frozen execution in read-only mode.
- The historical publication snapshot remains available to the athlete to understand the execution.
- No historical data is automatically deleted.

The backend must reject concurrent save or completion requests after revocation has taken effect.

### 8.2 Coach access after revocation — approved

The former coach retains access to their own data and the administrative history of the relationship, but loses access through that relationship to the athlete's personal execution data.

The coach may retain and consult:

- Relationship creation and acceptance dates.
- Revocation date and actor.
- Historical relationship states.
- Invitation history.
- Coach-owned source plans and publications, subject to the applicable data-retention policy.

The coach may no longer access through the revoked relationship:

- Actual sets, repetitions, and loads recorded by the athlete.
- Athlete-recorded RPE.
- Athlete personal notes.
- Execution revisions.
- Other personal execution data.

The athlete retains access to their own history.

Technical audit metadata (for example, operation type, actor, and timestamp) is a separate category. Retention of audit metadata does not automatically grant the coach permission to inspect it.

### 8.3 Archiving and deletion are distinct

The following operations must remain distinct:

- **Relationship revocation:** ends the Coach–Athlete relationship and changes access.
- **Athlete archival:** removes an athlete from operational lists without automatically deleting history.
- **Data deletion:** a separate process governed by an explicit retention/deletion policy.

This document does not make legal determinations about GDPR retention periods or lawful bases. Those policies require separate review.

## 9. Authorization and security requirements

### 9.1 General rules

- UI visibility is not an authorization boundary.
- Every protected operation must be checked server-side.
- New tables must have Row Level Security enabled and tested.
- Policies must validate the authenticated identity and the specific resource relationship.
- The client must not be trusted to supply authoritative ownership identifiers.
- Relationship revocation must immediately remove relationship-derived access.
- Invitation acceptance and relationship activation must be transactional.
- Cross-account access must be tested through direct API/database attempts, not only through UI tests.

### 9.2 Existing `coach_entities`

The existing `public.coach_entities` table remains private to its owning coach under its current `user_id = auth.uid()` security model. It must not be opened broadly to athletes as a shortcut for sharing plans or execution data.

The new collaboration model should use dedicated, normalized resources and explicit policies for relationships, invitations, publications, executions, and revisions. Exact table boundaries and policies remain part of the technical design.

### 9.3 Authorization matrix

| Resource | Coach owner / active coach | Linked athlete | Other account |
|---|---|---|---|
| Coach-owned source plan | Manage own plan | No access | No access |
| Invitation | Manage own pending invitation | Accept own matching invitation | No access |
| Relationship | Manage own relationship | View/revoke own relationship | No access |
| Publication | Manage own publication | Read assigned publication while authorized; retain historical snapshot needed for own execution | No access |
| In-progress execution | Read while relationship is active | Read/write own execution while authorized | No access |
| Completed execution | Read while relationship is active | Read own execution and create revisions | No access |
| Frozen execution after revocation | No access through revoked relationship | Read own history | No access |
| Relationship administrative history | Read own relationship history | Read own relationship history | No access |

This matrix describes product access intent. Exact SQL policies, service-role boundaries, and audit access must be specified and tested separately.

## 10. Legacy compatibility and migration

The new functionality must preserve the existing Coach experience and data.

Approved migration constraints:

- Existing `Customer` remains a coach-owned anagraphic/customer record.
- A `Customer` does not automatically become an authenticated athlete.
- An explicit mapping links an existing customer record to the new athlete profile.
- Existing workout-plan identifiers must be preserved.
- Existing `customerId` references remain valid for the legacy model.
- Existing coach data synchronization continues to work.
- Account linking occurs only after successful invitation acceptance.
- Existing plans are not retroactively rewritten as publications or executions.

A proposed migration sequence is:

1. Add the new identity and relationship resources.
2. Add the explicit legacy customer-to-athlete mapping.
3. Implement invitation and acceptance.
4. Implement immutable, athlete-specific publications.
5. Implement separate execution and revision records.
6. Add the Athlete experience and coach monitoring.
7. Release capabilities progressively through server-side feature flags.
8. Migrate eligible legacy data through explicit, idempotent jobs with per-run reporting.

The sequence is a planning recommendation; implementation details and release gates require technical review.


### 10.1 Progressive rollout and migration decisions (R-60–R-65)

#### R-60 — Progressive feature activation

New Coach/Athlete capabilities must be enabled progressively rather than exposed to every account at once.

- Activation is controlled by server-side feature flags.
- Flags can be configured by environment and account.
- Disabled capabilities must not be accessible through navigation, deep links, or API calls.
- Enabling a feature must not automatically migrate or mutate legacy data.
- A feature can be disabled without deleting data already created through it.
- Capability availability (Coach/Athlete) is distinct from feature-flag activation for individual workflows.

#### R-61 — Incremental, backward-compatible database migration

- Prefer additive schema changes.
- Do not remove or rename legacy tables or columns during the initial transition.
- Preserve the meaning and integrity of existing records.
- Introduce the new Coach/Athlete resources separately from the private `coach_entities` model.
- Keep schema migration independent from immediate migration of all existing records.
- Existing application flows must remain operational during the transition.

#### R-62 — Read/write strategy during transition

Do not introduce generalized dual writes between the legacy and new models.

- Existing legacy records continue to be managed through their current flows.
- New Coach/Athlete resources are written only to the new model.
- New features may read legacy data only through explicit mappings or adapters.
- A record must not become independently writable in both models.
- Mappings preserve original identifiers and traceability.
- Any synchronization between models must be explicit, idempotent, and limited to a defined use case.

#### R-63 — Migration failure handling

- Migration operations must be idempotent and safe to retry.
- Retrying must not create duplicates.
- Where feasible, failures must be isolated per record.
- Records that cannot be migrated must be reported and left intact.
- Each migration run must report processed, migrated, skipped, and failed records.
- Diagnostics must avoid unnecessary exposure of personal data.
- A migration must not be reported as complete while required records remain unprocessed.

#### R-64 — Athlete onboarding and access activation

- An account may authenticate without having an active Coach/Athlete relationship.
- A valid invitation acceptance creates the relationship and enables access to the publications assigned through it.
- One account may hold Coach and Athlete capabilities concurrently.
- Lack of an active relationship is not an authentication failure.
- The interface must distinguish authenticated account, available capabilities, and active relationships.
- An athlete must never access another account's Athlete resources.

#### R-65 — Verification, rollback, and compatibility

- Migration tests must cover both empty databases and databases containing legacy data.
- Tests must verify mappings, referential integrity, uniqueness, and RLS isolation.
- Retry, interruption, and partial-migration scenarios must be tested.
- Application feature rollout must be separable from structural database migrations.
- Application rollback must not require deleting data created by the new model.
- Destructive or irreversible migrations are excluded from the initial rollout.
- Rollback must not broaden permissions or bypass security controls.

These decisions define product rollout and migration requirements. Implementation choices such as feature-flag names, configuration services, migration versioning, and release-pipeline mechanics remain technical-design work.

## 11. User stories

| ID | User story |
|---|---|
| US-01 | As a coach, I want to invite an existing customer by email so that the customer's account can be linked to the existing profile. |
| US-02 | As an athlete, I want to accept an invitation using my verified matching email so that I can establish the relationship securely. |
| US-03 | As a coach, I want to publish a plan explicitly so that a specific athlete can access that version. |
| US-04 | As an athlete, I want to view plans published for me so that I know my assigned workouts. |
| US-05 | As an athlete, I want to start a workout and record what I actually performed. |
| US-06 | As an athlete, I want to save and resume an incomplete workout without losing recorded data. |
| US-07 | As a coach, I want to inspect executions of currently linked athletes so that I can monitor progress. |
| US-08 | As an athlete, I want to correct my completed execution data while preserving the original values and revision history. |
| US-09 | As a coach or athlete, I want to revoke the relationship so that the collaboration can end with predictable access behavior. |
| US-10 | As an athlete, I want to retain access to my own historical executions after revocation. |

## 12. Acceptance criteria summary

The following criteria summarize the approved behavior and must be expanded into automated tests during implementation.

### Invitations

- A verified, authenticated account with an email matching the invitation can proceed with acceptance.
- Unverified or non-matching email is rejected.
- Expired invitations (older than 7 days) cannot be accepted.
- A coach can revoke a pending invitation; its token becomes unusable immediately.
- Tokens are single-use.
- Acceptance links the account to the existing athlete profile, not a duplicate.
- Concurrent attempts cannot create two active coaches for one athlete.

### Publications

- Unpublished edits are invisible to the athlete.
- Each publication creates a new immutable version.
- Every publication has one athlete recipient.
- Source-plan or custom-exercise changes do not alter an existing snapshot.
- Media references remain resolvable to the intended historical media.
- An execution remains bound to the publication version from which it started.

### Executions

- Only one in-progress execution exists for an athlete/publication/logical-session combination.
- The athlete can save and resume an incomplete execution.
- Completion requires an explicit state for every exercise.
- Repetitions are required for performed sets; load, RPE, and notes are optional.
- Skipped exercises and unperformed sets are not represented as performed.
- Completed executions cannot be directly edited.
- Athlete corrections create append-only revisions.
- Coaches cannot directly edit execution records.

### Revocation

- Either party can revoke an active relationship.
- Revocation prevents new sessions and relationship-authorized writes.
- In-progress executions are frozen and retained.
- The athlete can read their own frozen history.
- The former coach loses access to athlete execution data and revisions through the revoked relationship.
- Relationship administrative history and coach-owned data remain distinct from athlete personal execution data.

## 13. Non-functional requirements

| ID | Requirement |
|---|---|
| NFR-01 | Protected operations require authentication. |
| NFR-02 | Authorization is enforced server-side and through RLS. |
| NFR-03 | Invitation acceptance and relationship activation are atomic. |
| NFR-04 | Writes support safe retries and idempotency. |
| NFR-05 | Publication snapshots are immutable. |
| NFR-06 | Completed execution history and revisions are auditable. |
| NFR-07 | Migration preserves legacy identifiers and data. |
| NFR-08 | Cross-account data access is prevented and tested. |
| NFR-09 | The feature integrates with the existing Flutter application and coach data model. |
| NFR-10 | New capabilities can be enabled or disabled progressively without relying on UI-only gating. |
| NFR-11 | Schema changes remain backward-compatible during the initial transition. |
| NFR-12 | Migration jobs are idempotent, retry-safe, and produce an auditable outcome summary. |
| NFR-13 | Application rollback does not require deleting data created by the new model. |

Quantitative performance, availability, retention, and media-size targets have not yet been approved.

## 14. Suggested conceptual data model

The following names are conceptual and are not an approved final SQL schema:

- `coach_profiles`
- `athlete_profiles`
- `coach_athletes`
- `athlete_invitations`
- `workout_plan_publications`
- `workout_session_executions`
- `workout_execution_revisions`
- `legacy_customer_mappings`

Technical design must define keys, foreign keys, uniqueness constraints, indexes, deletion semantics, transaction boundaries, and RLS policies. In particular:

- Enforce one active coach per athlete.
- Allow Pending invitations from different Coaches to coexist while no relationship is Active; enforce at most one Pending invitation per Coach/owned-Customer context; define competing invitations by the same normalized recipient email and invalidate that group atomically on successful acceptance.
- Prevent self-relations.
- Enforce one in-progress execution per athlete/publication/logical-session key.
- Ensure invitation tokens are single-use and expiry is checked server-side.
- Ensure revisions are append-only.
- Ensure publication snapshots and their media references remain historically stable.

## 15. Implementation roadmap

The following sequence is recommended:

1. **Identity and relationship:** profiles, legacy mapping, invitation lifecycle, acceptance, single active relationship, revocation.
2. **Athlete dashboard:** Athlete capability experience and read-only access to assigned publications.
3. **Workout execution:** execution records, save/resume, completion validation, history, revisions, freeze-on-revocation.
4. **Coach monitoring:** authorized execution review and comparison of prescription versus actual performance.

The publication snapshot model and authorization boundaries must be designed before execution implementation begins.

## 16. Refinement status and remaining design work

The product lifecycle and execution rules, relational design direction, authorization boundaries, critical RPC responsibilities and core schema invariants have been refined in Sections 24–34 and the companion SQL review documents. The following are not product-rule gaps; they are implementation or external validation gates and must not be silently assumed:

- Validate the proposed DDL against the exact PostgreSQL/Supabase version; it is not executable migration code.
- Complete and run the full RLS/GRANT/SECURITY DEFINER implementation and negative authorization tests.
- Finalize exact logical-session key derivation from stable publication session identity.
- Define and test RPC payload schemas, revision allowlists and optimistic concurrency behavior.
- Validate media Storage policies, immutable object lifecycle and signed-URL authorization.
- Obtain privacy/legal approval for retention, deletion, legal holds and backup propagation.
- Set numeric SLO, availability, RPO/RTO and capacity targets after workload and infrastructure validation.
- Provision the email provider, sender domain, secrets and production rate limits.
- Decide operational restoration behavior for archived customer mappings, without changing historical identity links.
- Validate legacy migration adapters and execution reconstruction rules against representative legacy data.

The product decisions are not reopened by these technical gates.

## 17. Definition of Done

A feature is complete only when:

- Its approved requirements and acceptance criteria are implemented.
- Backend authorization and RLS policies are tested.
- Unauthorized cross-account access attempts are rejected.
- Concurrency and idempotency cases are tested.
- Legacy data and identifiers remain intact.
- Error and boundary cases are covered.
- Relevant functional and technical documentation is updated.

## 18. Additional approved product decisions (R-66–R-233)

This section extends the approved baseline without replacing Sections 1–17. Requirement IDs are stable references for implementation, testing, and change control. Numeric thresholds and implementation mechanisms not explicitly approved remain technical-design work.

### 18.1 Operational lifecycle and consistency (R-66–R-69)

- **R-66 — Atomic operations and uncertain outcomes:** Critical operations return explicit outcomes. The client distinguishes validation, authentication, authorization, conflict, network, temporary, and unexpected errors. An uncertain server outcome is not treated as a confirmed failure. Reconcile server state before retrying; use idempotency keys or equivalent mechanisms. Show success only after backend confirmation.
- **R-67 — Server-confirmed recovery:** Confirmed state is recoverable after app restart. In-progress executions resume from server-confirmed data. Closing the app does not abandon an execution. Local state cannot overwrite newer server state. Unconfirmed writes are never presented as saved. No offline write outbox in v1.
- **R-68 — Concurrency control:** Backend owns state transitions. Incompatible concurrent operations cannot both succeed. Concurrent execution edits must not silently overwrite each other; use versioning, optimistic concurrency, or equivalent. Conflicts return authoritative server state and require explicit resolution, not ambiguous automatic merging.
- **R-69 — State and authorization presentation:** UI distinguishes confirmed, submitting, failed, and outcome-unknown states. After revocation, withdrawal, or expiry, resources leave operational views as applicable. Historical read-only access follows explicit rules. Cache never grants authorization; server access is revalidated.

### 18.2 Notifications and communications (R-70–R-75)

- **R-70:** MVP channels are persistent in-app notifications and email for invitations. Push is excluded. Email failure does not roll back invitation creation; delivery status and resend capability are visible.
- **R-71:** Event routing: invitation created → athlete by email and in-app when an account can be associated; invitation accepted/rejected/expired → coach in-app; invitation revoked → athlete in-app when account-associated; publication/version created → athlete in-app; execution completed/corrected → active coach in-app; relationship revoked → counterparty in-app when account-associated; publication withdrawn → athlete in-app. No post-revocation notification to an ex-coach and no retroactive notifications.
- **R-72:** Notifications and email minimize personal data. No actual sets, reps, loads, RPE, or personal notes in email or push. Details are retrieved only after authentication and fresh authorization. A link does not grant access.
- **R-73:** In-app notification state is Unread/Read. Reading does not change the business event. Retry deduplication is required. Historical notifications may remain after access changes, but opening them revalidates access. Archiving/deleting a notification does not alter its business resource.
- **R-74:** No granular notification preferences in MVP. Mandatory in-app notifications and invitation email remain enabled; resend rate limiting is required. No push or digest.
- **R-75:** A notification event is created only after the business operation succeeds. Business state and event creation are atomic or use an equivalently reliable mechanism. Email delivery is asynchronous and retryable. Delivery failure does not repeat the business operation. Stable event IDs support deduplication and tracing; event creation, delivery attempt, and delivery failure are distinct states.

### 18.3 Privacy, data ownership, export, and deletion (R-76–R-82)

- **R-76:** Athlete global profile is athlete-managed; Customer records are private and coach-managed; prescriptions are coach-authored; publications are associated with coach, athlete, and version; executions and revisions belong to the athlete; technical audit is separate. Personal profile changes do not propagate into coach-owned Customer records or historical snapshots.
- **R-77:** Athletes access and edit their own global profile. A coach sees only data required for an active relationship and authorized features. Coach-private records are never visible to athletes or other coaches. Revocation removes access to personal execution data and derived aggregates; athlete history remains available to the athlete.
- **R-78:** Athlete edits global profile; coach edits their own Customer record. No cross-editing or automatic propagation. Profile changes do not rewrite publication snapshots. Email changes use the authentication provider's verification flow.
- **R-79:** Athlete can export their own profile, publications, executions, revisions, and relationship history. Export excludes coach-private Customer records and other athletes' data. Prescription, execution, and corrections remain distinguishable, with dates and references preserved. A former coach cannot export ex-athlete data after revocation.
- **R-80:** An athlete deletion request starts an explicit workflow, not indiscriminate immediate deletion. The workflow classifies data and dependencies, retains only data with an applicable retention basis, deletes or anonymizes data no longer required, and considers database, media, cache, exports, and backups. Workflow states: Requested, UnderReview, Completed, Rejected.
- **R-81:** Deletion must not leave accessible references. Anonymization must be effective, not merely removal of a display name. Media must be deleted or made inaccessible. Deleting an Auth account alone does not constitute complete data deletion.
- **R-82:** Audit records modification, export, and deletion operations with actor, operation type, timestamp, and outcome. Avoid duplicating personal values in audit. Audit access and retention are separate; audit must not restore a former coach's access to athlete data.

### 18.4 Progress and statistics (R-83–R-90)

- **R-83:** Statistics are derived views, not sources of truth. Executions plus revisions provide actual performance data; publication snapshots provide prescribed data. Results must be reproducible. Corrected current values are reflected and logically voided data excluded.
- **R-84:** MVP descriptive indicators: completed/abandoned/in-progress session counts; completed-session frequency by period; actual sets/reps volume; actual loads by exercise; RPE; Completed/Skipped adherence; exercise history. Missing values are not zero; missing load/RPE are not calculated as values; abandoned, in-progress, and frozen sessions are not completed sessions.
- **R-85:** Volume uses actual reps multiplied by actual load where both exist. Sets without load do not contribute to load-volume. Bodyweight and non-quantifiable exercises remain separate; no invented equivalences. Units are explicit. Comparisons require the same exercise/variant and unit. Voided sets are excluded. e1RM, normalization, and variant conversion are out of MVP.
- **R-86:** Statistics use the effective current value after revisions. A revision is not a new performance. Voided data is excluded; calculations remain deterministic and reconstructible.
- **R-87:** Athletes see their own statistics; coaches see them only during an active relationship. Revocation removes coach access, including aggregates derived from protected personal data.
- **R-88:** Prescription-versus-execution comparison uses the exact publication snapshot. Republishing does not rewrite prior comparisons. Skipped and extra exercises remain distinct. Missing prescription is not inferred; no automatic quality assessment.
- **R-89:** Statistics support time filters with explicit inclusive/exclusive boundaries. Use the appropriate event timestamp (for example completion or measurement time); store system timestamps in UTC and display in local time. Empty periods are not zero values.
- **R-90:** MVP statistics are descriptive only. No diagnosis, clinical advice, automatic load recommendation, inferred missing RPE, or comparison of non-comparable exercises. Data completeness limitations must be visible.

### 18.5 Navigation and experience (R-91–R-98)

- **R-91:** Coach and Athlete are distinct functional areas in one app. A dual-capability account can switch contexts without changing identity or relationships.
- **R-92:** Post-auth landing depends on available capabilities. Single-capability accounts open that context; dual-capability accounts reopen the last available context. Accounts with no operational capability receive onboarding/waiting state. Relationship state is not authentication state.
- **R-93:** Coach dashboard covers active/archived customers, invitations, relationships, plans, publications, active-athlete progress, and notifications. Athlete data is visible only with an active relationship; revoked relationship history is administrative only.
- **R-94:** Athlete dashboard covers publications, resumable in-progress sessions, recent completions, history, statistics, invitations, and relationship status. Superseded/withdrawn versions are clearly distinguished. No other athlete's data is shown.
- **R-95:** Search is context-specific: Coach searches own customers, plans, invitations, and publications; Athlete searches own programs, sessions, and history. No cross-context search in MVP; search must not enumerate unauthorized resources.
- **R-96:** Operational lists prioritize active items and required actions; history is separate. Ordering is deterministic and stable; dates use local timezone. No user-defined layouts in MVP.
- **R-97:** Deep links revalidate authorization. Inaccessible resources return controlled outcomes. Historical notifications may remain visible, but opening them rechecks access. Athletes retain their own resources; former coaches cannot access execution data through URLs, cache, or navigation history.
- **R-98:** Accessibility requires non-color-only status communication, labels, assistive-technology support, loading/empty/error/denied states, confirmation for irreversible actions, and no essential dependence on animation.

### 18.6 Exercise catalog (R-99–R-106)

- **R-99:** Support global standard exercises and coach-owned custom exercises as distinct ownership/visibility classes.
- **R-100:** Exercise identity is stable and unique; renaming preserves identity. References use IDs. Duplicate consolidation is explicit.
- **R-101:** Custom exercises are owned by their coach. Only the owner edits them. Athletes see exercise details included in their publication snapshot. Ownership is not transferred.
- **R-102:** Catalog edits do not change existing publications. Substantive changes requiring a different meaning use a new identity.
- **R-103:** Archiving removes an exercise from new selection while preserving historical references. Hard deletion is prohibited where it would damage history.
- **R-104:** Exercise snapshot includes identity, name, description, instructions, category, prescription-relevant information, and historically stable media references.
- **R-105:** Execution uses the publication snapshot. Extra exercises are distinguishable and do not mutate the catalog or source plan; statistics separate extras.
- **R-106:** Search supports name and metadata with category filters. Standard and custom exercises are distinguishable; archived exercises are excluded from new selection. No automatic duplicate merge.

### 18.7 Workout prescription (R-107–R-117)

- **R-107:** Prescription and execution are separate data structures and concepts.
- **R-108:** Prescription hierarchy supports program, sessions, sections/groups, exercises, and sets, with stable IDs and explicit ordering.
- **R-109:** Sets may specify repetitions or ranges, load and unit, intensity target, rest, and notes. Optional fields remain optional; missing values are not invented.
- **R-110:** Repetitions support exact integers or ranges; values are positive integers and minimum cannot exceed maximum. Missing is distinct from an open-ended range.
- **R-111:** Load is optional and requires an explicit unit when present. No default kg/lb and no automatic conversion in MVP. Bodyweight/non-quantifiable prescriptions are represented distinctly.
- **R-112:** Intensity supports RPE target, RIR target, or text. RPE and RIR remain distinct; no automatic conversion.
- **R-113:** Rest duration, when present, is positive and can apply between sets or groups. Actual rest tracking is not required in MVP.
- **R-114:** Coach notes can be attached to program, session, exercise, or set and are included in publication snapshots. Athlete notes belong to execution.
- **R-115:** Groups/supersets support identity, ordering, rounds, and rest. Execution data remains separately attributable to each exercise.
- **R-116:** Legacy compatibility is additive and idempotent; missing legacy values are not invented.
- **R-117:** Publication validates the complete prescription structure, IDs, ordering, ranges, units, durations, and groups. Partial publication is prohibited; optional fields are not made mandatory.

### 18.8 Planning and calendar (R-118–R-127)

- **R-118:** Program structure is independent from calendar dates. A program can exist without scheduling; planning does not create an execution.
- **R-119:** Coach schedules session dates on the working version. Published dates are snapshots; subsequent changes require republishing. In-progress and completed executions remain historical.
- **R-120:** Athlete calendar distinguishes planned, in-progress, and completed sessions. It contains only the athlete's publications. Unscheduled sessions remain accessible from the program; obsolete sessions are distinguishable; no automatic state transitions.
- **R-121:** Schedule changes require a new publication. Executions remain bound to their original version and preserve the original planned date.
- **R-122:** A past planned date does not automatically create a skipped or abandoned session. Overdue is a calendar indication only.
- **R-123:** Athlete may maintain a separate personal schedule. It does not modify the coach schedule, is not automatically visible to the coach, and does not create executions.
- **R-124:** Publication validity start/end is separate from planned session dates. The server blocks new starts outside validity. An already in-progress execution may continue after the end date. Superseded and withdrawn publication rules remain separately applicable.
- **R-125:** Date-only values are not UTC timestamps. Zoned date-times retain timezone; system timestamps use UTC; display uses local time with deterministic DST handling.
- **R-126:** Coach calendar contains the coach's own publications. Athlete personal data is visible to the coach only during an active relationship. Appointment booking is out of MVP.
- **R-127:** Automatic session reminders are out of MVP. Publication notifications remain in scope; no push notifications.

### 18.9 Goals, measurements, and progress (R-128–R-140)

- **R-128:** Goals and measurements are separate domain concepts.
- **R-129:** Goals belong to the coach-athlete relationship. Coach creates/manages goals while active; athlete reads and proposes changes but does not directly edit agreed goals. History is preserved; former coach access ends on revocation.
- **R-130:** Goal fields include title, description, category, optional initial/target values, unit, dates, status, and agreed notes. Goals may be quantitative or descriptive.
- **R-131:** Goal statuses are Active, Achieved, Cancelled, and OnHold. Achievement is not automatic. Achieved is immutable; reactivation from OnHold is explicit.
- **R-132:** Athlete can propose goals or changes; coach accepts or rejects. Proposals remain historical.
- **R-133:** Measurements are independent events with ID, type, value, unit, measured_at, recorded_at, author, and notes. Missing is not zero; no silent overwrite; manual/import provenance is retained.
- **R-134:** Measurement categories include weight, circumference, supported body-composition measures, and custom types. Units are explicit; no inference.
- **R-135:** Coach records measurements for active athletes; athlete can consult them and may record personal measurements where supported. Author is always identifiable; coach cannot write after revocation.
- **R-136:** Measurement corrections are append-only and trace old/new value, author, timestamp, and optional reason. Logical voiding is supported; statistics use corrected current values and exclude voided records.
- **R-137:** Trends are grouped by measurement type, unit, and time. Missing dates are shown as missing; no interpolation or causal suggestions.
- **R-138:** Comparisons require compatible measurement types and units, or an explicit valid conversion. Differences are descriptive, not clinical thresholds.
- **R-139:** Athlete sees own measurements; coach sees them only while relationship is active. Revocation removes access to records and derived aggregates.
- **R-140:** Export includes measurements and revisions, units, dates, author, and void status, subject to privacy deletion rules.

### 18.10 Profiles, settings, and preferences (R-141–R-150)

- **R-141:** Account identity, AthleteProfile, CoachProfile, and user preferences are distinct concepts.
- **R-142:** Athlete edits own global profile; email changes use authentication-provider verification. Athlete cannot edit internal ID or account linkage. Changes do not propagate to Customer records or snapshots.
- **R-143:** Coach edits own professional profile; ownership is enforced and profile fields are not automatically exposed to athletes.
- **R-144:** Customer remains private and coach-owned.
- **R-145:** MVP preferences include theme, relevant units, and supported display preferences. Preferences do not rewrite historical data; original units are preserved.
- **R-146:** Navigation preferences are context-specific; theme may be shared. Last context can be remembered. Preferences never grant authorization.
- **R-147:** UI language follows user preference with system fallback; user-authored content is not automatically translated; locale formatting is respected.
- **R-148:** Supabase Auth manages account operations. Credentials are not stored in application profiles. Logout does not delete data; account deletion follows R-80.
- **R-149:** No granular notification preferences in MVP; mandatory in-app notifications and invitation email remain enabled; no push/digest.
- **R-150:** Account preferences sync across devices where appropriate; local-only preferences remain local. Preferences are not stored in coach_entities unless they belong to the coach business domain. Conflicts are resolved deterministically.

### 18.11 Error handling and support (R-151–R-162)

- **R-151:** Typed error categories: Validation, Auth, Authz, NotFound, Conflict, Network, Temporary, Unexpected.
- **R-152:** User-facing errors are contextual and must not expose raw backend errors, SQL, RLS details, or stack traces.
- **R-153:** UI operation states are Idle, Submitting, Confirmed, Failed, and OutcomeUnknown. Success requires backend confirmation.
- **R-154:** Interrupted critical operations reconcile server state before retry; idempotency prevents duplicates.
- **R-155:** Optimistic concurrency/versioning rejects stale updates; no ambiguous automatic merge.
- **R-156:** Authentication and authorization errors are distinct. Missing relationship does not log the user out. Capability is separate from relationship; server state is reloaded after authentication changes.
- **R-157:** Network failures are explicit. Cached data is usable only after permission validation. No offline write outbox and no blind retry on uncertain outcomes.
- **R-158:** In-progress sessions recover after app closure. Confirmed data is restored; unconfirmed data is not marked saved; revocation freezes the execution; no automatic abandonment.
- **R-159:** Users can report issues with category, description, time, app version, and request ID. Reports do not include credentials or automatic screenshots. Confirmation follows backend success.
- **R-160:** Correlation IDs support tracing. Logs are safe and minimized; audit is separate; diagnostics cannot bypass data access controls.
- **R-161:** UI distinguishes empty, loading, error, and denied states without resource enumeration.
- **R-162:** Notification delivery errors are separate from business errors. Delivery retries are deduplicated; opening a notification rechecks authorization.

### 18.12 Quality, testing, and release (R-163–R-178)

- **R-163:** Test strategy includes unit, integration, persistence, API, RLS, UI, end-to-end, and regression testing.
- **R-164:** Requirements are traceable to test cases.
- **R-165:** Coach/Athlete isolation tests use separate accounts and direct API, URL, download, export, and notification access attempts.
- **R-166:** RLS tests cover CRUD, roles/capabilities, cross-user identifiers, and privileged paths. Existing coach_entities RLS remains unchanged.
- **R-167:** Allowed and forbidden transitions are tested for invitations, relationships, publications, executions, goals, notifications, and deletion workflows.
- **R-168:** Concurrency/atomicity tests cover invitation acceptance, execution start, revoke-vs-complete, concurrent edits, publication, and retries.
- **R-169:** Immutability tests cover snapshots, exercise edits, republishing, corrections, withdrawal, and revocation.
- **R-170:** Migration tests cover empty and legacy databases, valid/incomplete/unmigratable records, duplicate references, interruption, retry, and repeat execution. Legacy data is not deleted.
- **R-171:** Existing legacy flows and identifier preservation are regression-tested.
- **R-172:** Recovery tests cover app closure, network loss, expired authentication, uncertain outcomes, retries, execution resume, and email delivery.
- **R-173:** Privacy export/deletion tests include cache, media, audit, and backup behavior.
- **R-174:** Notification tests cover event, recipient, deduplication, and authorization.
- **R-175:** Statistics tests cover missing values, voids, revisions, extra exercises, units, non-comparable exercises, and publication versions.
- **R-176:** Release gate requires no unaccepted critical security failures or critical regressions; repeatable migrations; passing RLS/auth, concurrency/idempotency, data-integrity, and acceptance tests. Exceptions require explicit approval.
- **R-177:** Tests run in isolated environments with controlled synthetic data; real PII is not used without an appropriate basis and authorization.
- **R-178:** CI/CD includes static analysis, formatting, unit/integration tests, database/RLS tests, migrations, and platform builds. Critical failures block the pipeline; manual tests are documented.

### 18.13 Performance, scalability, and observability (R-179–R-190)

- **R-179:** Core operations—authentication, dashboards, customer/athlete lists, plans, publications, execution start/resume/save, statistics, and measurements—must be responsive. Loading states are prompt; unnecessary requests are avoided; backend confirmation and authorization guarantees are preserved.
- **R-180:** Queries retrieve only required fields, support pagination, use appropriate indexes, avoid repetitive loading, respect RLS, and maintain stable pagination under concurrent inserts.
- **R-181:** Extended history remains usable without loading all records at once. Revision history is paginated; statistics support time ranges; operational dashboards do not load full history.
- **R-182:** Statistics do not block execution writes. Precomputed results are permitted only if invalidatable/rebuildable and consistent with revisions and voiding.
- **R-183:** Media delivery uses appropriate formats/sizes, does not block text rendering, exposes loading/error states, respects authorization, and preserves historical versions. Protected media must not rely on permanent public URLs.
- **R-184:** Cache is an optimization, not a source of truth or authorization. It is isolated by account/context, invalidated or isolated on logout/account switch, and cannot expose data after revocation.
- **R-185:** Operational observability covers application/API/database errors, latency, critical operation failures, authentication, sync, migration, notification, and media failures. Correlation is supported without logging secrets or full personal payloads.
- **R-186:** Aggregate metrics cover success rates, latency distributions, errors, timeouts, critical operations, migration duration, notification delivery, concurrency conflicts, and infrastructure usage. Metrics are filterable by environment and app version.
- **R-187:** Alerting detects measurable persistent failures, security incidents, migration failures, and repeated critical-operation errors while controlling alert noise. Operational ownership is defined.
- **R-188:** Capacity planning monitors active users, data volume, operation frequency, database growth, storage use, and bottlenecks. Scaling decisions are based on observed/expected load, not arbitrary assumptions.
- **R-189:** Asynchronous processes (email, notifications, retries, migrations, exports, and asynchronous statistics) have stable IDs, observable states, traceable retries, and recoverable failures. Their failure does not reverse confirmed business operations.
- **R-190:** Quantitative service objectives, latency targets, availability, and acceptable degradation are explicitly defined and measured after infrastructure capacity and workload are understood. No unsupported numeric targets are assumed.

### 18.14 Availability, backup, and disaster recovery (R-191–R-201)

- **R-191:** Core capabilities remain independent of secondary services. Email failure does not cancel invitations; statistics failure does not block execution writes; export failure does not mutate source data.
- **R-192:** Controlled degradation is required. Backend-dependent writes stop when correctness cannot be guaranteed. Cached reads require valid authorization. Unconfirmed writes are never presented as saved.
- **R-193:** Backup strategy covers profiles, relationships, invitations, plans, publications/snapshots, executions, revisions, measurements, goals, notifications, media references/versions, and legacy mappings. Database and media storage are considered separately.
- **R-194:** Restore procedures are documented and periodically tested in isolated environments. Restore preserves referential integrity, snapshots, revisions, and media references. A backup is not considered verified until restore has been tested.
- **R-195:** Disaster recovery documents critical components, dependencies, restoration sequence, operational responsibilities, and periodic exercises. Security boundaries remain enforced after recovery.
- **R-196:** RPO and RTO are defined for critical components, aligned with infrastructure capabilities, and verified through recovery tests. Numeric values remain open until validated.
- **R-197:** Post-restore checks verify references, uniqueness, relationship/invitation consistency, publication/execution linkage, append-only revisions, media references, and authorization policies. Anomalies are reported; no undocumented automatic repair.
- **R-198:** Backups are access-restricted, protected in transit and at rest, separated by environment, traceable, protected against accidental deletion/modification, and never exposed through public URLs.
- **R-199:** Valid deletion/anonymization requests must remain effective after restore. A mechanism reapplies deletion decisions; backup retention is documented and cannot be used to bypass deletion.
- **R-200:** Asynchronous work survives interruption. Confirmed business state remains identifiable; pending delivery is recoverable; retry does not duplicate completed effects; uncertain outcomes are reconciled.
- **R-201:** Incident management classifies severity and impact, assigns ownership and containment, separates security incidents from ordinary failures, records recovery actions and root causes, and handles user/regulatory communications under applicable policies.

### 18.15 Application architecture and integrations (R-202–R-220)

- **R-202:** Domains have explicit responsibilities and boundaries: identity/authentication, profiles, private Customer records, relationships/invitations, exercise catalog, prescriptions, publications, executions/revisions, goals/measurements, notifications, statistics, preferences, audit/diagnostics.
- **R-203:** Private Coach data remains separate from Athlete-shared data. coach_entities remains coach-private. New shared resources use dedicated models and explicit relationships.
- **R-204:** Authentication identifies the account; authorization governs resources and operations. Capabilities are not exclusive global roles. Active relationships govern shared access; backend/database remain authoritative.
- **R-205:** Component contracts have explicit inputs, outputs, errors, and compatibility behavior. They do not expose database internals. Critical transitions and authorization are validated server-side.
- **R-206:** Domain, persistence, and presentation models may differ. Mapping is explicit and testable; sensitive persistence fields are not exposed unnecessarily; business rules are not duplicated in UI.
- **R-207:** Backend owns critical operations: invitation acceptance, relationship creation/revocation, publication, execution lifecycle, revisions, withdrawal, notifications, export/deletion, and privileged migrations. Operations are validated, atomic where required, and retry-safe.
- **R-208:** Flutter owns presentation, navigation, immediate input validation, UI state, controlled cache, and server-state recovery. Backend owns authorization, definitive validation, integrity, transitions, atomicity, business events, privileged access, and audit. Exact division among PostgreSQL, RLS, RPC, Edge Functions, and services remains technical design.
- **R-209:** Coach/Athlete navigation is context-specific. Routes and deep links are not authorization boundaries; protected resources are revalidated and inaccessible outcomes are controlled.
- **R-210:** Legacy repositories and flows continue during migration. New domains use dedicated repositories. Customer mapping is explicit; plan IDs are preserved; adapters isolate legacy compatibility.
- **R-211:** External integrations are isolated behind defined responsibilities and replaceable interfaces. Errors are translated into application categories; credentials are protected; retries/timeouts are explicit.
- **R-212:** Client/backend contracts evolve compatibly where possible. Breaking changes require a transition/versioning strategy and tests against supported clients.
- **R-213:** Files have stable identifiers and domain-owned references. Access is authorized server-side. Historical media remains version-stable; uploads handle interruption; publication verifies referenced assets.
- **R-214:** Email delivery is isolated from business operations, asynchronous, observable, retryable, template-versioned, and does not expose provider credentials to Flutter.
- **R-215:** Notifications originate from verified business events. Recipient and content are determined server-side; delivery and opening follow authorization and deduplication rules.
- **R-216:** Business events and audit logs have distinct purposes. Events can trigger notifications/processes; audit is not an alternate business data source or access channel.
- **R-217:** Product analytics and technical monitoring are distinct. Analytics minimizes personal data, excludes personal workout-note content and unnecessary sensitive data, and never controls authorization.
- **R-218:** Development, test, and production have separate resources and credentials. Feature flags are environment-aware; test data cannot be confused with production; no silent environment fallback.
- **R-219:** Dependencies are version-controlled, security-reviewed, and updated with automated regression tests. Unmaintained or vulnerable dependencies are identified and mitigated.
- **R-220:** Architecture documentation covers domains, components, authorization, data model, contracts, critical flows, integrations, dependencies, legacy migration, and ADRs with alternatives and consequences.

### 18.16 Commercial model and billing (R-221–R-223)

Billing is deliberately excluded from the MVP. These requirements preserve future extensibility without approving a commercial model.

- **R-221:** Core Coach/Athlete flows operate independently of billing. Authentication, capabilities, relationships, publications, and executions do not require payment in MVP. Absence of subscription is not an authorization failure; commercial restrictions never delete history.
- **R-222:** If commercial plans are introduced later, entitlements remain separate from resource authorization. An entitlement does not grant access to another user's data and cannot override relationship revocation.
- **R-223:** Future plans, subscriptions, trials, recurring payments, invoices, renewals, upgrades/downgrades, failed-payment handling, coupons, and plan limits are possible extensions only; none is approved for MVP.

### 18.17 MVP scope and release readiness (R-224–R-233)

- **R-224:** MVP delivers the end-to-end flow: existing Customer → invitation → verified acceptance → active relationship → coach-authored plan → explicit athlete-specific publication → athlete execution → coach review while authorized.
- **R-225:** Coach MVP includes profile, Customer management/mapping, invitations and relationships, plan builder/prescriptions, publication/versioning, authorized execution review, descriptive progress, and basic goals/measurements.
- **R-226:** Athlete MVP includes account/profile, invitations/relationships, own publications and versions, calendar, execution start/resume/complete/abandon, actual performance capture, extra exercises, append-only corrections, history, descriptive statistics, goals, and measurements.
- **R-227:** Security and integrity are release-blocking MVP requirements: RLS/backend authorization, private coach_entities, immutable snapshots, prescription/execution separation, atomic transitions, idempotency, revocation behavior, append-only revisions, audit, protected media/downloads, and isolation tests.
- **R-228:** Defer advanced analytics, custom reports, push/digest/reminders, appointment booking, cross-athlete comparisons, automatic load recommendations, clinical features, e1RM/normalization, external fitness imports, billing, social features, and multiple active coaches. Clinical/diagnostic and cross-athlete ranking features are excluded rather than merely deferred.
- **R-229:** Recommended implementation increments: (1) identity/security foundation; (2) relationships/invitations; (3) prescriptions/publications/snapshots; (4) execution/revisions; (5) Coach monitoring; (6) Athlete calendar/history/statistics; (7) operational readiness. Each increment has testable acceptance criteria and controlled feature activation.
- **R-230:** Respect dependencies: identity → profiles/capabilities → Customer mapping → invitations/relationships → authorization → publications → executions → revisions/statistics. Notifications derive from successful business events; dashboards aggregate authorized domains.
- **R-231:** MVP acceptance requires verified invitation linking to existing Customer, single active coach, revocation, immutable publication, athlete-only access, resumable execution, valid completion/abandonment, append-only corrections, authorized coach review, legacy integrity, concurrency safety, and passing API/RLS tests.
- **R-232:** Release gate requires critical tests, security isolation, migrations, concurrency/idempotency, legacy regression, data integrity, error handling, backup/restore, monitoring, documentation, and increment acceptance criteria. Exceptions require explicit approval.
- **R-233:** Every requirement must trace to priority, user story, acceptance criteria, test case, affected components, dependencies, implementation status, and relevant ADR.

## 19. Consolidated MVP scope

### Included

**Coach**
- Customer records and explicit Athlete mapping.
- Invitations, relationship lifecycle, and revocation.
- Existing workout-plan builder and complete prescription model.
- Explicit athlete-specific publications and version history.
- Authorized review of executions and descriptive progress.

**Athlete**
- Account and personal profile.
- Invitation acceptance and relationship management.
- Assigned publications and calendar.
- Execution start, save, resume, complete, and abandon.
- Actual sets/reps/load/RPE/notes and extra exercises.
- Append-only corrections and personal history.
- Descriptive statistics, goals, and measurements.

**Mandatory foundations**
- RLS and backend authorization.
- Immutable snapshots and historical media strategy.
- Legacy compatibility and idempotent migration.
- In-app notifications and invitation email.
- Error handling, observability, backup/restore, and security testing.

### Excluded from MVP

Billing/subscriptions; push notifications; multi-coach relationships; social features; cross-athlete rankings; automatic training/clinical recommendations; advanced e1RM/normalization; appointment booking; external fitness-device integrations.

## 20. Open design decisions and constraints

The following points remain explicitly unresolved or require technical validation. Approved requirements above must not be weakened by implementation convenience.

| ID | Open point | Impact / required resolution |
|---|---|---|
| D-01 | InProgress execution after publication withdrawal | Resolved in Section 33.1: existing execution may continue while relationship is Active; no new starts. |
| D-02 | Completion validation for extra exercises | Resolved in Section 33.2: same classification and performed-set validation as prescribed exercises. |
| D-03 | Pending invitations when athlete has an Active relationship | Resolved in Section 33.3: acceptance invalidates competing Pending invitations; Active relationship blocks new invitation/acceptance. |
| D-04 | Stable media versioning and retention | Technical strategy resolved in Section 33.4; retention/deletion lifecycle follows D-05. |
| D-05 | Personal-data retention/deletion policy | Technical workflow defined; legal/privacy approval of purposes, schedule and exceptions remains a production gate. |
| D-06 | Exact set schema, partial performance, units, and volume calculation | Resolved in Section 33.6: performed-set rows, positive reps, optional unit-bound load/RPE, unit-aware descriptive volume. |
| D-07 | Numeric performance, availability, RPO, and RTO targets | Measurement framework defined; numeric targets remain an operational gate pending workload and infrastructure validation. |
| D-08 | Backend implementation boundaries | Resolved in Section 33.8: RLS + transactional RPC + server-side workers/Edge Functions. |
| D-09 | Email provider and delivery configuration | Provider-neutral adapter and delivery contract defined; concrete vendor/account provisioning remains open. |
| D-10 | Expected user/data volumes and infrastructure sizing | Workload model defined; numeric sizing remains pending rollout estimates and pilot telemetry. |

## 21. Recommended implementation sequence

1. **Foundation and authorization:** inspect existing Flutter architecture, Supabase schema, auth lifecycle, repositories, RLS, and test infrastructure. Produce domain boundaries and ADRs.
2. **Identity and relationships:** profiles, legacy mapping, invitation lifecycle, verified acceptance, single-active relationship, revocation, and isolation tests.
3. **Prescription and publication:** stable exercise identities, complete prescription schema, immutable snapshots, media versioning, publication lifecycle and validity.
4. **Execution:** logical-session identity, uniqueness constraints, start/resume/save/abandon/complete, extra exercises, append-only revisions, concurrency and revocation handling.
5. **Coach/Athlete experiences:** context navigation, dashboards, calendar, notifications, history, goals, measurements, and descriptive statistics.
6. **Operational readiness:** migration rehearsals, backup/restore, monitoring, performance/load tests, privacy workflows, regression and release gates.

Do not start execution workflow implementation before publication identity, authorization boundaries, and snapshot semantics are finalized.

## 22. Product decisions versus technical decisions

Requirements R-01–R-233 record approved product behavior and constraints. They do not prescribe every implementation detail.

Technical design must separately decide and document:
- Final SQL schema, constraints, indexes, and transaction boundaries.
- Exact RLS policies and privileged-operation boundaries.
- Flutter repository/service architecture and model mappings.
- RPC/Edge Function/service allocation.
- Media storage/versioning implementation.
- Email and monitoring providers.
- Quantitative SLO, RPO, and RTO targets.
- ADRs for material architecture choices.

No technical choice may silently change an approved product rule.

## 23. Decision status

- Product Discovery requirements R-01–R-233 have been consolidated in this document.
- Billing is excluded from MVP; future commercial extensibility is not approval to implement subscriptions.
- D-01, D-02, D-03 and D-06 are resolved; D-04 and D-08 have an approved technical direction.
- D-05, D-07, D-09 and D-10 remain external/legal or operational release gates, not unresolved product behavior.
- The product baseline and technical design are ready for local schema/RLS validation planning; they are not yet implementation-ready for production deployment.
- This document is the baseline; changes to approved behavior require explicit decision/change control.
- This document does not claim that any listed functionality has already been implemented.

## 24. Authorization architecture baseline

This section records the architecture direction adopted for the Coach–Athlete authorization boundary. It is a technical-design baseline, not a claim that the architecture has already been implemented.

### 24.1 Hybrid authorization model

Use a hybrid model combining PostgreSQL Row Level Security (RLS) with backend-orchestrated critical operations.

- **RLS is the permanent data-access boundary.** Every new shared-domain table must have RLS enabled and policies that authorize access using the authenticated identity, resource ownership/recipient, and the applicable relationship state.
- **Direct Supabase access is permitted for ordinary reads** when the table's RLS policies fully express the required authorization. The client must not be able to bypass those policies.
- **Backend operations are required for critical state transitions** that need atomicity, concurrency control, multi-record consistency, or privileged orchestration. These include invitation acceptance, relationship revocation, publication, execution lifecycle transitions, and append-only corrections where applicable.
- **The Flutter client is untrusted.** UI visibility, route guards, client-side validation, cached data, and client-supplied identifiers are not authorization controls.
- **Supabase Auth establishes identity, not resource permission.** A valid authenticated account or Coach/Athlete capability alone does not grant access to another account's data.
- **The service-role credential must never be shipped to or used by the Flutter client.** Any privileged server-side use must be narrowly scoped and separately controlled.

### 24.2 Private and shared data boundaries

- Existing public.coach_entities remains private to its owning Coach under its current owner-based RLS model.
- Athlete access must not be implemented by broadening coach_entities policies or exposing the original Customer record or source workout plan.
- Coach-authored source data remains in the private Coach domain.
- Data intentionally shared with an Athlete is represented by dedicated resources, including the relationship/invitation, publication snapshot, execution, and revision domains.
- A publication is the Athlete-facing immutable representation of a prescription; it is not permission to read the source plan.
- Coach access to Athlete execution data is relationship-dependent and ends when the relationship is revoked. The Athlete retains access to their own historical data as specified by the product requirements.

### 24.3 Authorization invariants

1. Every protected read and write is authorized at the data/backend boundary; UI checks are supplementary only.
2. Resource identifiers are references, not proof of permission. Knowing or guessing an ID must never grant access.
3. Coach access to Athlete operational data requires the specific relationship to be Active.
4. An invitation in Pending state grants no access to profiles, source plans, publications, or execution data.
5. Revocation removes relationship-derived Coach access and must be serialized against operations that require an active relationship.
6. Athlete access is limited to the Athlete's own profile, invitations, relationships, addressed publications, executions, and revisions, subject to the approved lifecycle rules.
7. Other Coaches and unrelated accounts receive no access, even if they can obtain a resource identifier or URL.
8. Cache, notifications, exports, downloads, and media delivery must not become alternate authorization paths; authorization is re-evaluated at the point of access.
9. Audit metadata is separate from business data and does not provide an alternate channel for reading Athlete personal or execution data.

### 24.4 Allocation of responsibilities

| Component | Responsibility | Must not be trusted to |
|---|---|---|
| Flutter client | Presentation, navigation, local input feedback, controlled cache, request initiation and recovery | Authorize resources, assert ownership, enforce relationship state, perform privileged transitions |
| Supabase Auth | Authenticate the account and provide verified identity claims | Decide access to a specific Customer, publication, execution, or relationship |
| PostgreSQL RLS | Enforce row-level access for ordinary client/database access | Replace transactional orchestration for multi-step critical operations |
| Database constraints and transactions | Preserve uniqueness, referential integrity, and atomic state transitions | Accept caller-supplied ownership or identity as authoritative without validation |
| RPC / Edge Functions / backend services | Orchestrate critical operations, validate business preconditions, serialize concurrent changes, emit business events | Expose unrestricted privileged access or bypass domain authorization |
| Service-role operations | Perform narrowly scoped server-only tasks that cannot safely use the caller's ordinary privileges | Run in the client or serve as a general-purpose authorization bypass |

The exact allocation between PostgreSQL functions/RPC, Edge Functions, and other backend services remains part of the detailed technical design (see D-08).

### 24.5 Consequences and constraints

- New shared-domain tables require explicit RLS policies and automated isolation tests.
- Complex policies must avoid recursive policy evaluation and must be reviewed for privilege escalation. Any helper function or privileged function requires a narrowly defined contract, safe execution context, and explicit identity checks.
- Critical operations must be atomic and retry-safe; revocation must take effect consistently against concurrent writes.
- Private media must use an access-controlled delivery mechanism. A permanent public URL is not sufficient. The immutable media strategy is resolved in Section 33.4: private, non-reused object revisions with publication references to exact versions. Retention and deletion remain subject to D-05.
- This architecture does not yet define the final SQL schema, exact policies, function signatures, or deployment topology. Those are subsequent technical-design outputs.

## 25. Authorization permission matrix

This section refines the product access matrix into an actor-by-resource baseline for RLS policies and backend authorization tests. It does not replace the lifecycle rules in earlier sections.

### 25.1 Actor contexts

| Actor context | Definition |
|---|---|
| Coach owner | Coach who owns a private Customer record or source plan. |
| Active Coach | Coach participating in the specific Active relationship with the Athlete. |
| Former Coach | Coach whose relationship with the Athlete is Revoked. |
| Intended Athlete | Authenticated account linked to the AthleteProfile addressed by an invitation or publication. |
| Pending invitee | Intended Athlete with an invitation that is still Pending. |
| Revoked Athlete | Athlete whose relationship with the Coach is Revoked. |
| Other Coach | Coach with no ownership or Active relationship for the resource. |
| Unrelated authenticated account | Authenticated account with no applicable ownership, recipient, or relationship context. |

An account may hold Coach and Athlete capabilities simultaneously. Authorization is evaluated for the specific resource, actor, operation, and relationship state; a global capability alone grants no cross-account access.

### 25.2 Resource permission matrix

Legend: Create, Read, Update, Archive, Revoke/Cancel are abbreviated as C, R, U, A, and V. A dash means no access. “Scoped R” means access only to fields and records explicitly permitted by the relevant domain rules.

| Resource / operation | Coach owner | Active Coach | Former Coach | Intended Athlete | Other Coach / unrelated account |
|---|---|---|---|---|---|
| Private Customer record | C/R/U/A own record | Scoped R only where explicitly required | — | — | — |
| Global AthleteProfile | — | — | — | R/U permitted personal fields | — |
| Own invitation | C/R/V own invitation | C/R/V own invitation | R own invitation history | R own invitation; reject or block as allowed | — |
| Relationship | R own relationship; revoke if Active | R; revoke if Active | R own administrative history | R own relationship; revoke if Active | — |
| Source workout plan | C/R/U/A own plan | C/R/U/A only when also its owner | R/U/A own plan subject to plan lifecycle | — | — |
| Publication | C/R/U/A own publication subject to lifecycle | C/R/U/A only when also its owner | R own publication history | R addressed snapshot subject to lifecycle | — |
| Athlete execution | — | R while relationship is Active | — | C/R/U own execution subject to lifecycle | — |
| Execution revision | — | R while relationship is Active | — | C/R own revisions | — |
| Athlete notification | — | — | — | R own notifications; update read state | — |
| Technical audit | Separately authorized administrative access only | — | — | — | — |

The Coach owner and Active Coach columns are intentionally distinct. Ownership of a Customer record does not itself grant access to Athlete execution data. The same account may satisfy both contexts, but each permission must be independently justified.

### 25.3 Relationship-state authorization

| Relationship state | Coach access | Athlete access | Authorization consequence |
|---|---|---|---|
| Pending invitation | Read/manage own invitation; no shared-data access | Read own invitation; accept, reject, or block as permitted | No access to Customer, source plan, publication, or execution data through the pending relationship |
| Active | Access explicitly permitted relationship resources | Access own profile, publications, and executions | Shared operations allowed subject to resource lifecycle and ownership |
| Revoked | Own administrative history and own source plans/publications only; no former Athlete personal/execution data | Own data and frozen execution history; frozen executions read-only | Relationship-derived Coach access ends |
| Archived relationship | Same permissions as Revoked | Same permissions as Revoked | Archival is administrative metadata and does not change authorization |

Archived is not an authorization state and must not restore or further broaden access.

### 25.4 Critical-operation authorization

| Operation | Required authorization and validation |
|---|---|
| Accept invitation | Authenticated caller; verified email matches recipient case-insensitively; invitation Pending and unexpired; no conflicting Active relationship; atomic consumption, profile linking, and relationship activation |
| Revoke relationship | Caller is one of the two parties to the specific Active relationship; atomic transition and serialization against operations requiring Active |
| Publish plan | Caller owns source plan; target relationship is Active; target Athlete is explicit; publication validation succeeds; immutable snapshot is created |
| Withdraw publication | Caller owns publication; Published → Withdrawn; block new starts while allowing existing InProgress executions to continue as specified in Section 33.1 |
| Start execution | Caller is intended Athlete; relationship and publication lifecycle permit start; logical session is startable; uniqueness enforced in database |
| Save execution | Caller owns execution; execution is InProgress; relationship remains Active; version and lifecycle constraints pass |
| Complete execution | Caller owns execution; execution is InProgress; completion validation passes; transition is atomic |
| Abandon execution | Caller owns execution; execution is InProgress; transition is atomic and terminal |
| Correct completed execution | Caller owns execution; execution is Completed; correction is appended with original/new value, author, timestamp, and optional reason |
| Read execution | Intended Athlete, or Coach with the specific Active relationship; no former-Coach access |
| Read revision | Intended Athlete, or Coach with the specific Active relationship; no former-Coach access |

All critical operations must derive caller identity from the validated authentication context. Client-supplied user, owner, coach, athlete, or recipient IDs are selectors to validate, never authoritative proof of permission.

### 25.5 Cross-cutting authorization invariants

1. Deny by default: access not explicitly granted is denied.
2. Ownership is verified against persisted resource ownership, not caller-supplied identifiers.
3. Coach access to Athlete operational data requires the specific relationship to be Active.
4. Pending invitations grant no access to shared profile, publication, or execution data.
5. Athlete access to publications requires explicit recipient matching.
6. Source plans and private Customer records are not exposed through publication access.
7. Authorization is re-evaluated at operation time, including after cache retrieval or deep-link navigation.
8. Downloads, media, signed URLs, exports, notifications, and API responses follow the same authorization boundary.
9. Historical retention does not imply access permission.
10. Audit metadata is not an alternate channel for reading Athlete personal or execution data.
11. Revocation is serialized against all writes and transitions that require an Active relationship.
12. Knowing or modifying an identifier must never grant access to another account's resource.

### 25.6 Minimum authorization test matrix

| Test ID | Scenario | Expected result |
|---|---|---|
| AUTH-01 | Unauthenticated caller reads a protected resource | Denied |
| AUTH-02 | Coach reads and updates own Customer | Allowed |
| AUTH-03 | Other Coach reads Customer | Denied |
| AUTH-04 | Active Coach reads linked Athlete execution | Allowed |
| AUTH-05 | Coach without relationship reads that execution | Denied |
| AUTH-06 | Former Coach reads execution after revocation | Denied |
| AUTH-07 | Former Coach reads own publication record | Allowed, subject to publication retention policy |
| AUTH-08 | Athlete reads publication addressed to another Athlete | Denied |
| AUTH-09 | Athlete attempts to modify publication prescription | Denied |
| AUTH-10 | Athlete updates own InProgress execution while relationship is Active | Allowed |
| AUTH-11 | Athlete directly updates Completed execution | Denied |
| AUTH-12 | Athlete appends a valid correction to own Completed execution | Allowed |
| AUTH-13 | Active Coach reads linked Athlete revision | Allowed |
| AUTH-14 | Former Coach reads the same revision | Denied |
| AUTH-15 | Caller changes a resource ID to another user's ID | Denied |
| AUTH-16 | Relationship is revoked concurrently with execution save | No write may commit without satisfying the serialized Active-relationship check |
| AUTH-17 | Client invokes a privileged RPC directly | RPC independently validates caller and all preconditions |
| AUTH-18 | Caller retrieves media without current authorization | Denied |

Tests must exercise database/RLS and backend entry points directly, not only Flutter UI behavior. The test fixture must include at least two Coaches, two Athletes, and an account holding both capabilities.

### 25.7 Open decisions surfaced by the matrix

| ID | Open decision | Constraint |
|---|---|---|
| D-01 | Resolved in Section 33.1 | Existing InProgress continues after withdrawal/supersession while relationship Active; revocation freezes |
| D-04 | Resolved technically in Section 33.4 | Immutable private object revisions; retention governed by D-05 |
| D-08 | Resolved direction in Section 33.8 | RLS + transactional RPC + server-side workers/Edge Functions |
| D-05 | External approval required | Privacy/legal approval of retention, deletion and backup policy |

The matrix does not grant blanket administrator access to personal or execution data. Any exceptional administrative access requires a separately approved policy and auditable authorization model.

## 26. Entity and data classification — next technical-design baseline

The next technical-design artifact is an entity catalogue. It must identify, for every domain entity, its owner, lifecycle, sensitivity, relationships, and access boundary before final SQL tables and RLS policies are designed.

At minimum, classify the following conceptual entities:

| Domain | Conceptual entity | Ownership / authority | Sensitivity and access boundary |
|---|---|---|---|
| Identity | Auth account | Supabase Auth | Authentication identifiers and verified claims; never a substitute for resource authorization |
| Identity | AthleteProfile | Athlete identity domain; account link may be absent until acceptance | Global identity linkage; Athlete-managed personal fields only |
| Coach records | Customer | Owning Coach | Private Coach data; existing coach_entities boundary remains unchanged |
| Coach records | Customer–Athlete mapping | Explicit mapping between Customer and AthleteProfile | Visible only to owning Coach and authorized identity/linking operations |
| Relationship | Invitation | Issuing Coach; addressed Athlete is recipient | Token hash and invitation metadata; no shared-data access while Pending |
| Relationship | Coach–Athlete relationship | Two parties, governed by relationship lifecycle | Access context for shared resources; state transitions are server-authoritative |
| Prescription | Exercise definition | Standard catalogue or owning Coach for custom exercise | Stable identity; custom definitions remain owner-scoped |
| Prescription | Source workout plan | Owning Coach | Private, mutable Coach prescription |
| Publication | Publication snapshot | Publishing Coach; addressed Athlete recipient | Immutable Athlete-facing snapshot; does not expose source plan |
| Publication | Publication media reference | Domain-owned stable media identity | Private/versioned media; authorization checked at delivery |
| Execution | Workout execution | Athlete | Athlete-owned actual performance; Coach read-only while relationship Active |
| Execution | Executed exercise / set | Parent execution and Athlete | Actual performance data; same access boundary as parent execution |
| Execution | Execution revision | Athlete author, linked to execution | Append-only correction history; Coach read-only only while Active |
| Planning | Athlete calendar/planned session | Athlete for personal planning; publication supplies assigned session context | Personal planning is private; assignment context follows publication access |
| Goals/measurements | Goal and measurement records | Must be classified by origin and owner | Athlete personal data and Coach operational proposals must remain distinguishable |
| Notifications | In-app notification | Recipient account | Recipient-only; payload minimized and resource access rechecked on open |
| Audit | Business audit event | System-generated, scoped to operation and actor | Separate from execution/business content; no indirect personal-data access |
| Diagnostics | Technical log/metric | System operations | Minimized metadata; exclude tokens, credentials, personal notes, and unnecessary PII |

This catalogue is conceptual. It does not approve table names, column layouts, foreign-key structure, or a specific normalization strategy. Those are subsequent technical decisions and must be documented with their trade-offs.

## 27. Critical operation API contracts — technical baseline

This section defines transport-neutral command contracts. It does not imply that endpoints or database functions exist. All commands derive the caller from the validated Supabase Auth context. Client-supplied actor, owner, Coach, Athlete, or recipient identifiers are never authoritative.

### 27.1 Common command envelope

Commands that can cause state changes accept:
- `idempotency_key`: client-generated UUID, stable across retries of the same logical command.
- `expected_revision`: required for mutable execution aggregates where optimistic concurrency applies.
- Resource identifiers and domain input only; no trusted ownership claims.

Successful responses return persisted resource identifiers, resulting lifecycle state, server timestamps, and aggregate revision where applicable.

Domain errors use stable machine-readable codes. Clients must branch on codes, not message text. Unauthorized and nonexistent resources may intentionally share a not-found response to prevent resource enumeration.

The idempotency scope is (authenticated actor, operation name, idempotency key). Reusing a key with a different canonical request hash returns `IDEMPOTENCY_CONFLICT`. Idempotency records and domain mutations commit in the same transaction. Retention and expiry policy remain a technical decision.

For operations that must persist a terminal transition while returning a domain conflict (for example, marking an expired invitation as Expired), the RPC must return a typed result value rather than raise an exception that rolls back the state transition. The client maps that result to the corresponding domain error presentation.

### 27.2 Command contracts

| Command | Caller | Required input | Atomic effects / invariants | Principal errors |
|---|---|---|---|---|
| `accept_invitation` | Authenticated invitee with verified email | `invitation_id`, `raw_token`, `idempotency_key` | Serialize by normalized recipient-email key then Auth-user/profile key; lock winning and same-email Pending invitations; verify token hash, current verified Auth email, Pending state and server-side expiry; reuse profile already linked to `auth.uid()` or create/link exactly one; reject active relationship, self-relation or block; bind winning Customer mapping, activate relationship, accept winner and invalidate same-email competitors atomically | `INVITATION_NOT_FOUND`, `INVALID_INVITATION_TOKEN`, `INVITATION_NOT_PENDING`, `INVITATION_EXPIRED`, `EMAIL_NOT_VERIFIED`, `RECIPIENT_EMAIL_MISMATCH`, `ATHLETE_ALREADY_LINKED`, `ATHLETE_ALREADY_HAS_ACTIVE_RELATIONSHIP`, `COACH_BLOCKED` |
| `revoke_relationship` | Either participant | `relationship_id`, `idempotency_key` | Lock relationship then affected InProgress executions in deterministic order; set relationship Revoked and freeze its InProgress executions atomically; preserve execution lifecycle state and data | `RELATIONSHIP_NOT_FOUND`, `NOT_RELATIONSHIP_PARTICIPANT`, `RELATIONSHIP_NOT_ACTIVE` |
| `publish_workout` | Coach owning source plan and mapping | `customer_mapping_id`, `source_plan_id`, optional validity dates, `idempotency_key` | Verify Active relationship and source ownership; read one consistent plan version; validate publication; allocate next version; create publication and immutable snapshot plus stable media references atomically | `CUSTOMER_MAPPING_NOT_FOUND`, `RELATIONSHIP_NOT_ACTIVE`, `PLAN_NOT_FOUND`, `PLAN_NOT_OWNED`, `PLAN_INVALID_FOR_PUBLICATION`, `INVALID_PUBLICATION_WINDOW`, `MEDIA_REFERENCE_INVALID` |
| `withdraw_publication` | Publishing Coach | `publication_id`, `idempotency_key` | Lock publication; transition Published to Withdrawn; prevent new execution starts; do not mutate existing executions automatically | `PUBLICATION_NOT_FOUND`, `NOT_PUBLICATION_OWNER`, `PUBLICATION_NOT_WITHDRAWABLE` |
| `start_execution` | Intended Athlete | `publication_id`, `logical_session_key`, `idempotency_key` | Verify intended Athlete and Active relationship; first look for an existing non-frozen InProgress execution for the same publication/session and return it for resume even if that publication is now Withdrawn or Superseded; only when none exists, require Published status, valid date window and a session belonging to the snapshot before creating a new execution; unique partial index is the concurrency backstop | `NOT_PUBLICATION_RECIPIENT`, `RELATIONSHIP_NOT_ACTIVE`, `PUBLICATION_WITHDRAWN`, `PUBLICATION_SUPERSEDED`, `PUBLICATION_NOT_YET_VALID`, `PUBLICATION_EXPIRED`, `SESSION_NOT_FOUND`, `SESSION_ALREADY_COMPLETED` |
| `save_execution` | Execution-owning Athlete | `execution_id`, `expected_revision`, execution-data patch, `idempotency_key` | Lock execution; verify Active relationship, InProgress and not frozen; validate patch; persist actual data only; increment aggregate revision; reject stale writes | `EXECUTION_NOT_FOUND`, `NOT_EXECUTION_OWNER`, `EXECUTION_NOT_IN_PROGRESS`, `EXECUTION_FROZEN`, `RELATIONSHIP_NOT_ACTIVE`, `EXECUTION_VERSION_CONFLICT`, `INVALID_EXECUTION_PAYLOAD`, `REPS_REQUIRED` |
| `complete_execution` | Execution-owning Athlete | `execution_id`, `expected_revision`, `idempotency_key` | Lock execution; validate revision, relationship, non-frozen InProgress state, exercise classification and performed-set data; transition to Completed atomically | `EXECUTION_NOT_IN_PROGRESS`, `EXECUTION_FROZEN`, `RELATIONSHIP_NOT_ACTIVE`, `EXECUTION_VERSION_CONFLICT`, `EXERCISES_NOT_CLASSIFIED`, `INVALID_EXECUTED_SET`, `REPS_REQUIRED` |
| `abandon_execution` | Execution-owning Athlete | `execution_id`, `expected_revision`, `idempotency_key` | Lock execution; validate Active relationship and InProgress/non-frozen state; transition to terminal Abandoned; preserve data | `EXECUTION_NOT_IN_PROGRESS`, `EXECUTION_FROZEN`, `RELATIONSHIP_NOT_ACTIVE`, `EXECUTION_VERSION_CONFLICT` |
| `create_execution_revision` | Execution-owning Athlete | `execution_id`, target type/id, allowlisted `field_path`, `new_value`, optional reason, `expected_revision`, `idempotency_key` | Lock execution and target; require Completed and Active relationship; read current effective value; validate allowlisted field/value; append revision and update/rebuild effective projection atomically | `EXECUTION_NOT_COMPLETED`, `RELATIONSHIP_NOT_ACTIVE`, `REVISION_TARGET_NOT_FOUND`, `FIELD_NOT_REVISIONABLE`, `INVALID_REVISION_VALUE`, `EXECUTION_VERSION_CONFLICT` |

### 27.3 Shared transaction and concurrency rules

- Every multi-entity state transition runs in one database transaction.
- Lock order is deterministic: relationship/profile coordination row, publication or invitation, execution aggregate, then child records. Each operation may omit irrelevant levels but must not invert the order.
- Unique constraints remain the final guard against concurrent duplicate state.
- Relationship revocation and execution writes serialize on the same relationship/execution lock path. A write either commits before revocation or is rejected after revocation; no write may bypass the ordering.
- Publication snapshots are created from one consistent source-plan version. A snapshot is canonicalized before its content hash is calculated.
- External email/media/provider work does not run inside the domain transaction.

### 27.4 Domain event and delivery contract

Domain events are inserted transactionally into an outbox in the same commit as the state change. A separate worker delivers notifications and external effects. Delivery is at-least-once; consumers deduplicate by event ID.

Initial event names:
- `invitation.accepted`, `invitation.invalidated`
- `relationship.activated`, `relationship.revoked`
- `workout_publication.published`, `workout_publication.withdrawn`
- `workout_execution.started`, `workout_execution.updated`, `workout_execution.completed`, `workout_execution.abandoned`, `workout_execution.revised`

Event payloads contain identifiers and minimal routing metadata only. They must not include execution notes, set values, tokens, credentials, or unnecessary personal data.

## 28. Relational schema — proposed technical baseline

The following is a conceptual relational design to be validated against the repository and Supabase/PostgreSQL behavior before writing migrations. It is additive: existing `coach_entities` remains private and unchanged. Because Customer records are JSONB entities, no relational foreign key can point directly to a Customer row.

### 28.1 Identity and legacy mapping

**`athlete_profiles`**
- `id uuid primary key`
- `user_id uuid null references auth.users(id)`
- `created_at timestamptz not null`, `updated_at timestamptz not null`
- Partial unique index on `user_id` where not null.
- One profile may exist before account registration; account linking occurs only during verified invitation acceptance.

**`customer_athlete_mappings`**
- `id uuid primary key`
- `coach_user_id uuid not null references auth.users(id)`
- `customer_id text not null` (legacy JSONB entity ID)
- `athlete_profile_id uuid not null references athlete_profiles(id)`
- `created_at timestamptz not null`, `archived_at timestamptz null`
- Partial unique index for active `(coach_user_id, customer_id)`.
- Partial unique index for active `(coach_user_id, athlete_profile_id)`.
- Backend must verify that the referenced legacy Customer exists and is owned by `coach_user_id`; this cannot be expressed as a normal FK to `coach_entities`.

### 28.2 Invitations, relationships and blocks

**`coach_athlete_invitations` — logical contract, physical schema still blocked**
- UUID identity; Coach Auth ownership; immutable reference to the Coach-owned Customer context; immutable recipient email and normalized comparison value; unique token hash; status; immutable optional message.
- The Pending invitation must not require a pre-existing mapping or AthleteProfile FK. Acceptance resolves/reuses the profile and creates/binds the winning Customer mapping.
- `created_at`, `expires_at`, `responded_at`, `revoked_at`, `invalidated_at` timestamps.
- Status values: `pending`, `accepted`, `rejected`, `revoked`, `expired`, `invalidated`.
- At most one Pending invitation per Coach and owned Customer context. Pending invitations from different Coaches may coexist; same-normalized-email invitations form the competing group and are invalidated atomically on successful acceptance.
- Expiration is computed/enforced server-side; status transition to Expired may be materialized lazily or by a job, but expired invitations must never be accepted.

**`coach_athlete_relationships`**
- UUID primary key; Coach Auth FK; AthleteProfile FK; unique invitation FK.
- Status `active` or `revoked`; activation/revocation timestamps and revoking actor; optional `archived_at`.
- Partial unique index on `athlete_profile_id` where status = `active`.
- Revoked relationships are terminal. Archiving is metadata and does not change authorization.

**`athlete_coach_blocks`**
- UUID primary key; AthleteProfile FK; Coach Auth FK; `created_at`, nullable `removed_at`.
- Partial unique index for an active block per Athlete/Coach pair.
- A block prevents a new relationship from being established; it does not revoke an existing relationship. If an exact existing Coach/Customer mapping identifies the target AthleteProfile, block the invitation before creating or delivering it. If no mapping exists, do not resolve the recipient by email: a Pending invitation may be created, but verified acceptance must resolve the Auth-linked AthleteProfile and enforce the block before mapping/relationship writes. A blocked acceptance invalidates the same-email Pending group.
- From a verified Pending invitation, an invitee with an existing AthleteProfile linked to `auth.uid()` may block its Coach. The server derives the Athlete from `auth.uid()` and the Coach from the immutable invitation, then invalidates Pending invitations for that same Coach and normalized recipient email; invitations from other Coaches remain unchanged. A first-time invitee without an AthleteProfile cannot block without violating PD-UX-01 and may reject instead. Unblock behavior is not defined by the approved MVP baseline and is outside this bounded slice. Do not expose an unblock command or UI; any future unblock lifecycle requires a separate product decision. Block history remains server-only and invalidated invitations are not restored.

### 28.3 Publications and immutable snapshots

**`workout_publications`**
- UUID primary key; Coach Auth FK; AthleteProfile FK; relationship FK.
- `source_plan_id text not null` preserving legacy ID; `version_number integer not null`.
- Status `published`, `withdrawn`, or `superseded`; optional `valid_from`, `valid_until`; publication/withdrawal timestamps.
- Unique version within the agreed publication scope.
- New publication is created for each explicit publish action; prior snapshot rows are never overwritten.

**`publication_snapshots`**
- `publication_id uuid primary key references workout_publications(id)`
- `schema_version integer not null`, `snapshot_data jsonb not null`, `content_hash text not null`, `created_at timestamptz not null`.
- Snapshot must be complete and self-sufficient for historical rendering and execution; it must not resolve mutable prescription data at read time.

**`publication_media_references`**
- UUID primary key; publication FK; stable asset ID and immutable asset version; storage bucket/object path; creation timestamp.
- Never store a temporary signed URL as the durable media identity.
- Immutable object revision identity is resolved in Section 33.4. Retention, legal hold and deletion timing remain subject to D-05.

### 28.4 Execution aggregate

**`workout_executions`**
- UUID primary key; AthleteProfile FK; publication FK; relationship FK.
- `logical_session_key text not null`; status `in_progress`, `completed`, `abandoned`.
- `started_at`, nullable `completed_at`, `abandoned_at`, nullable `frozen_at`, `created_at`, `updated_at`.
- Monotonic `revision_number bigint not null default 1`.
- Partial unique index on `(athlete_profile_id, publication_id, logical_session_key)` where status = `in_progress`.
- `frozen_at` is an access/editability marker and does not replace the lifecycle status.

**`executed_exercises`**
- UUID primary key; execution FK; nullable source exercise key; exercise name/description snapshot; `is_extra boolean not null`; status; sort order; creation timestamp.
- Extra exercises have no source exercise reference. Prescribed exercises retain a stable reference into the publication snapshot.

**`executed_sets`**
- UUID primary key; executed exercise FK; sort order; nullable reps; nullable numeric load; nullable load unit; nullable actual RPE; nullable notes; timestamps.
- Server validation distinguishes a performed set from a non-performed set. Reps are required for performed sets. Do not encode unperformed sets as performed rows with zero values.
- Set semantics, units, partial performance and descriptive volume are resolved in Section 33.6.

**`execution_revisions`**
- UUID primary key; execution FK; author Auth FK; target type/ID; field path; original value JSONB; new value JSONB; optional reason; creation timestamp.
- Append-only business history. A logical void is represented by a compensating revision/event; original revision rows are not updated or deleted.
- A deterministic projection defines the effective current value. Projection rebuild and schema evolution must be specified before implementation.

### 28.5 Notifications, audit and infrastructure

**`in_app_notifications`**
- UUID primary key; recipient Auth FK; event type; resource type/ID; minimized payload; creation and read timestamps.
- Recipient-only access. Opening a notification rechecks authorization to the referenced resource.

**`business_audit_events`**
- UUID primary key; actor Auth FK where available; event type; resource type/ID; optional relationship/correlation IDs; timestamp; minimized metadata.
- Must not store invitation tokens, credentials, execution notes, or unnecessary personal data.
- Audit access is separately authorized and does not grant access to the underlying personal or execution resource.

**`command_idempotency`**
- UUID primary key; actor Auth FK; operation; idempotency key; canonical request hash; stored result; creation and expiry timestamps.
- Unique key on actor, operation and idempotency key. Retention policy remains a technical decision.

**`domain_outbox`**
- UUID primary key; event type; aggregate type/ID; minimized payload; creation/processing timestamps; attempt count and last error.
- Inserted in the same transaction as the domain mutation; processed asynchronously with consumer deduplication.

### 28.6 Database invariants and referential rules

- All new domain tables enable RLS; child policies must not be more permissive than parent-resource policies.
- Use restrictive FK delete behavior for historical records. Domain deletion is logical or handled by an explicit retention workflow; cascade deletion must not silently erase execution history or audit records.
- Add check constraints for lifecycle values, validity windows, positive version numbers, nonnegative ordering and the field-level numeric bounds defined in Section 33.6.
- Add indexes for every RLS join path and common access path (Coach, Athlete, relationship, publication, execution, status, timestamps); validate with query plans rather than indexing every column.
- Cross-row invariants (single Active Coach, one InProgress execution, invitation acceptance, revocation serialization) require both database constraints and transactional server operations.
- Never broaden existing `coach_entities` RLS to implement Athlete sharing.

## 28.2 PD-UX-05 — Customer mapping created only on verified acceptance

**Status:** Approved by the Project Owner — 2026-12-18.

- Sending a Pending invitation does not create a Customer→AthleteProfile mapping, provisional mapping or unbound mapping row.
- A Pending invitation is anchored to the immutable Coach-owned Customer context and recipient email; it does not require an AthleteProfile or mapping FK to exist.
- Only after successful token, expiry and verified-email checks does the acceptance transaction resolve/reuse the AthleteProfile for the authenticated Auth user and create the explicit mapping for the invitation's Coach-owned Customer context.
- Mapping creation, Auth-user/profile link (when a new profile is required), relationship activation, winning invitation acceptance, same-normalized-email competitor invalidation and audit/outbox intent must share one atomic transaction.
- If any step fails, no partial profile link, mapping, relationship or invitation terminal transition may remain.
- Option of creating an unbound/provisional mapping at invitation time is rejected.
- Mapping archive/reactivation, historical mapping reuse and active uniqueness semantics remain technical design decisions; this approval does not prescribe a physical schema or migration.

The Pending invitation must retain a stable reference to the Coach-owned Customer context and revalidate Customer existence, type, ownership and non-deleted state during acceptance. It must not use email to discover or claim an AthleteProfile.

## 28.1 PD-UX-04 — Competing invitation correlation by normalized recipient email

**Status:** Approved by the Project Owner — 2026-12-18.

- Until acceptance, Pending invitations with the same normalized recipient email are considered competing invitations, including invitations issued by different Coaches.
- Canonical comparison is case-insensitive `lower(trim(email))`. Provider-specific alias folding is not allowed: plus-tags, dots and other provider-specific transformations are not removed or inferred.
- The recipient email and its normalized comparison value are immutable after an invitation is issued.
- Acceptance requires an authenticated user whose current Auth email is verified and normalizes to the invitation's stored recipient value.
- A successful acceptance resolves or creates the AthleteProfile using the authenticated Auth user identity, then invalidates every other Pending invitation with the same normalized recipient email atomically.
- Email is only an invitation-correlation key. It is not a permanent Athlete identity and must never be used to search for, expose, claim or auto-merge an unlinked AthleteProfile.
- If the Auth email changes before acceptance, the old invitation no longer matches; the Coach must revoke it and issue a new invitation to the new address. After acceptance, Auth user ID and the linked AthleteProfile remain authoritative; subsequent email changes do not alter the established relationship or mapping.
- Invitations sent to different normalized email addresses are not assumed to belong to the same person and are not correlated before acceptance. The one-active-Coach-per-Athlete invariant remains the final backstop if a different-address invitation is later presented by the same Auth user.

**Technical validation boundary:** the exact Supabase Auth email canonicalization behavior must be verified against the pinned runtime. The product comparison rule is approved; this decision does not approve a physical schema, locking primitive or migration.

## 29. Decision register status and corrections to the technical baseline

The decision register in Section 20 remains authoritative, with dispositions consolidated in Section 33:
- D-01 — **Resolved:** an InProgress execution may continue after publication withdrawal/supersession while the relationship remains Active; revocation freezes it.
- D-02 — **Resolved:** extra exercises use the same Completed/Skipped and performed-set validation as prescribed exercises.
- D-03 — **Resolved:** first successful acceptance invalidates competing Pending invitations; PD-UX-04 defines the pre-acceptance competing group as the same normalized recipient email. An Active relationship blocks new invitation creation/acceptance.
- D-04 — **Technical direction approved:** immutable private media object revisions and exact snapshot references; retention/deletion remains subject to D-05. Publication media is currently deferred from MVP by the later product scope decision.
- D-05 — **External legal/privacy gate:** retention, deletion, backup propagation and legal basis require approval.
- D-06 — **Resolved:** performed-set schema, units, RPE and volume semantics are specified in Section 33.6.
- D-07 — **Operational gate:** numeric performance, availability, RPO and RTO targets require workload/infrastructure evidence.
- D-08 — **Technical direction approved:** PostgreSQL constraints/RLS/narrow transactional RPCs and server-side workers/Edge Functions for external side effects.
- D-09 — **Partially resolved:** vendor-neutral asynchronous email contract is defined; provider/account/domain/sender configuration remains open.
- D-10 — **Operational gate:** workload and capacity assumptions require estimation and pilot evidence.

The former paragraph stating that D-01 remained open is obsolete and superseded by Section 33.1. The proposed schema and contracts remain design artifacts, not deployed implementation. No migration, RPC, RLS policy, Edge Function, Flutter screen or automated test is implied to exist by this document.

## 30. Repository compatibility review — verified against current main

This review is based on current repository files and migrations, not on a local Flutter/Supabase test run. It identifies compatibility constraints for the proposed relational design.

### 30.1 Existing Customer and plan persistence

Verified implementation:
- Customer is a Coach-owned entity with a string ID and userId; its payload includes contact and operational fields such as name, email, phone, date of birth, height, weight, notes and goals.
- CustomerRepository reads/writes OfflineEntityType.customer through OfflineRepositorySupport.
- WorkoutPlanApiModel has string id, customerId, userId, name, nested planData, schedule/lifecycle fields and rowVersion.
- WorkoutPlanRepository persists plans as coach_entities JSON payloads, with customerId used as scope and payload field. Plan IDs are strings, including temporary local IDs.
- The authoritative remote owner is the coach_entities.user_id column; payload userId is not an adequate authorization source.
- OfflineRepositorySupport.saveLocalEntity performs remote upsert before updating Drift. It blocks remote writes while unauthenticated/offline and has no outbox replay implementation.

Design consequences:
1. Keep customer_id and source_plan_id as text in the relational mapping/publication boundary. Do not force UUID conversion of legacy IDs.
2. Do not create a relational FK to coach_entities: its PK is (user_id, type, id), but the legacy records are JSONB and the new Athlete domain must not become a generic shared view of that table.
3. At mapping creation and publication time, server-side code must verify the exact coach_entities row has the expected user_id, type, id, deleted = false, and for plans the payload customerId matches the mapped Customer.
4. The mapping is a stable association, not a live join that grants Athlete access to Customer or source plan payload.
5. Existing Coach CRUD and sync behavior remains unchanged; Athlete operations must not write new collaboration state into legacy planData.

### 30.2 Existing execution representation

Verified implementation:
- SessionExecution is stored inside WorkoutRoutine.sessionExecutions, which is serialized into the source plan's planData.
- The legacy execution model has a sessionKey, weekIndex, dayIndex, sessionDate, status planned/completed/skipped, optional completion timestamp and notes.
- ExecutedExercise stores string exercise ID/name, optional custom exercise ID, a boolean completed, and nested sets.
- ExecutedSet stores reps and load as strings and a completed boolean. There is no persisted actual RPE or load unit in this model.
- The routine structure is Phase → Week → Day → Exercise. Phase, Week, Day and Exercise have string IDs. Exercise prescriptions include free-form strings and optional set detail blocks; RPE/load notation is not reliably a normalized numeric value.
- The current session key is generated from positional indexes (weekIndex-dayIndex), not stable Week/Day IDs.

Design consequences:
1. The new execution model must not be a direct SQL serialization of the legacy execution model. Its lifecycle and ownership semantics differ.
2. Use a stable publication-scoped logical session key derived from immutable snapshot structure IDs (or store a generated session UUID in the snapshot). Do not use mutable positional indexes as the sole identity.
3. Preserve source Phase/Week/Day/Exercise IDs as snapshot provenance, but use snapshot-owned session/exercise keys for execution foreign references.
4. Snapshot all presentation and prescription fields needed to render without reading mutable catalog or source-plan rows: phase/week/day names and order, scheduled weekday, exercise ID/name/short name, custom exercise identity, set details, prescription scope, superset grouping, notes, maximal reference display context, mobility sections/items and any other athlete-visible fields in the routine codec.
5. A MaximalRef or custom-exercise reference in the source is provenance only. Snapshot the descriptive values needed for historical rendering; do not make an Athlete read dependent on a Coach-private measurement or custom-exercise row.
6. Do not migrate legacy completed/skipped status stubs to the new InProgress/Completed/Abandoned lifecycle by inference. Migration eligibility must be explicit and reportable.
7. Actual reps/load remain strings in legacy records. A new normalized numeric set schema must not parse ambiguous historical strings or invent units. Keep non-migratable legacy executions read-only under the approved compatibility policy.

### 30.3 Supabase and test baseline

Verified implementation:
- coach_entities has primary key (user_id, type, id), JSONB payload, soft-delete flag and owner-only RLS.
- Entity types include customer, workoutPlan, measurement, customExercise, customerNote and customerMaximal.
- The existing coach_entities_rls.sql is a commented manual test recipe, not an automated assertion suite.
- Supabase config currently declares billing and waitlist Edge Functions; no Coach–Athlete operation function is present in the inspected config.

Design consequences:
- New collaboration tables must be separately migrated and independently secured.
- The existing owner-only coach_entities policies remain unchanged.
- The new RLS suite must be executable in local Supabase CI and include direct SQL/PostgREST tests, not only manual comments or Flutter tests.
- No current test evidence proves the proposed schema, RLS or concurrency behavior.

## 31. Relational integrity refinements

The conceptual schema in Section 28 requires the following refinements before migration design.

### 31.1 Composite relationship integrity

Simple foreign keys from publications/executions to a relationship do not prove that the Coach and Athlete columns match the referenced relationship. Add composite unique keys and composite foreign keys so these identities cannot diverge:

- customer_athlete_mappings: unique key on (id, coach_user_id, athlete_profile_id).
- coach_athlete_relationships: persist customer_mapping_id; enforce FK (customer_mapping_id, coach_user_id, athlete_profile_id) to the mapping composite key.
- workout_publications: enforce FK (relationship_id, coach_user_id, athlete_profile_id) to the relationship composite key.
- workout_executions: enforce FK (relationship_id, publication_id, athlete_profile_id) to a matching publication/relationship composite key.
- Child execution rows reference their parent execution by FK and inherit authorization through it.

These constraints prevent internally inconsistent rows even when a privileged RPC has a programming defect.

### 31.2 Publication version lifecycle

The current plan source is mutable and can be published repeatedly. A new publication must:
- Allocate a version under a lock scoped to the publishing Coach, source plan ID and AthleteProfile.
- Supersede the prior current publication for that same scope, without changing its snapshot.
- Preserve old publication and execution history.
- Prevent a not-yet-started session from an older superseded publication from starting.
- Keep an already-started execution bound to its original publication snapshot. It may continue while the relationship remains Active after withdrawal/supersession; relationship revocation freezes it.

Add a self-reference such as superseded_by_publication_id or equivalent lifecycle metadata if needed for traceability. Enforce unique (coach_user_id, source_plan_id, athlete_profile_id, version_number). The exact treatment of a prior Withdrawn publication when a new version is published must be deterministic and tested.

### 31.3 Stable session identity

The existing key weekIndex-dayIndex is positional and can be remapped when the plan structure changes. The new publication snapshot must create a stable logical_session_key for every session, preferably based on snapshot-owned UUIDs and the immutable source Day ID as provenance. Execution uniqueness is then scoped to (athlete_profile_id, publication_id, logical_session_key).

A publication version naturally scopes execution identity. A new publication has new session keys or a distinct publication scope even when source Day IDs are reused.

### 31.4 Account and invitation integrity

- athlete_profiles.user_id remains nullable and has a partial unique index where non-null.
- Invitation acceptance must receive the raw single-use invitation token (or an equivalent unguessable secret), not only an invitation UUID. The database stores only a cryptographic hash; the RPC compares the supplied token hash in constant time where supported.
- The verified email must be read from trusted Auth server state, including verification status, not accepted from request JSON or solely from a potentially stale client field.
- The token and verified-email checks are both required: the token proves possession of the invitation; the verified email binds it to the intended identity.
- Pending invitation uniqueness is enforced per Coach + owned Customer context, not through a pre-existing Customer→Athlete mapping. Same-normalized-email invitations from different Coaches form the competing group.
- An expired Pending invitation is unusable even if a background job has not yet materialized its status as Expired. Create-invitation must expire stale Pending rows for the same Coach/Customer context before inserting a replacement; acceptance must persist Expired before returning the typed expiry result.
- Invitation rejection, cancellation, resend and block/unblock commands require explicit API contracts and tests. The current critical-command table is a baseline, not an exhaustive public API inventory.

### 31.5 Source ownership validation

Because Customer and workout plans are JSONB entities, relational constraints cannot verify their legacy ownership. The mapping and publication RPCs must query the exact legacy row using the authenticated Coach ID and verify:
- Customer: user_id = auth.uid(), type = customer, matching id, deleted = false.
- Plan: user_id = auth.uid(), type = workoutPlan, matching id, deleted = false, and payload->>'customerId' equals the mapping's customer_id.
- Mapping and relationship are Active and belong to that same Coach/Athlete pair.

This is an explicit backend validation boundary, not a foreign-key guarantee.

## 32. RLS policy design baseline

This section defines the intended policy shape, not executable SQL. Exact helper functions, grants and policies require migration-level review and automated tests.

### 32.1 General policy structure

- Enable RLS on every new domain table and revoke unnecessary privileges from anon.
- Grant authenticated only the SQL privileges required by the selected access pattern.
- Deny direct client writes to lifecycle-controlled tables; route state transitions through narrowly scoped RPCs.
- Prefer direct RLS-protected reads for simple resources only when the policy can express the full owner/recipient/relationship condition.
- For child tables, authorize through the parent aggregate and current relationship state; never rely only on a caller-supplied parent ID.
- Do not use a broad policy such as “authenticated users can read if any relationship exists”.
- RLS must protect both SELECT and writes. UPDATE policies require both USING and WITH CHECK.
- A revoked relationship must immediately remove Coach access even if a cached row or previously obtained identifier remains available.

### 32.2 Intended row access

| Table/domain | Coach | Athlete | Direct client write |
|---|---|---|---|
| athlete_profiles | No global profile read from Customer ownership | Own linked profile only | Athlete may update allowlisted personal fields; account link is RPC-only |
| customer_athlete_mappings | Own mapping | No access | Coach creates/archives through backend after legacy ownership validation |
| coach_athlete_invitations | Issuing Coach reads/manages own history | Linked Athlete reads own history; unlinked invitee gets minimal invitation data only through verified-email/token RPC | No direct insert or lifecycle update |
| coach_athlete_relationships | Participant reads own relationship; Active Coach can operate permitted resources | Participant reads/revokes own relationship | No direct state transition |
| athlete_coach_blocks | No read | Own blocks | RPC only |
| workout_publications and snapshots | Publishing Coach manages own publication; former Coach retains only own publication/admin history | Addressed Athlete reads permitted snapshots, including historical snapshot required by own execution | No direct lifecycle write |
| publication_media_references | Owner only subject to retention | Addressed Athlete only after current authorization check | No direct mutation after publication |
| workout_executions | Read only through specific Active relationship | Own execution; write only InProgress, unfrozen and Active | State transitions and writes via RPC |
| executed_exercises, executed_sets | Read only through parent execution and Active relationship | Own child rows through parent execution | RPC only |
| execution_revisions | Read only through parent execution and Active relationship | Own revisions; append through RPC | No update/delete; append-only |
| in_app_notifications | Recipient only | Recipient only | Recipient may update read marker only |
| business_audit_events | No blanket business-user read | No blanket read | Server-only append |
| command_idempotency, domain_outbox | No direct access | No direct access | Server-only |

### 32.3 Safe authorization helpers

If RLS policies require reusable cross-table checks, use narrowly scoped helper functions with:
- Explicit caller identity from auth.uid(); no caller-supplied user ID.
- Fixed, empty or otherwise safe search_path.
- Fully schema-qualified object references.
- Minimal return values (boolean or a narrowly scoped identifier), not raw private rows.
- Explicit EXECUTE grants only to required roles.
- No dynamic SQL built from caller input.
- Documented SECURITY DEFINER ownership and privilege review if SECURITY DEFINER is necessary to avoid recursive RLS checks.

Do not create a generic is_authorized(resource_type, resource_id) function that becomes an unreviewable universal bypass. Prefer domain-specific helpers such as “is active participant in this relationship” or “can read this execution”.

### 32.4 Invitation read boundary

An invitation addressed to an email that has not yet been linked to an AthleteProfile cannot be safely exposed through a normal profile-based RLS predicate. Do not grant table-wide access based on an email claim alone.

Use a narrow server-side lookup/acceptance RPC that:
1. Requires an authenticated caller.
2. Reads the current Auth user record server-side and confirms verified email.
3. Validates the invitation secret/hash and recipient email.
4. Returns only minimal invitation details or performs acceptance.
5. Does not expose token hashes, other invitees, or unrelated Coach data.

### 32.5 Minimum new RLS and integrity tests

In addition to AUTH-01..18:
- Two concurrent invitation acceptances for one AthleteProfile: at most one Active relationship.
- Token UUID without the secret cannot accept an invitation.
- Correct token with unverified or mismatched email is denied.
- Invitation query cannot enumerate invitations by email or UUID.
- Coach cannot create a mapping for another Coach's Customer JSONB row.
- Coach cannot publish a plan whose customerId does not match the selected mapping.
- Publication cannot reference a relationship with a different Coach or Athlete.
- Execution cannot reference a publication and relationship belonging to different actors.
- Athlete cannot access a sibling execution child row by guessing its ID.
- Former Coach loses SELECT access to execution, exercises, sets and revisions immediately after revocation.
- Former Coach retains only permitted own publication and relationship administrative metadata.
- A superseded publication cannot start a new session.
- A stable session key remains the same within one immutable snapshot even if display ordering differs.
- Direct INSERT/UPDATE/DELETE against lifecycle-controlled tables is denied to authenticated clients.
- SECURITY DEFINER helpers cannot be used to enumerate arbitrary users, profiles, invitations or executions.

No SQL policy or function should be considered accepted until these tests run against a local Supabase instance with multiple authenticated JWT identities.

## 33. Refinement decisions — recommended baseline

This section resolves the product/technical questions where a safe and coherent default can be selected from the already approved behavior. These decisions refine, and do not override, Sections 1–19 or the approved R-01–R-233 requirements. Where legal review, workload evidence or provider configuration is required, the recommendation is recorded without fabricating a final external decision.

### 33.1 D-01 — InProgress execution after publication withdrawal

**Decision:** an execution that was already InProgress when its publication is withdrawn may continue to be saved and completed, provided the Coach–Athlete relationship remains Active.

- Withdrawal blocks new execution starts immediately.
- An existing InProgress execution remains bound to its immutable publication snapshot.
- The Athlete may save, resume and complete that execution.
- A Completed or Abandoned execution remains unchanged.
- Relationship revocation still freezes InProgress executions and takes precedence over this rule.
- The withdrawn publication remains unavailable for starting any new execution.

Rationale: publication withdrawal prevents future use of a prescription without invalidating work already underway. This is intentionally different from relationship revocation, which terminates the authorization context itself.

### 33.2 D-02 — Completion validation for extra exercises

**Decision:** extra exercises follow the same completion classification rules as prescribed exercises.

- Every prescribed or extra exercise must be explicitly Completed or Skipped before the execution can be completed.
- An extra exercise marked Completed may contain zero or more performed sets; if a performed set exists, repetitions are required.
- A skipped exercise must not contain performed sets.
- Unperformed sets are not persisted as performed-set rows and must not be represented with zero repetitions or zero load.
- Extra exercise data belongs only to the execution and never changes the publication snapshot.

### 33.3 D-03 — Pending invitations when an Athlete has an Active relationship

**Decision:** an Athlete with an Active relationship cannot accept another invitation. Under PD-UX-04, Pending invitations with the same normalized recipient email are competing invitations; successful acceptance invalidates all other Pending invitations in that group atomically.

- While no relationship is Active, Pending invitations from different Coaches may coexist, including invitations to the same normalized recipient email.
- A successful acceptance resolves the accepting Auth user's AthleteProfile, binds only the winning invitation's owned Customer context, creates one Active relationship, and invalidates every other Pending invitation with the same normalized recipient email in the same transaction.
- A Pending invitation to a different email address is not assumed to belong to the same person. If later presented by an Auth user who already has an Active relationship, acceptance is rejected and cannot create a second relationship.
- A new relationship after revocation requires a newly created invitation and token.
- Invitation creation may reject an Active relationship only where the target identity is already known through an explicit existing mapping. It must not search for an AthleteProfile by recipient email; verified acceptance is the authoritative identity-resolution gate.
- A block remains an independent control. A blocked Coach cannot create an invitation when an exact existing mapping identifies the target AthleteProfile and cannot complete acceptance. For an unmapped recipient, a Pending invitation may be created because email-based AthleteProfile lookup is prohibited; acceptance checks the block after Auth-linked profile resolution and fails closed.

### 33.4 D-04 — Immutable media versioning and retention

**Decision:** use immutable object identity in private Supabase Storage; do not rely on overwritable object paths or temporary signed URLs.

- Each uploaded media revision receives a new, non-reused object key. The key should include a generated immutable asset/revision identifier; content hash is stored as integrity metadata.
- Publication snapshots reference the exact immutable asset revision and object key.
- Replacing media creates a new object revision; it never overwrites an object referenced by an existing publication.
- Storage buckets remain private. Access is granted only after resource authorization, using short-lived signed URLs or an equivalent authenticated delivery mechanism.
- Deletion of an object is prohibited while a retained publication references it.
- Retention, legal hold, deletion timing and orphan cleanup follow the approved data-retention policy; D-05 remains subject to privacy/legal review.
- A missing or inaccessible historical object must be surfaced as unavailable media, not silently substituted with the latest revision.

### 33.5 D-05 — Personal-data retention and deletion

**Recommendation, not a legal determination:** implement a purpose-specific retention and deletion workflow, but do not hard-code retention periods until privacy/legal review approves the applicable purposes, lawful bases, statutory obligations and data-subject request handling.

The technical baseline is:
- Support deletion/anonymization workflows by data category rather than cascading deletion across the entire relationship graph.
- Preserve referential integrity while a deletion request is being assessed or legally restricted.
- Remove or irreversibly anonymize personal data when the approved policy requires it; retain only the minimum records that have a documented retention basis.
- Separate operational audit metadata from personal execution content. Audit retention does not authorize access to deleted or restricted business data.
- Propagate deletion decisions to backups according to a documented backup-expiry/restore-reconciliation procedure.
- Record request state, scope, decision, execution evidence and exceptions without duplicating the personal data being deleted.

**Open external gate:** legal/privacy review must approve the retention schedule and deletion matrix before production launch. No number of days or years is inferred here.

### 33.6 D-06 — Execution set schema, partial performance and volume

**Decision:** normalize performed sets and do not persist placeholder rows for sets that were not performed.

- A performed set has a positive integer reps value.
- load_value is optional and non-negative. If supplied, load_unit is mandatory and must be one of the explicitly supported units (kg, lb); a unit without a load value is invalid.
- Actual RPE is optional and is represented as a numeric value from 0 through 10. RIR is not part of this baseline.
- Notes and performed timestamp are optional.
- A set row represents an actually performed set only. No zero/default values are synthesized for missing performance.
- Partial performance is represented by storing only performed sets and classifying the containing exercise as Completed or Skipped. The product does not require the athlete to account for every prescribed set individually.
- Completed means the athlete considers the exercise completed, not that every prescribed set/repetition/load target was achieved. Actual performance remains descriptive.
- Volume is derived only from rows with both reps and load. It is calculated as reps × load_value, grouped by unit. Missing load excludes that set from load-volume calculations; it is not treated as zero.
- Do not aggregate kg and lb values in one total unless a documented, deterministic conversion is applied. Preserve original values and units.
- Missing data is distinct from zero. Statistics must expose coverage/availability where relevant and must not infer unrecorded performance.

The database and API schema must enforce these rules consistently. Numeric precision and allowed RPE step increments must be documented in the API contract; use decimal precision sufficient for half-point RPE values.

### 33.7 D-07 — Numeric performance, availability, RPO and RTO

**Decision:** do not invent numeric SLO, availability, RPO or RTO targets before workload and hosting topology are measured. Establish the measurement and release-gate framework now.

- Instrument API/RPC latency, error rate, database saturation, queue age, notification delivery latency, storage failures and critical workflow success rates.
- Define SLI measurement windows and alert thresholds during deployment design.
- Establish baseline load tests using expected user, relationship, publication, execution and media volumes.
- Set availability objectives and p95/p99 latency targets from measured baseline and business impact.
- Set RPO/RTO only after backup frequency, point-in-time recovery availability, restore duration and operational ownership are verified.
- A production launch requires approved numeric targets, monitoring, alert routing, backup verification and a successful restore rehearsal.

**Open operational gate:** numeric targets and capacity thresholds remain pending workload assumptions and environment validation.

### 33.8 D-08 — Backend implementation boundaries

**Decision:** adopt the following hybrid allocation as the implementation baseline.

- PostgreSQL constraints and indexes enforce local invariants and concurrency backstops.
- Narrow PostgreSQL RPC functions own transactional domain operations: invitation acceptance/rejection/revocation, relationship activation/revocation, publication creation/withdrawal, execution start/save/complete/abandon/revision, and other multi-row state transitions.
- RLS is the permanent data-access boundary for authenticated reads and any explicitly permitted row-level operations.
- Supabase Edge Functions or an equivalent server-side worker handle external effects and asynchronous orchestration: email delivery, media processing and outbox dispatch.
- External network calls must not execute inside database transactions.
- Service-role credentials are server-only and must never be embedded in Flutter. Prefer caller-scoped RPC for user-initiated operations; use service-role access only for narrowly scoped worker duties.
- Flutter performs presentation, navigation, local validation and non-authoritative caching only.
- Triggers enforce immutability and defensive invariants; they do not replace RPC authorization or RLS.
- Every SECURITY DEFINER function requires a dedicated owner/privilege review, fixed safe search_path, fully qualified object references, explicit EXECUTE grants and negative authorization tests.

The exact function signatures and deployment packaging remain technical implementation details, but this responsibility split is the approved direction.

### 33.9 D-09 — Email provider and delivery configuration

**Decision:** keep the domain independent of a specific email vendor. Define a provider adapter and select/configure the concrete provider during environment provisioning.

- Email is sent only by a server-side worker consuming the transactional outbox.
- Provider credentials are stored in server-side secrets management and are never exposed to Flutter or database-readable client tables.
- Templates are version-controlled, localized, and receive only the minimum invitation data needed for delivery.
- Delivery is at-least-once; provider message IDs, attempt count, last error category and retry schedule are recorded without storing credentials or raw invitation tokens in logs.
- Retry transient failures with bounded exponential backoff and jitter; permanent recipient/configuration failures are terminal and visible to operational monitoring.
- Apply provider/account rate limits and abuse controls to invitation creation and resend.
- Invitation state and seven-day validity are independent of email delivery success. Resending a Pending invitation sends the same invitation/token and does not reset expiry.
- In-app invitation access remains available even if email delivery fails.

**Open procurement/configuration gate:** concrete provider, account, domain verification, sender identity and production rate limits must be selected before production email delivery is enabled. No provider is assumed to be configured in the repository.

### 33.10 D-10 — Expected volumes and infrastructure sizing

**Decision:** use a workload model and measured capacity rather than unsupported user-count assumptions.

The sizing model must separately estimate:
- Registered Coach and Athlete accounts, including dual-capability accounts.
- Active relationships and pending invitation creation/resend rates.
- Publications per relationship, snapshot size and media references.
- Executions per Athlete per week, sets/exercises per execution and revision growth.
- Notification/outbox event rate and retry backlog.
- Concurrent active users and peak write contention.
- Data retention horizon, storage growth, backup size and restore duration.

Before production, record low/base/high scenarios, run representative database and API load tests, inspect query plans for RLS paths, validate index and storage growth, and verify queue-drain capacity after an outage.

**Open operational gate:** numeric volume assumptions require product rollout estimates and observed pilot telemetry. Do not select infrastructure tiers or capacity limits from guesswork.

### 33.11 Decision status summary

| Decision | Status | Baseline |
|---|---|---|
| D-01 | Resolved | Existing InProgress execution continues after publication withdrawal; relationship revocation freezes it |
| D-02 | Resolved | Extra exercises use the same classification and performed-set validation |
| D-03 | Resolved | Acceptance invalidates competing Pending invitations; active relationship blocks new acceptance/invitation |
| D-04 | Resolved technically | Immutable private object revisions; retention governed by D-05 |
| D-05 | External approval required | Technical deletion workflow defined; legal retention schedule remains open |
| D-06 | Resolved | Normalized performed sets, optional load/RPE, explicit units, descriptive volume |
| D-07 | Operational gate | SLI/SLO framework defined; numeric targets await workload and infrastructure validation |
| D-08 | Resolved direction | RLS + transactional RPC + server-side Edge Functions/workers |
| D-09 | Partially resolved | Vendor-neutral adapter; concrete provider configuration remains open |
| D-10 | Operational gate | Workload model defined; numeric sizing awaits estimates and pilot telemetry |

No unresolved item above authorizes bypassing the security, privacy, compatibility or release gates elsewhere in this document.


## 34. Cross-document refinement review — consistency baseline

### 34.4 Regression test additions

The database test suite must additionally prove:

- A Pending invitation older than seven days is transitioned to Expired during a replacement-invitation transaction, allowing a new token without relying on a scheduled worker.
- Acceptance of an expired invitation persists the Expired state and does not link the AthleteProfile or create a relationship.
- Concurrent create-invitation calls for the same Coach/Customer context produce one Pending invitation. Concurrent invitation creation/acceptance for the same normalized recipient email serialize on that email coordination key; acceptance also serializes on Auth user/profile identity. The exact database lock primitive and final FK-driven order require CA-01/CA-02 validation.
- Acceptance of one invitation invalidates all other Pending invitations with the same normalized recipient email atomically. Concurrent same-email acceptance attempts produce at most one Active relationship and one AthleteProfile per Auth user. Different-address invitations are not presumed to share identity; the Active-relationship invariant blocks a second relationship if one is later presented.
- A worker crash after claiming an outbox row is recovered after lease expiry; the previous worker cannot acknowledge or reschedule the row with a stale lease token.
- Repeated outbox delivery creates one logical in-app notification per recipient/event and does not duplicate email intent rows.
- A Pending or Skipped execution exercise cannot contain performed sets; a Completed exercise may contain zero or more performed sets; all performed sets require positive repetitions.
- A revision cannot target an exercise or set belonging to a different execution, and non-allowlisted field paths are rejected.
- Publication supersession links only publications for the same relationship and AthleteProfile, and concurrent publish operations allocate unique ordered versions.


This section records the integrated review of the product baseline, relational schema draft and SQL security/RPC design. It supersedes stale statements in earlier sections where explicitly noted; it does not authorize implementation or production data changes.

### 34.1 Resolved consistency corrections

- Relationship and invitation states are separate. Relationship states are Active/Revoked; invitation states are Pending/Accepted/Rejected/Revoked/Expired/Invalidated.
- Pending invitations from different Coaches may coexist while no Active relationship exists. Under PD-UX-04, invitations with the same normalized recipient email are the competing group; the first successful acceptance invalidates every other Pending invitation in that group atomically. Different-address invitations are not assumed to belong to the same person.
- An expired Pending invitation must be transitioned to Expired before a replacement invitation for the same mapping is inserted. Expiry is evaluated server-side; a background expiry worker may update inbox presentation, but correctness must not depend on that worker running.
- Invitation creation/acceptance must serialize by normalized recipient-email coordination key; acceptance additionally serializes by Auth-user/profile key before mutating invitation, Customer, mapping and relationship rows. The exact PostgreSQL lock primitive and final FK-driven row order remain CA-03/CA-04 design work and must be validated on the pinned CA-01/CA-02 environment. The former AthleteProfile-first lock order is incompatible with invitation creation before profile resolution.
- Publication withdrawal and supersession block new execution starts but do not invalidate an existing InProgress execution while the relationship remains Active. Relationship revocation freezes it using `frozen_at`; Frozen is not an execution lifecycle status.
- The notification outbox requires an explicit lease/claim contract. A dispatcher claims work atomically, records a lease expiry and claim token/worker identity, and may acknowledge/retry only while it owns the current lease. Inbox insertion remains idempotent on `(recipient_user_id, event_id)`.

### 34.2 Remaining technical validation findings

The following are implementation blockers for the first executable migration set, not reasons to reopen approved product behavior:

1. **Schema validity:** execute the DDL against the pinned Supabase/PostgreSQL version and verify all self/composite foreign keys, generated columns, partial indexes and check constraints through catalog assertions.
2. **Child-row integrity:** enforce execution → exercise → set/revision ownership through narrowly scoped RPCs and parent-row locks. Add negative tests proving that a target exercise/set cannot be referenced across executions.
3. **Revision integrity:** validate `target_type`, `target_id` and allowlisted `field_path` against the actual parent aggregate; the current polymorphic target cannot be guaranteed by a simple FK.
4. **Lifecycle constraints:** validate exercise/set state combinations (Pending/Skipped exercises cannot contain performed sets; Completed exercises may contain zero or more sets) in the same transaction that saves/completes an execution.
5. **Invitation expiry:** ensure create-invitation expires stale Pending rows for the mapping before applying the one-Pending-per-mapping uniqueness rule; acceptance must atomically transition an expired invitation to Expired and return the typed expiry error.
6. **Outbox lease:** add lease ownership/expiry fields and a reclaimable atomic claim operation. A status-only Processing flag is insufficient to recover safely after worker crashes.
7. **RLS migration sequencing:** every table must have RLS enabled and anon/client grants revoked in the migration that creates it. Purpose-specific policies and RPC grants may be added later, but there must be no intermediate exposed table.
8. **Publication supersession:** verify the supersession target belongs to the same relationship and AthleteProfile, is a distinct publication, and is the new version created in the same transaction. Concurrent publish operations must serialize on a stable source-plan/recipient coordination key.
9. **Legacy mapping:** verify Customer owner/type/id at mapping creation and every source-plan publication. Do not infer identity or backfill execution values that cannot be reconstructed.
10. **Operational gates:** D-05 legal/privacy approval, D-07 numeric SLO/RPO/RTO, D-09 provider provisioning and D-10 capacity estimates remain external release gates.

### 34.3 Refinement exit criteria and phase boundary

**Product Discovery and requirements refinement is complete** when the three artifacts agree on approved product behavior, lifecycle state machines, business invariants, authorization expectations, critical command contracts, data ownership, exception handling and testable acceptance criteria. The cross-document review has reconciled the identified contradictions and recorded the remaining matters as implementation or external release gates rather than unresolved product behavior.

The following deliverables form the handoff baseline:

- This document: approved product scope, user-facing behavior, business rules, user stories, acceptance criteria, decision register and product constraints.
- `docs/sql/coach-athlete-schema-review.sql`: proposed relational entities, keys, constraints and indexes; review draft only.
- `docs/sql/coach-athlete-security-rpc-review.md`: authorization model, RLS/grant strategy, privileged command responsibilities, transaction/concurrency contracts, migration sequence and database test plan.

The refinement closure does **not** certify that the proposed SQL compiles or that security controls have passed execution tests. Those are implementation-validation gates and must be completed by the engineering workflow before production use.

### 34.4 Technical validation gates for implementation

The following work is carried forward to the implementation phase. It does not require further product discovery unless validation reveals a contradiction with an approved requirement:

- Replay the proposed schema as executable migrations on a clean local Supabase stack and upgrade a sanitized legacy-shaped database.
- Validate PostgreSQL constraints, composite/self foreign keys, generated columns, indexes and transaction behavior against the pinned platform version.
- Implement and test deny-by-default RLS, grants, SECURITY DEFINER ownership/search_path and RPC authorization.
- Run the pgTAP/RLS role matrix, including anonymous, two Coaches, two Athletes, a dual-capability account and worker identity.
- Run independent-session concurrency tests for invitation creation/expiry/acceptance, publication supersession, execution start and relationship revocation.
- Test Storage object versioning, access revocation, signed URL expiry, outbox leases, retries, deduplication and crash recovery.
- Obtain privacy/legal approval for retention, deletion, legal holds and backup propagation (D-05).
- Set numeric availability, latency, RPO and RTO objectives after workload validation (D-07).
- Provision the email provider, sender domain, secrets and rate limits (D-09).
- Confirm workload assumptions and infrastructure sizing using rollout estimates and pilot telemetry (D-10).

If a technical test fails, the implementation team must correct the design or raise a specific change request. It must not silently weaken an approved product rule to make a test pass.

### 34.5 Refinement closure

- Product requirements R-01–R-233 and decisions D-01–D-10 have been consolidated. D-01, D-02, D-03 and D-06 are resolved; D-04 and D-08 have an approved technical direction. D-05, D-07, D-09 and D-10 are explicit external/operational gates.
- No unresolved product behavior is being treated as implicitly approved. Any newly discovered ambiguity during implementation must be recorded as a change request with impact analysis.
- The next phase is technical implementation planning and local validation, not another round of broad product discovery.
- The DDL and security artifacts remain proposals until implemented and tested. No claim of successful SQL execution, RLS validation, concurrency testing or production readiness is made by this closure.

No Flutter implementation, executable migration, production migration, backfill or cutover is included in this refinement review.


### PD-UX-06 — Customer unavailable or no longer Coach-owned at acceptance

**Status:** Approved by the Project Owner on 2026-12-18.

If the Customer referenced by a Pending invitation has been deleted or is no longer owned by the inviting Coach when acceptance is attempted, acceptance must fail closed. The invitation must transition to `Invalidated` atomically. The failed attempt must create or link no AthleteProfile, create no Customer–Athlete mapping, activate no Coach–Athlete relationship, and leave no partial side effects. This rule applies even when the recipient's Auth email is verified and matches the immutable normalized invitation recipient.

The ownership/state check is performed as part of the authoritative acceptance transaction. No profile resolution/linking or mapping creation may occur before this check succeeds. This is a product lifecycle decision; physical schema, transaction implementation, lock ordering and runtime verification remain technical work.


### PD-UX-07 — Existing active relationship blocks acceptance and invalidates same-email pending invitations

**Status:** Approved by the Project Owner on 2026-12-18.

If verified invitation acceptance resolves to an Athlete identity that already has an Active Coach–Athlete relationship, acceptance must be rejected. The existing Active relationship remains unchanged. No new AthleteProfile is created or linked, no Customer–Athlete mapping is created, and no new relationship is activated. As part of the same atomic outcome, every other Pending invitation in the same normalized-recipient-email group, including the attempted invitation, transitions to `Invalidated`.

This rule applies only after the accepting Auth user has been authoritatively resolved to the Athlete identity; email matching alone must not be used to discover or claim an unlinked AthleteProfile. The competing-invitation group is determined using the approved `lower(trim(email))` comparison. The rejection and group invalidation must be concurrency-safe and leave no partial side effects. Physical schema, transaction/lock ordering and runtime proof remain technical work.
### PD-UX-08 — Block enforcement with invite-first identity privacy

**Status:** Approved by the Project Owner under the standing instruction to proceed with the recommended solution — 2026-12-18.

A block prevents a new Coach–Athlete relationship but does not revoke an existing relationship. Because the invite-first flow deliberately does not resolve an AthleteProfile by recipient email, the server applies block checks only when the target identity is authoritatively known:

1. **Invitation creation with an exact existing mapping:** when the Coach/Customer pair already has a mapping to an AthleteProfile, check the Athlete/Coach block before creating or delivering a new invitation. If blocked, reject with a generic unavailable outcome and disclose no block/profile information.
2. **Invitation creation without a mapping:** do not look up Auth users or AthleteProfiles by recipient email. A Pending invitation may be created and delivered because the target identity is not yet known.
3. **Block from a Pending invitation:** the verified invitee may invoke `block_coach(invitation_id, idempotency_key)` only if an AthleteProfile is already linked to `auth.uid()`. The server must not create an AthleteProfile as a side effect of blocking; PD-UX-01 permits profile creation only during successful verified acceptance. The server verifies the invitation's current normalized recipient email, derives the Coach from the immutable invitation, creates the block history row and invalidates Pending invitations for that same Coach and normalized recipient email with reason `coach_blocked`. Other Coaches' invitations are not invalidated. If no AthleteProfile exists, the block action is unavailable and the invitee may reject the invitation; no profile or block row is created.
4. **Verified acceptance:** after verifying Auth identity and resolving the AthleteProfile only by `auth.uid()`, check the block before mapping or relationship writes. If blocked, invalidate the attempted invitation and every Pending invitation in the same normalized-email group, using reason `coach_blocked`; create no mapping or relationship and preserve any existing relationship.
5. **Unblock:** the Athlete may invoke `unblock_coach(block_id, idempotency_key)` for their own block history; the server verifies ownership from `auth.uid()` and sets `removed_at`, preserving the historical row. Unblocking does not recreate or revive invalidated invitations.
6. A blocked Coach is never told that a block exists. The recipient receives only a generic unavailable result. Email, name and phone are never used as permanent identity or profile lookup keys.

This adopts Option A in `docs/coach-athlete-open-product-decision-recommendations.md` §9. It explicitly accepts that a blocked Athlete may still receive a Pending invitation when no explicit mapping identifies that Athlete. The block remains effective against establishing a new relationship. Options based on email-to-profile lookup or email-keyed blocks are rejected.

| BASE-110 | A block prevents a new Coach–Athlete relationship. Invitation creation checks the block only when an exact existing mapping identifies the Athlete; otherwise no email-based profile lookup is allowed and the Pending invitation may be created. Verified acceptance checks the block after Auth-linked profile resolution and, if blocked, invalidates the same-email Pending group without mapping/relationship writes. | PD-UX-08 | P2 block/mapping contract; P3 invitation create/accept; P4 Coach invitation and Athlete inbox; P5 CA-08/CA-06/CA-07 | ID-035–ID-039; SEC-002/003; INV-022/023 | CA-06/07/08 | Designed — not run |