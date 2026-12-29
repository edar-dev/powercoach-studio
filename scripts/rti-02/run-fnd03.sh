#!/usr/bin/env bash
# FND-03 migration-derived security assertions; disposable local DB only.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib.sh"
rti02_export_identity

db_url="$(cat "$RTI02_EVIDENCE_DIR/.db_url")"
sql="$RTI02_ROOT/supabase/harness/rti-02-fnd03-security-assertions.sql"
log="$RTI02_EVIDENCE_DIR/fnd03-security-assertions.log"
out="$RTI02_EVIDENCE_DIR/fnd03-security-assertions.json"
status="Fail"
exit_code=1

if [[ -s "$sql" ]]; then
  if rti02_run fnd03-security-assertions psql "$db_url" -v ON_ERROR_STOP=1 -f "$sql" >"$log" 2>&1; then
    status="Pass"
    exit_code=0
  fi
fi

python3 - "$out" "$status" "$sql" "$RTI02_EVIDENCE_DIR/replay-1.sha256" <<'PY'
import hashlib, json, os, sys
from pathlib import Path
out, status, sql_path, fingerprint_path = sys.argv[1:]
sql = Path(sql_path)
fingerprint = Path(fingerprint_path)
payload = {
    "suite_id": "FND-03",
    "status": status,
    "commit_sha": os.environ["RTI02_COMMIT_SHA"],
    "pr_head_sha": os.environ["RTI02_PR_HEAD_SHA"],
    "baseline_kind": "pinned Supabase PostgreSQL 17 runtime default ACL baseline plus tracked migration deltas",
    "assertion_file": "supabase/harness/rti-02-fnd03-security-assertions.sql",
    "assertion_file_sha256": hashlib.sha256(sql.read_bytes()).hexdigest() if sql.is_file() else None,
    "clean_replay_catalog_fingerprint": fingerprint.read_text().strip() if fingerprint.is_file() else None,
    "evidence_log": "fnd03-security-assertions.log",
    "scope": [
        "effective anon/authenticated SELECT/INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER/MAINTAIN privilege matrix for the original application tables, plus service_role and coach_athlete_worker on the outbox, inbox and lifecycle tables",
        "CA-09 worker/recipient column privileges, policy inventory and function EXECUTE boundary",
        "pinned PostgreSQL 17.12 runtime baseline hashes for role memberships, schema ACLs, default privileges and complete function ACL/security catalog",
        "SECURITY DEFINER routine count, owner and fixed pg_catalog search_path assertions",
        "RLS enabled on all fifteen application tables and forced on the nine Coach-Athlete tables",
        "exact migration-defined public policy inventory, target roles, commands and user_id/auth.uid predicates",
        "Storage objects RLS and four user-backups policy roles, commands and bucket/folder/user predicates",
        "two authenticated synthetic users independently observe only their own billing, redemption, coupon-request and coach-entity rows",
        "authenticated coach_entities own-row INSERT/UPDATE/DELETE succeeds and cross-user INSERT/UPDATE/DELETE is denied or filtered",
        "all synthetic rows are rolled back"
    ],
    "function_security": {
        "tracked_migration_routine_ddl": "approved Coach-Athlete migrations create and alter application routines; complete owner, ACL and security configuration is pinned in the post-migration catalog digest",
        "catalog_evidence": "Complete function owner, ACL, SECURITY DEFINER, volatility and proconfig/search_path catalog is asserted against the pinned PostgreSQL 17.12 runtime baseline",
        "security_definer_assertion": "Exactly twenty-eight SECURITY DEFINER routines: three platform routines, five postgres-owned protected-schema helpers, two owner-to-worker helpers, thirteen user-facing RPCs and five CA-09 worker RPCs; ownership and fixed search_path are asserted by category",
        "assertion_boundary": "These are platform-runtime regression assertions, not application routine requirements; no platform ACL or function configuration is changed."
    },
    "schema_and_default_privileges": "Complete role membership, schema ACL and default privilege catalogs are asserted against retained PostgreSQL 17.12 runtime baseline hashes; no grants are changed.",
    "security_observations": [
        "The pinned local runtime baseline retains TRUNCATE, REFERENCES, TRIGGER and MAINTAIN for anon/authenticated on billing_entitlements, promo_redemptions and coupon_requests; anon/authenticated SELECT is filtered by the absence of anon policies.",
        "The pinned local runtime baseline retains TRUNCATE, REFERENCES, TRIGGER and MAINTAIN for authenticated on coach_entities in addition to intended CRUD.",
        "These privileges are asserted as observed baseline, not changed. RLS does not protect TRUNCATE; least-privilege remediation requires a separately reviewed migration and is outside this harness authorization."
    ],
    "evidence_status": status
}
Path(out).write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
PY

exit "$exit_code"
