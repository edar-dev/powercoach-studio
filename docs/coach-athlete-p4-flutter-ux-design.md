# Coach–Athlete — P4 Flutter & UX Design

**Status:** UX specification; design-complete for implementation planning  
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

### COACH-01 — Start an invitation from an owned Customer
1. Coach opens an existing Customer record that is owned by the authenticated Coach and is not soft-deleted.
2. Coach chooses the invite action for that Customer context.
3. Coach enters the recipient email and optional invitation message.
4. The system creates a Pending invitation without asking the Coach to select, search for, create or claim an AthleteProfile.
5. The invitation is accepted only by an authenticated account whose verified email matches the invitation recipient.
6. During successful acceptance, the backend resolves the AthleteProfile already linked to that Auth user or creates and links one atomically, then establishes the explicit Customer–Athlete mapping and relationship according to the final approved persistence contract.

Rules:
- No automatic identity mapping by email/name; the verified invitation email is an acceptance credential, not a profile-discovery or merge key.
- No global AthleteProfile directory, candidate hints, profile search, claim or Coach-driven profile creation.
- Coach cannot invite against a Customer owned by another Coach or a soft-deleted Customer.
- The exact pending-invitation-to-Customer persistence model and competing-invitation correlation are an open technical design blocker; do not infer them from the current SQL draft.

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
- Open details;
- Block Coach, only when an AthleteProfile is already linked to the authenticated Auth user. Blocking must not create an AthleteProfile; it invalidates Pending invitations for the same Coach and normalized recipient email. A first-time invitee without a profile may reject instead. No unblock action is included in MVP.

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
| UX-01 | Historical wording superseded by PD-UX-01 in §23 | Resolved: invite-first; no global discovery/claim; profile reuse/create only inside verified acceptance |
| UX-02 | Historical wording superseded by PD-UX-02 in §23 | Resolved: optional explicitly configured Coach display name only; generic fallback |
| UX-03 | Historical wording superseded by PD-UX-03 in §23 | Resolved: publication media excluded from MVP; no media controls or media states |
| DEC-UX-04 | Date/time display timezone policy | Resolved: UTC instants displayed in app/system timezone; date-only values are not UTC-converted |
| DEC-UX-05 | Final screen placement within current navigation | Resolved by §21 canonical shell/path recommendation for planning |
| UX-06 | Analytics/telemetry events | Resolved: no new product analytics events; privacy-minimized technical diagnostics only |

## 12. P4 exit checklist

- [x] Map every user story to a journey and screen/state.
- [x] Complete Coach, Athlete and dual-capability navigation.
- [x] Complete happy-path and non-happy-path state matrices.
- [x] Map backend error codes to UI outcomes.
- [x] Specify offline/cache behavior and authorization refresh.
- [x] Confirm accessibility/localization/responsive requirements.
- [x] Trace UX acceptance scenarios to product requirements.
- [x] Resolve adopted product UX decisions PD-UX-01–03 in §23; carry DEC-UX-04/05 as design decisions and explicitly defer media.

No Flutter widgets, routes, repositories, assets or application code are created in P4.


## 13. Additional MVP journeys and screens

The first screen inventory did not cover all approved MVP requirements. Extend it with the following journeys; this is scope completion, not a new feature proposal.

### ATHLETE-06 — Manage personal profile
Athlete reads/updates their own global profile. Email changes use Auth provider verification. Profile edits do not change Coach Customer records or historical publication snapshots. Coach sees only fields allowed by the active-relationship projection.

### COACH-06 / ATHLETE-07 — Goals and goal proposals
Coach creates and manages agreed goals while the relationship is Active. Athlete reads goals and submits proposals/changes. Coach accepts or rejects proposals; the decision and proposal history remain visible. Goal statuses and transitions follow R-131. Achieved is immutable.

### COACH-07 / ATHLETE-08 — Measurements
Coach records measurements for Active Athletes; Athlete reads their own and may record supported personal measurements. Every value shows type, unit, measured/recorded dates and author/provenance. Corrections are append-only; voided entries are visibly excluded from current statistics.

### ATHLETE-09 — Statistics and progress
Athlete views descriptive statistics, history and prescription-versus-execution comparison. Missing data remains visibly missing; units and comparison eligibility are explicit. No clinical interpretation, recommendation or cross-athlete comparison.

### COACH-08 — Authorized progress review
Coach sees descriptive progress and measurements only while relationship Active. Revocation removes both raw data and derived aggregates from Coach access. No cached dashboard may preserve access.

### ATHLETE-10 — Personal calendar
Athlete sees Coach-published schedule separately from their personal schedule. Personal schedule changes do not modify Coach publication and do not create executions. Overdue planned sessions are not auto-skipped.

### ATHLETE-11 — Export and deletion request
Athlete requests an export of own data and starts a deletion request workflow. UI displays workflow state and outcome. Export excludes Coach-private Customer records and other athletes' data. Deletion messaging must not promise a retention period before D-05 approval.

### COACH-09 / ATHLETE-12 — Search and dashboards
Coach search is limited to own Customers, plans, invitations and publications. Athlete search is limited to own programs, sessions and history. No cross-context or global Athlete directory search is assumed.

### Extended screen inventory

| ID | Screen / surface | Capability | Key states |
|---|---|---|---|
| UX-14 | Athlete profile | Athlete | loading, view, edit, validation, email verification |
| UX-15 | Goal list/detail/editor | Coach/Athlete | active, on hold, achieved, cancelled, proposal pending |
| UX-16 | Goal proposal review | Coach | pending, accepted, rejected, conflict |
| UX-17 | Measurement list/detail/editor | Coach/Athlete | empty, recorded, correction, voided, validation |
| UX-18 | Statistics/progress | Coach/Athlete | loading, empty, missing data, partial data, filtered |
| UX-19 | Calendar | Coach/Athlete | scheduled, overdue, unscheduled, personal event |
| UX-20 | Data export | Athlete | requested, processing, ready, failed, expired |
| UX-21 | Deletion request | Athlete | requested, under review, completed, rejected |
| UX-22 | Context-specific search/dashboard | Coach/Athlete | empty, results, denied, loading, error |

## 14. P4 global states and privacy requirements

