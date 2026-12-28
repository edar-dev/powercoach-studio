# PR #360 requirements and evidence register

**Date:** 2026-12-28
**PR:** #360, branch `feat/ca03-ca04-rti03-rti10`
**CA-02 Final Closure:** Open. This register does not mark it Pass.

Gate dispositions used by the registry:

| Disposition | Meaning |
|---|---|
| `pass` | Mandatory for PR #360 and passed with retained evidence |
| `deferred` | Recorded and still Blocked; owned by CA-09 or PR #361 |
| `required-but-not-run` | Mandatory for PR #360 and Not Run |
| `failed` | Mandatory suite failed, or a deferred suite was missing, failed, or marked Pass |
| `not-applicable` | Owned by another PR and not executed on PR #360 |

## Suite ownership

| Suite | Owner | PR #360 gate |
|---|---|---|
| FND-01..FND-04 | PR #360 | Mandatory |
| CA34-SCHEMA, CA34-IDENTITY, CA34-PRIVILEGE, CA34-INVITATION, CA34-ACCEPTANCE, CA34-MAPPING, CA34-BLOCK, CA34-IDEMPOTENCY, CA34-ATOMICITY, CA34-CONCURRENCY | PR #360 | Mandatory |
| GOTRUE-01..GOTRUE-10 | PR #360 | Mandatory |
| OUTBOX-01, OUTBOX-08 | PR #360 | Mandatory producer assertions |
| OUTBOX-02..OUTBOX-07 | CA-09 | Deferred; never Pass on this PR |
| RLS-T01..RLS-T04 | PR #361 cross-reference | Deferred on PR #360; not this PR's mandatory gate |
| CRLS-BASELINE, CRLS-01..CRLS-12 | PR #361 | Not applicable to PR #360 |

## Register

PR #360 evidence is run [52389668182](https://github.com/edar-dev/powercoach-studio/actions/runs/52389668182), artifact `18090316476`. The registry overall result for this PR's mandatory scope is Pass. CA-02 Final Closure remains Open.

| Requirement ID | Owning PR / workstream | Test suite | Evidence artifact | Commit SHA | Result | Dependency | Remaining blocker |
|---|---|---|---|---|---|---|---|
| CA-02 Foundation | PR #360 | FND-01..FND-04 | artifact `18090316476`: `runtime-manifest.json`, `fnd02-catalog-assertions.json`, `fnd03-security-assertions.json`, `fnd04-registry-tests.log` | head `74e39113970b054d379ec624c174e8f5c8e5b83d`; run `52389668182` tested merge commit `e3f3edf81af72e45c3a630412df0355d399a4a01` | Pass | Pinned disposable runtime | None inside this PR |
| CA-03/CA-04 database behavior | PR #360 | CA34 suites | artifact `18090316476`: `ca34-*.json` | same run and head | Pass | FND suites | None inside this PR |
| GoTrue local integration | PR #360 | GOTRUE-01..GOTRUE-10 | artifact `18090316476`: `gotrue-01.json`..`gotrue-10.json` | same run and head | Pass | Disposable GoTrue | Hosted Auth remains unverified |
| Outbox producer | PR #360 | OUTBOX-01, OUTBOX-08 | artifact `18090316476`: `outbox-01.json`, `outbox-08.json` | same run and head | Pass | Acceptance RPC | None for the producer |
| Outbox delivery and consumer | CA-09 | OUTBOX-02..OUTBOX-07 | artifact `18090316476`: `outbox-02.json`..`outbox-07.json` | same run and head | Deferred / Blocked | CA-09 consumer, in-app persistence and routing | Delivery is not implemented |
| Critical RLS baseline on PR #360 | PR #360 records; PR #361 owns target state | RLS-T01..RLS-T04 | artifact `18090316476`: `rls-t01.json`..`rls-t04.json` | same run and head | Deferred / Blocked | PR #361 | Target-state suites are not this PR's gate |
| Critical RLS disposable target state | PR #361 | FND-01..04, CRLS-BASELINE, CRLS-01..CRLS-12 | artifact `18089256517` | head `4d746c997361db3c95a3c8fe05d178108f1e616f`; run `52388553862` tested merge commit `8b614419271c20ababb26fcc0c5b1596c8c3c48d` | Pass on the disposable runtime | PR #361 | Not applicable as a PR #360 suite |
| Critical RLS production remediation | PR #361 | hosted rollout, not executed here | artifact `18089256517`, `critical-rls-summary.json` | `4d746c997361db3c95a3c8fe05d178108f1e616f` | Blocked | Separate production authorization | Hosted remediation is not complete |
| External consumer inventory | PR #361 / Project Owner | RLS-T01 on PR #360 remains deferred | PR #361 doc `docs/critical-rls-disposable-verification.md` | `4d746c997361db3c95a3c8fe05d178108f1e616f` | Incomplete | Owner confirmation of deployed consumers | Repository search is not an inventory |
| DDL provenance | Project Owner | none | no tracked `CREATE TABLE` for the legacy tables | searched at `2fa317d70f4e2cc6ad4aa64e7e401b153dac218a` and all fetched refs | Incomplete | Original DDL source | See `docs/pr-360-critical-rls-ddl-provenance.md` |
| CA-02 Final Closure | CA-02 | all CA-02 gates | this register | — | Open | Foundation, implementation-linked verification, Critical RLS production remediation | Not Pass |

PR #361 retained evidence, read from run [52388553862](https://github.com/edar-dev/powercoach-studio/actions/runs/52388553862) and artifact [18089256517](https://github.com/edar-dev/powercoach-studio/actions/runs/52388553862/artifacts/18089256517), head `4d746c997361db3c95a3c8fe05d178108f1e616f`:

- mandatory suites FND-01..04, CRLS-BASELINE and CRLS-01..12: Pass
- disposable target-state verification: Pass
- hosted production remediation: Blocked
- CA-02 Final Closure: Open
- external consumer inventory: incomplete; PR #361 states that the repository and Edge Function search is not proof that no external consumer exists
- DDL provenance: incomplete

## DDL provenance summary

No tracked migration, EF migration file, historical branch, or documentation file in this repository contains the original `CREATE TABLE` statements for `public.custom_exercises`, `public.audit_events`, `public.idempotency_records`, `public.customer_exercise_records` or `public.customers`. Partial column notes exist in `docs/supabase-critical-rls-remediation-plan.md`. Those notes are not a complete DDL source. Missing columns and constraints were not guessed. The Project Owner must supply the original DDL or authorize a hosted catalog export. Details: `docs/pr-360-critical-rls-ddl-provenance.md`.
