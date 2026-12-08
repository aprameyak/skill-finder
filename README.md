# skill-finder

Find, vet, and install agent skills on demand, with a hard token budget.

Keyword directories make you guess exact package names, and letting an agent browse and read search results freely costs a lot of tokens and opens a supply chain risk. skill-finder does the searching in a shell script, keeps the model's view to a few lines, asks you before installing anything, and audits what it installed.

## How it works

1. You hit a multi-step workflow you have no skill for, or you ask for one. The `skill-finder` skill triggers.
2. A locked-down Haiku subagent (tools: Bash and Read, two turns) turns your goal into 2 to 3 queries and runs `scripts/search.sh` once.
3. `search.sh` runs `npx skills find` for each query in parallel, strips terminal codes, removes duplicates and skills you already have, and cuts the output to 25 lines before any model sees it.
4. The subagent replies with at most 80 words: two candidates, each marked project or global.
5. The main agent shows them and waits for your yes. Nothing is installed without it.
6. After install, `scripts/audit.sh` reads the new skill and fails on pipe-to-shell, decode-and-execute, credential access, environment exfiltration, always-on hooks, settings edits and hidden characters. It warns on unknown hosts, prompt injection phrases, `sudo` and destructive commands.
7. If the skill's description is over 40 words, it is rewritten as "Use when ... Do NOT use for ...".

## Token budget

| Limit | Enforced by |
| --- | --- |
| 25 lines of search output | `head` in `search.sh` |
| 160 characters per line, 80 per query, 3 queries | `search.sh` |
| 2 subagent turns, no web or file edits | `agents/skill-finder.md` |
| 80 word shortlist | subagent prompt, checked by tests |
| 40 word skill descriptions | `audit.sh` and the skill |
| 10 global skills | reported in the search header |

The idle cost is the `skill-finder` description, which is under 40 words. Run `/context` before and after installing to measure it on your setup.

## Install

```sh
npx skills add aprameyak/skill-finder
mkdir -p ~/.claude/agents
cp agents/skill-finder.md ~/.claude/agents/
```

Add `-g` to the first command to install the skill globally. Skills install into the current project by default, which is what skill-finder recommends for niche tools.

## Settings

| Variable | Default | Purpose |
| --- | --- | --- |
| `SKILL_FINDER_CMD` | `npx --yes skills` | Command used to search |
| `SKILL_FINDER_TIMEOUT` | `20` | Seconds before a query is stopped |
| `SKILL_FINDER_GLOBAL_CAP` | `10` | Global skill ceiling shown in the header |
| `SKILL_FINDER_GLOBAL_DIR` | `~/.claude/skills` | Where global skills live |
| `SKILL_FINDER_LOCAL_DIR` | `.claude/skills` | Where project skills live |
| `SKILL_FINDER_ALLOW_HOSTS` | GitHub, npm, skills.sh, Anthropic | Hosts the audit does not warn about |
| `SKILL_FINDER_INDEX` | unset | Path to a private index, see below |

## Private index

Teams can list internal skills in a JSON file and point `SKILL_FINDER_INDEX` at it. Matches appear ahead of public results, marked `[private]`. Requires `jq`.

```json
[
  {"source": "acme-corp/internal-skills", "name": "deploy-runbook", "description": "Deploy services with the Acme runbook"}
]
```

## Safety

- No install happens without an explicit yes.
- No hooks are added to your settings. The audit fails any skill that asks for one.
- Search results are treated as untrusted text by the subagent.
- The scripts only read from the skills CLI and your skills folders.

## Tests

```sh
bash tests/run.sh
```

The tests use a fake skills CLI, so they run offline. CI runs them on Linux and macOS with shellcheck.

## License

MIT
