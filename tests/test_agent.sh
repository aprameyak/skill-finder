#!/usr/bin/env bash
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FILE="$ROOT/agents/skill-finder.md"

frontmatter=$(awk '/^---$/{n++; next} n==1' "$FILE")
body=$(awk '/^---$/{n++; next} n>=2' "$FILE")
body_words=$(echo "$body" | wc -w | tr -d ' ')

assert_eq "skill-finder" "$(echo "$frontmatter" | sed -n 's/^name: //p')" "agent name"
assert_eq "haiku" "$(echo "$frontmatter" | sed -n 's/^model: //p')" "agent uses haiku"
assert_eq "Bash, Read" "$(echo "$frontmatter" | sed -n 's/^tools: //p')" "agent tools are limited to Bash and Read"
assert_eq "2" "$(echo "$frontmatter" | sed -n 's/^maxTurns: //p')" "agent is limited to two turns"
for tool in WebFetch WebSearch Edit Write Task; do
  assert_not_contains "$tool" "$(echo "$frontmatter" | sed -n 's/^tools: //p')" "agent has no $tool"
done
assert_contains "search.sh" "$body" "agent runs the search script"
assert_contains "untrusted" "$body" "agent treats results as untrusted"
assert_contains "at most 80 words" "$body" "agent output is bounded"
assert_contains "Do not browse the web, edit files, or install anything" "$body" "agent is locked down"
assert_eq "yes" "$([ "$body_words" -le 250 ] && echo yes || echo no)" "agent prompt stays small ($body_words words)"
