#!/usr/bin/env bash
# Runs every RTI-02 suite and evaluates the registry. Fails closed on missing evidence.
# Order: FND-01..04, CA34, CA09, outbox and GoTrue, read-only RLS-T01..04, then the Critical RLS
# suites. Those last ones change the schema that the Foundation assertions pin.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib.sh"
rti02_export_identity

bin="$(rti02_require_cli_version)"
"$SCRIPT_DIR/assert-local-target.sh" --require-db
summary="$RTI02_EVIDENCE_DIR/test-summary.txt"
: > "$summary"

record_suite() { printf '%s\n' "$1" | tee -a "$summary"; }
record_suite "RTI-02 harness plumbing summary"
record_suite "catalog_fingerprint=$(cat "$RTI02_EVIDENCE_DIR/replay-1.sha256" 2>/dev/null || echo missing)"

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
  fnd02_exit=0
  # rti02_run re-enables errexit, so "set +e" would not keep a failed assertion from ending this script.
  rti02_run fnd02-catalog-assertions psql "$db_url" -v ON_ERROR_STOP=1 -f "$fnd02_sql" >/dev/null || fnd02_exit=$?
fi
if [[ "$fnd02_exit" -eq 0 ]]; then
  fnd02_status="Pass"
fi
python3 - "$RTI02_EVIDENCE_DIR/fnd02-catalog-assertions.json" "$fnd02_status" "$RTI02_EVIDENCE_DIR/replay-1.sha256" "$fnd02_sql" <<'PY'
import hashlib, json, os, sys
from pathlib import Path
out, status, fingerprint_path, sql_path = sys.argv[1:]
sql = Path(sql_path)
payload = {
    "suite_id": "FND-02",
    "status": status,
    "commit_sha": os.environ["RTI02_COMMIT_SHA"],
    "pr_head_sha": os.environ["RTI02_PR_HEAD_SHA"],
    "baseline_kind": "migration-derived application catalog contract",
    "assertion_file": "supabase/harness/rti-02-fnd02-assertions.sql",
    "assertion_file_sha256": hashlib.sha256(sql.read_bytes()).hexdigest() if sql.is_file() else None,
    "clean_replay_catalog_fingerprint": Path(fingerprint_path).read_text().strip() if Path(fingerprint_path).is_file() else None,
    "evidence_log": "fnd02-catalog-assertions.log",
    "scope": [
        "exact public application table and column set",
        "RLS enabled on all fifteen migration-created public application tables",
        "exact tracked migration ledger including approved Coach-Athlete and CA-09 migrations",
        "required migration-defined indexes",
        "stored generated normalization columns",
        "approved coach_entities type check and composite primary key",
        "CA-09 inbox uniqueness, explicit failed outbox state and lifecycle event triggers"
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

# FND-04 runs the registry contract tests. The runner fails on a skipped test and writes its own evidence.
fnd04_status="Fail"
fnd04_json="$RTI02_EVIDENCE_DIR/fnd04-registry-tests.json"
rm -f "$fnd04_json"
set +e
python3 "$SCRIPT_DIR/test-foundation-suite-registry.py" --evidence "$fnd04_json" \
  --log-name fnd04-registry-tests.log > "$RTI02_EVIDENCE_DIR/fnd04-registry-tests.log" 2>&1
fnd04_test_exit=$?
set -e
if [[ "$fnd04_test_exit" -eq 0 && -s "$fnd04_json" ]]; then
  fnd04_status="Pass"
fi

# Writes the registry input. Ownership is repeated here on purpose: the registry rejects a suite
# whose owner, gate family or requirement differs from its own table.
write_registry_input() {
  python3 - "$1" "$2" "$RTI02_EVIDENCE_DIR" "$fnd01_status" "$fnd02_status" "$fnd03_status" "$fnd04_status" <<'PY'
import json, os, sys
from pathlib import Path
path, scope, evidence, *statuses = sys.argv[1:]

def entry(suite_id, status, artifact, gate_family, owner, requirement="mandatory"):
    return {"suite_id": suite_id, "gate_family": gate_family, "owner": owner, "requirement": requirement,
            "status": status, "evidence_artifact": artifact}

suites = [
    entry(suite_id, status, artifact, "foundation", "PR #360")
    for suite_id, status, artifact in zip(
        ["FND-01", "FND-02", "FND-03", "FND-04"], statuses,
        ["runtime-manifest.json", "fnd02-catalog-assertions.json", "fnd03-security-assertions.json",
         "fnd04-registry-tests.json"])
]
families = [
    ("coach-athlete", "PR #360", "mandatory", [
        "CA34-SCHEMA", "CA34-IDENTITY", "CA34-PRIVILEGE", "CA34-INVITATION", "CA34-ACCEPTANCE",
        "CA34-MAPPING", "CA34-BLOCK", "CA34-IDEMPOTENCY", "CA34-ATOMICITY", "CA34-CONCURRENCY"]),
    ("ca-09", "CA-09", "mandatory", [
        "CA09-PRODUCER", "CA09-DELIVERY", "CA09-INBOX", "CA09-SECURITY", "CA09-WORKER",
        "CA09-CONCURRENCY", "CA09-EDGE"]),
    ("outbox-producer", "PR #360", "mandatory", ["OUTBOX-01", "OUTBOX-08"]),
    ("outbox-delivery", "CA-09", "mandatory", [f"OUTBOX-{i:02d}" for i in range(2, 8)]),
    ("gotrue", "PR #360", "mandatory", [f"GOTRUE-{i:02d}" for i in range(1, 11)]),
    ("critical-rls-rollout", "PR #361", "deferred", [f"RLS-T{i:02d}" for i in range(1, 5)]),
    ("critical-rls", "PR #361", "mandatory", ["CRLS-BASELINE"] + [f"CRLS-{i:02d}" for i in range(1, 13)]),
]
for gate_family, owner, requirement, ids in families if scope == "all" else []:
    for suite_id in ids:
        artifact = f"{suite_id.lower()}.json"
        status = "Not Run"
        try:
            value = json.loads((Path(evidence) / artifact).read_text(encoding="utf-8"))
            if value.get("status") in {"Pass", "Partial", "Not Run", "Fail", "Blocked"}:
                status = value["status"]
        except (OSError, ValueError, AttributeError):
            status = "Not Run"
        suites.append(entry(suite_id, status, artifact, gate_family, owner, requirement))
with open(path, "w", encoding="utf-8") as f:
    json.dump({"commit_sha": os.environ["RTI02_COMMIT_SHA"], "pr_head_sha": os.environ["RTI02_PR_HEAD_SHA"],
               "mandatory_suites": suites}, f, indent=2)
    f.write("\n")
PY
}

# The Foundation gate is closed before any other suite runs. A failure is recorded and keeps the
# Critical RLS fixtures from being applied; the read-only and self-cleaning suites still run.
foundation_exit=0
write_registry_input "$RTI02_EVIDENCE_DIR/foundation-registry-input.json" foundation
python3 "$SCRIPT_DIR/foundation-suite-registry.py" --scope foundation \
  --input "$RTI02_EVIDENCE_DIR/foundation-registry-input.json" \
  --output "$RTI02_EVIDENCE_DIR/foundation-suite-results.json" \
  --evidence-dir "$RTI02_EVIDENCE_DIR" || foundation_exit=$?
record_suite "foundation_registry_exit=$foundation_exit"

# Full pgTAP run through the Supabase CLI over every executable suite. A failure is recorded and
# fails the run at the end, so the remaining suites still produce evidence.
mapfile -t pgtap_files < <(find "$RTI02_ROOT/supabase/tests" -type f -name '*.sql' ! -name 'coach_entities_rls.sql' 2>/dev/null | sort || true)
if [[ "${#pgtap_files[@]}" -eq 0 ]]; then
  record_suite "pgtap_full=Not Run (no executable pgTAP suite implemented)"
else
  set +e
  (cd "$RTI02_RUNTIME_ROOT" && rti02_run test-db "$bin" test db) >/dev/null
  pgtap_full_exit=$?
  set -e
  if [[ "$pgtap_full_exit" -eq 0 ]]; then
    record_suite "pgtap_full=Pass (${#pgtap_files[@]} files, supabase test db)"
  else
    record_suite "pgtap_full=Fail (${#pgtap_files[@]} files, supabase test db exit $pgtap_full_exit)"
  fi
fi

# CA-03/CA-04 suites run after FND-03 so test tooling never alters the catalog it pins.
set +e
bash "$SCRIPT_DIR/run-ca34-suites.sh"
ca34_exit=$?
set -e
record_suite "ca34_runner_exit=$ca34_exit"

set +e
bash "$SCRIPT_DIR/run-ca09-suites.sh"
ca09_exit=$?
set -e
record_suite "ca09_runner_exit=$ca09_exit"

set +e
bash "$SCRIPT_DIR/run-final-verification.sh"
final_verification_exit=$?
set -e
record_suite "final_verification_runner_exit=$final_verification_exit"

set +e
bash "$SCRIPT_DIR/run-critical-rls.sh"
critical_rls_exit=$?
set -e
record_suite "critical_rls_runner_exit=$critical_rls_exit"

write_registry_input "$RTI02_EVIDENCE_DIR/suite-registry-input.json" all
registry_exit=0
python3 "$SCRIPT_DIR/foundation-suite-registry.py" \
  --input "$RTI02_EVIDENCE_DIR/suite-registry-input.json" \
  --output "$RTI02_EVIDENCE_DIR/suite-results.json" \
  --evidence-dir "$RTI02_EVIDENCE_DIR" || registry_exit=$?

if [[ -s "$RTI02_EVIDENCE_DIR/suite-results.json" ]]; then
  python3 -c '
import json, sys
value = json.load(open(sys.argv[1], encoding="utf-8"))
for s in value["mandatory_suites"]:
    print(s["suite_id"] + "=" + s["effective_status"])
print("foundation_overall=" + value["foundation_overall"])
print("ca34_overall=" + value["ca34_overall"])
print("ca09_overall=" + value["ca09_overall"])
print("ca09_uncovered_test_ids=" + (",".join(value["ca09_uncovered_test_ids"]) or "none"))
print("outbox_producer_overall=" + value["outbox_producer_overall"])
print("outbox_delivery_overall=" + value["outbox_delivery_overall"])
print("gotrue_overall=" + value["gotrue_overall"])
print("critical_rls_overall=" + value["critical_rls_overall"])
print("critical_rls_rollout_overall=" + value["critical_rls_rollout_overall"])
print("critical_rls_production_remediation=" + value["critical_rls_production_remediation"])
print("ca02_final_closure=" + value["ca02_final_closure"])
print("unexpected_failure_suites=" + (",".join(value["unexpected_failure_suites"]) or "none"))
print("overall=" + value["overall_status"])
' "$RTI02_EVIDENCE_DIR/suite-results.json" | tee -a "$summary"
else
  for pair in "FND-01:$fnd01_status" "FND-02:$fnd02_status" "FND-03:$fnd03_status" "FND-04:$fnd04_status"; do
    record_suite "${pair/:/=}"
  done
  record_suite "overall=Blocked (registry rejected the input)"
fi

suites_overall="Pass"
for code in "$foundation_exit" "$registry_exit" "$final_verification_exit" "$ca34_exit" "$ca09_exit" "$critical_rls_exit" "${pgtap_full_exit:-1}"; do
  [[ "$code" -eq 0 ]] || suites_overall="Blocked"
done
record_suite "suites_overall=$suites_overall"
[[ "$suites_overall" == "Pass" ]]
