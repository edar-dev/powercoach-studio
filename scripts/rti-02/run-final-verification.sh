#!/usr/bin/env bash
# Outbox (producer and consumer), GoTrue and read-only Critical RLS evidence on the disposable local stack.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib.sh"

"$SCRIPT_DIR/assert-local-target.sh" --require-db
bin="$(rti02_require_cli_version)"
db_url="$(cat "$RTI02_EVIDENCE_DIR/.db_url")"
export RTI02_COMMIT_SHA="${RTI02_COMMIT_SHA:-$(git -C "$RTI02_ROOT" rev-parse HEAD)}"
export PYTHONDONTWRITEBYTECODE=1

# Never reuse evidence from an earlier execution.
for i in 01 02 03 04 05 06 07 08; do rm -f "$RTI02_EVIDENCE_DIR/outbox-$i.json" "$RTI02_EVIDENCE_DIR/outbox-$i.log"; done
for i in 01 02 03 04 05 06 07 08 09 10; do rm -f "$RTI02_EVIDENCE_DIR/gotrue-$i.json" "$RTI02_EVIDENCE_DIR/gotrue-$i.log"; done
for i in 01 02 03 04; do rm -f "$RTI02_EVIDENCE_DIR/rls-t$i.json" "$RTI02_EVIDENCE_DIR/rls-t$i.log"; done

overall=0
run_one() {
  local label="$1"; shift
  local code=0
  set +e
  "$@" 2>&1 | rti02_redact | tee "$RTI02_EVIDENCE_DIR/$label-runner.log"
  code=${PIPESTATUS[0]}
  set -e
  rti02_record "exit=$code cmd=$label"
  record_exit "$label" "$code"
}

record_exit() {
  printf '%s=%s\n' "$1" "$2" >> "$RTI02_EVIDENCE_DIR/final-verification-exits.txt"
}

: > "$RTI02_EVIDENCE_DIR/final-verification-exits.txt"
run_one outbox python3 "$SCRIPT_DIR/outbox-integration.py" --db-url "$db_url" \
  --runtime-root "$RTI02_RUNTIME_ROOT" --cli "$bin" --evidence-dir "$RTI02_EVIDENCE_DIR"
run_one gotrue python3 "$SCRIPT_DIR/gotrue-integration.py" --db-url "$db_url" \
  --runtime-root "$RTI02_RUNTIME_ROOT" --cli "$bin" --evidence-dir "$RTI02_EVIDENCE_DIR"
run_one critical-rls python3 "$SCRIPT_DIR/critical-rls-baseline.py" --db-url "$db_url" --evidence-dir "$RTI02_EVIDENCE_DIR"

# A runner that crashed after writing passing artifacts must not leave a green result.
python3 - "$RTI02_EVIDENCE_DIR" <<'PY' || overall=1
import json, sys
from pathlib import Path
root = Path(sys.argv[1])
prefixes = {"outbox": "outbox-", "gotrue": "gotrue-", "critical-rls": "rls-t"}
bad = False
for line in (root / "final-verification-exits.txt").read_text().splitlines():
    label, code = line.split("=")
    if code == "0":
        continue
    statuses = []
    for p in root.glob(prefixes[label] + "*.json"):
        try:
            statuses.append(json.loads(p.read_text()).get("status"))
        except (OSError, ValueError):
            statuses.append("Fail")
    if not statuses or all(s == "Pass" for s in statuses):
        print(f"{label} runner exited {code} without recording a non-passing suite", file=sys.stderr)
        bad = True
sys.exit(1 if bad else 0)
PY
# Deferred PR #361 suites stay visible as Blocked. They do not fail this runner. A mandatory suite that is missing or not Pass does.
python3 - "$RTI02_EVIDENCE_DIR" <<'PY' || overall=1
import json, sys
from pathlib import Path
root = Path(sys.argv[1])
mandatory = [f"gotrue-{i:02d}.json" for i in range(1, 11)] + [f"outbox-{i:02d}.json" for i in range(1, 9)]
deferred = [f"rls-t{i:02d}.json" for i in range(1, 5)]
bad = False
for name in mandatory:
    path = root / name
    try:
        status = json.loads(path.read_text()).get("status")
    except (OSError, ValueError):
        status = "missing"
    if status != "Pass":
        print(f"{name} is mandatory and not Pass: {status}", file=sys.stderr)
        bad = True
for name in deferred:
    path = root / name
    try:
        status = json.loads(path.read_text()).get("status")
    except (OSError, ValueError):
        status = "missing"
    if status != "Blocked":
        print(f"{name} must remain visible as Blocked, got {status}", file=sys.stderr)
        bad = True
sys.exit(1 if bad else 0)
PY
exit "$overall"