- Profile: distinguish global AthleteProfile from Coach-private Customer data.
- Goals: distinguish agreed goal from Athlete proposal; proposal acceptance is a Coach action.
- Measurements: show author, units, measured date and correction/void history; never render missing as zero.
- Statistics: distinguish actual from prescribed values, exclude voided data and show incompleteness.
- Calendar: distinguish Coach-published schedule from Athlete personal schedule; planned does not imply execution.
- Export: only own data; show processing state and prevent cross-account download.
- Deletion: do not imply immediate deletion or a fixed retention period before legal policy approval.
- Search: context-scoped and authorization-safe; no global profile enumeration.
- Revocation: former Coach loses profile/measurement/goal/statistic access as specified; Athlete retains own history.
- Notifications: stale notifications remain non-authoritative; opening rechecks access.

## 15. P4 requirement coverage

At minimum, map journeys/screens to:
- R-76–R-82 profile ownership/export/deletion;
- R-83–R-90 statistics and progress;
- R-91–R-98 navigation, dashboards, search and accessibility;
- R-99–R-117 exercise catalog and prescription;
- R-118–R-127 calendar/scheduling;
- R-128–R-140 goals and measurements;
- R-151–R-162 errors/recovery;
- R-163–R-178 testing and release states;
- R-179–R-220 performance, operations, backup and integration;
- R-224–R-233 MVP acceptance and scope.

P4 is not complete until the full approved MVP is represented in the UX model, not only the invitation/publication/execution happy path.


## 16. Field-level UX acceptance contract

This section makes the existing screen inventory testable. It specifies user-visible data and behavior, not Flutter widget structure or physical database columns. Exact route names and placement remain subject to repository routing review (DEC-UX-05). A screen must not display a field merely because it exists in a backend response: the role/context projection and authorization contract determine visibility.

### 16.1 Shared screen contract

Every screen in UX-01–UX-24 must implement these states where applicable:
- **Loading:** indicate that canonical data is being retrieved; do not present an empty state before the initial request resolves.
- **Loaded/empty:** distinguish no records from unavailable, filtered-out, or not-yet-loaded data.
- **Validation:** associate safe field errors with the affected input; preserve valid user input.
- **Conflict/stale:** explain that server state changed, refresh canonical state, and never silently overwrite.
- **Denied/revoked:** remove protected content and actions after authorization failure; do not reveal whether an unrelated resource exists.
- **Offline/error:** distinguish read-cache availability from mutation failure; never imply an unconfirmed mutation succeeded.
- **Terminal/read-only:** show why an item cannot be changed and retain permitted history.

All mutations must be online and authenticated. A successful UI transition requires a successful canonical server response. On outcome-unknown network failure, reconcile by querying canonical state before offering a retry; do not generate a new idempotency key blindly.

### 16.2 Screen-to-contract matrix

