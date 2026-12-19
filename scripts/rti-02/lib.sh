#!/usr/bin/env bash
# Shared helpers for the RTI-02 local-only database harness.
set -euo pipefail

RTI02_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
RTI02_PIN_FILE="$RTI02_ROOT/tool/rti-02/cli-pin.env"
RTI02_EVIDENCE_DIR="${RTI02_EVIDENCE_DIR:-$RTI02_ROOT/artifacts/rti-02}"
RTI02_CLI_DIR="${RTI02_CLI_DIR:-$RTI02_ROOT/.tools/supabase-cli}"

# shellcheck disable=SC1090
source "$RTI02_PIN_FILE"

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
