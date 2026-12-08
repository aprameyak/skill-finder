#!/usr/bin/env bash
set -u

MAX_QUERIES=3
MAX_LINES=25
MAX_LINE_CHARS=160
MAX_QUERY_CHARS=80
GLOBAL_CAP="${SKILL_FINDER_GLOBAL_CAP:-10}"
QUERY_TIMEOUT="${SKILL_FINDER_TIMEOUT:-20}"
SKILLS_CMD="${SKILL_FINDER_CMD:-npx --yes skills}"
GLOBAL_DIR="${SKILL_FINDER_GLOBAL_DIR:-$HOME/.claude/skills}"
LOCAL_DIR="${SKILL_FINDER_LOCAL_DIR:-.claude/skills}"

usage() {
  echo "usage: search.sh \"query\" [\"query\" [\"query\"]]" >&2
  exit 2
}

sanitize() {
  printf '%s' "$1" |
    tr -d '[:cntrl:]' |
    sed -e 's/^[[:space:]-]*//' -e 's/[[:space:]]*$//' -e 's/[[:space:]][[:space:]]*/ /g' |
    awk -v max="$MAX_QUERY_CHARS" '{ print substr($0, 1, max) }'
}

count_dirs() {
  local dir="$1" count=0 entry
  [ -d "$dir" ] || { echo 0; return; }
  for entry in "$dir"/*; do
    [ -e "$entry" ] || continue
    case "$(basename "$entry")" in .*) continue ;; esac
    count=$((count + 1))
  done
  echo "$count"
}

list_names() {
  local dir="$1" entry
  [ -d "$dir" ] || return 0
  for entry in "$dir"/*; do
    [ -e "$entry" ] || continue
    basename "$entry"
  done
}

run_one() {
  local query="$1" out="$2" status="$3"
  local -a cmd
  read -r -a cmd <<<"$SKILLS_CMD"
  "${cmd[@]}" find "$query" >"$out" 2>/dev/null </dev/null &
  local pid=$! ticks=0 limit=$((QUERY_TIMEOUT * 5))
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$ticks" -ge "$limit" ]; then
      kill "$pid" 2>/dev/null
      break
    fi
    sleep 0.2
    ticks=$((ticks + 1))
  done
  wait "$pid" 2>/dev/null
  echo $? >"$status"
  return 0
}

clean_stream() {
  local esc
  esc=$(printf '\033')
  sed -e "s|${esc}\\[[0-9;?]*[ -/]*[@-~]||g" -e "s|${esc}\\][^${esc}]*${esc}\\\\||g" |
    tr -d '\r' |
    tr -d '\000-\010\013-\037' |
    sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' |
    awk 'NF && $0 !~ /^└/ && $0 !~ /^Install with / && $0 !~ /^https?:\/\/skills\.sh\// { print }' |
    awk -v max="$MAX_LINE_CHARS" '{ print substr($0, 1, max) }' |
    awk '!seen[$0]++'
}

interleave() {
  local count="$1" i tab
  tab=$(printf '\t')
  for i in $(seq 1 "$count"); do
    clean_stream <"$tmp/$i.out" 2>/dev/null | awk -v q="$i" '{ print NR "\t" q "\t" $0 }'
  done |
    sort -t "$tab" -k1,1n -k2,2n |
    awk '{ sub(/^[^\t]*\t[^\t]*\t/, ""); print }'
}

drop_installed() {
  local names_file="$1"
  awk -v names_file="$names_file" '
    BEGIN {
      while ((getline line < names_file) > 0) if (line != "") installed[line] = 1
      close(names_file)
    }
    {
      token = ""
      if (match($0, /[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+(@[A-Za-z0-9_.:-]+)?/)) {
        token = substr($0, RSTART, RLENGTH)
      }
      name = ""
      if (token != "") {
        at = index(token, "@")
        if (at > 0) name = substr(token, at + 1)
        else {
          slash = index(token, "/")
          name = substr(token, slash + 1)
        }
      }
      if (name != "" && (name in installed)) { dropped++; next }
      print
    }
    END { print "__dropped__ " dropped + 0 > "/dev/stderr" }
  '
}

private_results() {
  [ -n "${SKILL_FINDER_INDEX:-}" ] && [ -f "$SKILL_FINDER_INDEX" ] || return 0
  if ! command -v jq >/dev/null 2>&1; then
    echo "INDEX_SKIPPED jq-missing"
    return 0
  fi
  local words
  words=$(printf '%s\n' "$@" | tr '[:upper:]' '[:lower:]' | tr -s ' ' '\n' | awk 'length($0) > 1' | sort -u |
    jq -R . | jq -s -c .)
  jq -r --argjson words "$words" '
    .[]? | select((.source // "") != "" and (.name // "") != "") |
    (([.name, (.description // "")] | join(" ")) | ascii_downcase) as $hay |
    select($words | any(. as $word | $hay | contains($word))) |
    "\(.source)@\(.name)  \((.description // "") | .[0:100]) [private]"
  ' "$SKILL_FINDER_INDEX" 2>/dev/null | head -n 5
}

main() {
  [ $# -ge 1 ] || usage
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/skill-finder.XXXXXX") || exit 1
  trap 'rm -rf "$tmp"' EXIT

  local -a queries=()
  local arg clean
  for arg in "$@"; do
    clean=$(sanitize "$arg")
    [ -n "$clean" ] || continue
    queries+=("$clean")
    [ "${#queries[@]}" -ge "$MAX_QUERIES" ] && break
  done
  [ "${#queries[@]}" -ge 1 ] || usage

  local index=0 query
  for query in "${queries[@]}"; do
    index=$((index + 1))
    run_one "$query" "$tmp/$index.out" "$tmp/$index.status" &
  done
  wait

  local failures=0 i
  for i in $(seq 1 "$index"); do
    [ "$(cat "$tmp/$i.status" 2>/dev/null || echo 1)" = "0" ] || failures=$((failures + 1))
  done
  if [ "$failures" -ge "$index" ]; then
    echo "search failed: the skills CLI did not return results" >&2
    exit 3
  fi

  local global local_count
  global=$(count_dirs "$GLOBAL_DIR")
  local_count=$(count_dirs "$LOCAL_DIR")
  { list_names "$GLOBAL_DIR"; list_names "$LOCAL_DIR"; } | sort -u >"$tmp/installed"

  local results dropped
  results=$({ private_results "${queries[@]}" | clean_stream; interleave "$index"; } |
    awk '!seen[$0]++' |
    drop_installed "$tmp/installed" 2>"$tmp/dropped")
  dropped=$(awk '/^__dropped__/ {print $2}' "$tmp/dropped")

  {
    echo "GLOBAL $global/$GLOBAL_CAP LOCAL $local_count DUPLICATES_DROPPED ${dropped:-0}"
    if [ -n "$results" ]; then
      printf '%s\n' "$results"
    else
      echo "NO_RESULTS fallback: /skill-creator"
    fi
  } | head -n "$MAX_LINES"
}

main "$@"
