#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root/proofs/ownership"

if command -v lake >/dev/null 2>&1; then
  lake_bin="$(command -v lake)"
elif [[ -x "$HOME/.elan/bin/lake" ]]; then
  lake_bin="$HOME/.elan/bin/lake"
else
  echo 'Lean Lake is required to check the ownership proof; install elan first.' >&2
  exit 1
fi

"$lake_bin" build
