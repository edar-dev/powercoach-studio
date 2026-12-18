# Coach–Athlete — Verification Catalogue & Cursor Handover

**Status:** Preparation artifact; test cases are specified, not executed  
**Authority:** `coach-athlete-experience.md` R-01–R-233 and D-01–D-10  
**Related:** P2 database/security, P3 backend/integration, P4 Flutter/UX, P5 handover  
**Scope:** Future implementation guidance only. Do not execute code or migrations under this preparation task.

## 1. Test case conventions

- Test IDs are stable references for future implementation.
- Each case must run against synthetic isolated data.
- DB/RLS cases require separate authenticated identities and direct API/database attempts.
- Concurrency cases require independent DB sessions/transactions.
- A specified test is not a passed test. Execution status remains **Not run** until CI/runtime evidence exists.

## 2. Identity, profile and mapping

| Test ID | Scenario | Expected result | Requirement |
|---|---|---|---|
| ID-001 | AthleteProfile exists before Auth registration | Profile may have null user_id; no account is inferred | Identity baseline |
| ID-002 | Link verified Auth account to existing profile through accepted invite | Exactly one profile linked; no duplicate profile created | Invitation/identity |
| ID-003 | Same Auth user attempts link to second AthleteProfile | Rejected by uniqueness/invariant | Identity |
| ID-004 | Email matches but Coach mapping not explicitly created | No implicit Customer/Profile mapping | R-76–R-78 |
| ID-005 | Coach maps Customer owned by another Coach | Rejected without disclosing Customer details | RLS/ownership |
| ID-006 | Coach maps soft-deleted/non-Customer entity | Rejected | Mapping |
| ID-007 | Same Coach maps two Customer records to same AthleteProfile | Enforce one active mapping; explicit resolution required | Mapping cardinality |
| ID-008 | Athlete edits own profile | Only allowlisted Athlete fields change | R-76–R-78 |
| ID-009 | Coach attempts to edit Athlete global profile | Denied | R-77/R-78 |
| ID-010 | Athlete changes Auth email | Auth provider verification flow required; profile link not silently reassigned | R-78 |

## 3. Invitations and relationships

| Test ID | Scenario | Expected result | Requirement |
|---|---|---|---|
| INV-001 | Coach invites a syntactically valid recipient email from an owned Customer | Pending invitation created with immutable recipient and normalized comparison value; expiry exactly seven days from server creation; no AthleteProfile lookup required | PD-UX-01 / invitation rules |
| INV-002 | Accept using unverified Auth email | Rejected; invitation remains Pending until valid terminal transition/expiry | Email verification |
| INV-003 | Accept using different verified email | Rejected; no profile link or relationship created | Email matching |
| INV-004 | Accept after expiry | Rejected; invitation becomes Expired server-side | Expiry |
| INV-005 | Coach revokes Pending invitation | Token immediately unusable; state Revoked retained | Revocation |
| INV-006 | Athlete rejects Pending invitation | State Rejected; no relationship created | Rejection |
| INV-007 | Two Coaches invite the same normalized recipient email | Both Pending invitations may coexist before acceptance and belong to the same competing group; no AthleteProfile lookup occurs | D-03 / PD-UX-04 |
| INV-008 | One of multiple same-normalized-email invitations is accepted | Winner becomes Accepted; every other Pending invitation with that normalized email becomes Invalidated in the same transaction | D-03 / PD-UX-04 |
| INV-009 | Coach attempts second Pending invite for same Coach/Customer context | Rejected or returns canonical Pending invitation per idempotency contract | Invitation uniqueness |
| INV-010 | Invite while Athlete has Active relationship | Rejected; stale Pending invitations invalidated as specified | D-03 |
| INV-011 | Self-invitation | Rejected | Self-relation |
| INV-012 | Athlete blocks Coach then Coach invites | Rejected | Block |
| INV-013 | Block created while relationship Active | Existing relationship remains Active; block affects future invitations only | Block semantics |
| INV-014 | Recipient values differ only by case or surrounding whitespace | Canonical values compare equal under case-insensitive `lower(trim(email))` | PD-UX-04 / DB-23 |
| INV-015 | Recipient values differ by plus-tag or provider-specific dot alias | Values are not folded; they remain distinct invitation-correlation keys | PD-UX-04 |
| INV-016 | Attempt to change recipient email after invitation issue | Update is rejected; recipient and normalized comparison value remain immutable | Invitation integrity |
| INV-017 | Auth user changes verified email before accepting an older invitation | Old invitation fails recipient match; no profile link, mapping or relationship is created; Coach must revoke/reissue | PD-UX-04 |
| INV-018 | Auth user changes email after successful acceptance | Existing Auth-user/profile link and Customer mapping remain unchanged | PD-UX-04 / identity invariants |
| INV-019 | Same account has a Pending invitation to a different email address | Different-address invitation is not invalidated by same-email grouping; later acceptance cannot create a second Active Coach relationship | PD-UX-04 / one-active-Coach invariant |
| INV-020 | Invitation creation races with acceptance for the same normalized email | Operations serialize; no same-email Pending invitation survives incorrectly after the winning acceptance commits | PD-UX-04 / concurrency |
| INV-021 | Two same-email invitations are accepted concurrently in independent sessions | Exactly one relationship/profile link wins; all same-email Pending competitors are Invalidated; no partial state remains | PD-UX-04 / concurrency |

| REL-001 | Either party revokes Active relationship | One terminal Revoked relationship; actor/time recorded | Relationship lifecycle |
| REL-002 | Attempt to reactivate Revoked relationship using old invite | Rejected | Terminal revocation |
| REL-003 | New invite after revocation | New invitation and new relationship generation required | Relationship lifecycle |
| REL-004 | Coach archives revoked relationship | Presentation archive only; no permission/data mutation | Archive semantics |
| REL-005 | Former Coach reads Athlete execution/profile/measurement/statistics after revocation | Denied, including direct IDs, URLs, cache, exports and aggregates | R-77/R-87/R-97 |

## 4. Publication, snapshot and media

