#!/usr/bin/env bash
# RTI-02 end-to-end local harness: pin, guard, start, replay twice, catalog, teardown.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

rti02_mkdir_evidence
: > "$RTI02_EVIDENCE_DIR/commands.log"
: > "$RTI02_EVIDENCE_DIR/harness.log"

teardown_on_exit() {
  local code=$?
  "$SCRIPT_DIR/redact-artifacts.sh" || true
  "$SCRIPT_DIR/teardown.sh" || true
  exit "$code"
}
trap teardown_on_exit EXIT

"$SCRIPT_DIR/install-cli.sh"
bin="$(rti02_require_cli_version)"
"$SCRIPT_DIR/capture-help.sh"
"$SCRIPT_DIR/inventory-migrations.sh"

rti02_run config-validate "$bin" config validate
rti02_run docker-version docker version
"$SCRIPT_DIR/assert-local-target.sh"

# Start applies migrations; prove the live target before any later destructive reset.
if ! rti02_run supabase-start "$bin" start; then
  {
    echo "supabase start failed"
    docker ps -a || true
    docker network ls || true
  } > "$RTI02_EVIDENCE_DIR/start-failure-diagnostics.txt" 2>&1 || true
  exit 1
fi
"$SCRIPT_DIR/assert-local-target.sh" --require-db
rti02_run supabase-status "$bin" status --output-format json
rti02_run services "$bin" services

db_url="$(cat "$RTI02_EVIDENCE_DIR/.db_url")"
rti02_run empty-or-poststart-version psql "$db_url" -v ON_ERROR_STOP=1 -c "SHOW server_version;"

# Clean replay #1 from empty/reset state. Never pass --remote.
"$SCRIPT_DIR/assert-local-target.sh" --require-db
rti02_run replay-1 "$bin" db reset --no-seed
"$SCRIPT_DIR/assert-local-target.sh" --require-db
rti02_run migration-list-1 "$bin" migration list
"$SCRIPT_DIR/capture-catalog.sh" replay-1

# Second clean replay only if the first succeeded (rti02_run fails the script).
"$SCRIPT_DIR/assert-local-target.sh" --require-db
rti02_run replay-2 "$bin" db reset --no-seed
"$SCRIPT_DIR/assert-local-target.sh" --require-db
rti02_run migration-list-2 "$bin" migration list
"$SCRIPT_DIR/capture-catalog.sh" replay-2

if ! diff -u "$RTI02_EVIDENCE_DIR/replay-1.txt" "$RTI02_EVIDENCE_DIR/replay-2.txt" \
  > "$RTI02_EVIDENCE_DIR/catalog-diff.txt"; then
  echo "Catalog fingerprints differ between clean replays" >&2
  exit 1
fi
if [[ "$(cat "$RTI02_EVIDENCE_DIR/replay-1.sha256")" != "$(cat "$RTI02_EVIDENCE_DIR/replay-2.sha256")" ]]; then
  echo "SHA-256 catalog fingerprints differ" >&2
  exit 1
fi
rti02_log "Two clean replays produced identical catalog fingerprints"

"$SCRIPT_DIR/apply-fixtures.sh"
"$SCRIPT_DIR/independent-sessions.sh"
"$SCRIPT_DIR/run-suites.sh"

# Record image identity after a successful local run.
docker ps --format '{{.Names}} {{.Image}}' | tee "$RTI02_EVIDENCE_DIR/docker-images.txt"
db_image="$(docker ps --format '{{.Names}} {{.Image}}' | awk '/supabase_db/{print $2; exit}')"
if [[ -n "$db_image" ]]; then
  docker image inspect "$db_image" --format '{{.Id}} {{index .RepoDigests 0}}' \
    | tee "$RTI02_EVIDENCE_DIR/postgres-image.txt" || true
fi

rti02_log "RTI-02 harness completed"
