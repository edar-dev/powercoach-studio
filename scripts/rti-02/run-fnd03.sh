#!/usr/bin/env bash
# FND-03 migration-derived security assertions; disposable local DB only.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib.sh"

db_url="$(cat "$RTI02_EVIDENCE_DIR/.db_url")"
sql="$RTI02_ROOT/supabase/harness/rti-02-fnd03-security-assertions.sql"
log="$RTI02_EVIDENCE_DIR/fnd03-security-assertions.log"
out="$RTI02_EVIDENCE_DIR/fnd03-security-assertions.json"
status="Fail"
exit_code=1

if [[ -s "$sql" ]]; then
  if rti02_run fnd03-security-assertions psql "$db_url" -v ON_ERROR_STOP=1 -f "$sql" >/dev/null; then
    status="Pass"
    exit_code=0
  fi
fi

python3 - "$out" "$status" "$sql" "$RTI02_EVIDENCE_DIR/replay-1.sha256" <<'PY'
import hashlib, json, sys
from pathlib import Path
out, status, sql_path, fingerprint_path = sys.argv[1:]
sql = Path(sql_path)
fingerprint = Path(fingerprint_path)
payload = {
    "suite_id": "FND-03",
    "status": status,
    "baseline_kind": "tracked-migration-derived effective privilege and RLS contract",
    "assertion_file": "supabase/harness/rti-02-fnd03-security-assertions.sql",
    "assertion_file_sha256": hashlib.sha256(sql.read_bytes()).hexdigest() if sql.is_file() else None,
    "clean_replay_catalog_fingerprint": fingerprint.read_text().strip() if fingerprint.is_file() else None,
    "evidence_log": "fnd03-security-assertions.log",
    "scope": [
        "effective anon/authenticated SELECT/INSERT/UPDATE/DELETE privilege matrix for all six application tables",
        "RLS enabled on all six application tables",
        "exact migration-defined public policy inventory, target roles, commands and user_id/auth.uid predicates",
        "Storage objects RLS and four user-backups policy roles, commands and bucket/folder/user predicates",
        "two authenticated synthetic users independently observe only their own billing, redemption, coupon-request and coach-entity rows",
        "all synthetic rows are rolled back"
    ],
    "function_security": {
        "tracked_migration_routine_ddl": "none of the seven tracked migrations creates or alters an application routine",
        "catalog_evidence": "function owner, ACL, SECURITY DEFINER, volatility and proconfig/search_path inventory is retained in the catalog snapshot",
        "assertion_boundary": "No platform-owned function ACL or search_path expectation is invented or changed."
    },
    "schema_and_default_privileges": "Captured for diagnostics; no exact assertion is made because tracked migrations do not define schema grants or ALTER DEFAULT PRIVILEGES.",
    "evidence_status": status
}
Path(out).write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
PY

exit "$exit_code"