| Test ID | Scenario | Expected result | Requirement |
|---|---|---|---|
| PUB-001 | Publish valid source plan to one Athlete | One complete immutable snapshot/version created | R-107–R-117 |
| PUB-002 | Source plan changes after publication | Existing snapshot unchanged | Snapshot immutability |
| PUB-003 | Custom exercise changes after publication | Snapshot retains historical display fields | R-101–R-104 |
| PUB-004 | Snapshot mapper encounters unsupported/future codec shape | Publication rejected with actionable validation; no lossy defaults | Codec compatibility |
| PUB-005 | Snapshot omits required prescription field/order/identity | Publication rejected atomically | R-117 |
| PUB-006 | Concurrent republish of same relationship/source plan | Serialized monotonic versions; exactly one current Published version | Concurrency |
| PUB-007 | Prior version has InProgress execution during republish | Existing execution remains bound to old snapshot; may continue while Active | Version binding |
| PUB-008 | New start against Superseded/Withdrawn publication | Rejected | Publication lifecycle |
| PUB-009 | Start before starts_on or after ends_on | Rejected; existing InProgress may continue after end date | R-124 |
| PUB-010 | Coach withdraws publication with InProgress execution | New starts blocked; existing execution may continue while relationship Active | D-01 |
| MED-001 | Upload publication media revision | Private object, non-reused object key, immutable revision metadata | R-104/R-183/R-213 |
| MED-002 | Replace source media after publication | Existing publication resolves exact prior revision | Media versioning |
| MED-003 | Unrelated user requests signed URL | Denied | Media authorization |
| MED-004 | Former Coach requests signed URL after revocation | Denied | Revocation |
| MED-005 | Signed URL expires | Access fails; fresh authorization required for new URL | Signed URL lifecycle |
| MED-006 | Media deleted/anonymized under approved request | Object inaccessible/deleted according to legal policy; restore cannot resurrect access | R-80/R-81/R-199 |

## 5. Execution and revisions

| Test ID | Scenario | Expected result | Requirement |
|---|---|---|---|
| EXE-001 | Athlete opens session without selecting Start | No execution row created | Explicit start |
| EXE-002 | Athlete starts eligible session | InProgress execution bound to exact publication version/session key | Execution lifecycle |
| EXE-003 | Concurrent start from two clients | One InProgress execution; other receives/resumes canonical execution | R-68 |
| EXE-004 | Save and reopen InProgress | Server-confirmed data restored; no duplicate child rows | R-67/R-158 |
| EXE-005 | App closes while InProgress | Execution remains InProgress; no automatic abandon | R-67/R-158 |
| EXE-006 | Complete with Pending exercise | Rejected | Completion validation |
| EXE-007 | Complete with every exercise Completed/Skipped | Completed timestamp and immutable content committed atomically | Completion |
| EXE-008 | Skipped exercise has performed sets | Rejected | D-02 |
| EXE-009 | Completed exercise has zero sets | Allowed where explicitly classified Completed | D-02 |
| EXE-010 | Set has reps <= 0 | Rejected | D-06 |
| EXE-011 | Load supplied without kg/lb | Rejected | D-06 |
| EXE-012 | Load omitted | Remains missing, not zero | D-06 |
| EXE-013 | RPE outside 0..10 or not half-step | Rejected | D-06 |
| EXE-014 | Athlete adds extra exercise | Execution-only row; source plan/catalog/publication unchanged | R-105 |
| EXE-015 | Athlete abandons InProgress | Abandoned terminal; cannot resume or complete | Execution lifecycle |
| EXE-016 | Athlete corrects Completed execution | Append-only revision with old/new/author/time/reason | R-83–R-86 |
| EXE-017 | Revision targets row from another execution | Rejected | Revision integrity |
| EXE-018 | Direct UPDATE/DELETE of completed execution/revision | Denied | Immutability |
| EXE-019 | Revocation races with save/complete | Lock ordering yields one serial outcome; after revoke commit execution frozen and writes denied | D-01/R-68 |
| EXE-020 | Frozen execution read by Athlete | Read-only historical view | Revocation |
| EXE-021 | Former Coach reads execution/revisions after revocation | Denied | R-77 |

## 6. Goals, measurements and statistics

| Test ID | Scenario | Expected result | Requirement |
|---|---|---|---|
| GOAL-001 | Coach creates goal while Active | Goal attached to correct relationship with author/time | R-128–R-132 |
| GOAL-002 | Athlete proposes goal change | Proposal recorded separately; agreed goal unchanged | R-132 |
| GOAL-003 | Coach accepts/rejects proposal | Decision recorded; proposal history retained | R-132 |
| GOAL-004 | Goal transitions to Achieved | Explicit action; Achieved immutable | R-131 |
| GOAL-005 | Attempt to edit goal after revocation | Former Coach denied; Athlete retains allowed history | R-129 |
| MEAS-001 | Record measurement | Type/value/unit/measured_at/recorded_at/author/provenance persisted | R-133–R-140 |
| MEAS-002 | Measurement omits unit where required | Rejected; no inferred unit | R-134 |
| MEAS-003 | Correct measurement | Append-only old/new revision; original remains auditable | R-136 |
| MEAS-004 | Void measurement | Logical void; excluded from current statistics | R-136 |
| MEAS-005 | Former Coach queries measurement after revocation | Denied, including derived aggregates | R-139 |
| STAT-001 | Compute volume with reps and load | Reps × load, grouped by explicit unit | R-84/R-85 |
| STAT-002 | Set has missing load | No load-volume contribution; not zero | R-85 |
| STAT-003 | Statistics apply correction revision | Effective current value used; revision not counted as new performance | R-86 |
| STAT-004 | Statistics include voided set/measurement | Voided record excluded | R-85/R-86 |
| STAT-005 | Compare different units or exercise variants | No comparison unless explicit compatible unit/exercise semantics | R-85/R-90 |
| STAT-006 | Statistics service unavailable | Execution writes remain available | R-182/R-191 |

## 7. Calendar, notifications, export and deletion

