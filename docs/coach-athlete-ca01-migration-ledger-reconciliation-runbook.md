# CA-01 — Migration Ledger and Schema Provenance Reconciliation Runbook

**Status:** PREPARATION COMPLETE — REMOTE RECONCILIATION NOT EXECUTED  
**Assessment baseline:** 2026-12-18 read-only inventory  
**Target project:** `owtkzvphhapjdfibmebl` (PostgreSQL 17)  
**Related:** `docs/coach-athlete-ca01-ca02-environment-readiness.md`, `docs/supabase-critical-rls-remediation-plan.md`

## 1. Purpose and boundary

This runbook defines how to establish deterministic correspondence between tracked migration files, the remote Supabase migration ledger and the actual remote catalog. It also defines how to classify the overlapping JSONB and normalized Coach persistence surfaces without inferring data equivalence.

This is a reconciliation procedure, not authorization to change production. No migration repair, DDL, DML, schema pull, push, reset, table rename, data copy or cleanup is authorized by this document.

**Hard rule:** do not run `supabase db push` against the connected production project while either ledger discrepancy remains unresolved. Do not use production as a replay environment.

## 2. Confirmed baseline

### 2.1 Tracked migrations

| Tracked version | File |
|---|---|
| `20260709143000` | `20260709143000_billing_entitlements.sql` |
| `20260716220000` | `20260716220000_billing_entitlements_billing_details.sql` |
| `20260719220000` | `20260719220000_invite_promo_codes.sql` |
| `20260808220000` | `20260808220000_user_backups_storage.sql` |
| `20261003200000` | `20261003200000_coach_entities.sql` |
| `20261012120000` | `20261012120000_access_waitlist.sql` |
| `20261020085353` | `20261020085353_coach_entities_customer_maximal.sql` |

### 2.2 Remote ledger

| Remote version | Name | Initial classification |
|---|---|---|
| `20260709143000` | `billing_entitlements` | Exact version/name match |
| `20260716220000` | `billing_entitlements_billing_details` | Exact version/name match |
| `20260719220000` | `invite_promo_codes` | Exact version/name match |
| `20260808220000` | `user_backups_storage` | Exact version/name match |
| `20261003200000` | `coach_entities` | Exact version/name match |
| `20261020122505` | `coach_entities_customer_maximal` | Name/effect appear related; version mismatch |

The remote `public.access_waitlist` table exists, but version `20261012120000` is absent from the remote migration ledger. The remote `coach_entities_type_check` includes `customerMaximal`, but the ledger records the corresponding migration name under `20261020122505`, not tracked version `20261020085353`.

These observations establish discrepancies, not the historical cause or authorship of the remote objects.

## 3. Reconciliation principles

1. **Ledger identity and catalog state are separate evidence.** A table or constraint with a matching shape does not prove which SQL created it.
2. **Never replay a migration merely to make the ledger look complete.** Reapplying non-idempotent historical SQL can fail or mutate live objects.
3. **Never rewrite historical migration contents to fit production.** Preserve tracked migration files as immutable history unless a separately reviewed repository correction is required.
4. **Do not invent provenance.** If the original execution record, deployment log or exact SQL fingerprint is unavailable, classify provenance as unknown.
5. **Do not consolidate persistence models during ledger repair.** JSONB/normalized data lineage is a separate architecture investigation.
6. **Every remote mutation requires a separate explicit authorization** naming the exact operation and target project.
7. **No production mutation is needed to complete the read-only evidence phase.**

## 4. Required read-only evidence package

Before choosing any ledger repair action, capture and retain:

- Complete local migration filename list and SHA-256 checksum for every tracked migration.
- Complete remote migration history, including version, name and insertion timestamp.
- Full catalog snapshot for all objects touched by the seven tracked migrations: tables, columns/types/nullability/defaults, PK/FK/unique/check constraints, indexes, RLS flags/policies, grants, functions/triggers, Storage bucket/policies and relevant Auth/Edge Function metadata.
- Canonicalized definition comparison between each tracked migration's intended post-state and the remote catalog.
- Read-only data counts and non-sensitive structural checks only; do not export customer/profile payloads.
- Available Git history, PRs, deployment logs and operator records that could identify the original remote execution.
- A before-state snapshot and explicit list of objects that a proposed repair would affect.

