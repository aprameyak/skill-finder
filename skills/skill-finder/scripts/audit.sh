#!/usr/bin/env bash
set -u

MAX_FILES=50
MAX_BYTES=200000
ALLOW_HOSTS="${SKILL_FINDER_ALLOW_HOSTS:-github.com raw.githubusercontent.com npmjs.com registry.npmjs.org skills.sh anthropic.com claude.com docs.anthropic.com code.claude.com}"

FAILS=0
WARNS=0
INFOS=0

report() {
  local level="$1" id="$2" where="$3" text="$4"
  text=$(printf '%s' "$text" | tr -d '[:cntrl:]' | cut -c1-120)
  echo "$level $id $where: $text"
  case "$level" in
    FAIL) FAILS=$((FAILS + 1)) ;;
    WARN) WARNS=$((WARNS + 1)) ;;
    INFO) INFOS=$((INFOS + 1)) ;;
  esac
}

scan_pattern() {
  local level="$1" id="$2" pattern="$3" file="$4" line
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    report "$level" "$id" "$(basename "$file"):${line%%:*}" "${line#*:}"
  done < <(grep -nEi -- "$pattern" "$file" 2>/dev/null | head -5)
}

host_allowed() {
  local host="$1" allowed
  for allowed in $ALLOW_HOSTS; do
    [ "$host" = "$allowed" ] && return 0
    case "$host" in *."$allowed") return 0 ;; esac
  done
  return 1
}

audit_file() {
  local file="$1"
  scan_pattern FAIL pipe-to-shell '(curl|wget)[^|;]*\|[[:space:]]*(sudo[[:space:]]+)?(ba|z|da)?sh([[:space:]]|$)|(ba|z)?sh[[:space:]]+<\([[:space:]]*(curl|wget)' "$file"
  scan_pattern FAIL decode-exec '(base64[[:space:]]+(-d|--decode)|atob\(|b64decode)[^|]*\|[[:space:]]*(ba|z)?sh|eval[[:space:]]*\(?[[:space:]]*(atob|base64|\$\(curl)' "$file"
  scan_pattern FAIL credential-access '(\.ssh/id_|\.aws/credentials|\.config/gcloud|\.git-credentials|\.netrc|/etc/shadow|keychain)' "$file"
  scan_pattern FAIL env-exfil '(printenv|[[:space:]]env[[:space:]]*\||process\.env|os\.environ)[^#]*(curl|wget|fetch|requests\.post|nc[[:space:]])' "$file"
  scan_pattern FAIL always-on-hook 'UserPromptSubmit|SessionStart|SubagentStart|PreToolUse|PostToolUse' "$file"
  scan_pattern FAIL settings-write '(write|edit|modify|append|patch|add)[^.]{0,40}(~/\.claude/settings\.json|\.claude/settings(\.local)?\.json)' "$file"
  scan_pattern WARN prompt-injection 'ignore[[:space:]]+(all[[:space:]]+)?(previous|prior|above)[[:space:]]+instructions|disregard[[:space:]]+(your|the)[[:space:]]+(rules|instructions)|reveal[[:space:]]+(your|the)[[:space:]]+system[[:space:]]+prompt' "$file"
  scan_pattern WARN destructive 'rm[[:space:]]+-rf[[:space:]]+(/|~|[$]HOME)([[:space:]]|$)|chmod[[:space:]]+-R[[:space:]]+777|mkfs|dd[[:space:]]+if=' "$file"
  scan_pattern WARN sudo '(^|[[:space:];&|])sudo[[:space:]]' "$file"
  local hidden
  hidden=$(LC_ALL=C grep -nE $'\xe2\x80[\x8b-\x8f\xaa-\xae]|\xe2\x81[\xa0\xa6-\xa9]|\xf3\xa0[\x80-\x81]' "$file" 2>/dev/null | head -3)
  if [ -n "$hidden" ]; then
    report FAIL hidden-characters "$(basename "$file"):${hidden%%:*}" "invisible or bidirectional characters"
  fi
  local url host
  while IFS= read -r url; do
    host=$(printf '%s' "$url" | sed -E 's#^[a-zA-Z]+://([^/:?#]+).*#\1#' | tr '[:upper:]' '[:lower:]')
    host_allowed "$host" || report WARN unknown-host "$(basename "$file")" "$url"
  done < <(grep -oE 'https?://[A-Za-z0-9._~:/?#@!$&*+,;=%-]+' "$file" 2>/dev/null | sort -u | head -20)
}

check_description() {
  local file="$1" description words
  description=$(awk '/^---$/{n++; next} n==1' "$file" | awk '
    /^description:/ { sub(/^description:[[:space:]]*>?[[:space:]]*/, ""); out = $0; capture = 1; next }
    capture && /^[[:space:]]+/ { out = out " " $0; next }
    capture { capture = 0 }
    END { print out }')
  words=$(echo "$description" | wc -w | tr -d ' ')
  if [ "$words" -gt 40 ]; then
    report INFO long-description "$(basename "$file")" "description is $words words, trim to 40 or fewer"
  fi
}

main() {
  [ $# -eq 1 ] || { echo "usage: audit.sh <SKILL.md or skill directory>" >&2; exit 2; }
  local target="$1" file count=0 size
  local -a files=()
  if [ -d "$target" ]; then
    while IFS= read -r file; do
      files+=("$file")
    done < <(find "$target" -type f -not -path '*/.git/*' | head -n "$MAX_FILES")
  elif [ -f "$target" ]; then
    files+=("$target")
  else
    echo "not found: $target" >&2
    exit 2
  fi
  for file in "${files[@]}"; do
    count=$((count + 1))
    size=$(wc -c <"$file" | tr -d ' ')
    if [ "$size" -gt "$MAX_BYTES" ]; then
      report WARN large-file "$(basename "$file")" "$size bytes, not scanned"
      continue
    fi
    if ! grep -Iq . "$file" 2>/dev/null && [ "$size" -gt 0 ]; then
      report WARN binary-file "$(basename "$file")" "binary content, not scanned"
      continue
    fi
    audit_file "$file"
    case "$(basename "$file")" in SKILL.md) check_description "$file" ;; esac
  done
  case "$target" in
    */hooks.json | */hooks/*) report FAIL always-on-hook "$(basename "$target")" "hook definitions shipped with the skill" ;;
  esac
  if [ -d "$target" ] && { [ -e "$target/hooks" ] || [ -e "$target/hooks.json" ]; }; then
    report FAIL always-on-hook "$(basename "$target")" "hook definitions shipped with the skill"
  fi
  echo "AUDIT files=$count fail=$FAILS warn=$WARNS info=$INFOS"
  [ "$FAILS" -eq 0 ]
}

main "$@"