| Test ID | Scenario | Expected result | Requirement |
|---|---|---|---|
| CAL-001 | Coach changes schedule after publication | Existing publication schedule unchanged; new publication required | R-119–R-121 |
| CAL-002 | Planned date passes without execution | Overdue indication only; no automatic skip/abandon | R-122 |
| CAL-003 | Athlete changes personal schedule | Coach schedule/publication unchanged; no execution created | R-123 |
| CAL-004 | Date-only value crosses timezone/DST boundary | Date remains stable; zoned timestamps display deterministically | R-125 |
| NOT-001 | Invitation created | Email sent asynchronously; in-app notification if account association exists | R-70/R-71 |
| NOT-002 | Email provider fails | Invitation remains Pending; delivery status/retry visible | R-70/R-75 |
| NOT-003 | Execution completed/corrected after revocation | Former Coach receives no notification | R-71 |
| NOT-004 | Notification retried | Same event/recipient deduplicated | R-73/R-75 |
| NOT-005 | Stale notification opened after revocation | Resource authorization rechecked; access denied safely | R-72/R-73 |
| EXP-001 | Athlete requests export | Export includes own profile/publications/executions/revisions/measurements/relationship history only | R-79 |
| EXP-002 | Export includes Coach Customer or another Athlete data | Forbidden | R-79 |
| DEL-001 | Athlete requests deletion | Workflow enters Requested; no indiscriminate immediate delete | R-80 |
| DEL-002 | Deletion under review | Category/legal basis/hold disposition recorded | R-80 |
| DEL-003 | Deletion completed then backup restored | Deletion/anonymization decision reapplied; no resurrection of access | R-81/R-199 |

## 8. Security, migration and operations

| Test ID | Scenario | Expected result | Requirement |
|---|---|---|---|
| SEC-001 | Anonymous caller reads any new table | Denied |
| SEC-002 | Coach A accesses Coach B's mapping/invitation | Denied |
| SEC-003 | Athlete A accesses Athlete B's publication/execution | Denied |
| SEC-004 | Authenticated client invokes privileged RPC with spoofed actor ID | Actor is derived from auth context; spoof ignored/rejected |
| SEC-005 | PUBLIC executes SECURITY DEFINER helper | Denied |
| SEC-006 | SECURITY DEFINER search_path shadowing attempt | No object resolution outside fixed trusted path |
| SEC-007 | RLS bypass attempt through direct Storage object URL | Denied/private object; signed URL only after authorization |
| IDEM-001 | Retry command with same key and payload | One logical operation; stable result |
| IDEM-002 | Same key with different payload | Conflict |
| IDEM-003 | Replay after relationship revocation | No protected resource payload returned without current authorization |
| MIG-001 | Fresh apply complete migration chain | Reproducible schema and policies |
| MIG-002 | Upgrade from current legacy baseline | Existing IDs/data and Coach workflows preserved |
| MIG-003 | Backfill encounters ambiguous legacy execution | Classified, not fabricated or promoted |
| MIG-004 | Migration interrupted/retried | Idempotent; auditable counts; no duplicate or lost records |
| MIG-005 | Feature disabled but direct API/deep link attempted | Server rejects capability access |
| OPS-001 | Outbox worker lease expires | Work reclaimable; stale lease cannot acknowledge |
| OPS-002 | Worker delivers same event twice | Recipient-visible side effect deduplicated |
| OPS-003 | Restore database and media in isolated environment | Referential integrity and authorization verified |
| OPS-004 | Remote schema differs from repository migrations | Stop migration planning and reconcile baseline before proceeding |

## 9. Cursor handover prompt

Use the following instruction as the starting prompt for a future, separately authorized implementation phase:

> You are implementing Coach–Athlete in PowerCoach Studio. Before planning, read `docs/coach-athlete-experience.md`, `docs/coach-athlete-preparation-roadmap.md`, `docs/coach-athlete-m0-technical-baseline.md`, `docs/coach-athlete-m1-preparation.md`, P2/P3/P4/P5 documents, the requirements traceability baseline and the existing SQL/RPC review drafts.
>
> Treat R-01–R-233 and D-01–D-10 as authoritative. Do not invent product behavior. Preserve `public.coach_entities` owner-only and keep Customer distinct from AthleteProfile. Never infer identity from email. Never fabricate legacy execution timestamps, load units, RPE or performed-set facts. Keep publication snapshots and completed execution history immutable. Enforce all authorization server-side and test RLS with independent accounts and direct API attempts.
>
> The SQL/RPC files in the preparation branch are design drafts, not approved migrations. First verify remote Supabase migration/schema/grant/RLS/Storage/function parity and establish a disposable PostgreSQL/Supabase environment. Resolve P2 DB-01–DB-26 before writing executable migrations. Do not deploy or mutate production.
>
> Implement in dependency order with tests in each slice. Include database constraints, RLS, RPC transaction/concurrency tests, backend contract tests, Flutter tests, end-to-end and legacy regression. Use synthetic data only. Keep secrets server-side. Do not add offline writes, push notifications, billing dependencies, social features, clinical features or other excluded scope.
>
> When requirements conflict with repository reality, stop the affected slice, document the evidence and propose a change request. Do not silently weaken approved requirements. Update traceability from requirement to code to tests. Do not claim a test passed unless its execution evidence is available.

## 10. Execution status

All test cases in this document are **Not run**. They are a future verification specification. The current preparation activity has not created application code, executable migrations or deployed Supabase objects.


## 11. Additional cross-domain reconciliation test cases

The following scenarios extend the existing catalogue. All are **Not run** and require implementation/runtime verification in a separately authorized phase.

