# Coach–Athlete — Early Requirement Re-baseline Proposal (R-01–R-59)

**Status:** Adopted controlled early-requirement baseline — historical R-01–R-59 mapping remains unrecoverable.  
**Purpose:** Recover individually addressable requirement statements for the legacy R-01–R-59 range without fabricating an ID-to-statement mapping.  
**Source:** `docs/coach-athlete-experience.md`, Sections 2–9.  
**Method:** Extract normative bullet statements from the canonical narrative. The proposed BASE IDs are new inventory identifiers; they are not aliases for R-01–R-59.

## 1. Findings

The available Git history for `coach-athlete-experience.md` does not contain a complete individually addressable R-01–R-59 register. The original source commit and later consolidation commits contain the narrative rules in Sections 2–9, but no defensible mapping from each legacy R-ID to a specific statement. Some old D-01–D-03 entries refer to R-30/R-38/R-10/R-13/R-14, but those cross-references alone do not reconstruct the complete range.

This proposal makes the narrative rules individually addressable for review. It does **not** claim that there are exactly 59 early requirements, nor does it map BASE IDs to old R-IDs.

## 2. Proposed canonical statement inventory

| Proposed ID | Source section | Source line | Canonical statement | Legacy R-ID alias |
|---|---|---:|---|---|
| BASE-001 | 3.2 Relationship and invitation lifecycles | 59 | Relationship: `Active` or `Revoked`. | Unassigned |
| BASE-002 | 3.2 Relationship and invitation lifecycles | 60 | Invitation: `Pending`, `Accepted`, `Rejected`, `Revoked`, `Expired` or `Invalidated`. | Unassigned |
| BASE-003 | 3.3 Approved relationship decisions | 66 | At most one active relationship may exist per athlete. | Unassigned |
| BASE-004 | 3.3 Approved relationship decisions | 67 | Multiple Pending invitations from different Coaches may coexist while no relationship is Active; invitations with the same normalized recipient email form the competing group. | Unassigned |
| BASE-005 | 3.3 Approved relationship decisions | 68 | The same Coach may have at most one Pending invitation for the same owned Customer context. | Unassigned |
| BASE-006 | 3.3 Approved relationship decisions | 69 | The first successful acceptance creates the Active relationship and atomically invalidates all other Pending invitations with the same normalized recipient email. | Unassigned |
| BASE-007 | 3.3 Approved relationship decisions | 70 | Invitation creation and acceptance are rejected while an Active relationship exists. | Unassigned |
| BASE-008 | 3.3 Approved relationship decisions | 71 | Self-relations are prohibited. | Unassigned |
| BASE-009 | 3.3 Approved relationship decisions | 72 | Either the coach or athlete can revoke an active relationship. | Unassigned |
| BASE-010 | 3.3 Approved relationship decisions | 73 | A revoked relationship is historical and cannot be reactivated using its old invitation. | Unassigned |
| BASE-011 | 3.3 Approved relationship decisions | 74 | A new relationship requires a new invitation and token. | Unassigned |
| BASE-012 | 3.3 Approved relationship decisions | 75 | Revocation does not automatically delete historical records. | Unassigned |
| BASE-013 | 4.2 Email identity verification — approved | 95 | Is verified by the authentication provider. | Unassigned |
| BASE-014 | 4.2 Email identity verification — approved | 96 | Matches the invitation recipient email, using a case-insensitive comparison. | Unassigned |
| BASE-015 | 4.2 Email identity verification — approved | 97 | Has not been substituted or edited as part of the acceptance flow. | Unassigned |
| BASE-016 | 4.3 Expiration — approved | 103 | An invitation is valid for **7 days from creation**. | Unassigned |
| BASE-017 | 4.3 Expiration — approved | 104 | Expiration is calculated and enforced server-side. | Unassigned |
| BASE-018 | 4.3 Expiration — approved | 105 | After expiration, the invitation is unusable and has state `Expired`. | Unassigned |
| BASE-019 | 4.3 Expiration — approved | 106 | A replacement invitation is a new record with a new token. | Unassigned |
| BASE-020 | 4.3 Expiration — approved | 107 | The previous invitation remains in history. | Unassigned |
| BASE-021 | 4.4 Coach cancellation — approved | 113 | The invitation becomes `Revoked`. | Unassigned |
| BASE-022 | 4.4 Coach cancellation — approved | 114 | Its token is invalidated immediately. | Unassigned |
| BASE-023 | 4.4 Coach cancellation — approved | 115 | It cannot subsequently be accepted. | Unassigned |
| BASE-024 | 4.4 Coach cancellation — approved | 116 | The cancellation is retained in the invitation history. | Unassigned |
| BASE-025 | 4.4 Coach cancellation — approved | 117 | The coach may create a new invitation. | Unassigned |
| BASE-026 | 4.4 Coach cancellation — approved | 118 | Cancelling an invitation does not revoke an already active relationship. | Unassigned |
| BASE-027 | 4.5 Token security and atomicity | 122 | Store a token hash rather than the raw token. | Unassigned |
| BASE-028 | 4.5 Token security and atomicity | 123 | Tokens must be unguessable, single-use, and time-limited. | Unassigned |
| BASE-029 | 4.5 Token security and atomicity | 124 | Acceptance must be atomic: identity validation, invitation consumption, profile linking, and relationship activation must not partially succeed. | Unassigned |
| BASE-030 | 4.5 Token security and atomicity | 125 | Concurrent attempts to create incompatible active relationships for one athlete must result in at most one success. | Unassigned |
| BASE-031 | 4.5 Token security and atomicity | 126 | The client must not be trusted to choose arbitrary coach or athlete identifiers. | Unassigned |
| BASE-032 | 5.2 Approved publication rules | 138 | Publication is an explicit coach action. | Unassigned |
| BASE-033 | 5.2 Approved publication rules | 139 | Changes to a draft or source plan are not visible to the athlete until published. | Unassigned |
| BASE-034 | 5.2 Approved publication rules | 140 | Every publication creates a new version; it does not overwrite a prior publication. | Unassigned |
| BASE-035 | 5.2 Approved publication rules | 141 | Each publication has exactly one athlete recipient. | Unassigned |
| BASE-036 | 5.2 Approved publication rules | 142 | The same source plan may be reused to create separate publications for multiple athletes. | Unassigned |
| BASE-037 | 5.2 Approved publication rules | 143 | A publication for one athlete is independent of publications for other athletes. | Unassigned |
| BASE-038 | 5.2 Approved publication rules | 144 | A revoked relationship prevents new access to operational publications through that relationship. | Unassigned |
| BASE-039 | 5.2 Approved publication rules | 145 | Archiving a plan prevents new sessions from being started from it, but does not rewrite sessions already started. | Unassigned |
| BASE-040 | 5.3 Snapshot contents — approved | 151 | Source plan identifier and publication identifier. | Unassigned |
| BASE-041 | 5.3 Snapshot contents — approved | 152 | Version number. | Unassigned |
| BASE-042 | 5.3 Snapshot contents — approved | 153 | Plan name and description. | Unassigned |
| BASE-043 | 5.3 Snapshot contents — approved | 154 | Workout structure, days, sessions, exercises, and their ordering. | Unassigned |
| BASE-044 | 5.3 Snapshot contents — approved | 155 | Prescribed sets, repetitions, loads, rest periods, target RPE, and other prescription fields that exist in the source model. | Unassigned |
| BASE-045 | 5.3 Snapshot contents — approved | 156 | Exercise identity and the descriptive information needed to display the exercise correctly. | Unassigned |
| BASE-046 | 5.3 Snapshot contents — approved | 157 | Coach-authored notes and instructions intended for the athlete. | Unassigned |
| BASE-047 | 5.3 Snapshot contents — approved | 158 | Publication timestamp and coach/athlete ownership context. | Unassigned |
| BASE-048 | 5.5 Version binding | 170 | Every execution is bound to the exact publication snapshot from which it was started. | Unassigned |
| BASE-049 | 5.5 Version binding | 171 | When a new publication is created, new sessions use the new version. | Unassigned |
| BASE-050 | 5.5 Version binding | 172 | Sessions already started remain bound to the prior version. | Unassigned |
| BASE-051 | 5.5 Version binding | 173 | Completed executions are never rewritten when a plan is republished. | Unassigned |
| BASE-052 | 6.2 Execution lifecycle | 195 | `InProgress`: an execution has started and is not completed. | Unassigned |
| BASE-053 | 6.2 Execution lifecycle | 196 | `Completed`: the athlete has completed the session. | Unassigned |
| BASE-054 | 6.2 Execution lifecycle | 197 | `Abandoned`: the athlete has explicitly abandoned the session. | Unassigned |
| BASE-055 | 6.3 One incomplete execution — approved | 205 | The athlete resumes the existing incomplete execution. | Unassigned |
| BASE-056 | 6.3 One incomplete execution — approved | 206 | A second execution for the same logical session cannot be started while one is in progress. | Unassigned |
| BASE-057 | 6.3 One incomplete execution — approved | 207 | A new execution may be started after the previous execution is completed or abandoned. | Unassigned |
| BASE-058 | 6.3 One incomplete execution — approved | 208 | Completed executions remain in history. | Unassigned |
| BASE-059 | 6.3 One incomplete execution — approved | 209 | The logical session key must be scoped to the publication/version; matching only by display name is insufficient. | Unassigned |
| BASE-060 | 6.3 One incomplete execution — approved | 210 | The constraint must be enforced server-side/database-side to prevent concurrent duplicate creation. | Unassigned |
| BASE-061 | 6.4 Execution data and completion validation — approved | 218 | Every exercise must have an explicit state: `Completed` or `Skipped`. | Unassigned |
| BASE-062 | 6.4 Execution data and completion validation — approved | 219 | Repetitions are required for each set recorded as actually performed. | Unassigned |
| BASE-063 | 6.4 Execution data and completion validation — approved | 220 | Actual load is optional. | Unassigned |
| BASE-064 | 6.4 Execution data and completion validation — approved | 221 | Actual RPE is optional. | Unassigned |
| BASE-065 | 6.4 Execution data and completion validation — approved | 222 | Notes are optional. | Unassigned |
| BASE-066 | 6.4 Execution data and completion validation — approved | 223 | Sets not performed must not be represented as performed. | Unassigned |
| BASE-067 | 6.4 Execution data and completion validation — approved | 224 | Missing values must not be replaced with artificial defaults. | Unassigned |
| BASE-068 | 6.4 Execution data and completion validation — approved | 225 | An athlete may complete a session even if one or more exercises were skipped or execution data is partial. | Unassigned |
| BASE-069 | 6.5 Saving and resuming | 231 | An athlete can save an `InProgress` execution. | Unassigned |
| BASE-070 | 6.5 Saving and resuming | 232 | Reopening it restores previously saved execution data. | Unassigned |
| BASE-071 | 6.5 Saving and resuming | 233 | Save operations must be safe to retry and must not create duplicate sets or executions. | Unassigned |
| BASE-072 | 6.5 Saving and resuming | 234 | The athlete can complete the session when the completion validation rules are satisfied. | Unassigned |
| BASE-073 | 7.2 Revision history — approved | 248 | The affected field or data path. | Unassigned |
| BASE-074 | 7.2 Revision history — approved | 249 | The original value. | Unassigned |
| BASE-075 | 7.2 Revision history — approved | 250 | The corrected value. | Unassigned |
| BASE-076 | 7.2 Revision history — approved | 251 | The author of the correction. | Unassigned |
| BASE-077 | 7.2 Revision history — approved | 252 | The timestamp. | Unassigned |
| BASE-078 | 7.2 Revision history — approved | 253 | An optional reason. | Unassigned |
| BASE-079 | 8.1 Revocation behavior — approved | 267 | No new execution can be started through the relationship. | Unassigned |
| BASE-080 | 8.1 Revocation behavior — approved | 268 | Existing `InProgress` executions are frozen. | Unassigned |
| BASE-081 | 8.1 Revocation behavior — approved | 269 | Frozen executions cannot be edited or completed. | Unassigned |
| BASE-082 | 8.1 Revocation behavior — approved | 270 | Already recorded execution data is retained. | Unassigned |
| BASE-083 | 8.1 Revocation behavior — approved | 271 | The athlete can view their frozen execution in read-only mode. | Unassigned |
| BASE-084 | 8.1 Revocation behavior — approved | 272 | The historical publication snapshot remains available to the athlete to understand the execution. | Unassigned |
| BASE-085 | 8.1 Revocation behavior — approved | 273 | No historical data is automatically deleted. | Unassigned |
| BASE-086 | 8.2 Coach access after revocation — approved | 283 | Relationship creation and acceptance dates. | Unassigned |
| BASE-087 | 8.2 Coach access after revocation — approved | 284 | Revocation date and actor. | Unassigned |
| BASE-088 | 8.2 Coach access after revocation — approved | 285 | Historical relationship states. | Unassigned |
| BASE-089 | 8.2 Coach access after revocation — approved | 286 | Invitation history. | Unassigned |
| BASE-090 | 8.2 Coach access after revocation — approved | 287 | Coach-owned source plans and publications, subject to the applicable data-retention policy. | Unassigned |
| BASE-091 | 8.2 Coach access after revocation — approved | 291 | Actual sets, repetitions, and loads recorded by the athlete. | Unassigned |
| BASE-092 | 8.2 Coach access after revocation — approved | 292 | Athlete-recorded RPE. | Unassigned |
| BASE-093 | 8.2 Coach access after revocation — approved | 293 | Athlete personal notes. | Unassigned |
| BASE-094 | 8.2 Coach access after revocation — approved | 294 | Execution revisions. | Unassigned |
| BASE-095 | 8.2 Coach access after revocation — approved | 295 | Other personal execution data. | Unassigned |
| BASE-096 | 8.3 Archiving and deletion are distinct | 305 | **Relationship revocation:** ends the Coach–Athlete relationship and changes access. | Unassigned |
| BASE-097 | 8.3 Archiving and deletion are distinct | 306 | **Athlete archival:** removes an athlete from operational lists without automatically deleting history. | Unassigned |
| BASE-098 | 8.3 Archiving and deletion are distinct | 307 | **Data deletion:** a separate process governed by an explicit retention/deletion policy. | Unassigned |
| BASE-099 | 9.1 General rules | 315 | UI visibility is not an authorization boundary. | Unassigned |
| BASE-100 | 9.1 General rules | 316 | Every protected operation must be checked server-side. | Unassigned |
| BASE-101 | 9.1 General rules | 317 | New tables must have Row Level Security enabled and tested. | Unassigned |
| BASE-102 | 9.1 General rules | 318 | Policies must validate the authenticated identity and the specific resource relationship. | Unassigned |
| BASE-103 | 9.1 General rules | 319 | The client must not be trusted to supply authoritative ownership identifiers. | Unassigned |
| BASE-104 | 9.1 General rules | 320 | Relationship revocation must immediately remove relationship-derived access. | Unassigned |
| BASE-105 | 9.1 General rules | 321 | Invitation acceptance and relationship activation must be transactional. | Unassigned |
| BASE-106 | 9.1 General rules | 322 | Cross-account access must be tested through direct API/database attempts, not only through UI tests. | Unassigned |

