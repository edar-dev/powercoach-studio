# Coach–Athlete — CA-03/CA-04 verification and traceability matrix

**Status:** D-06 stores the acceptance outbox intent as `in_app`. Delivery remains deferred to CA-09 and is not implemented. D-09 residual risk: logout invalidates the GoTrue session and refresh token, but an already issued access JWT remains usable by PostgREST until expiry. CA-03/CA-04 remain **not fully integrated or release-ready** while delivery, hosted parity and Critical RLS stay open (§5).  
**Date:** 2026-12-28  
**Runtime:** disposable local Supabase stack only — Supabase CLI 3.7.0, `public.ecr.aws/supabase/postgres:17.12.0.009`, PostgreSQL 17.12, exact tracked migration replay  
**Sources:** `coach-athlete-ca03-ca04-implementation-contract.md` (ID-016–ID-039, §§4–6), `coach-athlete-ca03-ca04-rti-implementation-package.md` (AC-*, §§3–9), `coach-athlete-verification-and-cursor-handover.md` (ID-001–ID-015, INV-*, SEC-*, IDEM-*), `coach-athlete-ca02-disposable-runtime-verification-contract.md` §6.4 (races)

A requirement is **Pass** only when every mapped test passed on the pinned runtime; **Partial** when the core behavior passed but a mapped assertion failed; **Blocked** when a defect prevents the required behavior; **Not Run** when no executable test exists in this slice. Critical RLS remediation is a separate gate and is not covered here.

## 1. Mandatory suites

| Suite ID | Implementation | Kind | Scope |
|---|---|---|---|
| FND-01..FND-04 | `scripts/rti-02/run-suites.sh`, `run-fnd03.sh`, registry tests | catalog / registry | CA-02 Foundation (unchanged semantics) |
| CA34-SCHEMA | `supabase/tests/coach_athlete_schema.sql` | pgTAP | physical schema, constraints, RLS/grant posture |
| CA34-IDENTITY | `supabase/tests/ca34_identity.sql` | pgTAP | Auth-anchored identity, direct-DML denial, helper ACLs, email change |
| CA34-PRIVILEGE | `supabase/tests/ca34_rpc_privileges.sql` | pgTAP | protected-schema boundary; every RPC invoked as anon/authenticated |
| CA34-INVITATION | `supabase/tests/ca34_invitation_lifecycle.sql` | pgTAP | create/list/inbox/resend/revoke/reject, expiry, immutability |
| CA34-ACCEPTANCE | `supabase/tests/ca34_acceptance.sql` | pgTAP | verified acceptance, PD-UX-04/06/07, outbox and audit, mapping conflicts |
| CA34-MAPPING | `supabase/tests/ca34_mapping_lifecycle.sql` | pgTAP | archive/reactivate, cardinality, privacy, backstops |
| CA34-BLOCK | `supabase/tests/ca34_block.sql` | pgTAP | PD-UX-08 block history and enforcement |
| CA34-IDEMPOTENCY | `supabase/tests/ca34_idempotency.sql` | pgTAP | replay/conflict/scope for every mutating RPC |
| CA34-ATOMICITY | `supabase/tests/ca34_atomicity.sql` | pgTAP + in-transaction fault triggers | AC-TX-01 rollback of all writes |
| CA34-CONCURRENCY | `scripts/rti-02/ca34-concurrency.py` | independent PostgreSQL sessions | 12 race scenarios with barrier and lock-wait proof |

Shared fixtures: `supabase/tests/helpers/ca34_fixtures.psql` (temporary functions/tables inside each suite transaction; every pgTAP suite ends with `ROLLBACK`). The concurrency suite commits synthetic rows under per-scenario UUID prefixes and deletes them before and after each scenario.

Each suite writes `ca34-<id>.json` (status, executed test list, pass/fail counts, commit SHA, PR head SHA, runtime version, timestamps, covered test IDs), a sanitized log and, for pgTAP, the TAP stream. `scripts/rti-02/foundation-suite-registry.py` fails closed: a missing or duplicate suite is rejected; a Pass with missing, empty or inconsistent evidence is rejected; Not Run, Fail, Blocked or invalid evidence keep the overall result non-green.