### CoachProfile and preferences
| Test ID | Scenario | Expected result | Requirement |
|---|---|---|---|
| CPRO-001 | Coach reads own professional profile | Only own CoachProfile projection returned | R-141/R-143 |
| CPRO-002 | Coach attempts to update another CoachProfile | Denied without existence disclosure | R-143 |
| CPRO-003 | Athlete reads Coach relationship projection | No CoachProfile fields disclosed by default | R-143 |
| CPRO-004 | CoachProfile update submitted with account linkage/internal ID | Rejected; linkage remains server-managed | R-143 |
| PREF-001 | Theme changed in Coach context | Shared theme preference follows R-146 | R-145/R-146 |
| PREF-002 | Navigation preference changed in one context | Does not overwrite other context navigation preference | R-146 |
| PREF-003 | UI language preference absent | System locale fallback used | R-147 |
| PREF-004 | Local-only preference changed | No false claim of cross-device synchronization | R-150 |
| PREF-005 | Display unit preference changed | Historical stored measurement/load units remain unchanged | R-145 |
| PREF-006 | Client attempts to set notification preference | No such MVP preference operation is exposed | R-149 |
| PREF-007 | Preference value used as authorization input | Access decision ignores preference; server capability/relationship authorization remains authoritative | R-146 |

### Goals, measurements, statistics, calendar and export
| Test ID | Scenario | Expected result | Requirement |
|---|---|---|---|
| GOAL-006 | Descriptive goal submitted without numeric values | Accepted when required descriptive fields are valid | R-130 |
| GOAL-007 | Quantitative goal submitted with incompatible/missing unit | Rejected; no inferred unit | R-130 |
| MEAS-006 | Measurement type/unit pair unsupported | Rejected with field-level validation | R-134 |
| MEAS-007 | Custom measurement type recorded | Type identity and explicit unit/provenance retained | R-134 |
| MEAS-008 | Imported/manual measurement provenance queried | Original provenance remains visible and auditable | R-133 |
| STAT-007 | Measurement trend has missing dates | Gaps remain missing; no interpolation | R-137 |
| STAT-008 | Compare incompatible measurement types/units | Comparison unavailable unless explicit valid conversion exists | R-138 |
| EXP-003 | Export measurement history | Includes revisions, units, dates, author and void status | R-140 |
| CAL-005 | Athlete personal schedule entry edited | Publication schedule and execution state unchanged | R-123 |
| CAL-006 | Client requests unsupported personal schedule deletion/timed-entry operation | Operation not exposed until product contract is approved | R-123 |


## 12. Core lifecycle, concurrency and privacy regression additions

All scenarios below are specifications only; **Not run**.

### Mapping, invitations and relationships
| Test ID | Scenario | Expected result | Requirement / design |
|---|---|---|---|
| MAP-001 | Archive and reactivate same mapping | Stable mapping ID/history; no duplicate active mapping | DB-01/02 |
| MAP-002 | Concurrent reactivation through two Customer records for same Athlete | Exactly one active mapping; loser conflict | DB-02/R-68 |
| INV-014 | Resend Pending invitation | Same invitation/token/expiry; delivery attempt only | R-70/R-75 |
| INV-015 | Resend after expiry or terminal state | Rejected; no expiry reset/token revival | R-70 |
| INV-016 | Expiry races with accept | Exactly one terminal outcome; no relationship if expiry wins | R-66/R-68 |
| INV-017 | Case/whitespace email normalization | Trim/case behavior matches Auth; plus/dot aliases preserved | DB-23 |
| REL-006 | Block then revoke/unblock interactions | Block affects future invitation only; no implicit revoke/reactivate | Relationship baseline |
| REL-007 | Archive relationship while active | Rejected; only Revoked relationship archived | Relationship baseline |

### Publication, media and execution
| Test ID | Scenario | Expected result | Requirement / design |
|---|---|---|---|
| PUB-011 | Preview succeeds but source changes before commit | Publish revalidates source/version or returns conflict | R-66/R-68/R-117 |
| PUB-012 | Two simultaneous republish operations | Monotonic versions, one current publication, no partial supersession | R-68/R-117 |
| PUB-013 | Direct mutation of immutable snapshot/media binding | Denied; lifecycle fields only via authorized transition | DB-06 |
| MED-007 | Signed URL requested after relationship revocation | No new URL; prior URL exposure bounded by short TTL | R-77/R-183 |
| EXE-022 | Frozen InProgress and new start same publication/session | Frozen row retains uniqueness; no duplicate InProgress | DB-05 |
| EXE-023 | Revocation commits before concurrent save | Save denied; execution frozen/read-only | D-01/R-68 |
| EXE-024 | Completion commits before concurrent revocation | Completed remains Completed and immutable | D-01/R-68 |
| EXE-025 | Two concurrent edits with same expected row version | One wins; other version conflict and canonical state | R-68/R-155 |
| EXE-026 | Correction uses unsupported field path/cross-execution target | Rejected; no revision inserted | DB-08 |
| EXE-027 | Correction sets nullable field from value to null | Explicit old/new representation preserves null vs missing | R-83/R-86 |

### Notifications, export, deletion and operational delivery
| Test ID | Scenario | Expected result | Requirement / design |
|---|---|---|---|
| NOT-006 | Event transaction rolls back | No notification/outbox event remains | R-75 |
| NOT-007 | Same event delivered repeatedly | One recipient-visible notification; attempts observable | R-73/R-75 |
| NOT-008 | Notification opened after revocation | Historical inbox row may remain; target projection denied | R-72/R-73 |
| EXP-004 | Idempotent export retry after worker interruption | One logical job/artifact; no source mutation | R-79/R-80 |
| EXP-005 | Former Coach requests Athlete export | Denied even with stale export ID | R-79 |
| DEL-004 | Restore after completed deletion disposition | Ledger reapplied before restored data becomes accessible | R-80/R-81/R-199 |
| OPS-005 | Expired worker lease acknowledges after newer lease acquired | Rejected by fencing token | DB-26 |
| IDEM-004 | Resource-bearing replay after revocation | No protected payload; safe receipt only | DB-22 |
| SEC-008 | Direct table DML bypass against each domain aggregate | Denied; mutations only via authorized commands | R-165/R-166 |
| SEC-009 | Cross-tenant IDs in nested child/revision/media commands | Denied without resource enumeration | R-165/R-166 |


## 13. Requirement-level verification map (R-60–R-233)

Each REQ-ID is a one-to-one verification obligation for the canonical source statement with the same numeric suffix. The detailed scenario must be decomposed into executable unit/integration/RLS/UI/E2E assertions in the implementation task; the table below is not evidence of execution. All remain **Not run**.

