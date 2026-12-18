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
| `20261020122505` | `20261020122505_coach_entities_customer_maximal.sql` |

### 2.2 Remote ledger

| Remote version | Name | Initial classification |
|---|---|---|
| `20260709143000` | `billing_entitlements` | Exact version/name match |
| `20260716220000` | `billing_entitlements_billing_details` | Exact version/name match |
| `20260719220000` | `invite_promo_codes` | Exact version/name match |
| `20260808220000` | `user_backups_storage` | Exact version/name match |
| `20261003200000` | `coach_entities` | Exact version/name match |
| `20261020122505` | `coach_entities_customer_maximal` | Name/effect appear related; version mismatch |

The remote `public.access_waitlist` table exists, but version `20261012120000` is absent from the remote migration ledger. The remote `coach_entities_type_check` includes `customerMaximal`, but the ledger records the corresponding migration name under `20261020122505`, not tracked version `20261020122505`.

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

- Tracked file version: `20261020122505`.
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


## 11. Evidence update — 2026-12-18 read-only follow-up

This section supersedes the initial uncertainty recorded in §§2, 6 and 10 where the new evidence below provides a stronger disposition.

### 11.1 `coach_entities_customer_maximal` — execution identity established

A direct read-only query of `supabase_migrations.schema_migrations` returned:

| Field | Remote value |
|---|---|
| version | `20261020122505` |
| name | `coach_entities_customer_maximal` |
| created_by | `a non-null creator identity` |
| statement_count | `1` |
| idempotency_key | `NULL` |

The stored statement contains the same operative DDL as the tracked migration: drop `coach_entities_type_check`, then recreate it with `customerMaximal` appended to the allowed values. The current remote constraint definition matches that post-state.

Git history independently shows the implementation commit `f5e21917c4272ebdc2c0251a106f6c332f96fc6b` created at `2026-10-20T12:24:53Z`; the remote migration version encodes `12:25:05` on the same date. This is consistent with the remote migration being applied immediately after the source commit. The matching stored SQL and actor metadata establish the migration identity; the timestamp proximity is corroborating chronology, not the sole proof.

**Disposition:** the remote ledger identity `20261020122505` is the canonical applied version. The original repository filename used `20261020085353`, which would remain a local-only migration and could be treated as pending by a future CLI push. The repository migration file has therefore been renamed to `20261020122505_coach_entities_customer_maximal.sql` without changing its SQL body. Documentation and the shared Dart row-contract comment now reference the canonical filename. No remote ledger or schema change was made.

### 11.2 `access_waitlist` — catalog parity established; ledger provenance unresolved

The complete remote migration history was inspected, including all six rows and their stored statement arrays. No row or stored statement references `access_waitlist` or version `20261012120000`.

The tracked migration is present in commit `6bab414ed257f525367fd299c008b5e67a2408f3` (`2026-10-12T09:53:40Z`). That commit contains the migration, the `request-access` Edge Function, the function configuration and the waitlist operational documentation. This establishes repository origin and intended deployment context, but not the exact remote execution channel or timestamp.

A read-only catalog comparison confirms the current remote `public.access_waitlist` post-state matches the tracked migration:

| Object | Expected from tracked SQL | Observed remotely | Result |
|---|---|---|---|
| Columns | id, email, generated email_normalized, name, note, status, timestamps, reviewed_at, reviewed_note | Same names, types, nullability, defaults and generated expression | Match |
| Primary key | `access_waitlist_pkey(id)` | Same | Match |
| CHECK | status in pending/approved/rejected | Same | Match |
| Index | unique pending email_normalized partial index | Same name, key and predicate | Match |
| Index | status + created_at DESC | Same name, key and ordering | Match |
| RLS | enabled | Enabled; not forced | Match |
| Policies | none | None | Match |
| Client ACL | revoke all from anon/authenticated | No anon/authenticated table privileges observed | Match |
| Server/owner ACL | owner and trusted service access | postgres owner and service_role privileges observed | Compatible |

The migration ledger contains no stored SQL for this table. Therefore the database shape is proven equivalent to the intended post-state, but the original application event remains unknown. The available evidence is consistent with direct SQL Editor execution or another out-of-band schema application; neither path is proven.

**Disposition:** do not replay the migration. The only safe repair candidate is a ledger-only mark-as-applied for version `20261012120000`, after its exact behavior is demonstrated using the pinned CLI in the CA-02 disposable environment and after a fresh production catalog snapshot. This operation requires separate explicit Project Owner authorization. If the owner elects not to repair the historical ledger, record and accept the missing entry as a permanent historical exception; do not silently claim full ledger parity.

