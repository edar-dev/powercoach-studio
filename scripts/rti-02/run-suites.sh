#!/usr/bin/env bash
# RTI-02 suite runner. Future CA-02 suites are reported, never marked passed.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

bin="$(rti02_require_cli_version)"
"$SCRIPT_DIR/assert-local-target.sh" --require-db
summary="$RTI02_EVIDENCE_DIR/test-summary.txt"
: > "$summary"

record_suite() {
  printf '%s\n' "$1" | tee -a "$summary"
}

record_suite "RTI-02 harness plumbing summary"
record_suite "catalog_fingerprint=$(cat "$RTI02_EVIDENCE_DIR/replay-1.sha256" 2>/dev/null || echo missing)"

# pgTAP: run only if real pgTAP files exist. Do not treat commented recipes as tests.
mapfile -t pgtap_files < <(find "$RTI02_ROOT/supabase/tests" -type f -name '*.sql' ! -name 'coach_entities_rls.sql' 2>/dev/null | sort || true)
if [[ "${#pgtap_files[@]}" -eq 0 ]]; then
  record_suite "pgtap=Not Run (no pgTAP suite implemented in RTI-02)"
else
  rti02_run test-db "$bin" test db
  record_suite "pgtap=Run"
fi

record_suite "catalog_suite=Not Run (baseline fingerprint captured; assertion suite deferred)"
record_suite "rls_grants_suite=Not Run (plumbing only; coach_entities_rls.sql remains a commented recipe)"
record_suite "coach_athlete_suite=Not Run (RTI-03+ not authorized)"
record_suite "concurrency_suite=Not Run (independent-session plumbing only)"
record_suite "critical_rls_suite=Not Run (separate security work package)"