| Test ID | Requirement | Verification obligation | Verification level | Status |
|---|---|---|---|---|
| REQ-060 | R-60 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Integration / concurrency | Not run |
| REQ-061 | R-61 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Integration / concurrency | Not run |
| REQ-062 | R-62 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Integration / concurrency | Not run |
| REQ-063 | R-63 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Integration / concurrency | Not run |
| REQ-064 | R-64 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Integration / concurrency | Not run |
| REQ-065 | R-65 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Integration / concurrency | Not run |
| REQ-066 | R-66 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Integration / concurrency | Not run |
| REQ-067 | R-67 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Integration / concurrency | Not run |
| REQ-068 | R-68 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Integration / concurrency | Not run |
| REQ-069 | R-69 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Integration / concurrency | Not run |
| REQ-070 | R-70 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | RLS / privacy / integration | Not run |
| REQ-071 | R-71 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | RLS / privacy / integration | Not run |
| REQ-072 | R-72 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | RLS / privacy / integration | Not run |
| REQ-073 | R-73 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | RLS / privacy / integration | Not run |
| REQ-074 | R-74 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | RLS / privacy / integration | Not run |
| REQ-075 | R-75 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | RLS / privacy / integration | Not run |
| REQ-076 | R-76 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | RLS / privacy / integration | Not run |
| REQ-077 | R-77 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | RLS / privacy / integration | Not run |
| REQ-078 | R-78 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | RLS / privacy / integration | Not run |
| REQ-079 | R-79 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | RLS / privacy / integration | Not run |
| REQ-080 | R-80 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | RLS / privacy / integration | Not run |
| REQ-081 | R-81 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | RLS / privacy / integration | Not run |
| REQ-082 | R-82 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | RLS / privacy / integration | Not run |
| REQ-083 | R-83 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration | Not run |
| REQ-084 | R-84 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration | Not run |
| REQ-085 | R-85 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration | Not run |
| REQ-086 | R-86 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration | Not run |
| REQ-087 | R-87 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration | Not run |
| REQ-088 | R-88 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration | Not run |
| REQ-089 | R-89 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration | Not run |
| REQ-090 | R-90 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration | Not run |
| REQ-091 | R-91 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Flutter / E2E / accessibility | Not run |
| REQ-092 | R-92 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Flutter / E2E / accessibility | Not run |
| REQ-093 | R-93 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Flutter / E2E / accessibility | Not run |
| REQ-094 | R-94 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Flutter / E2E / accessibility | Not run |
| REQ-095 | R-95 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Flutter / E2E / accessibility | Not run |
| REQ-096 | R-96 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Flutter / E2E / accessibility | Not run |
| REQ-097 | R-97 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Flutter / E2E / accessibility | Not run |
| REQ-098 | R-98 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Flutter / E2E / accessibility | Not run |
| REQ-099 | R-99 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-100 | R-100 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-101 | R-101 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-102 | R-102 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-103 | R-103 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-104 | R-104 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-105 | R-105 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-106 | R-106 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-107 | R-107 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-108 | R-108 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-109 | R-109 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-110 | R-110 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-111 | R-111 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-112 | R-112 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-113 | R-113 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-114 | R-114 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-115 | R-115 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-116 | R-116 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-117 | R-117 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / regression | Not run |
| REQ-118 | R-118 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-119 | R-119 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-120 | R-120 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-121 | R-121 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-122 | R-122 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-123 | R-123 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-124 | R-124 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-125 | R-125 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-126 | R-126 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-127 | R-127 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-128 | R-128 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-129 | R-129 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-130 | R-130 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-131 | R-131 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-132 | R-132 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-133 | R-133 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-134 | R-134 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-135 | R-135 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-136 | R-136 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-137 | R-137 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-138 | R-138 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-139 | R-139 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-140 | R-140 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-141 | R-141 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-142 | R-142 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-143 | R-143 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-144 | R-144 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-145 | R-145 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-146 | R-146 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-147 | R-147 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-148 | R-148 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-149 | R-149 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-150 | R-150 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / RLS / UI | Not run |
| REQ-151 | R-151 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / UI | Not run |
| REQ-152 | R-152 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / UI | Not run |
| REQ-153 | R-153 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / UI | Not run |
| REQ-154 | R-154 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / UI | Not run |
| REQ-155 | R-155 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / UI | Not run |
| REQ-156 | R-156 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / UI | Not run |
| REQ-157 | R-157 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / UI | Not run |
| REQ-158 | R-158 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / UI | Not run |
| REQ-159 | R-159 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / UI | Not run |
| REQ-160 | R-160 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / UI | Not run |
| REQ-161 | R-161 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / UI | Not run |
| REQ-162 | R-162 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Unit / integration / UI | Not run |
| REQ-163 | R-163 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | All test levels | Not run |
| REQ-164 | R-164 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | All test levels | Not run |
| REQ-165 | R-165 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | All test levels | Not run |
| REQ-166 | R-166 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | All test levels | Not run |
| REQ-167 | R-167 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | All test levels | Not run |
| REQ-168 | R-168 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | All test levels | Not run |
| REQ-169 | R-169 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | All test levels | Not run |
| REQ-170 | R-170 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | All test levels | Not run |
| REQ-171 | R-171 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | All test levels | Not run |
| REQ-172 | R-172 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | All test levels | Not run |
| REQ-173 | R-173 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | All test levels | Not run |
| REQ-174 | R-174 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | All test levels | Not run |
| REQ-175 | R-175 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | All test levels | Not run |
| REQ-176 | R-176 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | All test levels | Not run |
| REQ-177 | R-177 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | All test levels | Not run |
| REQ-178 | R-178 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | All test levels | Not run |
| REQ-179 | R-179 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-180 | R-180 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-181 | R-181 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-182 | R-182 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-183 | R-183 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-184 | R-184 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-185 | R-185 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-186 | R-186 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-187 | R-187 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-188 | R-188 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-189 | R-189 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-190 | R-190 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-191 | R-191 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-192 | R-192 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-193 | R-193 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-194 | R-194 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-195 | R-195 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-196 | R-196 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-197 | R-197 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-198 | R-198 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-199 | R-199 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-200 | R-200 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-201 | R-201 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Performance / operations / recovery | Not run |
| REQ-202 | R-202 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-203 | R-203 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-204 | R-204 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-205 | R-205 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-206 | R-206 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-207 | R-207 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-208 | R-208 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-209 | R-209 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-210 | R-210 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-211 | R-211 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-212 | R-212 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-213 | R-213 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-214 | R-214 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-215 | R-215 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-216 | R-216 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-217 | R-217 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-218 | R-218 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-219 | R-219 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-220 | R-220 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Architecture / contract / security | Not run |
| REQ-221 | R-221 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Scope / integration | Not run |
| REQ-222 | R-222 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Scope / integration | Not run |
| REQ-223 | R-223 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | Scope / integration | Not run |
| REQ-224 | R-224 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | E2E / release acceptance | Not run |
| REQ-225 | R-225 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | E2E / release acceptance | Not run |
| REQ-226 | R-226 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | E2E / release acceptance | Not run |
| REQ-227 | R-227 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | E2E / release acceptance | Not run |
| REQ-228 | R-228 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | E2E / release acceptance | Not run |
| REQ-229 | R-229 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | E2E / release acceptance | Not run |
| REQ-230 | R-230 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | E2E / release acceptance | Not run |
| REQ-231 | R-231 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | E2E / release acceptance | Not run |
| REQ-232 | R-232 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | E2E / release acceptance | Not run |
| REQ-233 | R-233 | Assert the normative behavior and every explicit exception in the canonical requirement statement in the traceability register. | E2E / release acceptance | Not run |

