#!/usr/bin/env bash
[ "$1" = "find" ] || exit 64
esc=$(printf '\033')
case "$2" in
  alpha)
    printf '%s[32mvercel-labs/agent-skills@web-design%s[0m  1.2K installs\r\n' "$esc" "$esc"
    printf '\n'
    printf '%s[1mowner/repo@pdf-tools%s[0m  900 installs\n' "$esc" "$esc"
    ;;
  beta)
    printf 'owner/repo@pdf-tools  900 installs\n'
    printf 'acme/skills@calendar  50 installs\n'
    ;;
  many)
    for n in $(seq 1 60); do echo "acme/skills@tool-$n  $n installs"; done
    ;;
  long)
    printf 'acme/skills@long %s\n' "$(printf 'x%.0s' $(seq 1 400))"
    ;;
  real)
    printf '\nInstall with npx skills add <owner/repo@skill>\n\n'
    printf 'anthropics/skills@pdf 247.2K installs\n'
    printf '\xe2\x94\x94 https://skills.sh/anthropics/skills/pdf\n\n'
    printf 'openai/skills@pdf-fill 14.3K installs\n'
    printf '\xe2\x94\x94 https://skills.sh/openai/skills/pdf-fill\n\n'
    ;;
  qa)
    for n in $(seq 1 30); do echo "alpha/skills@a-$n  $n installs"; done
    ;;
  qb)
    for n in $(seq 1 30); do echo "beta/skills@b-$n  $n installs"; done
    ;;
  slow)
    sleep 5
    echo "acme/skills@slow  1 installs"
    ;;
  fail)
    exit 1
    ;;
  empty)
    ;;
  installed)
    echo "acme/skills@already-here  10 installs"
    echo "acme/skills@fresh-one  10 installs"
    ;;
  *)
    echo "acme/skills@$2  1 installs"
    ;;
esac
