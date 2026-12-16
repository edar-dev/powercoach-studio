# Coach–Athlete — P4 Flutter & UX Design

**Status:** UX specification draft  
**Scope:** User journeys, screen behavior and client integration boundaries. No Flutter implementation or visual assets are created by this document.

## 1. UX principles

- Coach and Athlete are capabilities, not mutually exclusive account types.
- A dual-capability account must always know which workspace/context it is using.
- The server is authoritative for permissions and lifecycle state. Client checks improve usability but never grant access.
- Preserve the existing Coach Customer and WorkoutPlan workflows.
- Do not expose private Coach Customer data to Athlete views.
- Show immutable publication versions and execution history clearly.
- Explain conflicts and revoked/expired states without leaking another user's data.
- Collaboration writes are online-only in v1; cached reads may be stale and must be refreshed before sensitive mutations.

## 2. Navigation and capability model

The application must support these capability combinations:
- Coach only;
- Athlete only;
- Coach and Athlete simultaneously.

The navigation design must not infer capability solely from a route or a client-side role flag. The authenticated session provides identity; the backend returns the capabilities/resources the actor is authorized to access.

For dual-capability accounts:
- Coach and Athlete workspaces have distinct entry points.
- The current context is visible in the app shell.
- Deep links resolve to the resource's authorized context after server validation.
- A Coach action must not accidentally execute as the same account's Athlete capability, or vice versa.
- Switching context must not mutate relationship state.

## 3. Coach journey inventory

### COACH-01 — Select or map a Customer
1. Coach opens an existing Customer record.
2. Coach starts explicit Athlete mapping.
3. System explains that mapping links a private Customer record to a distinct global Athlete identity.
4. Coach selects an existing AthleteProfile or starts the approved profile-creation flow, subject to identity matching rules.
5. System confirms the mapping and shows its current status.

Rules:
- No automatic mapping by email/name.
- Duplicate candidates may be suggested only as hints; consolidation/linking is explicit.
- Coach cannot map a Customer owned by another Coach or a soft-deleted Customer.
- Exact profile discovery/search UX must respect privacy and anti-enumeration rules; P4 must not invent a global directory.

### COACH-02 — Invite Athlete
1. Coach opens the mapped Customer/Athlete context.
2. Coach enters the recipient email and optional message.
3. System validates basic input locally, then server revalidates mapping, no-self, block and Active relationship.
4. Pending invitation is shown with expiry and delivery status.
5. Coach may revoke Pending invitation; revocation immediately invalidates its token.
6. Coach may resend the same Pending invitation without resetting expiry.

States:
- form ready;
- submitting;
- invitation pending;
- delivery delayed/failed but invitation remains pending;
- expired;
- revoked;
- accepted;
- rejected;
- invalidated by another Coach's successful invitation acceptance;
- active relationship already exists.

### COACH-03 — Manage relationship
Coach can view active/revoked status, publication history and permitted execution data while Active. Revocation is terminal and must communicate that the Athlete's InProgress sessions will be frozen and personal/execution access will be removed for the former Coach. Archiving a revoked relationship is an organizational view action only and does not change permissions.

### COACH-04 — Publish workout plan
1. Coach selects an eligible source WorkoutPlan and Active Athlete relationship.
2. System previews the exact publication snapshot.
3. Coach confirms publication and optional start/end dates.
4. System reports success with publication version.
5. Coach can view prior versions and withdraw the current publication.

The preview must identify that later source-plan edits do not alter the published version. Republish creates a new version. Publication snapshot completeness must be validated by backend; the client preview is not authoritative.

### COACH-05 — Review execution
Coach can inspect execution history only while relationship Active. Completed execution is read-only except the Athlete's append-only correction history. Coach cannot edit Athlete execution data. After relationship revocation, Coach loses access to personal/execution data.

## 4. Athlete journey inventory

### ATHLETE-01 — Invitation inbox
Athlete sees only invitations addressed to the verified email of the authenticated account. Each item shows Coach identity according to the approved minimum disclosure, recipient context, received date, expiry and available actions.