## 14. NFR verification obligations

| Test ID | NFR | Verification obligation | Level | Status |
|---|---|---|---|---|
| NFR-001 | NFR-01 | Verify the canonical non-functional requirement in the NFR traceability register with negative and failure-path coverage where applicable. | Security / integration | Not run |
| NFR-002 | NFR-02 | Verify the canonical non-functional requirement in the NFR traceability register with negative and failure-path coverage where applicable. | Security / integration | Not run |
| NFR-003 | NFR-03 | Verify the canonical non-functional requirement in the NFR traceability register with negative and failure-path coverage where applicable. | Security / integration | Not run |
| NFR-004 | NFR-04 | Verify the canonical non-functional requirement in the NFR traceability register with negative and failure-path coverage where applicable. | Security / integration | Not run |
| NFR-005 | NFR-05 | Verify the canonical non-functional requirement in the NFR traceability register with negative and failure-path coverage where applicable. | Security / integration | Not run |
| NFR-006 | NFR-06 | Verify the canonical non-functional requirement in the NFR traceability register with negative and failure-path coverage where applicable. | Security / integration | Not run |
| NFR-007 | NFR-07 | Verify the canonical non-functional requirement in the NFR traceability register with negative and failure-path coverage where applicable. | Security / integration | Not run |
| NFR-008 | NFR-08 | Verify the canonical non-functional requirement in the NFR traceability register with negative and failure-path coverage where applicable. | Security / integration | Not run |
| NFR-009 | NFR-09 | Verify the canonical non-functional requirement in the NFR traceability register with negative and failure-path coverage where applicable. | Integration / rollout | Not run |
| NFR-010 | NFR-10 | Verify the canonical non-functional requirement in the NFR traceability register with negative and failure-path coverage where applicable. | Integration / rollout | Not run |
| NFR-011 | NFR-11 | Verify the canonical non-functional requirement in the NFR traceability register with negative and failure-path coverage where applicable. | Migration / recovery | Not run |
| NFR-012 | NFR-12 | Verify the canonical non-functional requirement in the NFR traceability register with negative and failure-path coverage where applicable. | Migration / recovery | Not run |
| NFR-013 | NFR-13 | Verify the canonical non-functional requirement in the NFR traceability register with negative and failure-path coverage where applicable. | Migration / recovery | Not run |

## 15. Remaining aggregate command/query verification obligations

| Test ID | Scenario | Expected result | Requirement |
|---|---|---|---|
| PROF-001 | Update CoachProfile with Auth email/internal linkage | Rejected; Auth identity remains provider-managed | R-141/R-143 |
| PROF-002 | Local Coach profile exists during migration | No automatic remote CoachProfile migration or Athlete disclosure | R-143/R-202 |
| PREF-008 | Legacy notificationsEnabled=false | Mandatory Coach–Athlete in-app/email events remain enabled | R-149 |
| PREF-009 | Legacy calendar reminder preferences are present | No Coach–Athlete reminder is scheduled | R-127 |
| PREF-010 | Coach builder preference read in Athlete context | Not exposed or applied to Athlete experience | R-145/R-146 |
| GOAL-008 | Cancelled goal reactivation attempted | Rejected; only explicit OnHold reactivation is supported | R-131 |
| GOAL-009 | Two Coach decisions race on one proposal | One terminal decision; one atomic goal change at most | R-132/R-68 |
| MEAS-009 | Coach attempts to correct another author's measurement | Denied until cross-author policy is explicitly approved | R-133–R-136 |
| STAT-009 | Frozen execution included in session counts | Counted as InProgress/frozen, never Completed | R-84 |
| STAT-010 | RPE/load missing for some performed sets | Missing values omitted, not zero or inferred average | R-84/R-85 |
| CAL-007 | Personal schedule entry mutation | No publication snapshot or execution side effect | R-123 |
| EXP-006 | Export contains corrections and voided measurement history | Includes provenance and status; excludes Coach Customer/other Athlete data | R-79/R-140 |
| DEL-005 | Deletion review attempted by ordinary Coach | Denied; reviewer role required | R-80–R-82 |
| MEDIA-001 | Upload finalization checksum/type mismatch | Asset not published/referenced | R-104/R-213 |
| FLAG-001 | Feature flag absent or disabled and direct API invoked | Server default-denies capability | R-60/R-170 |
| MIG-006 | Migration batch retried after partial failure | Per-record outcome stable; no duplicate/lost data | R-63/R-65 |