| Screen | Data projection shown | User actions | Field validation / business rules | Required acceptance criteria | Verification IDs |
|---|---|---|---|---|---|
| UX-01 Workspace switcher | Available Coach/Athlete capabilities and current workspace context | Switch workspace; open authorized deep link | Capability list comes from server-authorized context; route alone never grants access | Given a dual-capability account, switching context changes the workspace without changing relationship state or leaking the other workspace's cached data | SEC-004, MIG-005 |
| UX-02 Customer–Athlete mapping | Current Coach-owned Customer summary, invitation/mapping status | Start invitation from owned Customer; view mapping state after acceptance | No profile discovery, candidate hints or Coach-supplied AthleteProfile ID; only own non-deleted Customer; backend binds the profile during verified acceptance | Customer remains without an AthleteProfile mapping until the acceptance transaction succeeds; another Coach's Customer and global directory enumeration are never exposed | ID-004–ID-007, ID-011–ID-015, SEC-002 |
| UX-03 Invitation composer | Mapped Athlete context, recipient email, optional message, submission state | Create invitation | Email syntax checked locally; server enforces verified recipient matching, no-self, block, Active relationship and duplicate Pending rules; expiry is server-derived | Invalid or unauthorized invitation is not submitted as successful; accepted create shows server expiry and Pending status | INV-001, INV-009–INV-012 |
| UX-04 Coach invitation list/detail | Invitation recipient context, state, created/expiry timestamps, delivery status | Revoke Pending; resend same Pending invitation | Resend does not reset expiry; terminal states are non-actionable; delivery failure does not imply invitation failure | Revocation immediately disables token; delayed email remains visibly distinct from invitation lifecycle state | INV-005, NOT-002 |
| UX-05 Athlete invitation inbox/detail | Only invitations addressed to authenticated verified email; privacy-minimal Coach identity; received/expiry dates | Accept; reject; inspect details | Accept requires verified exact case-insensitive email match; server handles expiry and competing acceptance | Unverified/mismatched account cannot accept; stale state is refreshed after action; competing Coach details are never disclosed | INV-002–INV-008 |
| UX-06 Relationship detail | Relationship status, permitted publication history, permitted execution summary, archive state | Revoke where allowed; archive revoked relationship | Revoked is terminal; archive is presentation-only; revocation removes former Coach access to personal/execution data | After revocation, Coach view contains no personal/execution projection; Athlete history remains read-only and InProgress is frozen | REL-001–REL-005, EXE-019–EXE-021 |
| UX-07 Publication composer/preview | Source plan identity/version, resolved prescription preview, optional start/end date | Preview; publish; withdraw; republish | Backend validates snapshot completeness; start/end are date-only if specified as calendar dates; start ≤ end; source edits do not mutate prior publication; media is not part of MVP | Preview and committed snapshot identify the same source revision; failed validation creates no partial publication; republish creates a new immutable version; no media control is rendered | PUB-001–PUB-010 |
| UX-08 Athlete publication list/detail/history | Publication version, Published/Superseded/Withdrawn status, schedule dates and prescription snapshot | Open detail/history; start eligible session | Superseded/Withdrawn versions are read-only for new starts; date gate is evaluated server-side; exact version remains visible; no media resolution | Source-plan edits do not alter displayed publication; date/status restrictions explain unavailable start without hiding historical data | PUB-002, PUB-007–PUB-010 |
| UX-09 Execution start/resume | Publication/version, logical session, execution status and last saved server version | Explicit Start; Resume existing InProgress | Opening detail never creates execution; only one InProgress per athlete/publication/logical session; no Paused status | No execution exists before explicit Start; repeated start resolves to canonical InProgress execution; frozen/abandoned cannot resume | EXE-001–EXE-005, EXE-015, EXE-020 |
| UX-10 Execution editor | Prescribed exercises and actual execution rows kept distinct; exercise status; performed sets; Athlete-added marker | Record sets; classify Completed/Skipped; add execution-only exercise; save; complete; abandon | Reps positive integer; load optional with explicit kg/lb; RPE optional 0–10 by 0.5; skipped has no performed sets; Completed may have zero or more; only performed sets represented | Missing load is displayed as missing, not zero; partial performance can complete only after every exercise is classified; invalid values are rejected before confirmation and revalidated by server | EXE-006–EXE-015 |
| UX-11 Execution summary/history | Execution status, publication version, session date, completion/abandonment/frozen status | Read permitted history | No edit action for Completed, Abandoned or Frozen; status is not inferred from missing timestamps | Summary identifies the exact publication version; terminal states cannot be edited or resumed | EXE-007, EXE-015, EXE-020–EXE-021 |
| UX-12 Correction history | Original value, corrected value, field/path, author, timestamp, optional reason | Athlete appends correction; Coach reads while relationship Active | No overwrite/delete; correction target must belong to execution; current effective value and revision history are distinguishable | Correction adds a revision and preserves original; Coach access disappears after revocation | EXE-016–EXE-018, EXE-021 |
| UX-13 Notification inbox | Event type, safe summary, created/read state, resource reference | Mark read; open resource | Notification is non-authoritative; resource access rechecked at open; no sensitive execution details in email | Stale notification cannot bypass revocation; duplicate delivery does not create duplicate visible event | NOT-001–NOT-005 |
| UX-14 Athlete profile | Allowlisted global AthleteProfile fields and own profile state | View/edit own profile | Auth email changes follow provider verification; Coach Customer fields are excluded; exact editable field catalogue follows P2 data dictionary | Editing profile does not mutate Customer or historical publication snapshot; Coach sees only approved relationship projection | ID-008–ID-010 |
| UX-15 Goal list/detail/editor | Agreed goal fields, status, author and timestamps; proposal state visually separate | Coach creates/updates permitted goal; Athlete reads agreed goal | Only Active relationship permits Coach mutation; statuses follow R-131; Achieved is immutable | Athlete proposal never mutates agreed goal; Achieved cannot be reopened/edited; revoked relationship blocks Coach mutation | GOAL-001, GOAL-004–GOAL-005 |
| UX-16 Goal proposal review | Proposed change, proposer, submitted time, decision/history | Coach accepts or rejects | Proposal is a separate object/state; only authorized Coach can decide while Active | Accept/reject records decision and preserves proposal history; stale decision conflict refreshes canonical goal/proposal | GOAL-002–GOAL-003 |
| UX-17 Measurement list/detail/editor | Measurement type, value, explicit unit, measured date, recorded date, author/provenance, correction/void state | Coach or Athlete records only permitted measurement; append correction; void | Required unit cannot be inferred; measured_at and recorded_at remain distinct; corrections append-only; voided entry excluded from current statistics | Each row exposes provenance and unit; correction preserves original; voided record is visibly excluded rather than deleted | MEAS-001–MEAS-005 |
| UX-18 Statistics/progress | Descriptive aggregates, time window, explicit units, source coverage, prescription-vs-execution distinction | Select supported time window/filter | Missing is not zero; volume grouped by kg/lb; voided data excluded; no e1RM, clinical inference, ranking or cross-athlete comparison | Empty, partial and unavailable data are distinct; changing filter updates the stated window; Coach data is unavailable after revocation | STAT-001–STAT-006 |
| UX-19 Calendar | Coach-published schedule and Athlete personal schedule in separate visual groups; date/status | View schedule; edit own personal schedule where allowed | Personal changes never mutate publication or create execution; overdue does not auto-skip; date-only values remain date-only across timezone changes | Calendar clearly labels schedule origin; DST/timezone display cannot shift a date-only session to another day; no execution is created by calendar interaction | CAL-001–CAL-004 |
| UX-20 Data export | Request status, created/ready/expiry timestamps where supplied, safe download state | Request export; download ready export | Export is own-data only; Coach-private Customer and other Athlete data excluded; URL/download authorization rechecked | Pending/processing/ready/failed/expired are distinct; download is unavailable until ready and after expiry; no cross-account export | EXP-001–EXP-002 |
| UX-21 Deletion request | Request status, review/outcome state, safe explanation | Start request; view status | Do not promise immediate deletion or fixed retention; legal holds/category handling follow D-05 | UI accurately reports workflow state and never represents Requested as Completed; final messaging follows approved retention policy | DEL-001–DEL-003 |
| UX-22 Context-specific search/dashboard | Coach: own Customers/plans/invitations/publications. Athlete: own programs/sessions/history | Search; open result | Search scope is workspace-bound and server-authorized; no global Athlete directory or cross-context result | Switching workspace changes search scope; direct result IDs are re-authorized; no unauthorized existence disclosure | ID-005, REL-005, SEC-002–SEC-004 |

### 16.3 Date, time, unit and numeric presentation rules

- **Date-only domain values:** publication start/end dates and calendar-day scheduling values must be displayed as calendar dates, not converted through UTC in a way that changes the day. A date-only value has no implied time or timezone.
- **Instants:** server-created/updated/completed/revision timestamps are canonical instants. Display them in the user's configured locale/timezone, while retaining the canonical instant for ordering and audit. The exact app timezone preference and fallback policy remain subject to DEC-UX-04 and R-141–R-150 review.
- **DST:** date-only scheduling must remain on the same calendar date across DST transitions. Zoned timestamps must display deterministically using the selected timezone; nonexistent/ambiguous local times require a defined backend policy before any timed scheduling feature is introduced.
- **Units:** execution load displays its explicit kg/lb unit. Do not silently convert stored values or combine volume across units. Measurement units follow the measurement type contract and are never inferred.
- **Numeric locale:** localized decimal/group separators are presentation only. Send canonical numeric values; preserve RPE increments of 0.5 and positive-integer reps. Invalid locale parsing must produce a field-level validation error.
- **Missing versus zero:** absent load, missing measurement, unavailable statistic and numeric zero are four distinct states. A zero is shown only when the underlying value is explicitly zero and valid.

### 16.4 Accessibility, localization and responsive acceptance

