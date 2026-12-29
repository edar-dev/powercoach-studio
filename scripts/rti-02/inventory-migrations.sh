#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

rti02_mkdir_evidence
expected="$RTI02_ROOT/tool/rti-02/expected-migrations.txt"
actual="$RTI02_EVIDENCE_DIR/migration-inventory.txt"
: > "$actual"

mapfile -t files < <(find "$RTI02_ROOT/supabase/migrations" -maxdepth 1 -type f -name '*.sql' -printf '%f\n' | sort)
for f in "${files[@]}"; do
  sha="$(sha256sum "$RTI02_ROOT/supabase/migrations/$f" | awk '{print $1}')"
  printf '%s  %s\n' "$sha" "$f" >> "$actual"
done

if ! diff -u "$expected" <(printf '%s\n' "${files[@]}"); then
  echo "Tracked migration inventory does not match the tracked RTI-01/CA-01 plus approved CA-03/CA-04 and CA-09 implementation baseline" >&2
  exit 1
fi

count="${#files[@]}"
if [[ "$count" -ne 14 ]]; then
  echo "Expected 14 tracked migrations, found $count" >&2
  exit 1
fi

rti02_log "Migration inventory matches 14 tracked files"
cat "$actual"