## 16. Route verification cases

| Test ID | Scenario | Expected result | Requirement |
|---|---|---|---|
| ROUTE-001 | Coach-only account opens Athlete shell path | Controlled unavailable/forbidden outcome; no Athlete data | R-91/R-92 |
| ROUTE-002 | Athlete-only account opens Coach invitation route | Denied without Coach resource disclosure | R-91/R-92 |
| ROUTE-003 | Dual-capability account switches workspace | Same Auth identity; isolated navigation/cache; relationship state unchanged | R-91/R-92 |
| ROUTE-004 | Authenticated user with no active relationship opens invitation inbox | Inbox/onboarding route available; no publication access implied | R-64/R-92 |
| ROUTE-005 | Invitation deep link opened by unverified/mismatched account | No invitation details or action; safe verification/mismatch state | R-02–R-14; R-97 |
| ROUTE-006 | Revoked Coach opens stale execution deep link | Denied after server reauthorization, including browser refresh | R-77/R-97 |
| ROUTE-007 | Athlete opens session route without explicit Start | No execution is created | R-107/R-118 |
| ROUTE-008 | Account switch while protected detail is cached | Prior account projection cleared/isolated before rendering | R-184 |
| ROUTE-009 | Unknown ID and unauthorized ID requested | Same safe not-found/denied presentation; no enumeration | R-95/R-97 |
| ROUTE-010 | Browser refresh/back on nested route | URL and authorized screen state remain consistent | R-209 |



## 17. Adopted UX identity/disclosure verification additions (2026-12-17)

These cases are designed obligations for the adopted PD-UX-01/PD-UX-02 baseline. They have **not been executed**.

| Test ID | Scenario | Expected result | Level |
|---|---|---|---|
| ID-011 | Accept invitation when accepting Auth user already has an AthleteProfile | Existing profile is reused; no duplicate is created | Integration / concurrency |
| ID-012 | Accept invitation when no AthleteProfile is linked to accepting Auth user | Exactly one new profile is created atomically with relationship activation | Integration |
| ID-013 | Two concurrent acceptances attempt to create/link a profile for same Auth user | At most one profile and one Active relationship; losing operation returns safe conflict/canonical state | Database / concurrency |
| ID-014 | Unlinked historical AthleteProfile shares recipient email or display name | No discovery, disclosure, claim or auto-merge occurs | RLS / integration |
| ID-015 | Invitation acceptance by mismatched or unverified Auth email | No profile creation or relationship activation; safe error | Integration / security |
| INV-019 | Invitation projection when Coach display name is explicitly configured | Only approved display name is exposed | API contract / UI |
| INV-020 | Invitation projection when Coach display name is absent | Generic Coach wording; no Auth email or other profile field fallback | API contract / UI |
| INV-021 | Invitation email and logs inspected for private fields | No phone, bio, avatar, website, subscription, Customer or Athlete personal data | Security / privacy |

### MVP media scope
Publication media is deferred from MVP. MEDIA-001 and MED-001–MED-007 are not MVP acceptance obligations for this release; retain them in the catalogue as **Deferred — future media scope** rather than Not run. Existing backup Storage regression obligations remain applicable and separate.

### Baseline linkage
BASE-001–BASE-106 are the adopted canonical early requirement inventory. R-01–R-59 are historical/unrecoverable and are not aliases. All BASE-linked tests remain Not run until executed in the implementation verification environment.


**Identifier clarification:** `PD-UX-01`–`PD-UX-03` identify product decision gates. They are distinct from the P4 screen inventory IDs `UX-01`–`UX-24`.

## 18. Verification decomposition and coverage rules (2026-12-18)

### Meaning of REQ-060–REQ-233 and NFR-001–013
The REQ and NFR rows are requirement-level coverage obligations, not individually executable test cases. A REQ row is satisfied only when it links to one or more concrete domain test IDs, the test asserts the normative behavior and relevant negative/failure/concurrency paths, and an implementation run later records evidence. Do not count the 174 REQ rows or 13 NFR rows as 187 executed tests. Their status remains **Designed — not run**.

Concrete suites (ID, INV, REL, PUB, EXE, GOAL, MEAS, STAT, CAL, EXP, DEL, NOT, PREF, CPRO, SEC, IDEM, MIG, OPS, ROUTE and NFR) are the executable test design units. For each REQ row, retain the exact suite IDs that cover its behavior; if one generic REQ row is the only link, coverage remains coarse and must be decomposed before that implementation slice is accepted.

### Additional explicit negative and boundary cases
| Test ID | Scenario | Expected result | Level |
|---|---|---|---|
| MEAS-010 | Coach B attempts to correct/void a measurement authored by Coach A | Denied; original/effective measurement and history unchanged | API / RLS |
| MEAS-011 | Athlete attempts to correct/void a Coach-authored measurement before cross-author policy is approved | Denied; same-author conservative rule enforced | API / RLS |
| MEAS-012 | Measurement has unsupported type/unit/precision combination | Rejected; no inferred conversion/default or partial write | Domain / API |
| CAL-009 | Athlete attempts to delete a personal schedule entry | No delete operation is exposed; state remains unchanged | API / UI |
| CAL-010 | Athlete attempts a timed personal entry when only date-only contract is available | Rejected or unavailable; no implicit timezone/time is generated | API / UI |
| PREF-011 | Client attempts to set a preference key outside the allowlist | Rejected; no arbitrary key is persisted | API |
| PREF-012 | Client attempts to use a preference to enable a disabled capability | Denied; feature flag and resource authorization remain server-side | API / security |
| CPRO-005 | Athlete requests CoachProfile fields not explicitly approved for disclosure | No CoachProfile field is returned | API / RLS |
| PUB-014 | Coach attempts to publish a plan with media-only dependency while media is excluded | Publication flow remains media-independent; no media command or policy is invoked | API / integration |
| SEC-010 | Former Coach replays an idempotency key whose original response contained protected Athlete data | Replay reauthorizes; protected data is not disclosed after revocation | API / security |
| NOT-009 | Stale notification is opened after relationship revocation | Notification may remain in history, but target access is denied | API / integration |
| MIG-007 | Migration is interrupted and retried against synthetic disposable data | Retry is idempotent; no duplicate mapping/profile and report counts reconcile | Migration / integration |

