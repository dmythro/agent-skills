---
name: coderabbit
description: >-
  CodeRabbit CLI local reviews, .coderabbit.yaml configuration, and cloud
  tasks (coderabbit code). Use when reviewing local changes before a push or
  PR, installing or driving the coderabbit/cr CLI, iterating fix-and-verify
  within its hourly limits, starting or following a cloud task, creating or
  tuning .coderabbit.yaml, or reducing review noise. Not for PR-side review
  rounds and threads (git-pr), commits (git-commit) or CI status (git-ci)
---

# CodeRabbit CLI and Configuration

**Local-first AI code review: catch issues before they reach the PR.** The CodeRabbit CLI (`coderabbit`, alias `cr`) reviews working-tree or branch changes locally, so the PR-side review becomes confirmation instead of iteration -- this saves billable PR review rounds (both CodeRabbit's own quota and any Copilot credits). This file holds the rules and the everyday local loop; the table at the end names the reference for each topic: review flags, output, rate limits, `.coderabbit.yaml`, setup, and the beta cloud Coding Agent. PR-side mechanics (threads, re-requests, bounces, the bot loop) live in the `git-pr` skill.

**Verified against CodeRabbit CLI v0.9.3** (2026-11-09): every subcommand's `--help` on the Homebrew build diffed against the official v0.9.2 build run alongside, and against the [CLI command reference](https://docs.coderabbit.ai/cli/reference), now generated from v0.9.2 `--help`. Only three things moved: `api me` (internal preview) and `code permissions` are new, and `code new --access` gains `full-access` and applies from the first turn. `api me` was run; the hidden and removed review flags re-run on a clean tree, unchanged from v0.9.2; the hidden top-level `handoff` alias still parses; `usage --agent` read. Also checked: the [CLI changelog](https://docs.coderabbit.ai/changelog), whose newest CLI entry is still v0.9.1, and the [agent-mode](https://docs.coderabbit.ai/cli/agent-mode) page. The cloud-task, review-command, plans, rate-limit and usage-based add-on pages are dated in the references that rest on them (`cloud-tasks.md`, `configuration.md`, `rate-limits.md`). Flags are tagged with the version that introduced them. If `coderabbit --version` reports something newer, diff `--help` of each subcommand against this skill and read the changelog entries since v0.9.3 before relying on flag details here.

## When to Use

- **Reviewing local changes** -- "review my changes", "run coderabbit", pre-commit, pre-push or pre-PR checks, and the fix-and-verify loop after them
- **Checking limits** -- CLI and PR allowances per plan, throttling, overage, budgeting a loop
- **Configuring CodeRabbit** -- create or tune `.coderabbit.yaml`, reduce review noise, disable redundant linters
- **Setting up the CLI** -- install, auth, updates, headless/CI usage
- **Running cloud Coding Agent tasks** -- `coderabbit code new`/`resume`/`push`, handing a local session off to the cloud (beta, v0.9.0)

## Critical Rules

1. **CodeRabbit is optional -- check the Code Review Policy first** (repo AGENTS.md/CLAUDE.md, falling back to the user's global agent instructions; `git-pr` skill) for the preferred reviewer and checkpoints. Never install, authenticate, or run it on a project whose policy or user hasn't opted in.
2. **Reviews upload code to CodeRabbit's service** -- the diff and its context. On a repo with sensitive or unpublished code, confirm the user is OK with that before the first run.
3. **Reviews spend a per-hour, per-developer quota** (Free: 3 CLI reviews/hour), separate from the PR-side bucket. Scope each run deliberately, read `coderabbit usage` before a loop, and replay with `coderabbit review findings` -- neither spends a review. A bounce means wait out its window, never retry in a loop.
4. **Use the commands as written; never guess flags.** `coderabbit review --help` on the installed binary is the supported surface. **Never pass `--plain`**: by binary it is rejected, ignored, or (v0.7) errored yet exited `0` while nothing was reviewed (`references/review-command.md`, Hidden and Removed Flags).
5. **A run is clean only if it exits `0` and its `complete` event reads `status: "review_completed"` with no `outcome: "failed"` and no positive `unreviewedFileCount`.** Exit `1` with no findings is a failure or a bounce, never a clean pass: branch on the `error` event's `errorType`, never on the findings count (`references/agent-output.md`).
6. **Validate findings before fixing** -- same rule as PR reviews: judge each finding on its merits; never blind-fix to silence the tool.
7. **Money and pushes only on the user's explicit request.** `--use-credits` bills a review; `coderabbit code new`, `ask` and anything sent through `resume` bill agent work; `code push` and Autofix (`code autofix`, or `@coderabbitai autofix` on a PR) write to the repository. Never rerun a `code` command that already reported its commit point -- the rerun duplicates the billed work (`references/cloud-tasks.md`).

## Setup

```bash
curl -fsSL https://cli.coderabbit.ai/install.sh | sh   # also links `cr`; or: brew install coderabbit (no `cr`)
coderabbit auth login        # browser OAuth; --agent emits JSON for agent-driven login
coderabbit auth status       # verify
coderabbit doctor            # diagnose runtime/auth/git/connectivity; exits 1 when any check fails
```

**`cr` is a symlink the install script creates (`~/.local/bin/cr`); the Homebrew cask links only `coderabbit`**, so a `cr ...` line copied from docs fails there with `command not found` -- write commands, scripts, and allowlist patterns with the full name. Local reviews must run inside a git worktree (`--dir` can target one); `--remote` reviews and `pullrequest <full URL>` work from anywhere. Headless/CI keys, updates and environment variables: `references/setup.md`.

## Local Review

| Checkpoint | Command | Reviews |
|------------|---------|---------|
| Before commit | `coderabbit review --uncommitted` | Staged + unstaged tracked changes |
| Before push | `coderabbit review --committed --base main` | Local commits not in the base branch |
| Before PR (full branch) | `coderabbit review --base main` | Working tree + branch commits vs base |
| Subdirectory only | `coderabbit review --base main --dir packages/api` | Changes under a path |
| Vs specific commit | `coderabbit review --committed --base-commit {sha}` | Changes since a commit |
| Include untracked files | `coderabbit review --base main --include-untracked` | Also files not yet added to git |

- **Always pass `--base`**: since v0.9.1 a `.coderabbit.yaml` whose `reviews.auto_review.base_branches` lists exactly one branch moves the default base (`references/review-command.md`, Defaults and the Base Branch).
- **Match the scope to the checkpoint**: `--committed` needs commits and `--uncommitted` a dirty tree -- the wrong one silently reviews nothing (`review_skipped`).
- **Add `--agent` whenever an agent drives the fixes**; plain text is the default, for humans.
- **Where the CLI is the only lane** (no PR-side auto-review), make the final pre-PR pass `--deep` (`references/review-command.md`, Depth: `--deep`).

### The Review-Fix Loop

1. Run `coderabbit review --committed --base {base} --agent` (or `--uncommitted` pre-commit). Background it and allow 15+ minutes (v0.9.0's `review_context.expectedDuration` states the range) -- stopping the command early discards the review.
2. Parse findings; triage by `severity`, `critical` and `major` first.
3. **Validate each finding** against the codebase (conventions, actual behavior, project docs). Fix valid ones per `codegenInstructions`; note invalid ones with a one-line rationale for the user. Between fixes, `coderabbit review findings` replays the cached findings for free -- only a fresh review verifies a fix.
4. Re-run the same review command to verify, with the fixes where its scope looks: committed for `--committed`, which reviews the Git snapshot, and left uncommitted for `--uncommitted`, which a commit leaves with nothing to review. It reviews the whole scope again, so new findings on untouched code are normal, not a regression (`references/review-command.md`, Checkpoints and Repeat Runs). Stop when a clean run (Critical Rule 5) leaves no valid `critical`/`major` findings, or the hourly bucket is exhausted (`coderabbit usage` shows what remains; a bounce reports the wait -- wait or stop, never hammer).
5. Then push or create the PR -- **once the change is completely finished**, not once the findings are fixed. Where PR-side auto-review and `auto_incremental_review` are on (both default), the push *is* the review request of whatever the branch holds, from a bucket that is per developer, not per PR: remaining tasks, tests, docs and config belong in the same push (`git-pr` skill, Critical Rule 3). The PR-side review (if any) should then come back clean or near-clean.

Commit fixes by what they change, never by what prompted them -- `fix: validate empty page cursor`, not `fix: coderabbit fixes` or `fix: review round 2` (`git-commit` skill). Fixes must not add code comments that restate what the code already reads.

Two passes (review, fix, verify) is the normal shape. More than three passes means findings are being treated as noise -- re-evaluate validity or tune the config.

## Rate Limits

Per developer, per hour; CLI and PR reviews draw from separate buckets, so local reviews never reduce the PR-side allowance -- the point of the local-first flow.

| Plan | CLI reviews | PR reviews | Chats | Files/review |
|------|-------------|------------|-------|--------------|
| Free | 3 | 1 (summary only) | -- | 150 |
| OSS (public repos) | 3 | 1--10, by repo popularity | 25 | 100--300, by popularity |
| Essentials (was Pro) | 5 | 5 | 50 | 150 |
| Team (was Pro+) | 8 | 8 | 75 | 300 |
| Advanced | 10 | 10 | 100 | 300 |
| Enterprise | 12 | 12 | 100 | 300 |

**The table is a ceiling**: fair-usage throttling sets the effective PR-side rate beneath it, and each posted review's run-configuration block or a `@coderabbitai rate limit` comment reports the live figure. Throttling ladders, plan renames, overage, trials and seats, reading `coderabbit usage`, and where a bounce shows up: `references/rate-limits.md`.

## Configuration

`.coderabbit.yaml` at the repo root governs both PR-side and CLI reviews. For typed, well-linted projects the goal is high-level findings only: `profile`, `tone_instructions`, disabled CI-redundant linters, `path_filters` for generated files -- and one automatic PR review per PR (`auto_incremental_review: false`), with later rounds closed in the review threads, whose replies are chats rather than reviews. Validate edits with `coderabbit config validate [file]` (checks against the current official schema, CI-friendly exit codes) before committing. The template, precedence, noise levers and PR-side commands: `references/configuration.md`.

## Cloud Coding Agent

`coderabbit code` (beta, v0.9.0) starts and follows tasks that CodeRabbit's Coding Agent runs in the cloud -- billed cloud work, not a review (Critical Rule 7). Read `references/cloud-tasks.md` before driving one: its commands, what needs the user's OK, the record stream, and which reruns are safe.

## References

| Read | When |
|------|------|
| `references/review-command.md` | The default base, checkpoints and repeat runs, `--deep`, `--gate` for CI, `--use-credits`, `--remote`, `-c`, hidden and removed flags (`--plain`, `--type`, `--light`) |
| `references/agent-output.md` | Parsing `--agent` events, deciding whether a run counts, errors (bounce, interrupt, too many files), `review findings`, `--show-prompts`, `stats`, `pullrequest` |
| `references/rate-limits.md` | Plans, trials and seats, overage, fair-usage throttling, `coderabbit usage` and the live allowance, where a bounce shows up |
| `references/configuration.md` | `.coderabbit.yaml`: precedence, the low-noise template, noise levers, auto-review keys, PR-side `@coderabbitai` commands, knowledge base |
| `references/setup.md` | Auth flags, org context, headless/CI API keys, `api me`, updating, environment variables, shell completion |
| `references/cloud-tasks.md` | `coderabbit code`: commands, approvals, the record stream, commit points, outcomes by command, limits |
| `references/allowlist.md` | Auto-approval patterns, and which commands must stay manual |
| `git-pr` skill | PR-side review rounds and bounces, thread handling, the bot review loop |
