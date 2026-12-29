#!/usr/bin/env bash
# Install the exact pinned Deno and verify the release checksum. Prints the binary path.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"
# shellcheck disable=SC1091
source "$RTI02_ROOT/tool/rti-02/deno-pin.env"

deno_bin="$RTI02_CLI_DIR/deno-$DENO_VERSION/deno"
if [[ ! -x "$deno_bin" ]]; then
  case "$(uname -s)-$(uname -m)" in
    Linux-x86_64) platform=LINUX_AMD64 ;;
    Linux-aarch64|Linux-arm64) platform=LINUX_ARM64 ;;
    Darwin-x86_64) platform=DARWIN_AMD64 ;;
    Darwin-arm64) platform=DARWIN_ARM64 ;;
    *) echo "Unsupported platform for the pinned Deno: $(uname -s)-$(uname -m)" >&2; exit 1 ;;
  esac
  asset_var="DENO_${platform}_ASSET"
  sha_var="DENO_${platform}_SHA256"
  tmpdir="$(mktemp -d)"
  trap 'rm -rf "$tmpdir"' EXIT
  curl -fsSL -o "$tmpdir/deno.zip" "https://github.com/denoland/deno/releases/download/v$DENO_VERSION/${!asset_var}"
  actual_sha="$(sha256sum "$tmpdir/deno.zip" | awk '{print $1}')"
  if [[ "$actual_sha" != "${!sha_var}" ]]; then
    echo "Checksum mismatch for ${!asset_var}: got $actual_sha expected ${!sha_var}" >&2
    exit 1
  fi
  mkdir -p "$(dirname "$deno_bin")"
  python3 -m zipfile -e "$tmpdir/deno.zip" "$tmpdir"
  install -m 0755 "$tmpdir/deno" "$deno_bin"
  rti02_log "Installed Deno $DENO_VERSION (sha256=$actual_sha)" >&2
fi

installed="$("$deno_bin" --version | awk 'NR==1 {print $2}')"
if [[ "$installed" != "$DENO_VERSION" ]]; then
  echo "Installed Deno '$installed' does not match pin '$DENO_VERSION'" >&2
  exit 1
fi
printf '%s\n' "$deno_bin"
