#!/usr/bin/env bash
# Fail-closed local-target guard for RTI-02.
# Insufficient proof (rejected even if present): project name, project ref,
# CLI default, mere absence of `supabase link`.
# Required proof: loopback connection host plus live database identity.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

fail() {
  local message="RTI-02 local-target guard FAILED: $*"
  echo "$message" >&2
  rti02_log "$message" || true
  exit 1
}

# Reject hosted/remote flags if a caller accidentally forwards them.
for arg in "$@"; do
  case "$arg" in
    --remote|--remote=*|--linked|--linked=*|--db-url|--db-url=*|--project-ref|--project-ref=*)
      fail "hosted/remote flag is forbidden in this harness: $arg"
      ;;
  esac
done

# Reject production/hosted connection material in the environment.
for var in DATABASE_URL SUPABASE_DB_URL SUPABASE_DB_PASSWORD SUPABASE_ACCESS_TOKEN SUPABASE_SERVICE_ROLE_KEY; do
  if [[ -n "${!var:-}" ]]; then
    fail "environment variable $var is set; RTI-02 must not use production credentials"
  fi
done

if [[ -n "${SUPABASE_URL:-}" && "${SUPABASE_URL}" == *supabase.co* ]]; then
  fail "SUPABASE_URL points at a hosted Supabase host"
fi

if [[ -f "$RTI02_ROOT/supabase/.temp/project-ref" ]]; then
  fail "supabase/.temp/project-ref exists; this harness refuses a linked checkout"
fi

bin="$(rti02_require_cli_version)"

# Static checks can run before the stack exists. Live proof requires --require-db.
require_db=0
if [[ "${1:-}" == "--require-db" ]]; then
  require_db=1
fi

if [[ "$require_db" -eq 0 ]]; then
  rti02_log "Static local-target checks passed (CLI pin, no hosted secrets/flags, no link file)."
  exit 0
fi

runtime_root="${RTI02_RUNTIME_ROOT:-$RTI02_ROOT}"
[[ -d "$runtime_root/supabase" ]] || fail "runtime workdir does not contain supabase/"
status_json="$(cd "$runtime_root" && "$bin" status --output-format json 2>"$RTI02_EVIDENCE_DIR/status-json.stderr" || true)"
status_text=""
db_url="$(printf '%s' "$status_json" | python3 -c '
import json,sys
try: data=json.load(sys.stdin)
except Exception: data={}
candidates=[]
if isinstance(data, dict):
    for key in ("DB_URL","db_url","dbUrl","db.url"):
        value=data.get(key)
        if isinstance(value,str) and value: candidates.append(value)
    for parent in ("db","database"):
        value=data.get(parent)
        if isinstance(value,dict):
            for key in ("url","URL","DB_URL","db.url"):
                nested=value.get(key)
                if isinstance(nested,str) and nested: candidates.append(nested)
print(candidates[0] if candidates else "")
')"

if [[ -z "$db_url" ]]; then
  status_text="$(cd "$runtime_root" && "$bin" status -o env 2>"$RTI02_EVIDENCE_DIR/status-env.stderr" || true)"
  db_url="$(printf '%s\n' "$status_text" | awk -F= '
    /^[[:space:]]*(export[[:space:]]+)?(DB_URL|DATABASE_URL)=/ {
      sub(/^[[:space:]]*(export[[:space:]]+)?[^=]*=/, "")
      gsub(/^["'\''"]|["'\''"]$/, "")
      print
      exit
    }')"
fi

{
  echo "json_bytes=${#status_json}"
  echo "env_bytes=${#status_text}"
  echo "db_url_found=$([[ -n "$db_url" ]] && echo yes || echo no)"
  if [[ -n "$db_url" ]]; then
    python3 - "$db_url" <<'PY'
import sys,urllib.parse
u=urllib.parse.urlparse(sys.argv[1])
print("db_url_scheme="+(u.scheme or ""))
print("db_url_host="+(u.hostname or ""))
print("db_url_port="+str(u.port or ""))
print("db_url_path="+(u.path or ""))
PY
  fi
} > "$RTI02_EVIDENCE_DIR/status-shape.txt"

[[ -n "$db_url" ]] || fail "could not read an explicit local database URL from supabase status (see status-shape.txt and sanitized stderr)"

host="$(python3 -c '
import sys,urllib.parse
u=urllib.parse.urlparse(sys.argv[1])
print(u.hostname or "")
' "$db_url")"
port="$(python3 -c '
import sys,urllib.parse
u=urllib.parse.urlparse(sys.argv[1])
print(u.port or "")
' "$db_url")"

case "$host" in
  127.0.0.1|localhost|::1) ;;
  *) fail "database host '$host' is not loopback/local" ;;
esac

if [[ "$db_url" == *supabase.co* || "$db_url" == *pooler.supabase* ]]; then
  fail "database URL looks hosted"
fi

# Live identity: connect to the inspected URL and prove PostgreSQL major 17.
identity="$(psql "$db_url" -v ON_ERROR_STOP=1 -Atqc "
SELECT current_database()
  || '|' || current_setting('server_version')
  || '|' || current_setting('server_version_num')
  || '|' || COALESCE(inet_server_addr()::text, 'unix-or-local')
  || '|' || COALESCE(inet_server_port()::text, '');
")"
IFS='|' read -r current_db server_version server_version_num inet_addr inet_port <<<"$identity"

[[ "$current_db" == "postgres" ]] || fail "unexpected database name '$current_db'"
major="${server_version_num:0:2}"
[[ "$major" == "$POSTGRES_MAJOR_REQUIRED" ]] || fail "PostgreSQL major is $major, required $POSTGRES_MAJOR_REQUIRED (server_version=$server_version)"

# Docker-published Postgres reports a container address; a public address is not local.
if [[ "$inet_addr" != "unix-or-local" ]]; then
  python3 - "$inet_addr" <<'PY' || fail "server address $inet_addr is not a local/private address"
import ipaddress,sys
# PostgreSQL/Docker may expose an interface address with a CIDR suffix.
addr=ipaddress.ip_interface(sys.argv[1]).ip
ok = addr.is_loopback or addr.is_private or addr.is_link_local
sys.exit(0 if ok else 1)
PY
fi

# Confirm a local Docker publish exists for the inspected port when Docker is available.
if command -v docker >/dev/null 2>&1 && [[ -n "$port" ]]; then
  published="$(docker ps --format '{{.Names}} {{.Ports}}' | grep -E "[:.]${port}->" || true)"
  [[ -n "$published" ]] || fail "no local Docker container publishes database port $port"
fi

rti02_mkdir_evidence
{
  echo "guard=pass"
  echo "db_host=$host"
  echo "db_port=$port"
  echo "current_database=$current_db"
  echo "server_version=$server_version"
  echo "server_version_num=$server_version_num"
  echo "inet_server_addr=$inet_addr"
  echo "inet_server_port=$inet_port"
} | tee "$RTI02_EVIDENCE_DIR/local-target-guard.txt"

# Export for callers without printing the password-bearing URL.
printf '%s\n' "$db_url" > "$RTI02_EVIDENCE_DIR/.db_url"
chmod 600 "$RTI02_EVIDENCE_DIR/.db_url"
rti02_log "Local-target guard passed for loopback host $host:$port PostgreSQL $server_version"
