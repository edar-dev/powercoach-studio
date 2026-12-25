#!/usr/bin/env bash
# RTI-02 / CA-02 Foundation suite registry. Missing or Not Run mandatory suites fail closed.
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

# Preserve the existing RTI-02 pgTAP discovery behavior, but never confuse it
# with the broader CA-02 Foundation catalog/security suites.
mapfile -t pgtap_files < <(find "$RTI02_ROOT/supabase/tests" -type f -name '*.sql' ! -name 'coach_entities_rls.sql' 2>/dev/null | sort || true)
if [[ "${#pgtap_files[@]}" -eq 0 ]]; then
  record_suite "pgtap=Not Run (no executable pgTAP suite implemented)"
else
  rti02_run test-db "$bin" test db
  record_suite "pgtap=Run"
fi

fnd01_status="Not Run"
if [[ -s "$RTI02_EVIDENCE_DIR/runtime-manifest.json" ]]; then fnd01_status="Pass"; fi

# These suites deliberately remain Not Run until their expected catalogs,
# privilege matrices and executable assertions are reviewed and implemented.
# A green RTI-02 replay must not be mistaken for FND-02/FND-03 completion.
fnd02_status="Not Run"
fnd03_status="Not Run"
# The registry is present, but its controlled failure-path validation is not yet
# retained as evidence; therefore FND-04 is not promoted to Pass.
fnd04_status="Partial"

python3 - "$RTI02_EVIDENCE_DIR/suite-results.json" "$fnd01_status" "$fnd02_status" "$fnd03_status" "$fnd04_status" <<'PY'
import json, sys
path, *statuses = sys.argv[1:]
ids = ["FND-01", "FND-02", "FND-03", "FND-04"]
suites = [{"suite_id": i, "status": s} for i, s in zip(ids, statuses)]
overall = "Pass" if all(x["status"] == "Pass" for x in suites) else "Blocked"
with open(path, "w", encoding="utf-8") as f:
    json.dump({"registry_version": 1, "overall_status": overall, "mandatory_suites": suites}, f, indent=2)
    f.write("\n")
PY

for pair in "FND-01:$fnd01_status" "FND-02:$fnd02_status" "FND-03:$fnd03_status" "FND-04:$fnd04_status"; do
  record_suite "${pair/:/=}"
done
record_suite "foundation_overall=Blocked"

if [[ "$fnd01_status" != "Pass" || "$fnd02_status" != "Pass" || "$fnd03_status" != "Pass" || "$fnd04_status" != "Pass" ]]; then
  echo "CA-02 Foundation mandatory suite registry is incomplete; refusing a green result." >&2
  exit 1
fi
