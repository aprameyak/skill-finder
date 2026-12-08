#!/usr/bin/env bash
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
TOTAL_PASSED=0
TOTAL_FAILED=0

for file in "$HERE"/test_*.sh; do
  [ -e "$file" ] || continue
  result=$(bash -c ". '$HERE/lib.sh'; . '$file'; echo \"__RESULT__ \$PASSED \$FAILED_COUNT\"" 2>&1)
  summary=$(printf '%s\n' "$result" | grep '^__RESULT__' | tail -1)
  printf '%s\n' "$result" | grep -v '^__RESULT__'
  passed=$(echo "$summary" | awk '{print $2}')
  failed=$(echo "$summary" | awk '{print $3}')
  TOTAL_PASSED=$((TOTAL_PASSED + ${passed:-0}))
  if [ -z "$summary" ]; then
    echo "  FAIL: $(basename "$file") did not complete"
    TOTAL_FAILED=$((TOTAL_FAILED + 1))
  else
    TOTAL_FAILED=$((TOTAL_FAILED + failed))
  fi
done

if [ "$TOTAL_FAILED" -eq 0 ]; then
  echo "OK: $TOTAL_PASSED assertions"
  exit 0
fi
echo "FAILED: $TOTAL_FAILED of $((TOTAL_PASSED + TOTAL_FAILED))"
exit 1
