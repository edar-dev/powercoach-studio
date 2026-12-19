#!/usr/bin/env bash
# Capture real --help output for every CLI command the harness runs.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

bin="$(rti02_require_cli_version)"
rti02_mkdir_evidence
help_dir="$RTI02_EVIDENCE_DIR/cli-help"
mkdir -p "$help_dir"

capture() {
  local name="$1"
  shift
  set +e
  "$bin" "$@" --help >"$help_dir/${name}.txt" 2>&1
  local code=$?
  set -e
  rti02_record "exit=$code cmd=$bin $* --help"
  [[ "$code" -eq 0 ]] || { echo "help capture failed for $*" >&2; exit "$code"; }
}

"$bin" --version | tee "$help_dir/version.txt"
capture start start
capture status status
capture stop stop
capture db-reset db reset
capture db-query db query
capture migration-list migration list
capture test-db test db
capture config-validate config validate
capture services services
rti02_log "Captured CLI help for pinned version $SUPABASE_CLI_VERSION"