- Every input has a persistent semantic label; placeholders are not labels.
- Validation errors are programmatically associated with inputs and announced to assistive technology.
- Status and permission are conveyed by text/icon semantics, never color alone.
- Focus order follows the visual and task order; dialogs return focus to their invoking control.
- Revoke, abandon and other terminal actions require an explicit confirmation that states the consequence in plain language.
- Italian and English use the same domain distinctions for Customer, AthleteProfile, invitation, relationship, publication version, execution, correction, goal, proposal and measurement. Translation must not collapse distinct states into a generic “inactive”.
- Narrow layouts must preserve access to status, unit, author/provenance and primary actions; horizontal scrolling must not be the only way to discover a destructive or required action.
- Numeric controls must support locale-aware entry while validating canonical constraints.

### 16.5 Decisions deliberately not invented

| Decision | Current handling | Closure evidence |
|---|---|---|
| UX-01 AthleteProfile discovery/creation | No public directory; explicit mapping only; unresolved candidate discovery mechanism | Privacy/anti-enumeration UX and API contract |
| UX-02 Minimum Coach identity shown to invitee | Display only privacy-approved minimum; do not add fields by assumption | Approved disclosure field list |
| UX-03 Media selection/preview and unavailable revision | Private immutable revision direction is approved; interaction/fallback details open | Media field contract, limits and failure-state review |
| DEC-UX-04 Timezone preference/fallback | Resolved: use system/device timezone for display; UTC for instants; date-only values remain timezone-free; no persisted timezone selector in MVP | Existing LocalizationSettingsScreen confirms system-derived read-only timezone; R-125; DST tests |
| DEC-UX-05 Route names and placement | Resolved recommendation in §21: preserve Coach shell and add sibling Athlete shell with canonical route proposal | Repository routing inventory and ROUTE-001–010 |
| UX-06 Analytics/telemetry | Resolved recommendation: no new product analytics events in MVP; retain only privacy-minimized technical telemetry required by R-185–R-187 | NFR/privacy review and telemetry allowlist |

### 16.6 P4 acceptance exit criteria

P4 may close only when:
- UX-01–UX-24 each has an approved route/context placement based on repository evidence;
- each screen's role projection, fields, actions, validation and state transitions are reconciled with P2/P3 contracts;
- every MVP requirement in R-76–R-150 and R-151–R-162 that affects UX is mapped to at least one screen-level acceptance criterion;
- timezone and date-only behavior is reconciled with existing app conventions;
- localization/accessibility requirements are testable in the Flutter test plan;
- UX-01, UX-02 and UX-03 are either resolved by explicit privacy-safe contract or accepted as blockers for the affected identity/media slices; DEC-UX-04/05 and UX-06 are resolved as recorded;
- all referenced verification IDs remain **Not run** until execution evidence is produced.

P4 remains a design artifact. This section does not create routes, widgets, localization files, telemetry, application code or executable tests.


## 17. Repository routing review and placement proposal

**Repository evidence inspected:** `lib/core/routing/app_routes.dart`, `lib/core/routing/app_paths.dart`, `lib/core/routing/app_navigation.dart`, `lib/core/routing/go_router_config.dart`, and `test/core/routing/app_navigation_test.dart` on the preparation branch. This is static source inspection only; no Flutter tests were executed.

### 17.1 Existing navigation constraints

- The authenticated primary shell is a `StatefulShellRoute.indexedStack` with six existing Coach-oriented branches: Today (`/dashboard`), Customers (`/customers`), Workout Builder/Exercise Library, Workout Diary, Settings, and Tools.
- Customer detail is a top-level `/customers/:id` route with nested edit, workouts, notes and measurement history routes. Customer workout editor paths are customer-scoped.
- Coach calendar is nested at `/dashboard/calendar`; schedule detail is a root-navigator child under `/dashboard/schedule/detail`.
- Personal information is nested under `/settings/personal-info`; `/profile` is a compatibility redirect.
- `navigateTo` uses `context.go` for declarative navigation and URL synchronization; `navigatePush` is reserved for nested child flows that need a return value. The code comments explicitly discourage using push for sibling destinations.
- Existing route comments and tests treat legacy redirects as compatibility-only. New Coach–Athlete surfaces must not be hidden behind unrelated legacy paths such as `/gym`, `/workouts/stats` or `/plans/diff`.
- `buildAppRoutes()` currently has no capability-aware Coach/Athlete route groups or route-level authorization boundary. Route visibility alone cannot authorize resources; backend authorization remains mandatory.

### 17.2 Placement recommendation (logical route contract, not approved path strings)

| UX surface | Recommended placement relative to current router | Rationale / constraint |
|---|---|---|
| UX-01 Workspace switcher | Existing authenticated shell/header context control, available only when server returns both capabilities | Avoid adding a seventh primary branch solely for switching; preserve shell state while ensuring account/context cache isolation |
| UX-02 Customer–Athlete mapping | Customer detail child journey under the selected own Customer | Reuses the existing customer-scoped context; never accept an arbitrary Customer ID without server ownership validation |
| UX-03/04 Coach invitation composer and list/detail | Dedicated Coach-area routes; composer may be launched from mapped Customer detail and return to invitation detail | Invitation management is a first-class domain, not a Customer edit form; list/detail need stable deep links |
| UX-05 Athlete invitation inbox/detail | Dedicated Athlete-area routes, with an invitation deep link resolving to authenticated inbox/detail | Must support invite-first onboarding even when no active relationship exists; route must not expose invitation by ID without verified-recipient check |
| UX-06 Relationship detail/management | Coach relationship detail in Coach area; Athlete relationship detail in Athlete area | Same aggregate, distinct role projections and actions; avoid a shared screen with accidental field leakage |
| UX-07 Coach publication composer/preview | Coach publication route launched from the selected Customer relationship and source plan context | Preserve source-plan ownership context while publication is athlete-specific and versioned |
| UX-08 Athlete publication list/detail/history | Athlete program/publication area | Must remain accessible for own historical snapshots after relationship revocation where product rules permit |
| UX-09/10/11/12 Execution start/editor/summary/corrections | Athlete execution route family, with detail/editor under publication/session identity | Stable deep-link identity must include publication and logical session; no route should create an execution before explicit Start |
| UX-13 Notification inbox | Context-specific inbox entry in shell; detail deep-links to the target after authorization recheck | Notification itself is not authority; target access is revalidated |
| UX-14 Profile | Athlete profile under Athlete account/settings context; do not reuse Coach Customer personal-info screen as the same model | Existing `/settings/personal-info` is account/profile UI but the Coach Customer and AthleteProfile are separate aggregates; reuse only generic presentation patterns |
| UX-15/16 Goals and proposals | Relationship-scoped Coach and Athlete detail routes, with distinct role-specific projections | Goal is relationship-owned; proposal is a separate workflow and should not be embedded as a generic Customer note |
| UX-17 Measurements | Athlete measurement history/detail under Athlete area; Coach measurement review under active relationship detail | Existing `/customers/:id/measurements/history` is Coach Customer measurement history and must not be silently repurposed as Athlete measurements |
| UX-18 Statistics/progress | Athlete progress area and Coach active-relationship progress area | Do not revive legacy `/workouts/stats` redirect as the new feature destination; authorization and source semantics differ |
| UX-19 Calendar | Athlete calendar in Athlete area; Coach publication calendar may reuse conceptual patterns from `/dashboard/calendar` but remains a separate projection | Existing calendar is Coach schedule; do not merge personal Athlete schedule into it |
| UX-20/21 Export and deletion | Athlete account/privacy area with dedicated request/detail states | These are account-level privacy workflows, not Coach Customer actions |
| UX-22 Search/dashboard | Separate Coach and Athlete dashboard/search scopes | Preserve existing Coach dashboard and search semantics; never share a cross-context result list |

