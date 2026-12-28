#!/usr/bin/env bash
# RTI-02 / CA-02 Foundation mandatory suite registry. Fails closed on missing evidence.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib.sh"

bin="$(rti02_require_cli_version)"
"$SCRIPT_DIR/assert-local-target.sh" --require-db
summary="$RTI02_EVIDENCE_DIR/test-summary.txt"
: > "$summary"

record_suite() { printf '%s\n' "$1" | tee -a "$summary"; }
record_suite "RTI-02 harness plumbing summary"
record_suite "catalog_fingerprint=$(cat "$RTI02_EVIDENCE_DIR/replay-1.sha256" 2>/dev/null || echo missing)"

# Preserve existing RTI-02 pgTAP discovery; do not treat commented recipes as tests.
mapfile -t pgtap_files < <(find "$RTI02_ROOT/supabase/tests" -type f -name '*.sql' ! -name 'coach_entities_rls.sql' 2>/dev/null | sort || true)
if [[ "${#pgtap_files[@]}" -eq 0 ]]; then
  record_suite "pgtap=Not Run (no executable pgTAP suite implemented)"
else
  rti02_run test-db "$bin" test db
  record_suite "pgtap=Run"
fi

# FND-01 passes only when the retained manifest is complete and identifies the
# actual PostgreSQL 17 runtime by immutable repository digest.
fnd01_status="Not Run"
if python3 - "$RTI02_EVIDENCE_DIR/runtime-manifest.json" <<'PY'
import json, re, sys
from pathlib import Path
p = Path(sys.argv[1])
required = {
    "commit_sha", "github_actions_run_id", "github_actions_run_attempt",
    "runner_os", "runner_arch", "docker_client_version", "docker_server_version",
    "supabase_cli_version", "supabase_cli_release_asset_sha256_verified",
    "postgres_container_id", "postgres_image_id", "postgres_image_repo_digest",
    "postgres_server_version", "postgres_server_version_num",
    "postgres_client_version", "postgres_client_package_version",
}
try:
    value = json.loads(p.read_text(encoding="utf-8"))
    missing = sorted(k for k in required if not value.get(k))
    digest_ok = bool(re.search(r"@sha256:[0-9a-f]{64}$", value["postgres_image_repo_digest"]))
    major_ok = str(value["postgres_server_version_num"]).startswith("17")
    if missing or not digest_ok or not major_ok:
        raise SystemExit(1)
except (OSError, KeyError, ValueError, TypeError):
    raise SystemExit(1)
PY
then
  fnd01_status="Pass"
fi

# FND-02 executes migration-derived catalog assertions against the disposable DB.
fnd02_status="Fail"
db_url="$(cat "$RTI02_EVIDENCE_DIR/.db_url")"
fnd02_sql="$RTI02_ROOT/supabase/harness/rti-02-fnd02-assertions.sql"
fnd02_log="$RTI02_EVIDENCE_DIR/fnd02-catalog-assertions.log"
fnd02_exit=1
if [[ -s "$fnd02_sql" ]]; then
  set +e
  rti02_run fnd02-catalog-assertions psql "$db_url" -v ON_ERROR_STOP=1 -f "$fnd02_sql" >/dev/null
  fnd02_exit=$?
  set -e
fi
if [[ "$fnd02_exit" -eq 0 ]]; then
  fnd02_status="Pass"
fi
python3 - "$RTI02_EVIDENCE_DIR/fnd02-catalog-assertions.json" "$fnd02_status" "$RTI02_EVIDENCE_DIR/replay-1.sha256" "$fnd02_sql" <<'PY'
import hashlib, json, sys
from pathlib import Path
out, status, fingerprint_path, sql_path = sys.argv[1:]
sql = Path(sql_path)
payload = {
    "suite_id": "FND-02",
    "status": status,
    "baseline_kind": "migration-derived application catalog contract",
    "assertion_file": "supabase/harness/rti-02-fnd02-assertions.sql",
    "assertion_file_sha256": hashlib.sha256(sql.read_bytes()).hexdigest() if sql.is_file() else None,
    "clean_replay_catalog_fingerprint": Path(fingerprint_path).read_text().strip() if Path(fingerprint_path).is_file() else None,
    "evidence_log": "fnd02-catalog-assertions.log",
    "scope": [
        "exact public application table and column set",
        "RLS enabled on all six migration-created public tables",
        "exact seven-version tracked migration ledger",
        "required migration-defined indexes",
        "stored generated normalization columns",
        "approved coach_entities type check and composite primary key"
    ],
    "platform_owned_schema_objects": "captured for diagnostics; not exact-pinned by this migration-derived assertion suite"
}
Path(out).write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
PY

# FND-03 executes migration-derived privilege/RLS assertions and two-user
# effective-role isolation probes against the disposable database.
fnd03_status="Fail"
set +e
bash "$SCRIPT_DIR/run-fnd03.sh"
fnd03_exit=$?
set -e
if [[ -s "$RTI02_EVIDENCE_DIR/fnd03-security-assertions.json" ]]; then
  fnd03_status="$(python3 - "$RTI02_EVIDENCE_DIR/fnd03-security-assertions.json" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as f:
    value=json.load(f)
status=value.get("status")
print(status if status in {"Pass","Fail","Partial","Not Run"} else "Fail")
PY
)"
fi