The snapshot must identify capture time, project ref, PostgreSQL version, tool versions and query/source revision. Secrets and row payloads must not be included.

## 5. Discrepancy A — access_waitlist migration absent from remote ledger

### Evidence currently known

- Tracked file: `20261012120000_access_waitlist.sql`.
- Remote ledger has no `20261012120000` entry.
- Remote `public.access_waitlist` exists and has the expected broad column shape.
- Current catalog observations indicate RLS enabled and no anon/authenticated table grants.
- The mechanism that created the remote table is unknown.

### Investigation and decision path

| Step | Evidence / test | Decision |
|---|---|---|
| A1 | Compare every statement in the tracked migration with the exact remote table, generated expression, indexes, constraints, grants and RLS state. | Record exact match, harmless drift or material mismatch per object. |
| A2 | Search Git history, PRs, deployment records and operator notes for the original migration execution. | Record attributable provenance or explicitly retain `unknown`. |
| A3 | Determine whether any remote object exists that the migration would create/alter differently today. | Any unexplained/material difference is a stop condition. |
| A4 | Validate the proposed ledger operation against the pinned CLI version in a disposable copy. | Confirm exact command semantics and expected ledger delta without touching production. |
| A5 | Obtain explicit production authorization for the exact ledger-only operation, if justified. | No authorization means no remote repair. |

**Conditional disposition:** if the full remote catalog exactly matches the migration's intended post-state, the migration is proven to have been applied by reliable deployment evidence, and the CLI's ledger-only repair semantics have been validated in the disposable environment, a ledger-only mark-as-applied operation may be proposed. It must not execute the migration SQL. If provenance cannot be established, retain the discrepancy as an explicitly documented historical exception rather than fabricating certainty.

If catalog parity fails, do not mark the migration applied. Produce a reviewed object-level delta and a separate repair proposal. Do not push the migration to production as a shortcut.

## 6. Discrepancy B — coach_entities_customer_maximal timestamp mismatch

### Evidence currently known

- Tracked file version: `20261020085353`.
- Remote ledger version: `20261020122505`, name `coach_entities_customer_maximal`.
- Remote type CHECK includes `customerMaximal`.
- The migration names/effect are related, but version identity differs.

### Investigation and decision path

1. Compare the full tracked SQL with the exact remote CHECK constraint definition and any other statements in the migration.
2. Search Git history and deployment records for both timestamps and the migration name.
3. Determine whether `20261020122505` is a renamed/recreated migration, a separately authored equivalent migration, or an unexplained ledger entry.
4. Verify whether any later migration depends on either version.
5. Validate any ledger correction in the pinned disposable environment using the exact CLI version.

**Do not keep both versions marked applied.** The final ledger must contain one unambiguous canonical migration identity for this logical change, unless evidence demonstrates that the two versions represent distinct operations. If they are the same operation, the proposed repair must explicitly remove the incorrect ledger identity and record the tracked identity without re-executing the SQL. This is a ledger-only operation and requires separate production authorization.

If reliable provenance is unavailable, preserve the current remote ledger and document the mismatch as unresolved. Do not rename the tracked file or rewrite history solely to mirror an unexplained production timestamp.

## 7. Persistence provenance — separate from migration ledger

Remote inventory found populated records in both:

- `public.coach_entities` (JSONB entity store);
- normalized tables including `customers`, `workout_plans`, `customer_measurements`, `customer_exercise_records` and `custom_exercises`.

The tracked architecture guide and `AGENTS.md` describe `coach_entities` as the current cloud source of truth for Coach business entities. The remote normalized tables are also populated. This establishes coexistence, not which normalized tables are active, legacy, transitional or externally consumed.

### Required investigation

