#!/usr/bin/env bash
# Check that every package pinned in plugins/couchbase/uv.lock installs from a pre-built wheel on each platform
# and Python version the Claude Code plugin supports.
#
# The plugin starts the MCP server with `uv run --frozen --no-build ...` (see
# plugins/couchbase/.claude-plugin/plugin.json), so a locked package with no wheel for a user's platform makes
# the server fail to start there. Run this after every `uv lock`.
#
# Linux targets assume glibc 2.28+ (Ubuntu 18.04+, RHEL 8+); rapidfuzz needs at least that.
set -euo pipefail
cd "$(dirname "$0")/../plugins/couchbase"

platforms=(
  x86_64-apple-darwin
  aarch64-apple-darwin
  x86_64-manylinux_2_28
  aarch64-manylinux_2_28
  x86_64-pc-windows-msvc
)
pythons=(3.11 3.12 3.13 3.14)

req=$(mktemp)
trap 'rm -f "$req"' EXIT
uv export --frozen --no-dev --no-hashes --no-emit-project --quiet > "$req"

failures=0
for platform in "${platforms[@]}"; do
  for python in "${pythons[@]}"; do
    if out=$(uv pip compile "$req" --python-platform "$platform" --python-version "$python" \
        --only-binary :all: --no-header --quiet 2>&1); then
      printf 'ok    %-26s Python %s\n' "$platform" "$python"
    else
      failures=$((failures + 1))
      printf 'FAIL  %-26s Python %s\n' "$platform" "$python"
      printf '%s\n' "$out" | sed 's/^/      /'
    fi
  done
done

if (( failures > 0 )); then
  echo "---"
  echo "$failures platform/Python combination(s) can't install uv.lock from wheels alone."
  exit 1
fi
echo "---"
echo "uv.lock installs from wheels on every supported platform."
