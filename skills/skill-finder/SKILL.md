---
name: skill-finder
description: Use when the user needs an unfamiliar multi-step workflow or asks to find or install a skill. Do NOT use for routine one or two step tasks or skills already installed.
---

# skill-finder

Find, vet, and install a skill with a fixed token budget. Never install without a yes from the user.

## Steps

1. Delegate to the `skill-finder` subagent with the user's goal. It runs `scripts/search.sh` once with 2 to 3 queries and returns at most 80 words: two candidates, each marked project or global.
2. Show the shortlist and ask the user to approve one. Stop until they answer. No answer or a no means do nothing.
3. Install the approved skill:
   - project: `npx skills add <package> -y`
   - global: `npx skills add <package> -g -y`, only when the search header shows global below its cap
4. Run `scripts/audit.sh` on the installed `SKILL.md`. If it reports findings, show them and ask before keeping the skill. Remove it on a no.
5. If the description is over 40 words, rewrite it as "Use when ... Do NOT use for ...".
6. Continue with the user's original task.

## Rules

- Prefer project installs. Use global only for skills needed across projects.
- Never read search results beyond what the subagent returns.
- Zero results: suggest `/skill-creator`.
- Never add hooks to settings or install anything silently.
