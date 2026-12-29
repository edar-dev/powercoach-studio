#!/usr/bin/env bash
# CA-03/CA-04 (CA34) mandatory suites against the disposable local database.
# Each suite writes ca34-<id>.json (machine-readable result), a sanitized log and,
# for pgTAP suites, the raw TAP stream. Exit status is non-zero unless every suite
# passes; the registry is the authority for the overall classification.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib.sh"

"$SCRIPT_DIR/assert-local-target.sh" --require-db
db_url="$(cat "$RTI02_EVIDENCE_DIR/.db_url")"
export RTI02_COMMIT_SHA="${RTI02_COMMIT_SHA:-$(git -C "$RTI02_ROOT" rev-parse HEAD)}" RTI02_PR_HEAD_SHA="${RTI02_PR_HEAD_SHA:-}"

# Never reuse evidence from an earlier execution.
rm -f "$RTI02_EVIDENCE_DIR"/ca34-*.{json,log,tap}

# Stable suite IDs. Order matters only for readability; each suite is isolated.
CA34_PGTAP_SUITES=(
  "CA34-SCHEMA:supabase/tests/coach_athlete_schema.sql"
  "CA34-IDENTITY:supabase/tests/ca34_identity.sql"
  "CA34-PRIVILEGE:supabase/tests/ca34_rpc_privileges.sql"
  "CA34-INVITATION:supabase/tests/ca34_invitation_lifecycle.sql"
  "CA34-ACCEPTANCE:supabase/tests/ca34_acceptance.sql"
  "CA34-MAPPING:supabase/tests/ca34_mapping_lifecycle.sql"
  "CA34-BLOCK:supabase/tests/ca34_block.sql"
  "CA34-IDEMPOTENCY:supabase/tests/ca34_idempotency.sql"
  "CA34-ATOMICITY:supabase/tests/ca34_atomicity.sql"
)

overall=0
rti02_run_pgtap_suites "${CA34_PGTAP_SUITES[@]}" || overall=1

# Independent-session concurrency suite (separate PostgreSQL backends).
set +e
python3 "$SCRIPT_DIR/ca34-concurrency.py" --db-url "$db_url" \
  --out "$RTI02_EVIDENCE_DIR/ca34-concurrency.json" \
  --log "$RTI02_EVIDENCE_DIR/ca34-concurrency.log" > /dev/null 2>&1
concurrency_code=$?
set -e
if [[ -f "$RTI02_EVIDENCE_DIR/ca34-concurrency.log" ]]; then
  rti02_redact < "$RTI02_EVIDENCE_DIR/ca34-concurrency.log" > "$RTI02_EVIDENCE_DIR/ca34-concurrency.log.tmp"
  mv "$RTI02_EVIDENCE_DIR/ca34-concurrency.log.tmp" "$RTI02_EVIDENCE_DIR/ca34-concurrency.log"
fi
rti02_record "exit=$concurrency_code cmd=ca34-concurrency.py (CA34-CONCURRENCY)"
[[ "$concurrency_code" -eq 0 ]] || overall=1
tail -n 1 "$RTI02_EVIDENCE_DIR/ca34-concurrency.log" 2>/dev/null | tee -a "$RTI02_EVIDENCE_DIR/harness.log" || true

exit "$overall"