## 3. Recommended controlled re-baseline procedure

1. Product owner reviews the BASE inventory against the approved discovery record and confirms which statements are normative, explanatory, duplicated or superseded.
2. Product owner either supplies the original R-01–R-59 register or approves a controlled re-baseline that retires the unrecoverable legacy IDs.
3. If re-baselined, assign final requirement IDs in a new stable namespace/version and create a signed supersession/alias record. Do not assign R-01–R-59 by paragraph order.
4. Link each approved statement to priority/scope, user story, P2/P3/P4 design, verification ID, component, implementation task, dependency and ADR.
5. Update D-01–D-10 references that currently cite legacy IDs only after the new crosswalk is approved.
6. Mark the legacy IDs as Superseded/Unrecoverable only after approval; until then they remain GAP in the traceability baseline.

## 4. Decision required

**Recommended option:** approve a controlled re-baseline using the reviewed BASE inventory if the original approved R-01–R-59 register cannot be recovered. Preserve the existing narrative behavior; do not invent new behavior or force a one-to-one mapping to the missing IDs.

**Approval owner:** Product owner, with BA maintaining the crosswalk.  
**Implementation effect:** no affected identity/invitation implementation should be declared fully ready until the early requirements and D-01–D-03 references are reconciled.

## 5. Explicit non-claims

