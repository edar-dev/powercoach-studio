# CA-01 / CA-02 — Repository Evidence and Environment Readiness Assessment

**Assessment date:** 2026-12-18  
**Repository:** edar-dev/powercoach-studio  
**Branch reviewed:** feature/coach-athlete-schema-draft  
**PR:** #347  
**Assessment type:** Read-only repository inspection; no live database connection  
**Status:** Repository-side preliminary inventory complete; remote parity and disposable runtime remain unverified.

## 1. Executive result

The repository contains a Supabase project configuration, seven timestamped SQL migrations, one manual SQL RLS checklist, and eight Edge Function directories. The project reference in `supabase/config.toml` matches the project reference embedded in `.env.example`. The repository does not pin the Supabase CLI or PostgreSQL major version, does not declare a local DB version in the Supabase config, and does not provide an automated Supabase migration/test workflow.

**CA-01 is not passed:** this assessment cannot inspect the remote project's migration history, actual schema, grants, RLS policies, functions, Storage state or drift. A repository manifest is not evidence of remote parity.

**CA-02 is not passed:** no pinned disposable PostgreSQL/Supabase runtime, reproducible reset procedure or clean migration replay has been evidenced.

## 2. Repository inventory observed

### 2.1 Supabase configuration

- Configuration file: `supabase/config.toml`.
- Project reference: `owtkzvphhapjdfibmebl`.
- The same project reference is present in the configured Supabase URL in `.env.example`.
- Config declares Auth site/redirect URLs, API enabled, Storage vector disabled, and Edge Function JWT settings.
- Config does not declare `[db]` / `major_version`, local database ports, seed configuration, migration schema settings or a CLI version.
- No service-role credential was found in the inspected tracked configuration. The publishable/anon client key in `.env.example` is not a service-role secret and is intentionally not reproduced in this report.

### 2.2 Tracked SQL migrations

Seven files are present under `supabase/migrations`:

| Timestamp | File | Scope |
|---|---|---|
| 2026-07-09 14:30 | `20260709143000_billing_entitlements.sql` | Billing entitlement table, RLS and write restrictions |
| 2026-07-16 22:00 | `20260716220000_billing_entitlements_billing_details.sql` | Billing cadence/price/currency columns |
| 2026-07-19 22:00 | `20260719220000_invite_promo_codes.sql` | Promo codes, redemptions, coupon requests and entitlement source |
| 2026-08-08 22:00 | `20260808220000_user_backups_storage.sql` | Private `user-backups` bucket and owner-folder Storage policies |
| 2026-10-03 20:00 | `20261003200000_coach_entities.sql` | Owner-scoped `public.coach_entities`, JSONB payload, RLS and authenticated CRUD grants |
| 2026-10-12 12:00 | `20261012120000_access_waitlist.sql` | Access waitlist, generated normalized email, no client grants |
| 2026-10-20 08:53:53 | `20261020085353_coach_entities_customer_maximal.sql` | Adds `customerMaximal` to entity type check |

This is a repository-side list only. It does not prove that these seven migrations are the complete, applied or ordered remote migration history.

### 2.3 Existing Customer persistence and deletion implications

The migration `20261003200000_coach_entities.sql` defines:

- `public.coach_entities` primary key: `(user_id, type, id)`;
- Customer as a permitted `type` value;
- Customer content stored in `payload jsonb`;
- `deleted boolean not null default false` for soft deletion;
- Authenticated owner-scoped SELECT/INSERT/UPDATE/DELETE grants and RLS policies.

The migration therefore supports the app's soft-delete convention, but it does not make hard deletion impossible at database permission level. The accompanying RLS test notes that the app uses soft delete, while the policy itself permits an owner to hard-delete their own row. This is material to PD-UX-06: the final invitation-to-Customer reference must survive Customer hard deletion long enough for acceptance to atomically invalidate the relevant Pending invitation group. A cascading FK from invitation to Customer would violate that behavior.

The Customer identity is a text `id` scoped by owner and type, not a standalone UUID Customer table. Any future relational mapping design must account for the actual composite key and cannot assume a Customer UUID FK.

### 2.4 Existing tests and automation

