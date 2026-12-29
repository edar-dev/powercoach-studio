#!/usr/bin/env bash
# CA-09 in-app notification suites against the disposable local stack. Every suite writes
# ca09-<id>.json and a sanitized log. Exit status is non-zero unless every suite passes;
# the registry remains the authority for the overall classification.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib.sh"

"$SCRIPT_DIR/assert-local-target.sh" --require-db
bin="$(rti02_require_cli_version)"
db_url="$(cat "$RTI02_EVIDENCE_DIR/.db_url")"
export RTI02_COMMIT_SHA="${RTI02_COMMIT_SHA:-$(git -C "$RTI02_ROOT" rev-parse HEAD)}" RTI02_PR_HEAD_SHA="${RTI02_PR_HEAD_SHA:-}"
export PYTHONDONTWRITEBYTECODE=1

# Never reuse evidence from an earlier execution.
rm -f "$RTI02_EVIDENCE_DIR"/ca09-*.{json,log,tap}

overall=0
rti02_run_pgtap_suites \
  "CA09-PRODUCER:supabase/tests/ca09_producers.sql" \
  "CA09-DELIVERY:supabase/tests/ca09_delivery.sql" \
  "CA09-INBOX:supabase/tests/ca09_inbox.sql" \
  "CA09-SECURITY:supabase/tests/ca09_privileges.sql" || overall=1

# Worker unit tests and type check, on the Deno version of the pinned Edge runtime.
worker_test="supabase/functions/_shared/notification_worker_test.ts"
started_at="$(date -u +%Y-%m-%dT%H:%M:%S.%3NZ)"
raw="$(mktemp)"
code=1
if deno_bin="$("$SCRIPT_DIR/install-deno.sh")"; then
  # The registry functions are executable only by the worker role, so the grant that lets
  # the test executor read them is rolled back.
  contract="$(psql "$db_url" -X -At -q -v ON_ERROR_STOP=1 <<'SQL'
BEGIN;
GRANT coach_athlete_worker TO postgres WITH INHERIT TRUE;
SELECT json_build_object(
  'templates', (SELECT json_agg(t) FROM public.coach_athlete_notification_templates() t),
  'batch_size', p.batch_size, 'lease_seconds', extract(epoch FROM p.lease_duration)::int)
FROM public.coach_athlete_notification_policy() p;
ROLLBACK;
SQL
)" || contract=""
  code=0
  (cd "$RTI02_ROOT" && rti02_run ca09-worker-check "$deno_bin" check --no-lock supabase/functions/notification-worker/index.ts) >/dev/null || code=$?
  (cd "$RTI02_ROOT" && NO_COLOR=1 CA09_DATABASE_CONTRACT="$contract" "$deno_bin" test --no-lock --reporter=tap \
    --allow-env=CA09_DATABASE_CONTRACT "$worker_test" supabase/functions/_shared/notification_worker_parity_test.ts) > "$raw" 2>"$RTI02_EVIDENCE_DIR/ca09-worker-stderr.log" || code=$?
fi
rti02_record "exit=$code cmd=deno check and test (CA09-WORKER)"
rti02_tap_report CA09-WORKER "$worker_test" "$raw" "$code" "$started_at" true || overall=1
rm -f "$raw"

run_python_suite() {
  local suite_id="$1" script="$2" name code=0
  shift 2
  name="$(printf '%s' "$suite_id" | tr '[:upper:]' '[:lower:]')"
  python3 "$SCRIPT_DIR/$script" --db-url "$db_url" --out "$RTI02_EVIDENCE_DIR/$name.json" \
    --log "$RTI02_EVIDENCE_DIR/$name.log" "$@" 2>&1 | rti02_redact > "$RTI02_EVIDENCE_DIR/$name-runner.log" || code=$?
  rti02_record "exit=$code cmd=$script ($suite_id)"
  tail -n 1 "$RTI02_EVIDENCE_DIR/$name-runner.log" | tee -a "$RTI02_EVIDENCE_DIR/harness.log"
  [[ "$code" -eq 0 ]] || overall=1
}
run_python_suite CA09-CONCURRENCY ca09-concurrency.py
run_python_suite CA09-EDGE ca09-edge.py --runtime-root "$RTI02_RUNTIME_ROOT" --cli "$bin"

exit "$overall"
