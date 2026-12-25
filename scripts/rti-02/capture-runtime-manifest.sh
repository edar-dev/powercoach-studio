#!/usr/bin/env bash
# Capture the resolved disposable PostgreSQL runtime identity after local startup.
# No connection string, credentials, or database row data are written to the manifest.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib.sh"

"$SCRIPT_DIR/assert-local-target.sh" --require-db
db_url="$(cat "$RTI02_EVIDENCE_DIR/.db_url")"

project_id="$(python3 - "$RTI02_ROOT/supabase/config.toml" <<'PY'
import sys, tomllib
with open(sys.argv[1], "rb") as f:
    print(tomllib.load(f)["project_id"])
PY
)"
if [[ ! "$project_id" =~ ^[a-zA-Z0-9_-]+$ ]]; then
  echo "Unsafe project_id in local Supabase config" >&2
  exit 1
fi

container_name="supabase_db_$project_id"
mapfile -t db_containers < <(docker ps --filter "name=^/$container_name$" --format '{{.ID}}')
if [[ "${#db_containers[@]}" -ne 1 ]]; then
  echo "Expected exactly one running local DB container named $container_name; found ${#db_containers[@]}" >&2
  exit 1
fi
container_id="${db_containers[0]}"

container_json="$(docker inspect "$container_id")"
image_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)[0]["Image"])' <<<"$container_json")"
configured_image="$(python3 -c 'import json,sys; print(json.load(sys.stdin)[0]["Config"]["Image"])' <<<"$container_json")"
image_json="$(docker image inspect "$image_id")"
read -r image_digest image_repo_digests < <(python3 -c '
import json,sys
item=json.load(sys.stdin)[0]
digests=item.get("RepoDigests") or []
print((digests[0] if digests else "MISSING"), ",".join(digests))
' <<<"$image_json")
if [[ "$image_digest" == "MISSING" ]]; then
  echo "Resolved PostgreSQL image has no immutable RepoDigest; FND-01 cannot pass" >&2
  exit 1
fi

server_version="$(psql "$db_url" -X -A -t -v ON_ERROR_STOP=1 -c 'select current_setting('\''server_version'\'');' | tr -d '[:space:]')"
server_version_num="$(psql "$db_url" -X -A -t -v ON_ERROR_STOP=1 -c 'select current_setting('\''server_version_num'\'');' | tr -d '[:space:]')"
database_name="$(psql "$db_url" -X -A -t -v ON_ERROR_STOP=1 -c 'select current_database();' | tr -d '[:space:]')"
postgres_client_version="$(psql --version | tr -s ' ')"
postgres_client_package="$(dpkg-query -W -f='${Version}' postgresql-client 2>/dev/null || true)"
docker_client_version="$(docker version --format '{{.Client.Version}}')"
docker_server_version="$(docker version --format '{{.Server.Version}}')"
cli_version="$("$("$SCRIPT_DIR/../rti-02/install-cli.sh" >/dev/null 2>&1; rti02_supabase_bin)" --version 2>/dev/null || rti02_require_cli_version | xargs -r basename)"
cli_checksum="$(grep -Eo 'sha256=[a-f0-9]{64}' "$RTI02_EVIDENCE_DIR/harness.log" | tail -n 1 | cut -d= -f2)"
if [[ -z "$cli_checksum" ]]; then
  echo "Pinned Supabase CLI asset checksum evidence is missing from harness.log" >&2
  exit 1
fi

export RTI02_MANIFEST_COMMIT="${GITHUB_SHA:-$(git -C "$RTI02_ROOT" rev-parse HEAD)}"
export RTI02_MANIFEST_RUN_ID="${GITHUB_RUN_ID:-local}"
export RTI02_MANIFEST_RUN_ATTEMPT="${GITHUB_RUN_ATTEMPT:-local}"
export RTI02_MANIFEST_RUNNER_OS="${RUNNER_OS:-$(uname -s)}"
export RTI02_MANIFEST_RUNNER_ARCH="${RUNNER_ARCH:-$(uname -m)}"
export RTI02_MANIFEST_PROJECT_ID="$project_id"
export RTI02_MANIFEST_CONTAINER_ID="$container_id"
export RTI02_MANIFEST_CONTAINER_NAME="$container_name"
export RTI02_MANIFEST_CONFIGURED_IMAGE="$configured_image"
export RTI02_MANIFEST_IMAGE_ID="$image_id"
export RTI02_MANIFEST_IMAGE_DIGEST="$image_digest"
export RTI02_MANIFEST_IMAGE_REPO_DIGESTS="$image_repo_digests"
export RTI02_MANIFEST_SERVER_VERSION="$server_version"
export RTI02_MANIFEST_SERVER_VERSION_NUM="$server_version_num"
export RTI02_MANIFEST_DATABASE_NAME="$database_name"
export RTI02_MANIFEST_POSTGRES_CLIENT_VERSION="$postgres_client_version"
export RTI02_MANIFEST_POSTGRES_CLIENT_PACKAGE="$postgres_client_package"
export RTI02_MANIFEST_DOCKER_CLIENT_VERSION="$docker_client_version"
export RTI02_MANIFEST_DOCKER_SERVER_VERSION="$docker_server_version"
export RTI02_MANIFEST_CLI_VERSION="$SUPABASE_CLI_VERSION"
export RTI02_MANIFEST_CLI_ASSET_SHA256="$cli_checksum"

python3 - "$RTI02_EVIDENCE_DIR/runtime-manifest.json" <<'PY'
import json, os, sys
keys = {
    "commit_sha": "RTI02_MANIFEST_COMMIT",
    "github_actions_run_id": "RTI02_MANIFEST_RUN_ID",
    "github_actions_run_attempt": "RTI02_MANIFEST_RUN_ATTEMPT",
    "runner_os": "RTI02_MANIFEST_RUNNER_OS",
    "runner_arch": "RTI02_MANIFEST_RUNNER_ARCH",
    "supabase_project_id_local_config": "RTI02_MANIFEST_PROJECT_ID",
    "docker_client_version": "RTI02_MANIFEST_DOCKER_CLIENT_VERSION",
    "docker_server_version": "RTI02_MANIFEST_DOCKER_SERVER_VERSION",
    "supabase_cli_version": "RTI02_MANIFEST_CLI_VERSION",
    "supabase_cli_release_asset_sha256_verified": "RTI02_MANIFEST_CLI_ASSET_SHA256",
    "postgres_container_id": "RTI02_MANIFEST_CONTAINER_ID",
    "postgres_container_name": "RTI02_MANIFEST_CONTAINER_NAME",
    "postgres_configured_image": "RTI02_MANIFEST_CONFIGURED_IMAGE",
    "postgres_image_id": "RTI02_MANIFEST_IMAGE_ID",
    "postgres_image_repo_digest": "RTI02_MANIFEST_IMAGE_DIGEST",
    "postgres_image_all_repo_digests": "RTI02_MANIFEST_IMAGE_REPO_DIGESTS",
    "postgres_server_version": "RTI02_MANIFEST_SERVER_VERSION",
    "postgres_server_version_num": "RTI02_MANIFEST_SERVER_VERSION_NUM",
    "database_name": "RTI02_MANIFEST_DATABASE_NAME",
    "postgres_client_version": "RTI02_MANIFEST_POSTGRES_CLIENT_VERSION",
    "postgres_client_package_version": "RTI02_MANIFEST_POSTGRES_CLIENT_PACKAGE",
}
manifest = {key: os.environ.get(env, "") for key, env in keys.items()}
missing = [key for key, value in manifest.items() if not value]
if missing:
    raise SystemExit("Runtime manifest has missing fields: " + ", ".join(missing))
if not manifest["postgres_server_version_num"].startswith("17"):
    raise SystemExit("Runtime PostgreSQL major is not 17")
with open(sys.argv[1], "w", encoding="utf-8") as f:
    json.dump(manifest, f, indent=2, sort_keys=True)
    f.write("\n")
PY

rti02_log "Complete disposable runtime identity captured in runtime-manifest.json"
