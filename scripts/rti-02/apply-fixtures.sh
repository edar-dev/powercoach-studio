#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

"$SCRIPT_DIR/assert-local-target.sh" --require-db
db_url="$(cat "$RTI02_EVIDENCE_DIR/.db_url")"
rti02_run apply-fixtures psql "$db_url" -v ON_ERROR_STOP=1 -f "$RTI02_ROOT/supabase/harness/rti-02-synthetic-fixtures.sql"
