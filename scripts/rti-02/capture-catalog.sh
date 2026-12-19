#!/usr/bin/env bash
# Capture migration ledger and catalog fingerprint from the proven local DB.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

label="${1:-catalog}"
"$SCRIPT_DIR/assert-local-target.sh" --require-db

db_url="$(cat "$RTI02_EVIDENCE_DIR/.db_url")"
out="$RTI02_EVIDENCE_DIR/${label}.txt"
raw_out="$(mktemp)"
stderr_out="$RTI02_EVIDENCE_DIR/${label}-psql.stderr"
set +e
psql "$db_url" -v ON_ERROR_STOP=1 -f "$RTI02_ROOT/supabase/harness/rti-02-catalog.sql" \
  >"$raw_out" 2>"$stderr_out"
psql_code=$?
set -e
rti02_redact < "$raw_out" > "$out"
rm -f "$raw_out"
rti02_redact < "$stderr_out" > "${stderr_out}.redacted"
mv "${stderr_out}.redacted" "$stderr_out"
if [[ "$psql_code" -ne 0 ]]; then
  rti02_log "Catalog capture $label failed (psql exit=$psql_code); see ${label}-psql.stderr"
  cat "$stderr_out" >&2
  exit "$psql_code"
fi

fingerprint="$(sha256sum "$out" | awk '{print $1}')"
printf '%s\n' "$fingerprint" | tee "$RTI02_EVIDENCE_DIR/${label}.sha256"
rti02_record "exit=0 cmd=psql catalog $label fingerprint=$fingerprint"

# Ledger must equal the seven tracked versions after a successful replay.
ledger="$RTI02_EVIDENCE_DIR/${label}-ledger.txt"
grep '^ledger|' "$out" | sed 's/^ledger|//' > "$ledger" || true
rti02_log "Catalog $label fingerprint $fingerprint"