- BASE-001–BASE-106 are proposal identifiers only.
- No BASE identifier is approved or mapped to R-01–R-59.
- No product behavior is added by this extraction.
- This document does not authorize implementation, migration, testing or scope changes.



## 6. Controlled re-baseline disposition (2026-12-17)

**Status:** Adopted as the canonical early-requirement baseline by Product Owner instruction to proceed with the recommended solution. This supersedes Sections 3–5 above to the extent they describe the baseline as awaiting product-owner approval.

- BASE-001–BASE-106 are the canonical, stable identifiers for the extracted early normative statements.
- They are not aliases and do not claim one-to-one correspondence with legacy R-01–R-59.
- Legacy R-01–R-59 are retained as historical references with disposition **Unrecoverable / superseded by controlled baseline**; no missing source mapping is fabricated.
- The narrative source Sections 2–9 remains the provenance for these statements. The inventory must be treated as controlled baseline content, not as evidence that each statement has already passed independent legal, security or runtime verification.
- D-01–D-03 must be referenced by decision name and canonical BASE statement(s)/behavior. Any old R-ID citations are historical only until their exact intended statement is independently established.
- The traceability matrix must link each BASE row to design, journey, verification and implementation task references. A missing test or task link remains a traceability defect, not a reason to invent an alias.

The adoption decision authorizes requirements and design preparation only. It does not authorize implementation, executable migrations, deployment or testing claims.


**Identifier clarification:** `PD-UX-01`–`PD-UX-03` identify product decision gates. They are distinct from the P4 screen inventory IDs `UX-01`–`UX-24`.