### 17.3 Route contract requirements before implementation

1. Add canonical path constants to `AppPaths` only after route names are approved; do not add them to the existing shell as placeholder paths.
2. Prefer dedicated top-level routes for the new capability areas, consistent with `.cursor/rules/15-dedicated-routes.mdc`, and use the root navigator for full-page details where appropriate.
3. Keep the existing six Coach shell branches and current Coach route behavior unchanged in the first design increment. Whether Athlete requires a separate shell or a capability-switched shell is a product/architecture decision that must be resolved before route implementation; current evidence does not justify silently changing the shell.
4. Deep-link handling must first establish authenticated identity and server-returned capability/context, then request the resource through an authorized backend contract. An inaccessible resource returns a controlled outcome without resource enumeration.
5. Route parameters carry resource identifiers only; never trust a `coachUserId`, `athleteProfileId`, role flag or ownership value from the URL as authority.
6. Use declarative `go` navigation for leaving a branch or moving between sibling destinations. Use `push` only for nested child interactions that need a return result; test browser URL synchronization and refresh behavior.
7. On account switch, logout, capability change or relationship revocation, clear/partition protected in-memory and local cached projections before rendering the next context.
8. Add route tests for authenticated/unauthenticated entry, Coach-only/Athlete-only/dual-capability contexts, invitation-first onboarding, stale deep links, revoked relationships, unknown IDs, refresh and browser back behavior.

### 17.4 Route decisions still open

- No additional route decision remains open after the recommendation in §21. Implementation must preserve the existing Coach routes and apply the capability/authorization guard contract there.
- PD-UX-01, PD-UX-02 and PD-UX-03 are adopted product decisions in §23; media is deferred from MVP. They are not open gates.

**DEC-UX-05 status:** resolved by the recommended canonical path/shell baseline in §21. The earlier exact-path-open bullets are superseded by §21. No route, widget, path constant or application code was changed.


## 19. P2–P3–P4 reconciliation amendments

### 19.1 Additional screen contracts
| Screen | Context / projection | Actions | Validation and privacy | Acceptance criteria | Verification |
|---|---|---|---|---|---|
| UX-23 Coach professional profile | Coach-only own CoachProfile using approved professional field allowlist | View/edit own profile | Account linkage/internal IDs never editable; no field disclosed to Athlete by default; separate from Customer and AthleteProfile | Coach can edit only own allowlisted fields; another Coach denied; Athlete projection contains no CoachProfile fields absent explicit approval | Profile owner/read/write and projection tests; SEC-002 |
| UX-24 Preferences and language | Shared theme/language plus context-specific navigation and supported display preferences | Change supported preferences; remember workspace context | Every preference declares synced/local and account/context scope; units affect display only; no notification preferences; never authorization | Theme shared; navigation context-specific; language falls back to system; historical units unchanged; local-only settings do not sync across devices | Preference scope/sync, localization and workspace-isolation tests |

### 19.2 Existing screen corrections
- **UX-14 Athlete profile:** remains AthleteProfile only; never combine with CoachProfile or Coach Customer data. Email remains Auth-managed.
- **UX-17 Measurements:** expose R-134 categories only after type/unit/precision catalogue is defined. Preserve manual/import provenance; no external fitness-provider integration is implied. Athlete self-recording is limited to the supported R-135 subset.
- **UX-18 Statistics:** include measurement trends by type/unit/time, preserve missing dates, compare only compatible types/units or explicit valid conversions; descriptive differences only. Export includes revisions and provenance.
- **UX-19 Calendar:** label Coach-published and private Athlete personal schedule separately. Do not assume personal schedule deletion or timed-entry support from R-123. Coach calendar remains own-publications only; appointment booking/reminders remain excluded.
- **UX-24 Preferences:** no granular notification controls; mandatory in-app notifications and invitation email remain enabled (R-149).

### 19.3 Corrected decision identifiers
Prior §16.3/§16.5 text used `UX-04`/`UX-05` as decision identifiers, colliding with existing screen IDs (Coach invitation list and Athlete invitation inbox). Rename those references `DEC-UX-04` (timezone preference/fallback) and `DEC-UX-05` (route names/placement). Reserve `DEC-UX-01`–`DEC-UX-06` for decision rows; screen IDs remain UX-01–UX-24.

### 19.4 P4 acceptance exit criteria amendments
P4 coverage includes UX-01–UX-24. Closure additionally requires separate CoachProfile/AthleteProfile projections; a complete preference scope/sync matrix with no notification preferences; measurement type/unit/precision and comparison rules; export of measurement revisions; personal schedule actions limited to R-123; UX-01–03 gates resolved or accepted as slice blockers; and decision references using `DEC-UX-*` only. Route/shell recommendation is resolved in §21.

## 20. Core journey edge-state reconciliation

The UX-01–UX-24 inventory remains the screen baseline. These edge states and interaction rules are mandatory additions.