Actions:
- Accept;
- Reject;
- Open details.

States:
- empty inbox;
- pending;
- expired;
- revoked by Coach;
- invalidated because another invitation was accepted;
- rejected;
- email verification required;
- verified email mismatch;
- active relationship already exists.

The UI must refresh after an action and treat server state as authoritative.

### ATHLETE-02 — Publication list and detail
Athlete sees publications belonging to the active relationship and their own history. Each publication clearly distinguishes current Published, Superseded and Withdrawn versions. Previous versions are read-only. Date constraints explain why a publication cannot be started.

### ATHLETE-03 — Start/resume execution
- Start is available only for a currently startable publication and eligible logical session.
- Explicit start creates an execution; opening a session does not.
- If an InProgress execution already exists, primary action is Resume.
- A withdrawn/superseded publication cannot start a new execution.
- Existing InProgress execution may resume while relationship Active.
- Relationship revocation freezes the execution and makes it read-only.

### ATHLETE-04 — Record execution
The execution UI must distinguish prescription from actual performance. Only actually performed sets are stored. Reps are required and positive; load and RPE are optional; load requires kg/lb when supplied. Missing load must not display as zero. Extra exercises are marked as Athlete-added and do not alter the publication.

Exercise classification:
- Completed;
- Skipped.

Completion is allowed only when every exercise is Completed or Skipped. Partial performance is valid. Skipped exercises cannot contain performed sets; Completed exercises may have zero or more performed sets under the approved rule.

### ATHLETE-05 — Abandon and correct
Abandoning an InProgress execution is terminal; it cannot be resumed or completed. A new execution may be started where publication/relationship rules permit. Completed execution corrections are explicit, append-only and show original value, corrected value, author, timestamp and optional reason. No direct overwrite or delete is presented.

## 5. Screen inventory

| ID | Screen / surface | Capability | Key states |
|---|---|---|---|
| UX-01 | Workspace/capability switcher | Both | Coach, Athlete, dual capability |
| UX-02 | Coach Customer→Athlete mapping | Coach | unmapped, mapped, candidate ambiguity, forbidden |
| UX-03 | Invitation composer | Coach | ready, validation, submitting, conflict |
| UX-04 | Coach invitation list/detail | Coach | pending, expired, revoked, accepted, rejected, invalidated |
| UX-05 | Athlete invitation inbox/detail | Athlete | empty, pending, expired, invalidated, mismatch |
| UX-06 | Relationship detail/management | Both | active, revoked, archived view |
| UX-07 | Coach publication composer/preview | Coach | source unavailable, preview, publish, date validation, conflict |
| UX-08 | Athlete publication list/detail/history | Athlete | current, superseded, withdrawn, date-gated |
| UX-09 | Execution start/resume | Athlete | startable, in progress, not startable, frozen |
| UX-10 | Execution editor | Athlete | pending exercise, completed, skipped, validation, conflict |
| UX-11 | Execution summary/history | Both | in progress, completed, abandoned, frozen |
| UX-12 | Correction history | Athlete and Coach while Active | no corrections, revision timeline, access revoked |
| UX-13 | Notification inbox | Both | unread, read, stale resource, empty |

This inventory is a planning baseline. It does not authorize implementation of all screens if later scope review moves a capability out of MVP.

## 6. Global state matrix

| Condition | Coach UI | Athlete UI |
|---|---|---|
| Invitation Pending | Manage/revoke/resend same token | Accept/reject |
| Invitation Expired | Read-only status; new invite may be created after server expiry transition | Non-actionable |
| Invitation Revoked | Non-actionable | Non-actionable |
| Invitation Invalidated | Explain another invitation established relationship, without exposing competing Coach data | Non-actionable |
| Relationship Active | Manage, publish, review execution | View publications and execute |
| Relationship Revoked | No personal/execution access; archive view only | Relationship/history read-only; InProgress frozen |
| Publication Published | View/withdraw/republish | View; start only within dates |
| Publication Superseded | Historical read-only | Historical read-only; no new start |
| Publication Withdrawn | Historical read-only | Historical read-only; no new start |
| Execution InProgress | Read while relationship Active; no edit | Resume/edit while relationship Active |
| Execution Completed | Read and inspect corrections while relationship Active | Read; corrections append-only |
| Execution Abandoned | Read while relationship Active | Read-only; cannot resume |
| Execution Frozen | Former Coach denied after revocation | Read-only |