### 11.3 Current CA-01 reconciliation matrix

| Item | Evidence-backed disposition | State |
|---|---|---|
| First five migrations | Exact version/name match in remote ledger | Reconciled |
| `coach_entities_customer_maximal` | Remote applied identity proven; tracked filename aligned to remote version | Repository aligned; remote unchanged |
| `access_waitlist` | Remote catalog matches migration; no ledger record or execution statement | Ledger-only repair pending CA-02 validation and explicit authorization, or accepted exception |
| JSONB vs normalized Coach persistence | Coexistence confirmed; per-domain provenance/consumer mapping not completed | Separate architecture investigation open |
| Critical RLS findings | Remediation contract exists; not applied | Separate security gate open |

**CA-01 status:** migration identity for the maximal change is reconciled. The waitlist ledger discrepancy is now reduced to a bounded ledger-only decision, not a schema replay. CA-01 remains OPEN until that decision is authorized and verified or formally accepted as a historical exception, and until the persistence-provenance boundary is explicitly dispositioned for this slice.

### 11.4 Safety and evidence limits

- All Supabase queries in this follow-up were SELECT-only catalog/history reads.
- No row payloads, user emails from waitlist rows, customer/profile content, Auth secrets or Storage objects were read.
- No DDL, DML, migration repair, migration apply, push, reset, branch creation, deployment or production mutation was performed.
- The remote schema and ledger may change after the capture; take a fresh snapshot immediately before any separately authorized repair.
- CA-02 must validate the exact CLI repair behavior. Do not infer CLI flags or use a production-target command from this document alone.


## 12. Superseding reconciliation summary — 2026-12-18

This section supersedes contradictory preliminary wording in §§2, 5 and 6. The evidence follow-up in §11 is authoritative.

### Canonical migration set

The repository branch now contains seven tracked migrations with the following versions:

- `20260709143000`
- `20260716220000`
- `20260719220000`
- `20260808220000`
- `20261003200000`
- `20261012120000`
- `20261020122505`

The last file is `20261020122505_coach_entities_customer_maximal.sql`. Its SQL body was preserved while its timestamp was aligned with the proven remote ledger identity. The shared catalog documentation and Dart row-contract comment were updated to reference the canonical filename.

### Final migration dispositions

| Migration | Remote ledger/catalog evidence | Repository disposition |
|---|---|---|
| First five versions | Exact version/name match | No change |
| `20261020122505` customer maximal | Remote row and stored SQL match the tracked DDL; remote CHECK matches | Canonical filename aligned |
| `20261012120000` access waitlist | No remote ledger row; remote catalog matches migration post-state | Do not replay; ledger-only repair candidate pending isolated command validation and explicit production authorization |

The previous §6 wording suggesting a second timestamp mismatch is superseded: after repository alignment, there is no separate `20261020085353` tracked migration. The canonical remote version is `20261020122505`.

### CA-01 closure boundary

The migration-file/ledger comparison has one remaining discrepancy: `access_waitlist`. Its original execution channel is unknown, so catalog parity must not be overstated as proof of deployment provenance.

CA-01 can be closed for the bounded Coach–Athlete implementation slice only after one of these explicit outcomes:
1. a separately authorized ledger-only repair is validated and verified; or
2. the Project Owner formally accepts the missing history row as a documented historical exception, with an explicit rule that no production replay occurs.

The broader JSONB/normalized persistence provenance remains a separate architecture investigation. For the Coach–Athlete slice, preserve both representations and do not infer data equivalence or deprecation.

## 13. Project Owner decision — accept `access_waitlist` ledger gap as historical exception — 2026-12-18

**Decision:** The Project Owner explicitly accepts the missing remote migration-history row for `20261012120000_access_waitlist` as a documented historical exception. This decision selects the exception path in §12; it does not authorize or request a production ledger repair.

### Accepted facts and rationale

- The remote `public.access_waitlist` table exists and its inspected columns, generated normalization expression, primary/check constraints, indexes, RLS state, policy absence and client grants match the tracked migration's intended post-state.
- The complete inspected remote migration history and stored migration statements contain no corresponding `20261012120000` row or SQL.
- The original execution channel/provenance remains unknown. Catalog parity is not treated as proof of when, by whom or through which channel the table was created.
- The repository migration remains tracked as historical source context. Its SQL must not be replayed against production to resolve the missing ledger row.