All new cases are **Designed — not run**. Add their exact links to the requirement rows and implementation tasks before a slice is accepted.

### Test data and execution evidence
- Use synthetic accounts: Coach A, Coach B, Athlete A, Athlete B, dual-capability user, unverified user and restricted worker/operator.
- Use independent Auth identities and independent DB sessions for RLS and race tests; mocks alone are insufficient.
- Capture test runner, commit SHA, environment/runtime version, test ID, result, timestamp and sanitized artifact reference.
- A failed test remains failed until the defect is fixed and the test rerun; weakening an assertion does not close it.
- Deferred media tests MED-001–007 and MEDIA-001 are **Deferred — future scope**, not Not run MVP obligations. Existing backup Storage regression tests remain applicable and separate.

### INV-022 — Customer unavailable or no longer Coach-owned at acceptance

**Status:** Designed — not run.

Given a Pending invitation whose Customer is deleted or transferred away from the inviting Coach before acceptance, attempt acceptance with the correctly authenticated user and verified matching recipient email.

Assertions:
- Acceptance is rejected.
- Invitation transitions to `Invalidated` atomically.
- No AthleteProfile is created or linked.
- No Customer–Athlete mapping is created.
- No Coach–Athlete relationship is activated.
- No partial acceptance/audit/outbox side effects remain.
- The response does not disclose unrelated AthleteProfile existence or data.

Cover both deletion and ownership-transfer variants, plus a control case where the Customer remains owned by the inviting Coach.

### INV-023 — Existing active relationship blocks acceptance

**Status:** Designed — not run.

Given a verified accepting Auth user whose linked Athlete identity already has an Active Coach–Athlete relationship, attempt to accept a Pending invitation.

Assertions:
- Acceptance is rejected.
- The existing Active relationship remains unchanged.
- The attempted invitation and every other Pending invitation with the same normalized recipient email become `Invalidated` atomically.
- No new AthleteProfile is created or linked.
- No Customer–Athlete mapping is created.
- No new Coach–Athlete relationship is activated.
- No partial acceptance/audit/outbox side effects remain.
- Concurrent attempts cannot create duplicate Active relationships or leave a partially invalidated invitation group.
- Email matching does not disclose or discover unlinked AthleteProfiles.



## 19. CA-03/CA-04 verification additions

The authoritative CA-03/CA-04 logical contract is **docs/coach-athlete-ca03-ca04-implementation-contract.md**. It adds ID-016–ID-034 for Pending invite persistence, Customer deletion/ownership transfer, mapping reactivation/conflicts, PD-UX-07 rejection, concurrency, email changes, idempotency, expiry, DML denial and enumeration resistance. Existing INV-022 and INV-023 remain canonical product-decision verification cases.

All new and existing cases are **Designed — not run**. Each must be linked to exact BASE requirements and executed on the pinned disposable PostgreSQL/Supabase environment with independent sessions for race tests. Do not count requirement rows as executed tests or infer remote parity from local inventory.


## 19. CA-03/CA-04 verification additions

The authoritative CA-03/CA-04 logical contract is **docs/coach-athlete-ca03-ca04-implementation-contract.md**. It adds ID-016–ID-034 for Pending invite persistence, Customer deletion/ownership transfer, mapping reactivation/conflicts, PD-UX-07 rejection, concurrency, email changes, idempotency, expiry, DML denial and enumeration resistance. Existing INV-022 and INV-023 remain canonical product-decision verification cases.

All new and existing cases are **Designed — not run**. Each must be linked to exact BASE requirements and executed on the pinned disposable PostgreSQL/Supabase environment with independent sessions for race tests. Do not count requirement rows as executed tests or infer remote parity from local inventory.

## 14. Current implementation-design handover — 2026-12-18

For the bounded identity/mapping foundation, Cursor must use:
- `docs/coach-athlete-ca03-ca04-implementation-contract.md` as the normative logical contract;
- `docs/coach-athlete-ca03-ca04-physical-design-proposal.md` as the non-executable physical design proposal;
- `docs/coach-athlete-ca01-migration-ledger-reconciliation-runbook.md` for the accepted waitlist historical exception and repository persistence-consumer evidence;
- `docs/coach-athlete-ca02-disposable-runtime-verification-contract.md` for the mandatory runtime verification plan.

The current state is **Ready for implementation planning and detailed physical-design review, not RTI for database implementation**. The existing `docs/sql/coach-athlete-schema-review.sql` remains incompatible/non-executable until reconciled with the physical proposal. Do not copy it into a migration.

Hard stops:
1. Do not create executable migrations or deploy SQL without CA-02 clean replay, PostgreSQL constraint/catalog, Auth canonicalization, RLS/grant and independent-session concurrency evidence.
2. Do not change normalized Coach tables or their ACL/RLS; external consumers and provenance are unknown.
3. Do not repair or replay `20261012120000_access_waitlist`; the Project Owner accepted the missing ledger row as a historical exception.
4. Do not claim tests passed without execution artifacts.
5. Do not expand the first slice into profile attributes, media, goals, measurements, calendar, export or deletion workflows.

This handover is documentation-only. No application implementation, migration, test execution or remote mutation is authorized.

## 15. CA-02 execution host update — GitHub Actions

Use the repository's existing GitHub Actions platform as the planned disposable execution host. A dedicated workflow can start a local Supabase stack on an ephemeral `ubuntu-latest` runner and run the pinned migration/catalog/RLS/concurrency suites without local Docker or a hosted Supabase project.

This is an identified execution route, not execution evidence. The workflow, CLI pin, executable database tests and concurrency harness remain future implementation tasks. Until those tasks are authorized, completed and run, CA-02 checks remain **Not run**. Apply the local-only/no-production-secret guards in CA-02 §15.
