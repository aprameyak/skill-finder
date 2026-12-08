#!/usr/bin/env bash
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SEARCH="$ROOT/skills/skill-finder/scripts/search.sh"
export SKILL_FINDER_CMD="bash $ROOT/tests/fixtures/fake-skills.sh"
WORK=$(mktemp -d)
export SKILL_FINDER_GLOBAL_DIR="$WORK/global"
export SKILL_FINDER_LOCAL_DIR="$WORK/local"
mkdir -p "$SKILL_FINDER_GLOBAL_DIR" "$SKILL_FINDER_LOCAL_DIR"

run() {
  OUT=$(bash "$SEARCH" "$@" 2>"$WORK/err")
  STATUS=$?
  ERR=$(cat "$WORK/err")
}

run alpha
assert_status 0 "$STATUS" "basic query succeeds"
assert_contains "vercel-labs/agent-skills@web-design  1.2K installs" "$OUT" "ANSI codes and CR are stripped"
assert_not_contains "$(printf '\033')" "$OUT" "no escape characters remain"
assert_not_contains "$(printf '\r')" "$OUT" "no carriage returns remain"
assert_eq "GLOBAL 0/10 LOCAL 0 DUPLICATES_DROPPED 0" "$(echo "$OUT" | head -1)" "header line"

run alpha beta
assert_eq "1" "$(echo "$OUT" | grep -c 'owner/repo@pdf-tools')" "duplicate rows across queries are merged"
assert_contains "acme/skills@calendar" "$OUT" "second query results are included"

run many
assert_eq "25" "$(echo "$OUT" | wc -l | tr -d ' ')" "output is capped at 25 lines"

run long
assert_eq "1" "$(echo "$OUT" | awk 'length($0) > 160' | wc -l | tr -d ' ' | awk '{print ($1 == 0) ? 1 : 0}')" "long lines are truncated"

run empty
assert_status 0 "$STATUS" "empty results are not an error"
assert_contains "NO_RESULTS fallback: /skill-creator" "$OUT" "zero matches suggest skill-creator"

run fail
assert_status 3 "$STATUS" "all queries failing exits with 3"
assert_contains "search failed" "$ERR" "failure is explained on stderr"

run fail alpha
assert_status 0 "$STATUS" "one failing query does not fail the search"
assert_contains "web-design" "$OUT" "results from the working query remain"

run
assert_status 2 "$STATUS" "no arguments is a usage error"
run "" "   "
assert_status 2 "$STATUS" "blank queries are a usage error"

run a b c d e
assert_status 0 "$STATUS" "extra queries are ignored"
assert_not_contains "skills@d " "$OUT" "only three queries run"
assert_contains "skills@c " "$OUT" "third query runs"

run "--help"
assert_contains "skills@help" "$OUT" "leading dashes are stripped from queries"

run "$(printf 'x%.0s' $(seq 1 300))"
assert_status 0 "$STATUS" "very long queries are accepted"
assert_eq "1" "$(echo "$OUT" | grep -c 'skills@x\{80\} ')" "queries are cut to 80 characters"

SKILL_FINDER_TIMEOUT=1 run slow alpha
assert_status 0 "$STATUS" "a slow query is killed without failing the others"
assert_not_contains "acme/skills@slow" "$OUT" "slow output is dropped"
assert_contains "web-design" "$OUT" "fast query still returns"

mkdir -p "$SKILL_FINDER_GLOBAL_DIR/already-here" "$SKILL_FINDER_LOCAL_DIR/other"
run installed
assert_not_contains "already-here" "$OUT" "installed skills are removed from results"
assert_contains "fresh-one" "$OUT" "new skills remain"
assert_eq "GLOBAL 1/10 LOCAL 1 DUPLICATES_DROPPED 1" "$(echo "$OUT" | head -1)" "counts reflect installed skills"

for n in 1 2 3 4 5 6 7 8 9; do mkdir -p "$SKILL_FINDER_GLOBAL_DIR/skill-$n"; done
run alpha
assert_contains "GLOBAL 10/10" "$OUT" "global cap is reported when reached"