# FND-04 contract tests exercise success, missing/duplicate/unknown suites,
# invalid status, missing artifact, non-Pass status and unsafe artifact paths.
fnd04_status="Fail"
set +e
python3 "$SCRIPT_DIR/test-foundation-suite-registry.py" > "$RTI02_EVIDENCE_DIR/fnd04-registry-tests.log" 2>&1
fnd04_test_exit=$?
set -e
if [[ "$fnd04_test_exit" -eq 0 && -s "$RTI02_EVIDENCE_DIR/fnd04-registry-tests.log" ]]; then
  fnd04_status="Pass"
fi

python3 - "$RTI02_EVIDENCE_DIR/suite-registry-input.json" "$fnd01_status" "$fnd02_status" "$fnd03_status" "$fnd04_status" <<'PY'
import json, sys
path, *statuses = sys.argv[1:]
ids = ["FND-01", "FND-02", "FND-03", "FND-04"]
artifacts = [
    "runtime-manifest.json",
    "fnd02-catalog-assertions.json",
    "fnd03-security-assertions.json",
    "fnd04-registry-tests.log",
]
suites = [
    {"suite_id": suite_id, "status": status, "evidence_artifact": artifact}
    for suite_id, status, artifact in zip(ids, statuses, artifacts)
]
with open(path, "w", encoding="utf-8") as f:
    json.dump({"gate": "pr-361-critical-rls-disposable", "mandatory_suites": suites}, f, indent=2)
    f.write("\n")
PY

registry_exit=0
python3 "$SCRIPT_DIR/foundation-suite-registry.py" \
  --input "$RTI02_EVIDENCE_DIR/suite-registry-input.json" \
  --output "$RTI02_EVIDENCE_DIR/foundation-suite-results.json" \
  --evidence-dir "$RTI02_EVIDENCE_DIR" \
  --scope foundation || registry_exit=$?

for pair in "FND-01:$fnd01_status" "FND-02:$fnd02_status" "FND-03:$fnd03_status" "FND-04:$fnd04_status"; do
  record_suite "${pair/:/=}"
done

if [[ "$registry_exit" -ne 0 ]]; then
  record_suite "foundation_overall=Blocked"
  exit 1
fi

record_suite "foundation_overall=Pass"

# Critical RLS fixtures must not run until Foundation assertions have passed.
# FND-02 pins the exact six-table migration catalog; the disposable fixture is
# applied only after that baseline is proven.
crls_status="Fail"
set +e
bash "$SCRIPT_DIR/run-critical-rls.sh"
crls_exit=$?
set -e
if [[ "$crls_exit" -eq 0 && -s "$RTI02_EVIDENCE_DIR/critical-rls-summary.json" ]]; then
  crls_status="$(python3 - "$RTI02_EVIDENCE_DIR/critical-rls-summary.json" <<'PY'
import json, sys
value = json.load(open(sys.argv[1], encoding="utf-8"))
print(value.get("disposable_target_state", "Fail"))
PY
)"
fi

python3 - "$RTI02_EVIDENCE_DIR/suite-registry-input.json" "$RTI02_EVIDENCE_DIR/critical-rls-registry-input.json" <<'PY'
import json, sys
from pathlib import Path
foundation_path, crls_path = map(Path, sys.argv[1:])
foundation = json.loads(foundation_path.read_text(encoding="utf-8"))
if crls_path.is_file():
    crls = json.loads(crls_path.read_text(encoding="utf-8"))
else:
    crls = {"mandatory_suites": []}
suites = list(foundation.get("mandatory_suites") or []) + list(crls.get("mandatory_suites") or [])
payload = {
    "gate": "pr-361-critical-rls-disposable",
    "mandatory_suites": suites,
    "non_mandatory_suites": [
        {"suite_id": suite_id, "status": "Not Applicable", "owner": "pr-360"}
        for suite_id in (
            "CA34-SCHEMA", "CA34-IDENTITY", "CA34-PRIVILEGE", "CA34-INVITATION",
            "CA34-ACCEPTANCE", "CA34-MAPPING", "CA34-BLOCK", "CA34-IDEMPOTENCY",
            "CA34-ATOMICITY", "CA34-CONCURRENCY",
            "GOTRUE-01", "GOTRUE-02", "GOTRUE-03", "GOTRUE-04", "GOTRUE-05",
            "GOTRUE-06", "GOTRUE-07", "GOTRUE-08", "GOTRUE-09", "GOTRUE-10",
            "OUTBOX-01", "OUTBOX-08",
        )
    ] + [
        {"suite_id": f"OUTBOX-{i:02d}", "status": "Deferred", "owner": "ca-09"}
        for i in range(2, 8)
    ],
}
foundation_path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
PY

registry_exit=0
python3 "$SCRIPT_DIR/foundation-suite-registry.py" \
  --input "$RTI02_EVIDENCE_DIR/suite-registry-input.json" \
  --output "$RTI02_EVIDENCE_DIR/suite-results.json" \
  --evidence-dir "$RTI02_EVIDENCE_DIR" || registry_exit=$?

record_suite "critical_rls_disposable=$crls_status"
record_suite "critical_rls_production_remediation=Blocked"
record_suite "ca02_final_closure=Open"

if [[ "$registry_exit" -ne 0 ]]; then
  record_suite "mandatory_overall=Blocked"
  exit 1
fi

record_suite "mandatory_overall=Pass"
