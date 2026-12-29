#!/usr/bin/env bash
# Critical RLS disposable verification. Runs only after FND-03 Pass.
# Local disposable runtime only. Does not apply production migrations.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib.sh"

"$SCRIPT_DIR/assert-local-target.sh" --require-db

fnd03_json="$RTI02_EVIDENCE_DIR/fnd03-security-assertions.json"
if [[ ! -s "$fnd03_json" ]]; then
  echo "Critical RLS suite refused: FND-03 evidence is missing" >&2
  exit 1
fi
fnd03_status="$(python3 - "$fnd03_json" <<'PY'
import json, sys
print(json.load(open(sys.argv[1], encoding="utf-8")).get("status", "missing"))
PY
)"
if [[ "$fnd03_status" != "Pass" ]]; then
  echo "Critical RLS suite refused: FND-03 status is $fnd03_status" >&2
  exit 1
fi

# Foundation catalog assertions must already have passed on the clean replay.
if [[ ! -s "$RTI02_EVIDENCE_DIR/fnd02-catalog-assertions.json" ]]; then
  echo "Critical RLS suite refused: FND-02 evidence is missing" >&2
  exit 1
fi

db_url="$(cat "$RTI02_EVIDENCE_DIR/.db_url")"
runtime_root="${RTI02_RUNTIME_ROOT:-$RTI02_ROOT}"
commit="${RTI02_COMMIT_SHA:-$(git -C "$RTI02_ROOT" rev-parse HEAD)}"

set +e
python3 "$SCRIPT_DIR/critical-rls-verification.py" \
  --db-url "$db_url" \
  --evidence-dir "$RTI02_EVIDENCE_DIR" \
  --runtime-root "$runtime_root" \
  --commit "$commit" \
  >"$RTI02_EVIDENCE_DIR/critical-rls-verification.log" 2>&1
code=$?
set -e
rti02_redact < "$RTI02_EVIDENCE_DIR/critical-rls-verification.log" \
  > "$RTI02_EVIDENCE_DIR/critical-rls-verification.log.redacted"
mv "$RTI02_EVIDENCE_DIR/critical-rls-verification.log.redacted" \
  "$RTI02_EVIDENCE_DIR/critical-rls-verification.log"
rti02_record "exit=$code cmd=python3 scripts/rti-02/critical-rls-verification.py"
exit "$code"