SKILL_FINDER_GLOBAL_CAP=3 run alpha
assert_contains "GLOBAL 10/3" "$OUT" "cap is configurable"

rm -rf "$WORK"

WORK=$(mktemp -d)
export SKILL_FINDER_GLOBAL_DIR="$WORK/global"
export SKILL_FINDER_LOCAL_DIR="$WORK/local"
mkdir -p "$SKILL_FINDER_GLOBAL_DIR" "$SKILL_FINDER_LOCAL_DIR"
cat >"$WORK/index.json" <<'JSON'
[
  {"source": "acme-corp/internal-skills", "name": "deploy-runbook", "description": "Deploy services with the Acme runbook"},
  {"source": "acme-corp/internal-skills", "name": "invoice-tools", "description": "Generate invoices"},
  {"source": "", "name": "broken"},
  {"name": "nosource"}
]
JSON

SKILL_FINDER_INDEX="$WORK/index.json" run "deploy service"
assert_contains "acme-corp/internal-skills@deploy-runbook  Deploy services with the Acme runbook [private]" "$OUT" "private index entries are included"
assert_not_contains "invoice-tools" "$OUT" "unrelated private entries are excluded"
assert_not_contains "broken" "$OUT" "malformed entries are ignored"
assert_eq "acme-corp/internal-skills@deploy-runbook" "$(echo "$OUT" | sed -n 2p | awk '{print $1}')" "private results come first"

SKILL_FINDER_INDEX="$WORK/missing.json" run alpha
assert_status 0 "$STATUS" "a missing index is ignored"
assert_not_contains "[private]" "$OUT" "no private results without an index"

printf 'not json' >"$WORK/bad.json"
SKILL_FINDER_INDEX="$WORK/bad.json" run alpha
assert_status 0 "$STATUS" "an invalid index does not break search"
assert_contains "web-design" "$OUT" "public results still return"

rm -rf "$WORK"

WORK=$(mktemp -d)
export SKILL_FINDER_GLOBAL_DIR="$WORK/global"
export SKILL_FINDER_LOCAL_DIR="$WORK/local"
mkdir -p "$SKILL_FINDER_GLOBAL_DIR" "$SKILL_FINDER_LOCAL_DIR"

run real
assert_eq "3" "$(echo "$OUT" | wc -l | tr -d ' ')" "real CLI output keeps only header and result rows"
assert_not_contains "skills.sh" "$OUT" "url lines are dropped"
assert_not_contains "Install with" "$OUT" "boilerplate line is dropped"
assert_contains "anthropics/skills@pdf 247.2K installs" "$OUT" "result rows are kept"

LC_ALL=C run real
assert_status 0 "$STATUS" "works in the C locale with multibyte output"
assert_contains "openai/skills@pdf-fill" "$OUT" "results survive the C locale"

rm -rf "$WORK"

WORK=$(mktemp -d)
export SKILL_FINDER_GLOBAL_DIR="$WORK/global"
export SKILL_FINDER_LOCAL_DIR="$WORK/local"
mkdir -p "$SKILL_FINDER_GLOBAL_DIR" "$SKILL_FINDER_LOCAL_DIR"

run qa qb
assert_eq "25" "$(echo "$OUT" | wc -l | tr -d ' ')" "interleaved output is still capped"
assert_eq "12" "$(echo "$OUT" | grep -c 'alpha/skills@')" "first query gets half of the rows"
assert_eq "12" "$(echo "$OUT" | grep -c 'beta/skills@')" "second query gets half of the rows"
assert_eq "alpha/skills@a-1" "$(echo "$OUT" | sed -n 2p | awk '{print $1}')" "first row comes from the first query"
assert_eq "beta/skills@b-1" "$(echo "$OUT" | sed -n 3p | awk '{print $1}')" "second row comes from the second query"

run qa qb alpha
assert_eq "25" "$(echo "$OUT" | wc -l | tr -d ' ')" "three queries stay capped"
assert_contains "agent-skills@web-design" "$OUT" "the third query is represented"

rm -rf "$WORK"
