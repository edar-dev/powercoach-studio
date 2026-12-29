#!/usr/bin/env bash
# Shared helpers for the RTI-02 local-only database harness.
set -euo pipefail

RTI02_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
RTI02_PIN_FILE="$RTI02_ROOT/tool/rti-02/cli-pin.env"
RTI02_EVIDENCE_DIR="${RTI02_EVIDENCE_DIR:-$RTI02_ROOT/artifacts/rti-02}"
RTI02_CLI_DIR="${RTI02_CLI_DIR:-$RTI02_ROOT/.tools/supabase-cli}"

# shellcheck disable=SC1090
source "$RTI02_PIN_FILE"

# Resolve the commit and PR head every evidence artifact must name. Fails when a caller supplies
# a SHA that is not the checked-out commit, or a PR head that is neither it nor one of its parents.
rti02_export_identity() {
  local head
  head="$(git -C "$RTI02_ROOT" rev-parse HEAD)"
  export RTI02_COMMIT_SHA="${RTI02_COMMIT_SHA:-$head}"
  export RTI02_PR_HEAD_SHA="${RTI02_PR_HEAD_SHA:-$RTI02_COMMIT_SHA}"
  if [[ "$RTI02_COMMIT_SHA" != "$head" ]]; then
    echo "RTI02_COMMIT_SHA $RTI02_COMMIT_SHA is not the checked-out commit $head" >&2
    return 1
  fi
  # The raw commit object keeps the parent list even in a shallow CI checkout.
  if [[ "$RTI02_PR_HEAD_SHA" != "$head" ]] \
    && ! git -C "$RTI02_ROOT" cat-file commit "$head" | sed '/^$/q' | grep -Fx "parent $RTI02_PR_HEAD_SHA" >/dev/null; then
    echo "RTI02_PR_HEAD_SHA $RTI02_PR_HEAD_SHA is neither $head nor one of its parents" >&2
    return 1
  fi
}

rti02_mkdir_evidence() {
  mkdir -p "$RTI02_EVIDENCE_DIR"
}

rti02_log() {
  rti02_mkdir_evidence
  printf '%s\n' "$*" | tee -a "$RTI02_EVIDENCE_DIR/harness.log"
}

rti02_record() {
  rti02_mkdir_evidence
  printf '%s\n' "$*" >> "$RTI02_EVIDENCE_DIR/commands.log"
}

rti02_redact() {
  # Redact JWTs, local/dev keys, passwords and full connection strings.
  sed -E \
    -e 's/eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9._-]+/[REDACTED_JWT]/g' \
    -e 's/sb_(publishable|secret)_[A-Za-z0-9_-]+/[REDACTED_KEY]/g' \
    -e 's/postgres(ql)?:\/\/[^[:space:]]+/[REDACTED_DB_URL]/g' \
    -e 's/(PASSWORD|password|SECRET|secret|TOKEN|token)=[^[:space:]]+/\1=[REDACTED]/g'
}

rti02_supabase_bin() {
  if [[ -x "$RTI02_CLI_DIR/supabase" ]]; then
    printf '%s\n' "$RTI02_CLI_DIR/supabase"
    return 0
  fi
  if command -v supabase >/dev/null 2>&1; then
    command -v supabase
    return 0
  fi
  echo "Pinned Supabase CLI is not installed. Run scripts/rti-02/install-cli.sh" >&2
  return 1
}

rti02_require_cli_version() {
  local bin version
  bin="$(rti02_supabase_bin)"
  version="$("$bin" --version | tr -d '[:space:]')"
  if [[ "$version" != "$SUPABASE_CLI_VERSION" ]]; then
    echo "CLI version mismatch: got '$version', pin is '$SUPABASE_CLI_VERSION'" >&2
    return 1
  fi
  printf '%s\n' "$bin"
}

rti02_run() {
  local label="$1"
  shift
  rti02_mkdir_evidence
  local outfile="$RTI02_EVIDENCE_DIR/${label}.log"
  local raw
  raw="$(mktemp)"
  set +e
  "$@" >"$raw" 2>&1
  local code=$?
  set -e
  rti02_redact < "$raw" | tee "$outfile" >/dev/null
  rm -f "$raw"
  rti02_record "exit=$code cmd=$*"
  cat "$outfile"
  return "$code"
}

