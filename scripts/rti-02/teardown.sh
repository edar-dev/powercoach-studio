#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

bin="$(rti02_supabase_bin || true)"
if [[ -n "${bin:-}" ]]; then
  set +e
  "$bin" stop --no-backup > "$RTI02_EVIDENCE_DIR/teardown.log" 2>&1
  code=$?
  set -e
  rti02_record "exit=$code cmd=$bin stop --no-backup"
fi

rm -f "$RTI02_EVIDENCE_DIR/.db_url"
rti02_log "Teardown attempted"