### Binding disposition

1. Record `20261012120000` as an **accepted historical ledger exception** in repository readiness and migration reconciliation records.
2. Do not execute `supabase migration repair`, `db push`, migration replay or any other production mutation to backfill the row under this decision.
3. Do not delete, rename, rewrite or otherwise alter the migration SQL solely to make the ledger appear aligned.
4. Preserve the observed remote catalog state; any future schema change must be a separately reviewed migration with its own forward-only rollout and verification.
5. If future evidence materially changes the provenance assessment, reopen this exception through an explicit Project Owner decision; do not silently repair history.
6. Treat the migration-ledger discrepancy as **closed by accepted exception for the bounded Coach–Athlete preparation scope**, not as exact ledger parity.

### Scope boundary

This decision closes only the `access_waitlist` migration-history disposition. It does not close the separate JSONB-versus-normalized persistence provenance investigation, the three Critical RLS findings, CA-02 runtime verification, Supabase Auth canonicalization proof, physical schema/RPC validation or any operational/privacy/capacity gate.

**Execution evidence:** decision recorded from Project Owner approval on 2026-12-18. No remote command, ledger repair, DDL/DML, migration apply, deployment or database mutation was executed as part of this decision.

## 14. Repository consumer evidence — JSONB and normalized Coach persistence — 2026-12-18

A repository-side consumer review was performed after the Project Owner accepted the `access_waitlist` ledger exception. This review is limited to tracked repository evidence; it does not inspect third-party clients, deployed SQL outside the repository, Edge Function runtime behavior or other external consumers.

### Confirmed tracked Flutter data path

The repository's declared architecture and implementation identify `public.coach_entities` as the cloud source of truth and Drift `LocalEntities` as a per-user cache:

- `AGENTS.md` declares Coach business entities in `public.coach_entities` JSONB, Drift as cache, authenticated user JWT access, and owner-scoped RLS.
- `docs/data-catalog.md` identifies `coach_entities` as the cloud SoT and lists the supported entity types, including customer, workoutPlan, measurement, customExercise, customerNote and customerMaximal.
- `lib/core/remote/coach_entities_remote.dart` defines `tableName = 'coach_entities'`; its list/upsert/soft-delete operations target that table.
- `lib/core/sync/offline_repository_support.dart` performs remote upsert before updating the Drift cache and replaces the local cache from pulled `coach_entities` rows.
- The tracked Customer, measurement, maximal, workout-plan, note and custom-exercise repositories instantiate `OfflineRepositorySupport(remote: CoachEntitiesRemote())`; the inspected implementations therefore use the JSONB path rather than direct PostgREST operations against the similarly named normalized tables.

### Migration inventory evidence

The tracked SQL migration directory contains seven migration files covering billing entitlements, promo codes, Storage backups, `coach_entities`, `access_waitlist` and the `customerMaximal` type extension. It contains no tracked CREATE/ALTER migrations for the remote normalized tables `customers`, `workout_plans`, `customer_measurements`, `customer_exercise_records` or `custom_exercises`.

### What this evidence does and does not establish

**Established:** the inspected current Flutter repository path uses `coach_entities` for the relevant Coach customer, workout, measurement and custom-exercise entities. The repository does not contain tracked SQL migrations that explain the origin of the normalized tables found in the remote inventory.

**Not established:** whether deployed Edge Functions, scheduled jobs, SQL functions, reporting/BI tools, legacy app versions, external integrations or other clients read/write the normalized tables; who created/populated them; whether they are still operationally required; or whether they contain records equivalent to JSONB entities.

### Required disposition

1. Preserve `coach_entities` and every normalized table. No table deletion, data migration, consolidation or equivalence assumption is authorized.
2. Keep normalized-table provenance and external-consumer inventory as a separate architecture/security investigation.
3. Before any normalized-table ACL/RLS change, identify all deployed functions, jobs, clients and external consumers, then validate the exact required role/privilege matrix.
4. The three Critical RLS findings remain open until their remediation plan's consumer preconditions and runtime security tests are satisfied. Repository-side absence of direct Flutter table access is not proof that no external consumer exists.

**CA-01 implication:** repository-side evidence narrows the active Flutter path to `coach_entities`, but does not close the broader persistence-provenance or Critical RLS gates. The accepted `access_waitlist` historical exception remains a separate, closed ledger disposition. No remote query or mutation was performed for this repository-side review.
