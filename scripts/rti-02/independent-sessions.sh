#!/usr/bin/env bash
# Independent PostgreSQL session plumbing. Not a Coach-Athlete race suite.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

"$SCRIPT_DIR/assert-local-target.sh" --require-db
db_url="$(cat "$RTI02_EVIDENCE_DIR/.db_url")"
out="$RTI02_EVIDENCE_DIR/independent-sessions.log"
: > "$out"

# Session A holds a transaction-scoped advisory lock; session B must observe it.
lock_key=872314001
tmpdir="$(mktemp -d)"
cleanup() { rm -rf "$tmpdir"; }
trap cleanup EXIT

psql "$db_url" -v ON_ERROR_STOP=1 -Atqc "SELECT pg_backend_pid();" > "$tmpdir/pid_a_probe"
(
  psql "$db_url" -v ON_ERROR_STOP=1 <<SQL
BEGIN;
SELECT pg_backend_pid() AS session_a_pid;
SELECT pg_advisory_xact_lock($lock_key);
SELECT pg_sleep(3);
COMMIT;
SQL
) > "$tmpdir/session_a.out" 2>&1 &
pid_a=$!

sleep 1
set +e
psql "$db_url" -v ON_ERROR_STOP=1 -Atqc "
SELECT pg_backend_pid() AS session_b_pid;
SELECT pg_try_advisory_lock($lock_key);
" > "$tmpdir/session_b.out" 2>&1
code_b=$?
set -e
wait "$pid_a"
code_a=$?

{
  echo "session_a_exit=$code_a"
  echo "session_b_exit=$code_b"
  echo "--- session A ---"
  cat "$tmpdir/session_a.out"
  echo "--- session B ---"
  cat "$tmpdir/session_b.out"
} | rti02_redact | tee "$out"

rti02_record "exit=$code_a cmd=independent session A advisory lock"
rti02_record "exit=$code_b cmd=independent session B try advisory lock"

[[ "$code_a" -eq 0 && "$code_b" -eq 0 ]] || exit 1
# Session B should report false while A holds the lock.
if ! grep -Eq '(^|[[:space:]])f$' "$tmpdir/session_b.out"; then
  echo "Independent-session plumbing did not observe lock contention" >&2
  exit 1
fi
rti02_log "Independent-session plumbing observed two distinct PostgreSQL sessions"
