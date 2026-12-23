#!/usr/bin/env bash
set -euo pipefail

# Check or update all Skillshare-managed upstream skills and unpacked plugin bundles,
# then re-sync every configured target.
#
# Usage:
#   ./skillshare/update.sh            # Update upstream skills & bundles, then sync
#   ./skillshare/update.sh --check    # Read-only check for available upstream updates
#   ./skillshare/update.sh --dry-run  # Preview updates and sync without writing

MODE="apply"
for arg in "$@"; do
  case "$arg" in
    --check|-c) MODE="check" ;;
    --dry-run|-n) MODE="dry-run" ;;
    -h|--help)
      sed -n '3,10p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

if ! command -v skillshare >/dev/null 2>&1; then
  echo "skillshare is not installed or not in PATH" >&2
  exit 1
fi

list_plugin_names() {
  # Query bundles and managed plugins via JSON; avoids `plugin update --all`
  # hanging on unconfigured native plugin CLIs in skillshare v0.38.8.
  local json
  json="$(skillshare plugin check -g --json </dev/null 2>/dev/null || true)"
  [ -z "$json" ] && return 0
  python3 -c '
import json, sys
data = json.loads(sys.stdin.read())
seen = set()
for item in data.get("bundles", []) + data.get("changes", []):
    name = item.get("name")
    if name and name not in seen:
        seen.add(name)
        print(name)
' <<<"$json"
}

case "$MODE" in
  check)
    echo "==> Checking standalone/tracked skills & agents..."
    skillshare check --all -g
    echo
    echo "==> Checking unpacked bundles & plugins..."
    skillshare plugin check -g --no-tui
    ;;
  dry-run)
    echo "==> Previewing skill updates..."
    skillshare update --all --dry-run -g
    while IFS= read -r name; do
      [ -z "$name" ] && continue
      echo
      echo "==> Previewing bundle/plugin update: $name..."
      skillshare plugin update "$name" --dry-run -g --no-tui </dev/null
    done < <(list_plugin_names)
    echo
    echo "==> Previewing target sync..."
    skillshare sync --all --dry-run -g
    ;;
  apply)
    echo "==> Updating standalone/tracked skills..."
    skillshare update --all --discover --prune --diff -g
    while IFS= read -r name; do
      [ -z "$name" ] && continue
      echo
      echo "==> Updating bundle/plugin: $name..."
      skillshare plugin update "$name" -g --no-tui </dev/null
    done < <(list_plugin_names)
    echo
    echo "==> Syncing all targets..."
    skillshare sync --all -g
    ;;
esac