- Only one file exists under `supabase/tests`: `coach_entities_rls.sql`.
- Its SQL assertions are entirely commented examples/manual instructions. It is not an executable pgTAP or automated test suite.
- The checklist describes two authenticated users and anon access, but contains no automated setup/assertion harness.
- The inspected `.github/workflows` directory contains Flutter CI, screenshot QA, PR labeling, privacy pages, uptime and Vercel deployment workflows. No Supabase migration replay, local Supabase stack, SQL lint, pgTAP or PostgreSQL concurrency workflow was found.
- The Flutter CI workflow does not provision PostgreSQL/Supabase and does not execute `supabase/tests`.
- README pins Flutter 3.35.6, but no equivalent Supabase CLI or PostgreSQL major version pin was found in the inspected root/config/workflow files.
- No tracked Docker Compose/local Supabase runtime manifest was present in the repository root inventory.

## 3. Documentation inconsistency requiring correction

The README's Architecture section currently says Supabase is used for authentication only. That statement conflicts with tracked migrations and the repository's operational instructions:
- `public.coach_entities` is explicitly described as cloud source of truth for Coach business entities;
- billing entitlements and promo/waitlist tables exist;
- private user backup Storage policies exist;
- `AGENTS.md` describes remote `coach_entities` writes.

This is a documentation inconsistency, not evidence that any remote object is absent. Correct the README architecture wording in a separate documentation change after the Project Owner confirms the intended current architecture baseline. Do not silently infer that Supabase is Auth-only.

## 4. CA-01 evidence register

| Evidence item | Repository evidence | Remote evidence | Status |
|---|---|---|---|
| Project reference | Config and env URL agree | Must verify connected project identity | Partial |
| Migration files | Seven tracked migrations enumerated | Applied migration history not inspected | Open |
| Tables/columns/constraints | Partial source SQL available | Actual remote catalog not inspected | Open |
| Grants and RLS | Migration intent visible | Actual role grants/policies not inspected | Open |
| Functions/triggers | Edge Function directories enumerated; SQL functions not inventoried remotely | Remote function catalog/logs not inspected | Open |
| Storage buckets/policies | user-backups migration intent visible | Actual buckets/objects/policies not inspected | Open |
| Drift | No repo-only proof possible | Requires remote catalog vs repository diff | Open |
| Customer lifecycle | Soft-delete field plus owner hard-delete permission visible in migration | Actual app/runtime and remote behavior still needs confirmation | Partial |

Required read-only remote inventory after Supabase connection:
1. Confirm project reference and environment (production/staging/development) with the Project Owner.
2. Enumerate applied migration history and compare it with the seven tracked files.
3. Inventory schemas, tables, columns, PKs, unique constraints, FKs, indexes, triggers and extensions.
4. Inventory table/sequence/function grants, RLS enablement and policies by role.
5. Inventory SQL functions, Edge Functions and relevant configuration.
6. Inventory Storage buckets, public/private flags and object policies.
7. Produce a deterministic drift report. Do not apply or repair any difference during inventory.

## 5. CA-02 readiness register

| Requirement | Evidence observed | Status |
|---|---|---|
| Supabase CLI version pinned | None found | Open |
| PostgreSQL major version pinned | None found in Supabase config | Open |
| Local Supabase runtime manifest | None found | Open |
| Reproducible reset/seed procedure | None found | Open |
| Clean migration replay | Not executed | Open |
| Automated RLS/pgTAP tests | No executable Supabase test suite found | Open |
| Independent-session concurrency harness | None found | Open |
| CI migration/test job | None found | Open |

CA-02 closure requires the Project Owner to approve a disposable environment strategy, pin the Supabase CLI and PostgreSQL versions, provide a repeatable reset procedure, replay every migration from an empty database, and run executable SQL/RLS/concurrency tests. A production database must not be used as the disposable test target.

## 6. Access and safety boundary

No Supabase database connector was connected during this assessment. GitHub repository access does not confer database access. The Supabase connector must be connected and the Project Owner must confirm the intended project/environment before any remote inspection.

After connection, the next operation is strictly read-only inventory. Do not create a database branch, alter project settings, apply migrations, run DDL/DML, modify Storage, deploy functions or change Auth settings without a separate explicit authorization.

## 7. Recommended next sequence

1. Connect the Supabase project integration and confirm the project reference/environment.
2. Perform CA-01 read-only remote inventory and publish a sanitized drift report.
3. Resolve the README architecture wording discrepancy against the approved architecture baseline.
4. Pin the Supabase CLI and PostgreSQL major version for CA-02.
5. Prepare a disposable local Supabase/PostgreSQL runtime and reset procedure.
6. Replay the seven repository migrations from empty state; record failures and runtime versions.
7. Replace the commented RLS checklist with executable assertions and add independent-session concurrency tests for the invite-first contract.
8. Only after evidence is recorded, finalize the physical schema and migration design for CA-03/CA-04.

**No implementation authorization is implied.** This report records repository facts and environment gaps only.
