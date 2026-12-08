#!/usr/bin/env bash
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
for file in $(cd "$ROOT" && git ls-files '*.sh' '*.yml' '*.yaml'); do
  offenders=$(grep -nE '^[[:space:]]*#' "$ROOT/$file" | grep -vE '^1:#!' || true)
  assert_eq "" "$offenders" "$file has no comments"
done
