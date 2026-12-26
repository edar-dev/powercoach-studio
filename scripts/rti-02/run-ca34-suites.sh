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
commit_sha="${RTI02_COMMIT_SHA:-$(git -C "$RTI02_ROOT" rev-parse HEAD)}"
pr_head_sha="${RTI02_PR_HEAD_SHA:-}"
export RTI02_COMMIT_SHA="$commit_sha" RTI02_PR_HEAD_SHA="$pr_head_sha"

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

db_available=true
server_version="$(psql "$db_url" -X -At -c 'SHOW server_version' 2>/dev/null)" || db_available=false
server_version_num="$(psql "$db_url" -X -At -c 'SHOW server_version_num' 2>/dev/null)" || db_available=false

# pgTAP is installed only for this phase and removed afterwards so the platform
# function catalog asserted by FND-03 is never altered by test tooling.
created_pgtap=false
if [[ "$db_available" == true ]] && [[ "$(psql "$db_url" -X -At -c "SELECT count(*) FROM pg_extension WHERE extname='pgtap'")" == "0" ]]; then
  psql "$db_url" -X -q -v ON_ERROR_STOP=1 -c "CREATE EXTENSION pgtap WITH SCHEMA extensions" >/dev/null
  created_pgtap=true
fi

overall=0
for entry in "${CA34_PGTAP_SUITES[@]}"; do
  suite_id="${entry%%:*}"
  rel="${entry#*:}"
  name="$(printf '%s' "$suite_id" | tr '[:upper:]' '[:lower:]')"
  tap="$RTI02_EVIDENCE_DIR/$name.tap"
  log="$RTI02_EVIDENCE_DIR/$name.log"
  started_at="$(date -u +%Y-%m-%dT%H:%M:%S.%3NZ)"
  code=0
  if [[ -f "$RTI02_ROOT/$rel" && "$db_available" == true ]]; then
    set +e
    psql "$db_url" -X -At -q -v ON_ERROR_STOP=1 -f "$RTI02_ROOT/$rel" > "$tap.raw" 2>&1
    code=$?
    set -e
  else
    : > "$tap.raw"
    code=1
  fi
  rti02_redact < "$tap.raw" > "$tap"
  rm -f "$tap.raw"
  cp "$tap" "$log"
  rti02_record "exit=$code cmd=psql -f $rel ($suite_id)"
  python3 "$SCRIPT_DIR/ca34-tap-report.py" \
    --suite-id "$suite_id" --suite-file "$RTI02_ROOT/$rel" --repo-root "$RTI02_ROOT" \
    --tap "$tap" --exit-code "$code" --out "$RTI02_EVIDENCE_DIR/$name.json" --log-name "$name.log" \
    --commit-sha "$commit_sha" --pr-head-sha "$pr_head_sha" \
    --server-version "${server_version:-}" --server-version-num "${server_version_num:-}" \
    --started-at "$started_at" --db-available "$db_available" | tee -a "$RTI02_EVIDENCE_DIR/harness.log" || overall=1
done

if [[ "$created_pgtap" == true ]]; then
  psql "$db_url" -X -q -v ON_ERROR_STOP=1 -c "DROP EXTENSION pgtap" >/dev/null
fi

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
