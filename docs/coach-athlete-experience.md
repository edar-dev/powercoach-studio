# Coach–Athlete Experience

> **Status:** Product decisions approved; technical design partially open  
> **Repository:** `edar-dev/powercoach-studio`  
> **Last updated:** 2026-12-14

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

### 3.2 Relationship lifecycle

The relationship lifecycle includes:

- `Pending`: an invitation is awaiting acceptance.
- `Active`: the invitation was accepted and the relationship is active.
- `Revoked`: an active relationship was terminated.
- `Expired`: an invitation expired before acceptance.
- `Rejected`: an invitation was rejected.

Invitation state and relationship state are distinct concepts. The implementation may represent them in separate records; it must not conflate an expired or revoked invitation with a previously active relationship.

### 3.3 Approved relationship decisions

- At most one active relationship may exist per athlete.
- Conflicting pending invitations must be prevented.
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
- Prevent conflicting pending invitations.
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

## 16. Remaining design work

Product decisions recorded in this document are approved. The following implementation details are not yet fully specified and must not be silently assumed:

- Final SQL schema, constraints, indexes, and transaction/RPC boundaries.
- Exact RLS policy for every table and operation.
- Detailed exercise/set payload schema, including partially performed exercises.
- Exact logical-session key derivation.
- Abandonment behavior and whether an abandoned execution can be replaced.
- Media object versioning/retention implementation.
- Audit metadata access and retention policy.
- Data deletion and retention policy, including applicable privacy/legal review.
- Whether and how archived athletes can be restored.
- Quantitative non-functional targets.

## 17. Definition of Done

A feature is complete only when:

- Its approved requirements and acceptance criteria are implemented.
- Backend authorization and RLS policies are tested.
- Unauthorized cross-account access attempts are rejected.
- Concurrency and idempotency cases are tested.
- Legacy data and identifiers remain intact.
- Error and boundary cases are covered.
- Relevant functional and technical documentation is updated.

---

**Decision status:** the product decisions in Sections 2–10, including rollout and migration decisions R-60–R-65, reflect the decisions approved during Product Discovery. The remaining items in Section 16 are implementation/design work, not unresolved product approvals.