| Domain | Required evidence | Forbidden inference |
|---|---|---|
| Customer | Active app read/write call sites, UUID-to-composite-key mapping evidence, backend references | Matching IDs/names imply same Customer |
| Workout plan | Active repository paths, table writers, foreign keys and deployment history | Similar counts imply synchronized copies |
| Measurement | Read/write paths, ownership and correction semantics | Matching values imply same measurement |
| Custom exercise | Current Flutter repository path and any legacy/external consumers | Normalized table is safe to drop because current Flutter uses JSONB |
| Exercise records | Consumers, FK dependencies, data lifecycle | Zero/small count means unused |

For each domain, classify separately:
- **Current app source of truth**
- **Remote objects with active writers**
- **External consumers confirmed / not confirmed**
- **Historical provenance**
- **Data identity mapping**
- **Read/write ownership**
- **Deletion and retention semantics**

Use source code, deployed function configuration, database catalog and deployment records. Do not inspect personal row payloads unless a separately approved data-access task requires it.

### Decision boundary

The current repository evidence supports `coach_entities` as the app's documented cloud SoT. It does not establish that every normalized table is unused. Until active consumers and provenance are confirmed:
- preserve all normalized tables and rows;
- do not create synchronization, backfill, deduplication or consolidation jobs;
- do not add FKs between the two representations;
- do not change README architecture wording to imply a single exclusive physical store;
- keep CA-03/CA-04 logical contract independent of unresolved legacy data consolidation.

## 8. Proposed execution sequence after preparation

| Order | Task | Environment | Required evidence | Authorization |
|---|---|---|---|---|
| 1 | Capture complete local/remote snapshots | Read-only remote + local repo | Checksums and catalog diff | Existing read-only access |
| 2 | Investigate migration provenance | Git/deployment records | Evidence-backed mapping | None if read-only |
| 3 | Validate repair commands | Disposable local DB | Before/after ledger and catalog | Local disposable only |
| 4 | Review exact repair proposal | Documentation/PR | One-operation change plan and recovery | Project Owner review |
| 5 | Execute ledger-only repair, if justified | Production remote | Post-repair ledger and unchanged catalog | Separate explicit authorization |
| 6 | Re-inventory remote state | Read-only remote | Ledger parity and catalog diff | Read-only access |
| 7 | Record persistence provenance | Repository + external consumer inventory | Domain-by-domain evidence | Read-only access |

A production ledger repair must not be bundled with the Critical RLS migration, Coach–Athlete schema deployment, normalized data migration or any application release.

## 9. Stop conditions

Stop and leave CA-01 open if any of the following is true:

- The tracked SQL and remote catalog do not match exactly where the migration claims to have acted.
- The original migration provenance cannot be established and the proposed action would assert unverified history.
- The CLI repair behavior cannot be demonstrated in the pinned disposable environment.
- A repair would execute SQL, alter application objects, change data or apply pending migrations.
- The remote catalog changes between snapshot and proposed operation.
- A proposed operation would create duplicate migration identities or obscure a distinct historical change.
- Persistence consumers or identity mapping are being inferred from aggregate counts.

## 10. CA-01 acceptance criteria

CA-01 can be marked **LEDGER RECONCILED** only when:

- [ ] All tracked migration files are checksummed and mapped to remote ledger identities.
- [ ] Every mismatch has an evidence-backed disposition: repaired with authorization, proven equivalent and ledger-only reconciled, or explicitly accepted as a documented historical exception.
- [ ] No migration SQL was replayed on production as a ledger repair.
- [ ] Post-repair ledger and catalog snapshots are retained and compared.
- [ ] No unrelated schema/data/ACL changes occurred.
- [ ] JSONB/normalized persistence provenance is documented independently, or the remaining unknowns are explicitly accepted as out of scope for the bounded Coach–Athlete slice.
- [ ] The Critical RLS remediation remains separately gated and is not implicitly considered complete by ledger reconciliation.

**Current result:** CA-01 inventory is complete; ledger reconciliation and persistence provenance are not complete. This runbook closes the procedural/design gap, not the remote evidence gap.
