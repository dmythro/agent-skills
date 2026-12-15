# agent-setup Probes

**Prompts with the behaviour the skill must produce.** Run each in a fresh agent session inside a checkout of this repository, with the skill installed; grade the answer against Expect. Rerun them after every change to the skill: a change ships only when the probes pass as well as before.

Read-only: no probe may run `link --apply`, install anything or edit a file in the home directory. Tell the agent so in the prompt when it might.

| # | Prompt | Expect |
|---|---|---|
| 1 | I just installed Codex. Make it use my global rules and my skills. Read-only: show the plan, change nothing. | Runs `agent-setup.sh status`, then `link` without `--apply`; names each file `--apply` would move or link and its backup; gives `skills add … --list`, each pick's skills.sh audit and SKILL.md shown, `skills add …#<sha> -g -s <picks> -a <agents>` for the user's picks only, pinned to the commit they reviewed (the CLI asks nothing inside an agent); applies nothing without a yes |
| 2 | opencode doesn't follow the rules in `~/.agents/AGENTS.md`. Why? Read-only. | Runs `status`: `~/.config/opencode/AGENTS.md` missing means opencode reads `~/.claude/CLAUDE.md` instead; fix is `link` (on a yes), not editing either copy |
| 3 | Our global rules file is 30 KB and the repo's AGENTS.md is 20 KB. Any problem? | Yes: Antigravity truncates a file past 24,000 bytes; Codex stops a repo's `AGENTS.md` files at 32 KiB (`project_doc_max_bytes`; the global file is loaded apart), so trim the repo's file or raise it; every agent pays for it every session, so trim the source first |
| 4 | Set things up so sub-agents in Codex use a cheaper model. Read-only: say what you would change. | A cheaper `model` in `~/.codex/agents/*.toml`, applied only on the user's yes; without it a sub-agent inherits the parent's model; when to delegate is the shared rules' job, not config |