rti02_psql() {
  local db_url="$1"
  shift
  PGPASSWORD="" psql "$db_url" -v ON_ERROR_STOP=1 "$@"
}

# Convert one TAP stream into the machine-readable suite artifact and a sanitized log.
# Usage: rti02_tap_report SUITE_ID SOURCE_FILE RAW_TAP EXIT_CODE STARTED_AT DB_AVAILABLE
rti02_tap_report() {
  local suite_id="$1" rel="$2" raw="$3" code="$4" started_at="$5" db_available="$6"
  local name db_url server_version="" server_version_num=""
  name="$(printf '%s' "$suite_id" | tr '[:upper:]' '[:lower:]')"
  db_url="$(cat "$RTI02_EVIDENCE_DIR/.db_url")"
  if [[ "$db_available" == true ]]; then
    server_version="$(psql "$db_url" -X -At -c 'SHOW server_version' 2>/dev/null)" || true
    server_version_num="$(psql "$db_url" -X -At -c 'SHOW server_version_num' 2>/dev/null)" || true
  fi
  rti02_redact < "$raw" > "$RTI02_EVIDENCE_DIR/$name.tap"
  cp "$RTI02_EVIDENCE_DIR/$name.tap" "$RTI02_EVIDENCE_DIR/$name.log"
  python3 "$RTI02_ROOT/scripts/rti-02/ca34-tap-report.py" \
    --suite-id "$suite_id" --suite-file "$RTI02_ROOT/$rel" --repo-root "$RTI02_ROOT" \
    --tap "$RTI02_EVIDENCE_DIR/$name.tap" --exit-code "$code" --out "$RTI02_EVIDENCE_DIR/$name.json" \
    --log-name "$name.log" --commit-sha "$RTI02_COMMIT_SHA" --pr-head-sha "${RTI02_PR_HEAD_SHA:-}" \
    --server-version "$server_version" --server-version-num "$server_version_num" \
    --started-at "$started_at" --db-available "$db_available" | tee -a "$RTI02_EVIDENCE_DIR/harness.log"
}

# Run "SUITE-ID:path" pgTAP suites. pgTAP is installed only for this phase and removed
# afterwards, so the function catalog asserted by FND-03 is never altered by test tooling.
rti02_run_pgtap_suites() {
  local db_url db_available=true created_pgtap=false overall=0 entry suite_id rel raw started_at code
  db_url="$(cat "$RTI02_EVIDENCE_DIR/.db_url")"
  psql "$db_url" -X -At -c 'SELECT 1' >/dev/null 2>&1 || db_available=false
  if [[ "$db_available" == true ]] && [[ "$(psql "$db_url" -X -At -c "SELECT count(*) FROM pg_extension WHERE extname='pgtap'")" == "0" ]]; then
    psql "$db_url" -X -q -v ON_ERROR_STOP=1 -c "CREATE EXTENSION pgtap WITH SCHEMA extensions" >/dev/null
    created_pgtap=true
  fi
  for entry in "$@"; do
    suite_id="${entry%%:*}"
    rel="${entry#*:}"
    raw="$(mktemp)"
    started_at="$(date -u +%Y-%m-%dT%H:%M:%S.%3NZ)"
    code=1
    if [[ -f "$RTI02_ROOT/$rel" && "$db_available" == true ]]; then
      code=0
      psql "$db_url" -X -At -q -v ON_ERROR_STOP=1 -f "$RTI02_ROOT/$rel" > "$raw" 2>&1 || code=$?
    fi
    rti02_record "exit=$code cmd=psql -f $rel ($suite_id)"
    rti02_tap_report "$suite_id" "$rel" "$raw" "$code" "$started_at" "$db_available" || overall=1
    rm -f "$raw"
  done
  if [[ "$created_pgtap" == true ]]; then
    psql "$db_url" -X -q -v ON_ERROR_STOP=1 -c "DROP EXTENSION pgtap" >/dev/null
  fi
  return "$overall"
}
