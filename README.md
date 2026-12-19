# Agent Skills

A collection of agent skills for [OpenCode](https://opencode.ai), [Claude Code](https://docs.anthropic.com/en/docs/claude-code) and other AI agents, installable via [skills.sh](https://skills.sh).

## Available Skills

| Skill | Description | Install |
|---|---|---|
| `bun-cli` | Bun CLI: package management, scripts, type checking (`bun check`), linting (`bun lint`), formatting (`bun fmt`), testing with Vitest and Jest imports, bundling and `.d.ts` output, executables and the `bun compile` AOT compiler, install layout (isolated linker + global store), per-release upgrade guide | `bunx skills add dmythro/agent-skills --skill bun-cli` <br> `npx skills add dmythro/agent-skills --skill bun-cli` |
| `bun-api` | Bun runtime API: HTTP server + routes, WebSockets, `fetch()` sessions and proxies, file I/O, shell, SQLite, SQL client (PostgreSQL/MySQL), S3 storage, Redis, tar and zip archives, compression, diffs, images, WebView, secrets, cron, parsers, hashing, utilities, per-release upgrade guide | `bunx skills add dmythro/agent-skills --skill bun-api` <br> `npx skills add dmythro/agent-skills --skill bun-api` |
| `git-commit` | Conventional Commits format for all git commits and PR/MR titles | `bunx skills add dmythro/agent-skills --skill git-commit` <br> `npx skills add dmythro/agent-skills --skill git-commit` |
| `git-pr` | PR and MR workflows for GitHub (gh) and GitLab (glab): creation, review, comments, cost-aware bot review loop (GitHub: Copilot, CodeRabbit), Copilot review configuration, merging, stacked PRs | `bunx skills add dmythro/agent-skills --skill git-pr` <br> `npx skills add dmythro/agent-skills --skill git-pr` |
| `coderabbit` | CodeRabbit CLI local reviews (pre-commit/pre-push/pre-PR) + `.coderabbit.yaml` low-noise configuration + cloud Coding Agent tasks (`coderabbit code`) | `bunx skills add dmythro/agent-skills --skill coderabbit` <br> `npx skills add dmythro/agent-skills --skill coderabbit` |
| `git-ci` | CI/CD status queries for GitHub Actions (gh) and GitLab CI (glab) | `bunx skills add dmythro/agent-skills --skill git-ci` <br> `npx skills add dmythro/agent-skills --skill git-ci` |
| `git-project` | GitHub Projects (v2) setup + management: epics with native sub-issues, board Status flow, Project priorities, native issue Types, milestone scoping, Epic/Upcoming roadmap views, team access grants | `bunx skills add dmythro/agent-skills --skill git-project` <br> `npx skills add dmythro/agent-skills --skill git-project` |
| `deps-upgrade` | Dependency upgrade validation for bun/npm/pnpm/yarn: delta from git, peer and engine conflicts, release notes, breaking changes, migrations and codemods, held-back package analysis, verification gates | `bunx skills add dmythro/agent-skills --skill deps-upgrade` <br> `npx skills add dmythro/agent-skills --skill deps-upgrade` |
| `agent-setup` | One rules file linked into every coding agent's global instructions (Claude Code, Codex, opencode, Gemini CLI, Antigravity), one skills install, size budgets, cheaper models for sub-agents | `bunx skills add dmythro/agent-skills --skill agent-setup` <br> `npx skills add dmythro/agent-skills --skill agent-setup` |

## Tool Versions

The CLI version each skill was last verified against. A newer installed version is not an error -- it is the gap to check: read that tool's changelog since the pinned version, then update the skill and this table together.

| Skill | Tool | Verified against | Checked |
|---|---|---|---|
| `bun-cli`, `bun-api` | Bun | v1.5.0 | 2026-12-18 |
| `coderabbit` | CodeRabbit CLI | v0.9.9 | 2026-12-15 |
| `git-pr`, `git-ci`, `git-project` | GitHub CLI (`gh`) | v2.107.0 | 2026-12-10 |
| `git-pr`, `git-ci` | GitLab CLI (`glab`) | not verified | -- |
| `deps-upgrade` | bun / npm / pnpm / yarn | 1.3.14 / 11.19.0 / 11.21.0 / 4.18.0 | 2026-08-15 |
| `deps-upgrade` | GitHub CLI (`gh`) | v2.107.0 | 2026-12-10 |
| `agent-setup` | opencode | v2.5.1 (Codex, Gemini CLI, Antigravity: docs only) | 2026-12-15 |

`git-commit` drives no CLI surface beyond plain `git`, so it carries no pin.

## Install

Install individual skills:

```bash
bunx skills add dmythro/agent-skills --skill bun-cli
bunx skills add dmythro/agent-skills --skill bun-api
bunx skills add dmythro/agent-skills --skill git-commit
bunx skills add dmythro/agent-skills --skill git-pr
bunx skills add dmythro/agent-skills --skill git-ci
bunx skills add dmythro/agent-skills --skill git-project
bunx skills add dmythro/agent-skills --skill coderabbit
bunx skills add dmythro/agent-skills --skill deps-upgrade

# or with npx
npx skills add dmythro/agent-skills --skill bun-cli
npx skills add dmythro/agent-skills --skill bun-api
npx skills add dmythro/agent-skills --skill git-commit
npx skills add dmythro/agent-skills --skill git-pr
npx skills add dmythro/agent-skills --skill git-ci
npx skills add dmythro/agent-skills --skill git-project
npx skills add dmythro/agent-skills --skill coderabbit
npx skills add dmythro/agent-skills --skill deps-upgrade
```

Or install all skills at once:

```bash
bunx skills add dmythro/agent-skills
# or
npx skills add dmythro/agent-skills
```

Or use the GitHub CLI (`gh` >= 2.90, `gh skill` is in public preview and may change):

```bash
gh skill install dmythro/agent-skills git-pr
# alias: gh skills add dmythro/agent-skills git-pr
```

`gh skill install` auto-detects the agent host (Claude Code, Copilot, Cursor, OpenCode, and others) and supports `--agent` and `--scope` to target one explicitly.

## Update

```bash
bunx skills update
# or
npx skills update
```

## Recommended Skills

Other useful skills from the community:

| Skill | Description | Install |
|---|---|---|
| `gh-cli` | GitHub CLI: comprehensive command reference for repos, PRs, issues, Actions, releases | `bunx skills add github/awesome-copilot --skill gh-cli` <br> `npx skills add github/awesome-copilot --skill gh-cli` |
| `next-best-practices` | Next.js: RSC, data patterns, routing, metadata, error handling, optimization | `bunx skills add vercel-labs/next-skills --skill next-best-practices` <br> `npx skills add vercel-labs/next-skills --skill next-best-practices` |
| `elysiajs` | Elysia: type-safe Bun web framework -- routing, validation, auth, WebSocket | `bunx skills add elysiajs/skills --skill elysiajs` <br> `npx skills add elysiajs/skills --skill elysiajs` |

## Agent Allowlist

Skills with CLI commands include a `references/allowlist.md` with tiered auto-approval patterns for Claude Code `settings.json` or OpenCode config -- read-only commands safe to auto-approve:

- [`bun-cli/references/allowlist.md`](skills/bun-cli/references/allowlist.md) -- `bun info`, `bun pm`, `bun run`, `bun test`, etc.
- [`git-pr/references/allowlist.md`](skills/git-pr/references/allowlist.md) -- `gh pr view`, `gh issue list`, `glab mr view`, `glab mr list`, etc.
- [`git-ci/references/allowlist.md`](skills/git-ci/references/allowlist.md) -- `gh pr checks`, `gh run list`, `glab ci status`, `glab ci list`, etc.
- [`git-project/references/allowlist.md`](skills/git-project/references/allowlist.md) -- `gh project list`, `gh project field-list`, `gh project item-list`, sub-issue reads, etc.
- [`coderabbit/references/allowlist.md`](skills/coderabbit/references/allowlist.md) -- `coderabbit auth status`, `coderabbit doctor`, `coderabbit stats`, cached findings replay, etc.
- [`deps-upgrade/references/allowlist.md`](skills/deps-upgrade/references/allowlist.md) -- `bun outdated`, `npm view`, `npm ls`, `bun why`, `pnpm audit`, `gh release view`, etc.

## License

MIT
