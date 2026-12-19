# RTI-02 — Local migration/runtime harness

**Status:** Implemented harness for local/disposable verification only.  
**Authorization:** D-04 / `docs/coach-athlete-rti-02-migration-runtime-harness-task.md`.  
**Does not authorize:** RTI-03, CA-03/CA-04 schema, hosted operations, migration repair, or release.

This document is the developer/CI invocation guide. Execution evidence belongs in the RTI-02 report for the exact commit.

## Pins

| Item | Value |
|---|---|
| Supabase CLI | `3.7.0` (`tool/rti-02/cli-pin.env`) |
| PostgreSQL major | `17` (`supabase/config.toml` `[db] major_version`) |
| Seed | Disabled for replay (`[db.seed] enabled = false`) |
| Runner | GitHub-hosted `ubuntu-latest` via `.github/workflows/rti-02-database-harness.yml` |

The workflow is intentionally **not** a required branch-protection check.

## Invocation

```bash
bash scripts/rti-02/install-cli.sh
bash scripts/rti-02/run-harness.sh
```

Manual pieces:

```bash
bash scripts/rti-02/assert-local-target.sh              # static checks
bash scripts/rti-02/assert-local-target.sh --require-db # live loopback + PG17 proof
bash scripts/rti-02/inventory-migrations.sh
bash scripts/rti-02/teardown.sh
```

## Safety

Destructive commands run only after `assert-local-target.sh --require-db` proves:

- CLI version equals the pin
- no hosted flags, production secrets, or `supabase/.temp/project-ref`
- `supabase status` database host is loopback
- live `SHOW server_version` is PostgreSQL 17
- a local Docker container publishes the inspected port

Project ref, CLI defaults, and absence of `supabase link` are not accepted as proof.

## Out of scope / Not Run by this harness

- Coach–Athlete tables, RPCs, RLS, grants
- pgTAP catalog/RLS assertion suites
- Independent-session Coach–Athlete races
- Hosted `migration repair`, `db push`, `supabase link`

`scripts/rti-02/run-suites.sh` records those suites as **Not Run**.