| Screen | Additional visible states | Interaction rule | Must not imply |
|---|---|---|---|
| UX-02 mapping | Archived mapping, reactivation conflict, Customer no longer owned/deleted | Reactivate same mapping only after server uniqueness check | Archive revokes relationship or deletes history |
| UX-03/04 invitations | Delivery queued/delivered/retryable failure/permanent failure; expired-but-not-materialized | Resend same Pending invitation/token without resetting seven-day expiry | Email failure means invitation transaction failed |
| UX-05 inbox | Expiry race, accepted elsewhere, competing invitation invalidated | Refresh canonical state after accept/reject conflict | Other Coach identity/details disclosed |
| UX-06 relationship | Revocation in progress, frozen execution count, archived administrative view | Confirm terminal revocation; stale cache revalidates | Archive changes authorization |
| UX-07 publication | Preview errors by path, unsupported codec version, unresolved exercise/media, concurrent republish conflict | Preview is non-persisting; publish revalidates server-side | Successful local decode guarantees publishable snapshot |
| UX-08 history | Current/superseded/withdrawn/before-start/after-end; execution bound to older version | Distinguish validity dates from planned session dates | Republish mutates old publication or execution |
| UX-09/10 execution | Outcome unknown, version conflict, frozen, expired Auth, no network | Confirmed only after server response; reconcile unknown outcome before retry; no offline write | Local optimistic data is saved or automatically abandoned |
| UX-11/12 history | Corrected effective value, original value, voided record, former Coach denied | Display provenance without unauthorized fields | Revision is a second performance or overwrite |
| UX-13 notifications | Delivery state distinct from business event; stale target; no longer authorized | Mark read independently; opening target reauthorizes | Notification grants resource access |
| UX-17/18 measurements/statistics | Unsupported unit/type, missing value/date, voided record, stale projection | Explain completeness; compare compatible types/units/exercises only | Missing means zero or clinical interpretation |
| UX-19 calendar | Overdue, unscheduled session, obsolete publication, personal entry separate | Calendar status is projection; explicit Start creates execution | Overdue creates Skipped/Abandoned execution |
| UX-20 export/deletion | Export processing/failed/expired, deletion under review/rejected/completed | Reauthorize download; show workflow status without fixed retention promise | Auth deletion alone completes data deletion |
| UX-23/24 profile/preferences | Field unavailable by role, synced/local preference state, Auth email verification | Do not show fields beyond allowlist; local preference not falsely represented as synced | Preference grants capability or profile edit changes Customer/snapshot |

### 20.1 Cross-screen transition and stale-state acceptance

1. Every mutation surface implements Idle → Submitting → Confirmed / Failed / OutcomeUnknown from R-153. Confirmed is server response only.
2. On OutcomeUnknown, query canonical state and reuse the same idempotency key where retry is valid. Do not mint a new key blindly.
3. Version conflict shows authoritative current state and requires explicit user reconciliation; no silent merge.
4. Authentication expiry, missing capability, missing relationship and resource denial are distinct. A missing relationship does not sign the user out.
5. After account/workspace switch, cached data from previous identity/context is isolated or invalidated before display.
6. Revocation invalidates former Coach access to every personal/execution projection, including dashboards, search, notification targets, export and media URL issuance.

### 20.2 P4 closure rule

Each surface must link to exact R-IDs, field allowlist, command/query, lifecycle state, typed error, test IDs, accessibility/localization behavior and route decision. Logical route placement, canonical path proposal and Athlete shell topology are documented in §21. Route implementation remains unauthorized; no route strings have been added to application code.

## 21. Recommended canonical route and shell baseline

This section resolves DEC-UX-05 as a technical recommendation for implementation planning. It preserves all existing Coach paths and does not change application code.

### 21.1 Shell topology

**Recommendation:** retain the current six-branch Coach StatefulShellRoute and add a separate Athlete StatefulShellRoute as a sibling authenticated area. Do not combine Coach and Athlete destinations in one shell: their navigation scopes, resource projections and cache lifecycles differ. A dual-capability account switches between the two areas through UX-01; switching changes workspace, not identity or relationship state.

Athlete primary navigation is five logical destinations: Home, Programs, Calendar, Progress, Account. Notifications are an inbox entry in the context header/account area, not a sixth primary branch. Invite-first onboarding is a standalone authenticated route available even before an active relationship or Athlete publication exists.

### 21.2 Canonical path proposal

| Surface | Canonical path proposal | Notes |
|---|---|---|
| Coach invitation inbox | /coach/invitations | New dedicated route; existing six Coach branches unchanged |
| Coach invitation detail | /coach/invitations/:invitationId | Server reauthorizes Coach ownership |
| Customer mapping | /customers/:id/athlete-mapping | Child of existing Customer detail; current Customer ownership rechecked |
| Coach relationship detail | /coach/relationships/:relationshipId | Coach projection; archive/revoke actions only as permitted |
| Coach publication composer | /coach/relationships/:relationshipId/publications/new | Source plan and active relationship validated server-side |
| Coach publication detail | /coach/publications/:publicationId | Coach-owned snapshot projection |
| Coach execution review | /coach/relationships/:relationshipId/executions/:executionId | Active relationship required; no edit controls |
| Athlete invite-first inbox | /athlete/invitations | Authenticated and verified-recipient inbox; does not require active relationship |
| Athlete home | /athlete | Athlete shell landing; onboarding/empty state allowed |
| Athlete relationship detail | /athlete/relationships/:relationshipId | Own relationship projection |
| Athlete publication list | /athlete/programs | Own assigned publications only |
| Athlete publication detail | /athlete/programs/:publicationId | Immutable version detail/history |
| Athlete session start/editor | /athlete/programs/:publicationId/sessions/:sessionKey | Opening route does not create execution; explicit Start command does |
| Athlete execution detail | /athlete/executions/:executionId | Own execution; server reauthorization |
| Athlete correction history | /athlete/executions/:executionId/revisions | Read-only append-only history |
| Athlete calendar | /athlete/calendar | Published schedule and private entries separately labeled |
| Athlete progress | /athlete/progress | Derived statistics; no clinical interpretation |
| Athlete goals | /athlete/goals | Own goals and proposals |
| Athlete measurements | /athlete/measurements | Own measurements and revisions |
| Athlete profile | /athlete/profile | AthleteProfile, never Customer or CoachProfile |
| Athlete preferences | /athlete/settings/preferences | Account/context preferences; no notification controls |
| Athlete export | /athlete/privacy/exports | Own export jobs/downloads |
| Athlete deletion | /athlete/privacy/deletion | Own deletion request/status |
| Context notification inbox | /notifications | Projection scoped to active workspace and recipient |

