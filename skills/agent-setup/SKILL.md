---
name: agent-setup
description: >-
  Set up coding agents from one shared rules file and one skills install:
  link each installed agent's global instructions (Claude Code, Codex,
  opencode, Gemini CLI, Antigravity) to a single source, install the skills
  for every detected agent, check instruction size budgets, and give
  sub-agents cheaper models. Use when installing or trying a coding agent,
  syncing global rules across agents, or finding why an agent ignores them.
  Not for a repo's own AGENTS.md content or for writing skills
---

# Agent Setup

**One rules file, linked into every agent's global instructions; one skills install for every agent.** Edit the source and every agent reads the change at its next session.

**Verified:** opencode v2.5.1 run (2026-12-15). Codex, Gemini CLI, Antigravity and T3 Code from their own docs on 2026-12-15, not run: check the paths below against an installed version before relying on them, and run `status` after installing one.

## Critical Rules

1. **`status` first, `link` as a dry run, `--apply` only on the user's yes.** It replaces files in the user's home; it keeps each one as `<file>.bak-<stamp>`, but say which files it moves before applying.
2. **The source holds rules, never secrets**: every agent reads it every session, and the user may publish it.
3. **Keep the source small** -- it costs context in every session of every agent (Budgets).
4. **Never edit an agent's own copy.** A linked file is the source; an unlinked one drifts. Only agents whose directory exists are linked, and an agent creates it on its first run or sign-in: install it, run it once, then run `link` again.

## Steps

```bash
bash {skill_dir}/scripts/agent-setup.sh status            # read-only: each agent, what is there, the budgets
bash {skill_dir}/scripts/agent-setup.sh link              # dry run: what --apply would move and link
bash {skill_dir}/scripts/agent-setup.sh link --apply      # on the user's yes
bunx skills add dmythro/agent-skills#<sha> --list         # read-only: the skills on offer at one commit
bunx skills add dmythro/agent-skills#<sha> -g -s <names> -a <agents>   # the user's picks, on their yes
```

**Skills install only on the user's yes, after they have seen what they get**: a skill is third-party instructions every agent then follows. Inside an agent the CLI asks nothing -- it detects the agent and answers yes itself (skills v1.11.0) -- and it prints no audit while telemetry is off (`DO_NOT_TRACK`, `DISABLE_TELEMETRY`). So list the skills and show the user each pick's audit (`https://skills.sh/<owner>/<repo>/<skill>`) and its SKILL.md first, whichever way it installs; then install only their picks, or give them the command for their own terminal. Name the agents with `-a` (`claude-code`, `codex`, `opencode`, `gemini-cli`, `antigravity`, as `status` found them; it reports Gemini CLI and Antigravity as one, so ask which the user has): inside an agent the CLI installs only for itself, and a terminal may reuse an earlier choice. Review and install one commit (`#<sha>`, from `git ls-remote https://github.com/dmythro/agent-skills HEAD`), so what installs is what was shown.

The source is `$AGENT_RULES`, else `~/.agents/AGENTS.md`; `--source FILE` picks another. Later: `bunx skills update -g`, which only refreshes installed skills. To check an agent loaded the rules, ask it what its global instructions say about one rule; that costs one short turn.

## Agents

| Agent | Global rules file | Skills (`skills add -g`) |
|---|---|---|
| Claude Code | `~/.claude/CLAUDE.md` | `~/.claude/skills` |
| Codex | `~/.codex/AGENTS.md` (`$CODEX_HOME`) | `~/.agents/skills` |
| opencode | `$XDG_CONFIG_HOME/opencode/AGENTS.md` (`~/.config/opencode`) | `~/.config/opencode/skills`; also reads `~/.claude/skills`, `~/.agents/skills` |
| Gemini CLI | `~/.gemini/GEMINI.md` | `~/.gemini/skills`; `~/.agents/skills` wins |
| Antigravity | `~/.gemini/GEMINI.md` (shared with Gemini CLI) | `~/.gemini/config/skills` (sources disagree: check) |
| T3 Code | None: a GUI over the agents above, each with its own files | -- |

**When to delegate is a rule, not setup**: it belongs in the shared rules file. A sub-agent without a model inherits its parent's; where an agent fixes sub-agent models in files rather than per call (Codex `~/.codex/agents/*.toml`, opencode an agent's `model`, Antigravity `model: flash` in `~/.gemini/config/agents/`), set a cheaper one there on the user's request.

## Traps

- **opencode falls back to `~/.claude/CLAUDE.md`** while its own file is missing (`status` says so). `OPENCODE_DISABLE_CLAUDE_CODE_PROMPT=1` stops it reading any CLAUDE.md; `OPENCODE_DISABLE_CLAUDE_CODE=1` also skips `.claude` skills.
- **Codex reads `AGENTS.override.md` first**, in `~/.codex` and in each project directory: a non-empty one hides `AGENTS.md`. `status` names one it finds.
- **Antigravity also reads `~/.gemini/AGENTS.md`, `~/.gemini/config/AGENTS.md` and `~/.gemini/config/GEMINI.md`**: keep only the linked `GEMINI.md`, or the rules load twice. Gemini CLI reads `AGENTS.md` in projects only with `"context": {"fileName": ["AGENTS.md", "GEMINI.md"]}` in `~/.gemini/settings.json`.

## Budgets

- **Codex** stops reading a repo's `AGENTS.md` files (root down to the working directory) at `project_doc_max_bytes`, 32 KiB by default; the global file is loaded apart from that budget (`codex-rs/core/src/agents_md.rs`, 2026-12-15). `status`, run inside a repo, sums those files. Over it: trim the repo's file, or raise `project_doc_max_bytes` in `~/.codex/config.toml`.
- **Antigravity** truncates each rules file past 24,000 bytes, and the global and always-on rules share 20,000 tokens.
- **Claude Code and opencode** set no limit, but every byte is read every session.
