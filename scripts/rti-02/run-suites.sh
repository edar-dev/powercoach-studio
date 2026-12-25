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

# FND-02 and FND-03 remain explicitly Not Run until the reviewed expected
# catalog and privilege/security baselines are implemented. Their status
# artifacts are retained so Not Run cannot be confused with missing execution.
fnd02_status="Not Run"
fnd03_status="Not Run"
python3 - "$RTI02_EVIDENCE_DIR/fnd02-catalog-assertions.json" "$RTI02_EVIDENCE_DIR/fnd03-security-assertions.json" <<'PY'
import json, sys
for path, suite_id, reason in [
    (sys.argv[1], "FND-02", "Reviewed expected catalog baseline and executable assertions are not yet implemented."),
    (sys.argv[2], "FND-03", "Reviewed privilege/RLS/function-security baseline and executable assertions are not yet implemented."),
]:
    with open(path, "w", encoding="utf-8") as f:
        json.dump({"suite_id": suite_id, "status": "Not Run", "reason": reason}, f, indent=2)
        f.write("\n")
PY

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
    json.dump({"mandatory_suites": suites}, f, indent=2)
    f.write("\n")
PY

registry_exit=0
python3 "$SCRIPT_DIR/foundation-suite-registry.py" \
  --input "$RTI02_EVIDENCE_DIR/suite-registry-input.json" \
  --output "$RTI02_EVIDENCE_DIR/suite-results.json" \
  --evidence-dir "$RTI02_EVIDENCE_DIR" || registry_exit=$?

for pair in "FND-01:$fnd01_status" "FND-02:$fnd02_status" "FND-03:$fnd03_status" "FND-04:$fnd04_status"; do
  record_suite "${pair/:/=}"
done

if [[ "$registry_exit" -ne 0 ]]; then
  record_suite "foundation_overall=Blocked"
  exit 1
fi

record_suite "foundation_overall=Pass"