These are canonical proposed path strings, not existing routes. Route names and path constants are to be added only during separately authorized implementation. Existing /dashboard, /customers, /workouts, /settings and legacy redirects remain unchanged.

### 21.3 Route guard contract

1. Coach shell requires authenticated Coach capability returned by server; Athlete shell requires authenticated Athlete capability. Capability is not inferred from route prefix or profile existence.
2. /athlete/invitations requires authentication and server-side verified-email inbox eligibility, but not an active relationship or publication.
3. A dual-capability account may open either shell; last valid workspace may be remembered as a preference but never authorizes access.
4. Every detail/deep link loads a server-authorized projection. Route parameters are selectors only; no role/owner claim is trusted from URL state.
5. Revocation, logout, account switch and capability changes clear/partition protected caches before the next projection renders.
6. Unknown and unauthorized resources return controlled indistinguishable outcomes where enumeration is possible.
7. Use declarative navigation for sibling destinations; push only for nested flows requiring a return result. Browser refresh/back behavior is covered by route tests.

### 21.4 Route verification obligations

| Test ID | Scenario | Expected result |
|---|---|---|
| ROUTE-001 | Coach-only account opens Athlete shell path | Controlled unavailable/forbidden outcome; no Athlete data |
| ROUTE-002 | Athlete-only account opens Coach invitation route | Denied without Coach resource disclosure |
| ROUTE-003 | Dual-capability account switches workspace | Same Auth identity; isolated navigation/cache; relationship state unchanged |
| ROUTE-004 | Authenticated user with no active relationship opens invitation inbox | Inbox/onboarding route available; no publication access implied |
| ROUTE-005 | Invitation deep link opened by unverified/mismatched account | No invitation details or action; safe verification/mismatch state |
| ROUTE-006 | Revoked Coach opens stale execution deep link | Denied after server reauthorization, including browser refresh |
| ROUTE-007 | Athlete opens session route without explicit Start | No execution is created |
| ROUTE-008 | Account switch while protected detail is cached | Prior account projection cleared/isolated before rendering |
| ROUTE-009 | Unknown ID and unauthorized ID requested | Same safe not-found/denied presentation; no enumeration |
| ROUTE-010 | Browser refresh/back on nested route | URL and authorized screen state remain consistent |

DEC-UX-05 is considered design-resolved by recommendation. Reopening requires an explicit architecture change request; implementation remains unauthorized.

## 22. Existing settings compatibility and UX scope

P2 §9 inventories current settings. UX-24 must not reproduce every legacy setting in the Athlete area:
- Language/locale is the only currently evidenced account-level preference candidate; system fallback remains required. Do not promise cross-device sync until verified.
- Theme may be shared if the existing theme controller is the source of truth; do not introduce a second theme preference store.
- Do not expose notification opt-out controls. Mandatory Coach–Athlete notifications remain enabled even if a legacy global notificationsEnabled setting is false.
- Do not expose calendar reminder toggles or lead-time controls in Athlete settings; automatic reminders are excluded by R-127.
- Builder, Coach tools, pinned/recent exercises and maximal-weight rounding remain Coach-context settings.
- CoachProfile field editor must not automatically expose displayName, phone, bio, avatarUrl or website to Athletes. Those are current local profile fields and require field-level approval before remote persistence or disclosure. Auth email remains Auth-managed; subscriptionPlan is excluded.



## 23. Adopted PD-UX-01–PD-UX-03 decisions (2026-12-17)

This section supersedes earlier statements that PD-UX-01–PD-UX-03 remain unresolved product gates.

### 23.1 PD-UX-01 — Invite-first AthleteProfile onboarding
- No public AthleteProfile directory, profile search, email-based discovery or name-based matching is exposed.
- Coach starts from an existing owned Customer record and sends an invitation to the recipient email.
- Invitee authenticates and verifies the invited email before acceptance.
- Acceptance reuses only an AthleteProfile already linked to the authenticated account; otherwise the backend creates one new AthleteProfile atomically.
- An unlinked historical profile is never shown as a candidate and cannot be claimed in MVP. Duplicate resolution is a separate, audited support workflow outside MVP.
- UI states: invitation received, authentication required, email verification required, ready to accept, accepted, expired/revoked/invalidated, account mismatch, active relationship conflict, generic unavailable/error. Do not show profile-existence hints.

### 23.2 PD-UX-02 — Minimum Coach identity disclosure
- Invitation UI/email shows optional Coach display name only when explicitly configured for this purpose.
- If absent, use generic Coach wording. Never show Auth email, phone, bio, avatar, website, subscription, Customer name or Customer notes.
- Email content contains no workout, measurement or other Athlete personal data.
- Invitation link is not authority; authenticated app rechecks verified email, token and state.

### 23.3 PD-UX-03 — Publication media deferred
- No media picker, upload, preview, replacement, media error state or media resolver is included in MVP screens.
- Publication composition and Athlete publication detail must work without media.
- Do not show disabled/placeholder media controls in MVP.
- Future media capability requires a separate product scope decision, accessibility specification, file constraints and Platform/Security capacity review.

### 23.4 Route and acceptance implications
- Invitation-first onboarding remains available to authenticated accounts without an active relationship.
- Profile creation is a server-side acceptance side effect; Flutter never creates or selects a global AthleteProfile directly.
- All profile/relationship state is loaded from authorized server projections. Route IDs never authorize access.
- Add/retain negative UX tests for mismatched account, duplicate acceptance, concurrent acceptance and non-disclosure of unlinked profile existence.


**Identifier clarification:** `PD-UX-01`–`PD-UX-03` identify product decision gates. They are distinct from the P4 screen inventory IDs `UX-01`–`UX-24`.

## 24. Final acceptance reconciliation and MVP screen contract (2026-12-18)

This section is the current P4 acceptance baseline and supersedes historical open-question wording in §§11–12 and any media-dependent acceptance text elsewhere in this document.

### 24.1 Adopted product decisions
- PD-UX-01, PD-UX-02 and PD-UX-03 are adopted product decisions in §23. They are not open product questions.
- DEC-UX-04: timestamps are instants displayed in the user's configured/system timezone; date-only values are rendered as calendar dates without UTC conversion. Where no user timezone preference exists, use the app/system timezone fallback. No timed personal-schedule semantics are added by this rule.
- DEC-UX-05: canonical shell and route recommendation in §21 is the planning baseline; existing Coach routes remain unchanged.
- UX-06 analytics: no new product analytics event is introduced. Privacy-minimized technical diagnostics remain subject to NFR/logging policy.

