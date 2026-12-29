#!/usr/bin/env bash
# Critical RLS disposable verification (CRLS-BASELINE, CRLS-01..12). It creates and alters tables, so
# it runs last and only after the registry has accepted FND-01..04 for this commit.
# Local disposable runtime only. Does not apply production migrations.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib.sh"
rti02_export_identity

# Never reuse evidence from an earlier execution.
rm -f "$RTI02_EVIDENCE_DIR"/crls-*.{json,log} "$RTI02_EVIDENCE_DIR/critical-rls-summary.json" \
  "$RTI02_EVIDENCE_DIR"/critical-rls-catalog-{baseline,target,diff}.txt "$RTI02_EVIDENCE_DIR/critical-rls-verification.log"

"$SCRIPT_DIR/assert-local-target.sh" --require-db

if ! python3 - "$RTI02_EVIDENCE_DIR/foundation-suite-results.json" <<'PY'
import json, os, sys
try:
    value = json.load(open(sys.argv[1], encoding="utf-8"))
    accepted = (value["scope"] == "foundation" and value["overall_status"] == "Pass"
                and value["commit_sha"] == os.environ["RTI02_COMMIT_SHA"])
except (OSError, ValueError, KeyError, TypeError):
    accepted = False
sys.exit(0 if accepted else 1)
PY
then
  echo "Critical RLS suites refused: FND-01..04 are not accepted for $RTI02_COMMIT_SHA" >&2
  exit 1
fi

db_url="$(cat "$RTI02_EVIDENCE_DIR/.db_url")"
runtime_root="${RTI02_RUNTIME_ROOT:-$RTI02_ROOT}"

set +e
python3 "$SCRIPT_DIR/critical-rls-verification.py" \
  --db-url "$db_url" \
  --evidence-dir "$RTI02_EVIDENCE_DIR" \
  --runtime-root "$runtime_root" \
  --commit "$RTI02_COMMIT_SHA" \
  --pr-head "$RTI02_PR_HEAD_SHA" \
  >"$RTI02_EVIDENCE_DIR/critical-rls-verification.log" 2>&1
code=$?
set -e
rti02_redact < "$RTI02_EVIDENCE_DIR/critical-rls-verification.log" \
  > "$RTI02_EVIDENCE_DIR/critical-rls-verification.log.redacted"
mv "$RTI02_EVIDENCE_DIR/critical-rls-verification.log.redacted" \
  "$RTI02_EVIDENCE_DIR/critical-rls-verification.log"
rti02_record "exit=$code cmd=python3 scripts/rti-02/critical-rls-verification.py"
exit "$code"