## 2. Result on the pinned disposable runtime

| Suite | Result |
|---|---|
| FND-01, FND-02, FND-03, FND-04 | Pass |
| CA34-SCHEMA | Pass 21/21 |
| CA34-IDENTITY | Pass 32/32 |
| CA34-PRIVILEGE | Pass 23/23 |
| CA34-INVITATION | Pass 44/44 |
| CA34-ACCEPTANCE | Pass 32/32 |
| CA34-MAPPING | Pass 23/23 |
| CA34-BLOCK | Pass 18/18 |
| CA34-IDEMPOTENCY | Pass 22/22 |
| CA34-ATOMICITY | Pass 14/14 |
| CA34-CONCURRENCY | Pass 12/12 scenarios |
| Exact replay, second replay fingerprint | passed, identical, empty catalog diff |
| Registry before the 2026-12-28 extension | foundation Pass, CA34 Pass, overall Pass |
| Registry with final verification suites | PR #360 mandatory suites are the gate. OUTBOX-02..07 and RLS-T01..04 stay visible as deferred/Blocked and are not Pass. CA-02 Final Closure remains Open. |

CI evidence for D-06: database run [52323341376](https://github.com/edar-dev/powercoach-studio/actions/runs/52323341376), PR head `41ca7c80b2cbc88b0b8daf228ce4d07f385bd94a`, merge commit `156aa5887c6f2d453d402b0ecdf1e72658221c5c`, artifact `18061128172`. FND-01..04 and all CA34 suites passed. OUTBOX-01 and OUTBOX-08 passed with the acceptance intent on `in_app`. OUTBOX-02..07 and RLS-T01..04 remained Blocked, so the registry overall result stayed Blocked.

CI evidence for the pushed head is recorded in the PR description and the RTI-02 harness guide.

## 3. Defects found by the suites

| ID | Defect | Fix | Verified by | Status |
|---|---|---|---|---|
| D-0 | Every SECURITY DEFINER RPC failed with `42501 permission denied for schema auth` | Identity through `coach_athlete_auth_context()`, token bytes through `coach_athlete_generate_delivery_token()`, SHA-256 through core `pg_catalog.sha256()`; owner keeps no USAGE on `auth`/`extensions` | CA34-PRIVILEGE 1–23 | Resolved |
| D-1 | Same-key retry of accept/block could not replay once the first call made the invitation terminal | After locks and identity/token checks, a completed receipt (actor, operation, key) is looked up before the Pending check: same hash replays (acceptance re-reads the current authorized relationship), different hash conflicts | CA34-IDEMPOTENCY 9–17; CONCURRENCY C3, C12 | Resolved |
| D-2 | Successful acceptance persisted no outbox intent | One `coach_athlete_invitation_accepted` intent (`resource_type='relationship'`, payload `{relationship_id}`, no secret) in the acceptance transaction. D-06 later set that intent's channel to `in_app`. | CA34-ACCEPTANCE; IDEMPOTENCY; ATOMICITY 9; CONCURRENCY C3 | Resolved |
| D-3 | PD-UX-06/07/08 committed rejections persisted no audit event | One `invitation_invalidated` audit row (outcome = reason, empty metadata) in the same transaction as invalidation and receipt | CA34-ACCEPTANCE 18–25; BLOCK 12–13; ATOMICITY 10–12 | Resolved |
| D-4 | Archive refused by an Active relationship returned `active_relationship_exists` | Returns `relationship_must_be_revoked_first`; mapping and relationship unchanged | CA34-MAPPING 1–3 | Resolved |
| D-5 | Reactivating a missing mapping returned `customer_unavailable` and wrote audit + receipt | NULL-safe owner comparison (`IS DISTINCT FROM`), consistent with archive | CA34-MAPPING 8–12 | Resolved |

## 4. Traceability

| Test ID | Requirement | RPCs / tables | Suite (test) | Status |
|---|---|---|---|---|
| ID-001 | Profile Auth link NOT NULL (RTI §3.1 supersedes the nullable draft) | `athlete_profiles` | CA34-IDENTITY 1 | Pass |
| ID-002 / ID-011 | Accepted invite reuses an existing Auth-linked profile | accept | CA34-ACCEPTANCE 10 | Pass |
| ID-003 | One Auth user cannot link a second profile | `athlete_profiles` | CA34-IDENTITY 2–3; SCHEMA 9 | Pass |
| ID-004 / ID-016 | Pending invite stores Customer context; no profile/mapping | create | CA34-INVITATION 1–4; SCHEMA 12 | Pass |
| ID-005 | Another Coach's Customer rejected generically | create | CA34-INVITATION 15 | Pass |
| ID-006 | Soft-deleted Customer rejected | create | CA34-INVITATION 14 | Pass |
| ID-007 / ID-021 | One non-archived mapping per Coach/Athlete | accept, reactivate | CA34-ACCEPTANCE 29; MAPPING 16, 19 | Pass |
| ID-008 / ID-009 | Athlete/Coach profile edits | — | not in slice (no profile attributes) | Not Run |
| ID-010 / ID-027 | Email change after acceptance keeps identity | accept | CA34-IDENTITY 28–29 | Pass |
| ID-012 | First acceptance creates exactly one profile | accept | CA34-ACCEPTANCE 1–5; ATOMICITY 2 | Pass |
| ID-013 | Concurrent acceptances cannot duplicate profile/relationship | accept | CA34-CONCURRENCY C1, C2, C3 | Pass |
| ID-014 | No discovery/claim of another profile by email | accept | CA34-IDENTITY 23–25 | Pass |
| ID-015 / INV-002 | Unverified Auth email cannot accept | accept, inbox | CA34-IDENTITY 30–31 | Pass |
| ID-017 | Customer soft/hard deleted after invite | accept | CA34-ACCEPTANCE 17–20 | Pass |
| ID-018 | Ownership transfer; new owner does not inherit | accept | CA34-ACCEPTANCE 21 | Pass |
| ID-019 | Exact archived mapping reactivated in place | accept, reactivate | CA34-ACCEPTANCE 27; MAPPING 14 | Pass |
| ID-020 | Customer mapped to another Athlete fails closed | accept | CA34-ACCEPTANCE 28 | Pass |
| ID-022 / INV-023 | Existing Active relationship rejects acceptance, group Invalidated, audited | accept | CA34-ACCEPTANCE 23–25; ATOMICITY 11 | Pass |
| ID-023 / INV-021 | Same-email concurrent acceptance by different Coaches | accept | CA34-CONCURRENCY C1 | Pass |
| ID-024 / INV-019 | Different-email acceptances serialize on Auth-user lock | accept | CA34-CONCURRENCY C4; ACCEPTANCE 7 | Pass |
| ID-025 / INV-009 | One Pending per Coach/Customer (sequential and concurrent) | create | CA34-INVITATION 9–12, 41; CONCURRENCY C5 | Pass |
| ID-026 / INV-017 | Email change before acceptance | accept | CA34-IDENTITY 26–27 | Pass |
| ID-028 / IDEM-001 | Same key + payload → same logical result | all mutating RPCs | CA34-IDEMPOTENCY 1–2, 5, 7–10, 13, 15–18; CONCURRENCY C3, C12 | Pass |
| ID-029 / IDEM-002 | Same key + different payload → conflict, no side effect | create, revoke, accept, block | CA34-IDEMPOTENCY 3, 6, 11, 14 | Pass |
| ID-030 / INV-004 | Expired invite: Expired committed, no identity writes | accept, revoke, resend, block | CA34-ACCEPTANCE 15–16; INVITATION 33–34; BLOCK 15 | Pass |
| ID-031 | Customer delete race vs acceptance (both orders) | accept, `coach_entities` | CA34-CONCURRENCY C7, C8; ACCEPTANCE 20 | Pass |
| ID-032 | Mapping archive/reactivation race | reactivate | CA34-CONCURRENCY C9; MAPPING 4–5, 14 | Pass |
| ID-033 / SEC-008 | Direct client DML denied | all tables | CA34-IDENTITY 9–14; MAPPING 23; BLOCK 18; SCHEMA 15–16 | Pass |
| ID-034 | No existence disclosure via errors/lists/inbox | accept, archive, reactivate, lists | CA34-ACCEPTANCE 13; IDENTITY 31–32; INVITATION 42–44; MAPPING 7–12 | Pass |
| ID-035 | Mapped blocked target: generic unavailable, no invitation | create | CA34-BLOCK 8 | Pass |
| ID-036 | Unmapped blocked target: acceptance invalidates group (`coach_blocked`), audited | create, accept | CA34-BLOCK 9, 11–13; ATOMICITY 12 | Pass |
| ID-037 | Block vs mapped creation/acceptance race | block, accept | CA34-CONCURRENCY C10, C11 | Pass |
| ID-038 | Direct block access / cross-Coach probing denied | blocks table, create | CA34-BLOCK 10, 18 | Pass |
| ID-039 | Block from verified Pending invitation | block, reject | CA34-BLOCK 1–6; CONCURRENCY C12 | Pass |
| INV-001 | Create with seven-day expiry, immutable context | create | CA34-INVITATION 1–4 | Pass |
| INV-003 | Different verified email cannot accept/reject | accept, reject | CA34-ACCEPTANCE 11, 13–14; INVITATION 32 | Pass |
| INV-005 | Revoke makes token unusable; secret cleared | revoke, accept | CA34-INVITATION 25–28 | Pass |
| INV-006 | Reject: terminal, Coach notified, no identity writes | reject | CA34-INVITATION 30–31 | Pass |
| INV-007 | Competing same-email invitations coexist | create | CA34-INVITATION 22 | Pass |
| INV-008 | Winner Accepted, same-email competitors Invalidated | accept | CA34-ACCEPTANCE 6, 8; CONCURRENCY C1 | Pass |
| INV-011 | Self-invitation rejected | accept | CA34-ACCEPTANCE 26 | Pass |
| INV-013 | Block keeps an existing Active relationship | block | CA34-BLOCK 14; CONCURRENCY C11 | Pass |
| INV-014 / INV-015 | `lower(btrim())` normalization; no alias folding | create, accept | CA34-INVITATION 7–8; ACCEPTANCE 30 | Pass |
| INV-016 | Immutable recipient/token/context | invitations trigger | CA34-INVITATION 35–38 | Pass |
| INV-020 | Creation racing acceptance for the same email | create, accept | CA34-CONCURRENCY C6 | Pass |
| INV-022 | Customer unavailable at acceptance, audited | accept | CA34-ACCEPTANCE 17–22; ATOMICITY 6, 10 | Pass |
| IDEM-003 / IDEM-004 | Replay after revocation re-reads the current projection; nothing protected disclosed | accept | CA34-IDEMPOTENCY 12 | Pass |
| SEC-001 | anon denied (tables and all 10 RPCs) | all | CA34-IDENTITY 9; PRIVILEGE 14–15; INVITATION 20 | Pass |
| SEC-002 / SEC-009 | Cross-tenant operations denied | all RPCs | CA34-PRIVILEGE 18–20; INVITATION 25, 32; MAPPING 6, 11 | Pass |
| SEC-003 | Athlete publication/execution isolation | — | outside CA-03/CA-04 | Not Run |
| SEC-004 | Actor derived from Auth context; no spoofable argument | all RPCs | CA34-IDENTITY 21; PRIVILEGE 7, 17, 23 | Pass |
| SEC-005 | Helpers not executable by PUBLIC/anon/authenticated/service_role | helpers | CA34-IDENTITY 15–19; PRIVILEGE 1–3, 12–13 | Pass |
| SEC-006 | Fixed search_path resists shadowing | DEFINER routines | CA34-IDENTITY 20; PRIVILEGE 12, 21 | Pass |
| SEC-007 | Storage object URL bypass | Storage | outside slice (Storage policies verified by harness) | Not Run |
| RPC-PRIV | Owner has no USAGE on auth/extensions/vault; direct access fails; helper path works | all RPCs, helpers | CA34-PRIVILEGE 1–11, 16 | Pass |
| AC-INV-03 | Token SHA-256 only; ciphertext worker-only; crypto end to end | create, resend, accept | CA34-INVITATION 5, 24; PRIVILEGE 8, 10, 21–22 | Pass |
| AC-INV-08 | Success writes profile, mapping, relationship, transitions, audit and outbox together | accept | CA34-ACCEPTANCE 1–9; ATOMICITY 9 | Pass |
| AC-MAP-04 | Archive refused while relationship Active (`relationship_must_be_revoked_first`) | archive | CA34-MAPPING 1–3 | Pass |
| AC-TX-01 | Fault after intermediate writes rolls back everything | all mutating RPCs | CA34-ATOMICITY 1–14 | Pass |
| AC-BLOCK-06 | No unblock / block-list surface | catalog | CA34-BLOCK 16–17 | Pass |
| CA-02 §6.4 race 7 | No deadlock under global lock order | all race scenarios | CA34-CONCURRENCY (deadlock check in C1–C12) | Pass |

## 5. Not executable here (explicit)

- **Supabase Auth service canonicalization** (contract §11): the CA34 suites insert synthetic `auth.users` rows. The separate GOTRUE suites exercise the local GoTrue service (§6). Hosted Auth settings are **Not Run**.
- **Outbox delivery:** acceptance stores one `in_app` intent. No consumer delivers it. Delivery is deferred to CA-09 and is not implemented. OUTBOX-02..07 remain **Blocked**. See `coach-athlete-outbox.md`.
- **D-09 residual risk:** logout deletes the GoTrue session and invalidates the refresh token. An already issued access JWT remains usable by PostgREST until it expires. Authentication behavior was not changed.
- **Hosted parity:** no hosted database was accessed. See `coach-athlete-hosted-compatibility-runbook.md`; hosted compatibility is **not claimed**.
- **D-01 external Customer hard-delete actors:** hard delete is simulated by the owning role in the database only.
- **Critical RLS remediation:** separate gate on PR #361. Final retained evidence: head `4d746c997361db3c95a3c8fe05d178108f1e616f`, run `52388553862`, artifact `18089256517`. Disposable target-state Pass; hosted production remediation Blocked; CA-02 Final Closure Open. RLS-T01..04 on this PR stay deferred and Blocked.

## 6. Final verification suites — 2026-12-28

| Suite | Scope | Result on disposable runtime |
|---|---|---|
| GOTRUE-01 | Signup creates an Auth user; duplicate and malformed signup | Pass |
| GOTRUE-02 | Email verification through local Mailpit; invalid and reused tokens | Pass |
| GOTRUE-03 | Login and session issuance | Pass |
| GOTRUE-04 | JWT claims, `auth.uid()` and `coach_athlete_auth_context()` | Pass |
| GOTRUE-05 | Verified and unverified email; metadata cannot confirm email | Pass |
| GOTRUE-06 | Email normalization, alias, mismatch and email change | Pass |
| GOTRUE-07 | Expired and invalid tokens | Pass |
| GOTRUE-08 | Logout invalidates the session and refresh token | Pass, with the observation below |
| GOTRUE-09 | RPCs with real JWTs; anonymous denial; user isolation | Pass |
| GOTRUE-10 | Payload or metadata cannot forge identity | Pass |
| OUTBOX-01, OUTBOX-08 | Acceptance creates one `in_app` intent; replay creates no second event | Pass |
| OUTBOX-02..OUTBOX-07 | Consumer recognition, template, validation, recipient, message, retry and recovery | Blocked |
| RLS-T01..RLS-T04 | Critical RLS inventory, target state, application regression and rollout | Blocked |

**D-09 residual risk (GOTRUE-08):** logout invalidates the GoTrue session and the refresh token. An already issued access JWT remains usable by PostgREST until expiration. The local tests record PostgREST HTTP 200 after logout. Authentication and RPC behavior were not changed. This risk stays open for hosted review.

GOTRUE-05: GoTrue does not issue a password session to an unverified user. To exercise the RPC's own verification check, that test sends a locally signed JWT for the unverified subject through PostgREST. All other authenticated flows use tokens issued by GoTrue.
