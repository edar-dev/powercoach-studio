#!/usr/bin/env bash
# RTI-02 local-only harness. Original migration replay is attempted first.
# The explicitly approved compatibility replay uses an isolated temporary project
# copy and never edits tracked migration files.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib.sh"

rti02_mkdir_evidence
: > "$RTI02_EVIDENCE_DIR/commands.log"
: > "$RTI02_EVIDENCE_DIR/harness.log"

runtime_root=""
teardown_on_exit() {
  local code=$?
  "$SCRIPT_DIR/redact-artifacts.sh" || true
  if [[ -n "$runtime_root" && -d "$runtime_root/supabase" ]]; then
    (cd "$runtime_root" && "$(rti02_supabase_bin)" stop --no-backup) >"$RTI02_EVIDENCE_DIR/teardown.log" 2>&1 || true
  fi
  rm -rf "${runtime_root:-}"
  rm -f "$RTI02_EVIDENCE_DIR/.db_url"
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

# Preserve an immutable copy of the exact tracked Supabase project as the runtime.
runtime_root="$(mktemp -d "$RUNNER_TEMP/rti02-runtime.XXXXXX")"
mkdir -p "$runtime_root"
cp -a "$RTI02_ROOT/supabase" "$runtime_root/supabase"
export RTI02_RUNTIME_ROOT="$runtime_root"

# Supabase's default local DB port can already be occupied on hosted runners.
# Allocate free host ports for the disposable runtime without changing tracked config.
read -r runtime_db_port runtime_shadow_port < <(python3 - <<'PY'
import socket
ports = []
sockets = []
for _ in range(2):
    sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    sock.bind(("0.0.0.0", 0))
    sockets.append(sock)
    ports.append(sock.getsockname()[1])
print(*ports)
for sock in sockets:
    sock.close()
PY
)
python3 - "$runtime_root/supabase/config.toml" "$runtime_db_port" "$runtime_shadow_port" <<'PY'
from pathlib import Path
import re
import sys

path = Path(sys.argv[1])
text = path.read_text()
match = re.search(r"(?ms)^(\[db\]\s*\n)(.*?)(?=^\[|\Z)", text)
if not match:
    raise SystemExit("temporary Supabase config has no [db] section")
body = match.group(2)
for key, value in (("port", sys.argv[2]), ("shadow_port", sys.argv[3])):
    pattern = re.compile(rf"(?m)^[ \t]*{key}\s*=.*$")
    assignment = f"{key} = {value}"
    if pattern.search(body):
        body = pattern.sub(assignment, body, count=1)
    else:
        body = assignment + "\n" + body
path.write_text(text[:match.start(2)] + body + text[match.end(2):])
PY
{
  echo "runtime_db_port=$runtime_db_port"
  echo "runtime_shadow_port=$runtime_shadow_port"
  echo "tracked_config_modified=false"
} | tee "$RTI02_EVIDENCE_DIR/runtime-ports.txt"
rti02_log "Disposable runtime ports selected: db=$runtime_db_port shadow=$runtime_shadow_port"

migration="$runtime_root/supabase/migrations/20260808220000_user_backups_storage.sql"
original="$RTI02_ROOT/supabase/migrations/20260808220000_user_backups_storage.sql"
original_sha="$(sha256sum "$original" | awk '{print $1}')"
compat_line='alter table storage.objects enable row level security;'
statement_count="$(grep -Fxc "$compat_line" "$migration" || true)"

if [[ "$statement_count" -eq 0 ]]; then
  # RTI-02C corrected tracked migration: exact replay is the authoritative path.
  {
    echo "tracked_migration_sha256=$original_sha"
    echo "transformation=none"
    echo "tracked_file_modified=false"
    echo "replay_mode=exact_tracked"
  } | tee "$RTI02_EVIDENCE_DIR/replay-manifest.txt"

  if ! (cd "$runtime_root" && rti02_run exact-supabase-start "$bin" start); then
    echo "original_replay=blocked" | tee "$RTI02_EVIDENCE_DIR/replay-classification.txt"
    echo "compatibility_replay=not_run" | tee -a "$RTI02_EVIDENCE_DIR/replay-classification.txt"
    echo "Exact tracked replay failed; preserve evidence and stop without fallback transformation." >&2
    exit 1
  fi
  echo "original_replay=passed" | tee "$RTI02_EVIDENCE_DIR/replay-classification.txt"
  echo "compatibility_replay=not_required" | tee -a "$RTI02_EVIDENCE_DIR/replay-classification.txt"
  replay_mode="exact_tracked"
elif [[ "$statement_count" -eq 1 ]]; then
  # Legacy migration path retained for historical RTI-02 diagnostics only.
  # Probe the exact tracked migration before applying the approved temp-copy omission.
  if (cd "$runtime_root" && rti02_run original-supabase-start "$bin" start); then
    echo "original_replay=passed" | tee "$RTI02_EVIDENCE_DIR/replay-classification.txt"
    (cd "$runtime_root" && "$bin" stop --no-backup) >"$RTI02_EVIDENCE_DIR/original-replay-teardown.log" 2>&1 || true
  else
    echo "original_replay=blocked" | tee "$RTI02_EVIDENCE_DIR/replay-classification.txt"
    (cd "$runtime_root" && "$bin" stop --no-backup) >"$RTI02_EVIDENCE_DIR/original-replay-teardown.log" 2>&1 || true
  fi

  # Apply the single approved transformation only after the exact diagnostic probe.
  python3 - "$migration" "$compat_line" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1])