### 24.2 Screen-level acceptance coverage
The following is the authoritative acceptance summary for UX-01–UX-24. Detailed field and state behavior remains in §§16, 19–22.

| Screen | Required acceptance outcome | Verification |
|---|---|---|
| UX-01 Workspace switcher | Server-authorized capabilities determine available workspaces; switching clears/partitions prior context data and never changes identity or relationship state | SEC-004, ROUTE-003, ROUTE-008 |
| UX-02 Customer–Athlete mapping | Only owned active Customer records can be explicitly mapped; no email/name inference; one active mapping per Coach/Athlete; archive/reactivation preserves history and is serialized | ID-004–ID-007, SEC-002 |
| UX-03 Invitation composer | Coach selects an owned Customer; no AthleteProfile/mapping is required before invitation; recipient and optional message are validated; server determines expiry and enforces no-self, exact-mapped-target block/active-relationship and duplicate rules | INV-001, INV-009–INV-012, ID-035 |
| UX-04 Coach invitation list/detail | Pending invitation can be revoked or resent using same token/expiry; terminal invitations are read-only; delivery state is distinct from invitation state | INV-005, NOT-002 |
| UX-05 Athlete invitation inbox/detail | Only verified matching recipient can inspect/accept; reject/accept is single-use; an existing Auth-linked AthleteProfile may block the Coach from a Pending invitation without profile creation; block invalidates same-Coach/same-email Pending invitations; no profile/block-existence disclosure; no unblock UI in MVP | ID-011–ID-015, ID-035–ID-039, INV-002–INV-008 |
| UX-06 Relationship detail | Revocation is terminal and freezes InProgress execution; archive is presentation-only; former Coach loses all Athlete personal/derived access | REL-001–REL-005, EXE-019–EXE-021 |
| UX-07 Publication composer/preview | Preview is non-persisting; backend validates a complete snapshot; publish creates immutable version; republish creates a new version; no media UI or dependency | PUB-001–PUB-010 |
| UX-08 Athlete publication list/detail/history | Athlete sees only assigned snapshots and permitted history; source edits never rewrite snapshots; withdrawn/superseded versions cannot start new sessions | PUB-002, PUB-007–PUB-010 |
| UX-09 Execution start/resume | Opening a route never creates execution; explicit Start creates at most one InProgress execution per publication/session; resume returns canonical server state | EXE-001–EXE-005 |
| UX-10 Execution editor | Performed facts are distinct from prescription; validation enforces reps/load/unit/RPE and Completed/Skipped rules; uncertain writes reconcile before retry | EXE-006–EXE-015 |
| UX-11 Execution summary/history | Completed, Abandoned and Frozen are distinguishable; terminal/frozen executions are read-only and remain bound to exact publication version | EXE-007, EXE-015, EXE-020–EXE-021 |
| UX-12 Correction history | Athlete corrections append revisions; original/effective values and provenance remain visible; voided facts are excluded from current statistics | EXE-016–EXE-018, EXE-026/027 |
| UX-13 Notification inbox | Recipient-only inbox; read state does not mutate business event; opening target reauthorizes; stale notifications do not grant access | NOT-001–NOT-008 |
| UX-14 Athlete profile | Athlete edits only approved own AthleteProfile fields; Auth email remains provider-managed; Customer and CoachProfile are separate | ID-008–ID-010, PROF-001/002 |
| UX-15 Goal list/detail/editor | Coach mutates only while relationship Active; goal state transitions and Achieved immutability are enforced; proposal remains separate | GOAL-001, GOAL-004–GOAL-007 |
| UX-16 Goal proposal review | Athlete proposal does not mutate agreed goal; Coach decision is single-winner and acceptance applies approved change atomically | GOAL-002/003 |
| UX-17 Measurement list/detail/editor | Every value has supported type/unit/provenance; measured and recorded timestamps differ; correction is append-only; void is auditable; cross-author correction/void is blocked | MEAS-001–MEAS-012 |
| UX-18 Statistics/progress | Metrics are descriptive, unit-compatible, time-window explicit and derived from effective non-voided data; missing is not zero; no clinical inference or cross-athlete comparison | STAT-001–STAT-010 |
| UX-19 Calendar | Published and personal schedules are visually distinct; date-only semantics survive timezone/DST; no automatic execution/skip; unsupported timed/delete actions are absent | CAL-001–CAL-008, CAL-009/010 |
| UX-20 Data export | Export is own-data only, excludes Customer/other-Athlete data, exposes explicit job states and reauthorizes download | EXP-001–EXP-003/006 |
| UX-21 Deletion request | Request state is accurately represented; Requested is not Completed; no fixed retention promise before D-05 approval | DEL-001–DEL-005 |
| UX-22 Context-specific search/dashboard | Search is workspace-scoped and server-authorized; no global Athlete directory; direct IDs are reauthorized | ID-005, REL-005, SEC-002–SEC-004 |
| UX-23 Coach professional profile | Coach can read/update only the approved own-field allowlist; no candidate local field is automatically migrated or disclosed to Athlete; Auth email and subscription are excluded | CPRO-001–005, SEC-002 |
| UX-24 Preferences and language | Every preference has explicit account/context and local/synced classification; locale fallback is deterministic; units affect display only; no notification preferences or authorization effects | PREF-001–012, SEC-004 |

### 24.3 Remaining implementation inputs (not product blockers)
- Final CoachProfile and AthleteProfile field allowlists must be taken only from the approved product field catalogue; candidate local fields are not implicitly approved.
- Measurement type/unit/precision catalogue is constrained to R-134 and supported custom types. Until its values are enumerated and reviewed, unsupported type/unit combinations must be rejected rather than inferred.
- Preferences are limited to the bounded R-145–R-150 matrix; no remote sync is claimed for a local-only preference.
- Personal schedule remains limited to fields/actions explicitly supported by R-123. Delete, timed entries and free-text notes are not exposed without an approved requirement.
- Accessibility, localization, responsive layout and typed error copy are mandatory acceptance dimensions; exact localized copy is an implementation artifact and must not alter behavior.

### 24.4 P4 exit assessment
P4 product UX decisions are reconciled and UX-01–UX-24 have explicit acceptance outcomes and verification references. P4 is **design-complete for implementation planning**, not implemented or runtime-verified. Route implementation, UI tests and accessibility validation remain future engineering work.
