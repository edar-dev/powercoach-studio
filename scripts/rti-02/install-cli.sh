#!/usr/bin/env bash
# Install the exact pinned Supabase CLI and verify the release checksum.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

os="$(uname -s | tr '[:upper:]' '[:lower:]')"
arch="$(uname -m)"
case "$arch" in
  x86_64|amd64) arch_key=AMD64 ;;
  aarch64|arm64) arch_key=ARM64 ;;
  *) echo "Unsupported architecture: $arch" >&2; exit 1 ;;
esac

case "$os" in
  linux) platform="LINUX_${arch_key}" ;;
  darwin) platform="DARWIN_${arch_key}" ;;
  *) echo "Unsupported OS: $os" >&2; exit 1 ;;
esac

asset_var="SUPABASE_CLI_${platform}_ASSET"
sha_var="SUPABASE_CLI_${platform}_SHA256"
asset="${!asset_var-}"
expected_sha="${!sha_var-}"
if [[ -z "$asset" || -z "$expected_sha" ]]; then
  echo "No pinned asset/checksum for platform $platform" >&2
  exit 1
fi

tmpdir="$(mktemp -d)"
cleanup() { rm -rf "$tmpdir"; }
trap cleanup EXIT

url="https://github.com/supabase/cli/releases/download/${SUPABASE_CLI_RELEASE_TAG}/${asset}"
rti02_log "Downloading pinned CLI ${SUPABASE_CLI_VERSION} from ${url}"
curl -fsSL -o "$tmpdir/$asset" "$url"
actual_sha="$(sha256sum "$tmpdir/$asset" | awk '{print $1}')"
if [[ "$actual_sha" != "$expected_sha" ]]; then
  echo "Checksum mismatch for $asset: got $actual_sha expected $expected_sha" >&2
  exit 1
fi

tar -xzf "$tmpdir/$asset" -C "$tmpdir"
mkdir -p "$RTI02_CLI_DIR"
install -m 0755 "$tmpdir/supabase" "$RTI02_CLI_DIR/supabase"

installed="$("$RTI02_CLI_DIR/supabase" --version | tr -d '[:space:]')"
if [[ "$installed" != "$SUPABASE_CLI_VERSION" ]]; then
  echo "Installed CLI version '$installed' does not match pin '$SUPABASE_CLI_VERSION'" >&2
  exit 1
fi

rti02_log "Installed Supabase CLI $installed at $RTI02_CLI_DIR/supabase (sha256=$actual_sha)"
printf '%s\n' "$RTI02_CLI_DIR/supabase"