s=p.read_text()
needle=sys.argv[2]
if s.count(needle) != 1:
    raise SystemExit(f"expected exactly one compatibility statement, found {s.count(needle)}")
p.write_text(s.replace(needle, "-- RTI-02 approved compatibility omission: Storage owns RLS state.\n", 1))
PY
  compat_sha="$(sha256sum "$migration" | awk '{print $1}')"
  {
    echo "decision=D-RTI02B-3 APPROVED"
    echo "decision=D-RTI02B-6 APPROVED"
    echo "tracked_migration_sha256=$original_sha"
    echo "temporary_compat_migration_sha256=$compat_sha"
    echo "transformation=omit exactly one ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY statement"
    echo "tracked_file_modified=false"
    echo "replay_mode=legacy_compatibility"
  } | tee "$RTI02_EVIDENCE_DIR/compatibility-manifest.txt"
  diff -u "$original" "$migration" > "$RTI02_EVIDENCE_DIR/compatibility-diff.patch" || test "$?" -eq 1

  if ! (cd "$runtime_root" && rti02_run compatibility-supabase-start "$bin" start); then
    echo "compatibility_replay=failed" | tee -a "$RTI02_EVIDENCE_DIR/replay-classification.txt"
    exit 1
  fi
  echo "compatibility_replay=started" | tee -a "$RTI02_EVIDENCE_DIR/replay-classification.txt"
  replay_mode="legacy_compatibility"
else
  echo "Unexpected number of Storage RLS enablement statements: $statement_count" >&2
  exit 1
fi

"$SCRIPT_DIR/assert-local-target.sh" --require-db
db_url="$(cat "$RTI02_EVIDENCE_DIR/.db_url")"
rti02_run storage-rls-preflight psql "$db_url" -v ON_ERROR_STOP=1 -Atqc "SELECT relrowsecurity FROM pg_class WHERE oid='storage.objects'::regclass;"
if ! grep -qx 't' "$RTI02_EVIDENCE_DIR/storage-rls-preflight.log"; then
  echo "storage.objects RLS is not enabled in the disposable runtime" >&2
  exit 1
fi
rti02_run storage-policy-verification psql "$db_url" -v ON_ERROR_STOP=1 -Atqc "SELECT policyname FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname IN ('user_backups_select_own','user_backups_insert_own','user_backups_update_own','user_backups_delete_own') ORDER BY policyname;"
expected_policies=$'user_backups_delete_own\nuser_backups_insert_own\nuser_backups_select_own\nuser_backups_update_own'
actual_policies="$(cat "$RTI02_EVIDENCE_DIR/storage-policy-verification.log")"
[[ "$actual_policies" == "$expected_policies" ]] || { echo "Storage policy set mismatch" >&2; exit 1; }

"$SCRIPT_DIR/assert-local-target.sh" --require-db
(cd "$runtime_root" && rti02_run migration-list-1 "$bin" migration list)
"$SCRIPT_DIR/capture-catalog.sh" replay-1

# Second clean replay: reset the same disposable project, then compare catalogs.
"$SCRIPT_DIR/assert-local-target.sh" --require-db
(cd "$runtime_root" && rti02_run replay-2 "$bin" db reset --no-seed)
"$SCRIPT_DIR/assert-local-target.sh" --require-db
(cd "$runtime_root" && rti02_run migration-list-2 "$bin" migration list)
"$SCRIPT_DIR/capture-catalog.sh" replay-2
if ! diff -u "$RTI02_EVIDENCE_DIR/replay-1.txt" "$RTI02_EVIDENCE_DIR/replay-2.txt" > "$RTI02_EVIDENCE_DIR/catalog-diff.txt"; then
  echo "Clean replay catalog differs between clean resets" >&2
  exit 1
fi
if [[ "$(cat "$RTI02_EVIDENCE_DIR/replay-1.sha256")" != "$(cat "$RTI02_EVIDENCE_DIR/replay-2.sha256")" ]]; then
  echo "Clean replay fingerprints differ" >&2
  exit 1
fi
rti02_log "Two clean replays produced identical catalog fingerprints (mode=$replay_mode)"
"$SCRIPT_DIR/apply-fixtures.sh"
"$SCRIPT_DIR/independent-sessions.sh"
"$SCRIPT_DIR/run-suites.sh"

{
  echo "exact_original_replay=$(grep '^original_replay=' "$RTI02_EVIDENCE_DIR/replay-classification.txt" | cut -d= -f2)"
  echo "compatibility_replay=$(grep '^compatibility_replay=' "$RTI02_EVIDENCE_DIR/replay-classification.txt" | cut -d= -f2)"
  if [[ "$replay_mode" == "exact_tracked" ]]; then
    echo "acceptance_equivalence=EXACT_TRACKED_REPLAY"
  else
    echo "acceptance_equivalence=NOT_EQUIVALENT_TO_EXACT_TRACKED_REPLAY"
  fi
  echo "storage_rls_preflight=passed"
  echo "storage_policies=4_verified"
  echo "coach_athlete_suites=Not Run"
} | tee "$RTI02_EVIDENCE_DIR/final-classification.txt"
rti02_log "RTI-02 harness completed; replay classification retained (mode=$replay_mode)"
