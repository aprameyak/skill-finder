#!/usr/bin/env bash
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FILE="$ROOT/skills/skill-finder/SKILL.md"

frontmatter=$(awk '/^---$/{n++; next} n==1' "$FILE")
name=$(echo "$frontmatter" | sed -n 's/^name: //p')
description=$(echo "$frontmatter" | sed -n 's/^description: //p')
words=$(echo "$description" | wc -w | tr -d ' ')
body_words=$(awk '/^---$/{n++; next} n>=2' "$FILE" | wc -w | tr -d ' ')

assert_eq "skill-finder" "$name" "name matches the folder"
assert_contains "Use when" "$description" "description has a trigger"
assert_contains "Do NOT use for" "$description" "description has a boundary"
assert_eq "yes" "$([ "$words" -le 40 ] && echo yes || echo no)" "description is at most 40 words ($words)"
assert_eq "yes" "$([ "$body_words" -le 300 ] && echo yes || echo no)" "body stays under 300 words ($body_words)"
assert_eq "1" "$(grep -c '^---$' "$FILE" | awk '{print ($1 == 2) ? 1 : 0}')" "frontmatter is delimited"
assert_contains "yes from the user" "$(cat "$FILE")" "approval gate is stated"
assert_not_contains "UserPromptSubmit" "$(cat "$FILE")" "no always-on hooks are mentioned"
