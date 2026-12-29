#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

rti02_mkdir_evidence
rm -f "$RTI02_EVIDENCE_DIR/.db_url"
# Re-redact text artifacts in place.
while IFS= read -r -d '' file; do
  tmp="$(mktemp)"
  rti02_redact < "$file" > "$tmp"
  # Keep the timestamp: the evidence index uses it to tell this run's files from older ones.
  touch -r "$file" "$tmp"
  mv "$tmp" "$file"
done < <(find "$RTI02_EVIDENCE_DIR" -type f \( -name '*.log' -o -name '*.txt' -o -name '*.json' \) -print0)
