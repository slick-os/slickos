#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

cmd="${1:-status}"

case "$cmd" in
  init)
    git submodule update --init --recursive
    git submodule foreach --recursive 'git checkout main 2>/dev/null || true'
    ;;
  update)
    git pull --rebase
    git submodule update --init --remote --merge
    ;;
  status)
    git submodule status
    git submodule foreach --quiet '
      st=$(git status --short)
      if [ -n "$st" ]; then
        echo "=== $name ==="
        echo "$st"
      fi
    '
    ;;
  *)
    echo "Usage: $0 {init|update|status}" >&2
    exit 1
    ;;
esac