## 7. Validation and error presentation

- Client performs basic required-field and numeric format validation.
- Server remains authoritative for email verification, invitation expiry, relationship state, permissions, publication startability, execution lifecycle and concurrency.
- Validation errors should identify the affected field when safe.
- Authorization failures must not reveal whether an unrelated resource exists.
- Version conflicts should prompt refresh/reconciliation, not blind overwrite.
- Network failure must not imply a mutation succeeded. Client should query canonical server state before retrying with a new idempotency key.
- Rate-limit responses should provide bounded retry guidance without exposing anti-abuse thresholds.

## 8. Offline and cache behavior

- No offline write queue/outbox for collaboration operations in v1.
- Invitation, relationship, publication, execution and correction mutations require connectivity and current authentication.
- Cached read data may be shown with a stale indicator where appropriate.
- Before a sensitive mutation, refresh or rely on server-side conditional validation.
- Local cache must not extend authorization after relationship revocation.
- Signed media URLs are ephemeral and must not be treated as durable cache identifiers.

## 9. Accessibility, localization and responsive behavior

- All actions must be keyboard/screen-reader accessible and have semantic labels.
- Status must not rely on color alone.
- Numeric inputs must support locale-aware display while sending canonical numeric values and explicit units.
- Dates and times must be presented consistently with the app's locale and timezone policy; server timestamps remain canonical.
- Long names, messages and historical notes must remain readable on narrow screens.
- Destructive/terminal actions (revoke, abandon) require explicit confirmation and explain consequences.
- Italian and English copy should use stable domain terminology; localization keys are implementation deliverables, not hardcoded strings.

## 10. UX acceptance scenarios

- Dual-capability account can switch workspaces without role collision.
- Coach cannot see Athlete private data after relationship revocation.
- Athlete cannot accept invitation with unverified/mismatched email.
- Stale invitation states update after server response and refresh.
- Source-plan edits do not change existing publication detail.
- Athlete cannot start superseded/withdrawn/out-of-date publication.
- Existing InProgress execution resumes after withdrawal/supersession while relationship Active.
- Revocation makes InProgress execution read-only and cannot be bypassed by stale cache.
- Partial execution can complete when all exercises are classified Completed/Skipped.
- Skipped exercise cannot contain performed sets; missing load is not shown as zero.
- Abandoned execution cannot resume.
- Completed execution correction is shown as a revision, not an overwrite.
- Offline mutation clearly fails without claiming success.

## 11. P4 open questions

| ID | Topic | Status |
|---|---|---|
| UX-01 | Exact global AthleteProfile discovery/creation journey | Must follow privacy and identity policy; no public directory assumed |
| UX-02 | Minimum Coach identity fields shown to an invited Athlete | Needs privacy-minimal product definition if not already specified |
| UX-03 | Publication media selection/preview and unavailable-revision behavior | Define UI details consistent with approved private immutable media direction |
| UX-04 | Date/time display timezone policy | Must be consistent with existing app conventions and backend canonical timestamps |
| UX-05 | Final screen placement within current navigation | Requires repository routing review during detailed UX mapping |
| UX-06 | Analytics/telemetry events | No tracking scope assumed without product approval |

## 12. P4 exit checklist

- [ ] Map every user story to a journey and screen/state.
- [ ] Complete Coach, Athlete and dual-capability navigation.
- [ ] Complete happy-path and non-happy-path state matrices.
- [ ] Map backend error codes to UI outcomes.
- [ ] Specify offline/cache behavior and authorization refresh.
- [ ] Confirm accessibility/localization/responsive requirements.
- [ ] Trace UX acceptance scenarios to product requirements.
- [ ] Resolve or explicitly carry open UX decisions.

No Flutter widgets, routes, repositories, assets or application code are created in P4.
