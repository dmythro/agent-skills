---
name: git-pr
description: >-
  PR and MR workflows for GitHub (gh) and GitLab (glab): creating, querying,
  review comments and threads, merging (stacked PRs too), and cost-aware
  Copilot and CodeRabbit review rounds. Use for any step on a PR or MR --
  opening one, addressing review feedback, waiting for or looping bot reviews,
  checking approvals, merging, configuring Copilot review or gh/glab
  allowlists. Not for commits (git-commit), CI status (git-ci) or local
  CodeRabbit CLI reviews (coderabbit)
---

# PR and MR Workflows

**The pull request and merge request lifecycle on GitHub and GitLab: create, query, handle review, merge.** This file holds the rules and the everyday commands; each section names the reference with the detail. The commands are written to match the allowlist patterns, with minimal field sets -- use them as shown.

**Verified against gh v2.103.3** (2026-11-09): every `gh` subcommand and flag used here. **glab: not verified** -- check `glab <cmd> --help` before relying on a `glab` flag. If `gh --version` is newer, read the [release notes](https://github.com/cli/cli/releases) since v2.103.3 before relying on flag details. The CodeRabbit CLI pin lives in the `coderabbit` skill.

## When to Use

- **Creating a PR or MR**, or stacking one on another
- **Addressing review feedback** -- "fix PR comments", "address review", "resolve review threads"
- **Checking review state or PR data** -- approvals, pending reviewers, files, commits
- **Bot review rounds** (GitHub: Copilot, CodeRabbit) -- waiting for one, re-requesting, "loop the review"
- **Merging**, a stack included
- **Configuring** Copilot code review or auto-approval allowlists

## Context Check (Do This First)

```bash
gh pr view --json number,state,reviewDecision,reviewRequests,title 2>/dev/null
```

| Result | Next action |
|---|---|
| PR exists, `CHANGES_REQUESTED` | Fetch unresolved threads (Review Comment Handling) |
| PR exists, `REVIEW_REQUIRED` or pending `reviewRequests` | Check review state or wait for reviewers |
| PR exists, a bot review in flight: pending in REST `requested_reviewers` (Copilot shows as `Copilot`), or HEAD's `CodeRabbit` check still running | Wait for it the way the host allows (Critical Rule 7); do NOT re-request |
| PR exists, unresolved review comments | Address them first; never request a review over outstanding ones |
| PR exists, no unresolved CodeRabbit threads, `coderabbitai` resolved every thread of its newest round after answering, no review running (`status` exit `7`) | Round closed in the threads: run the body-only check (Critical Rule 5), report it done, request no review (Critical Rule 8) |
| PR exists, `APPROVED` | Check CI, then merge -- after the stack check (Critical Rule 9) |
| PR exists, no review decision yet | On an auto-review repo, read the bot round's outcome first (`status`, Bot Review Loop) -- a clean or rate-limited round shows nothing in this query; then CI, review state, or more changes |
| No PR for the current branch | Create one (Create PR/MR) |

**Detect auto-review, never assume it** (GitHub). Copilot auto-review comes from a ruleset or from the author's personal setting, which has no API, so check for a pending request or an existing bot review before requesting one. A pending bot request shows only in `gh api repos/{owner}/{repo}/pulls/{n}/requested_reviewers` -- `gh pr view --json reviewRequests` omits bots. Detail: `references/copilot-review-config.md`.

**Bot rounds cost money or quota.** Every Copilot review bills in full, re-requests included; CodeRabbit PR reviews draw from an hourly bucket that is **per developer, not per PR**. Read the Code Review Policy before requesting anything billable, and iterate locally first (`coderabbit` skill).

## Critical Rules

1. **Prefer CLI subcommands over raw API calls** -- they handle pagination, errors and repo detection. Use `gh api` / `glab api` only for what subcommands don't cover: line comments, thread resolution, GraphQL.
2. **Filter output, and use commands exactly as shown.** `gh … --json field1,field2` with only the fields you need; `glab` has no field filter, so `-F json | jq '{…}'`. The commands match the allowlist patterns; an improvised flag order or a `VAR=` prefix triggers permission prompts.
3. **Push only finished work -- one push per round.** Where auto-review and `auto_incremental_review` are on (both default), a push **is** the review request. Commit every fix, test, doc and local check (`coderabbit review --committed`) first, then push once; keep a still-moving PR in draft, since marking it ready is the request. Gate: `references/bot-review-loop.md`, One Push Per Round.
4. **The local CodeRabbit command is exactly `coderabbit review --committed --base {base}`**, plus `--agent` for JSON lines. Never `--plain` or another flag from memory: the `coderabbit` skill owns the CLI surface.
5. **A review is not handled until its body-only findings are.** CodeRabbit's nitpick, outside-diff-range, duplicate and failed-to-post findings live only in the review body, invisible to thread queries. Triage them and reconcile the claimed `Actionable comments posted: N` before calling a round done (`references/bot-review-loop.md`, Findings That Never Become Threads).
6. **A passing bot check is not a completed review.** HEAD's `CodeRabbit` check is `success` or `neutral` even when the round was refused; only its verdict (`Review completed` / `Review rate limited`) says which, and `gh pr checks` and `statusCheckRollup` drop it. Read it with `bot-review.sh coderabbit check` before reporting a PR as reviewed or merging on that basis (`references/bot-review-limits.md`, The Status Check Nobody Reads).
7. **Never end a turn on an in-flight bot round without a way back to it.** Where the host allows polling, run `tick`. Where it forbids self-polling, look for the user's **standing consent to wait** (a line in their CLAUDE.md, AGENTS.md or memory): with it, start one background `bot-review.sh … wait` and ask nothing, and switch the host's PR monitor on (Claude Code desktop app: Auto-fix) only where the line names that too. Without consent but with a monitor, ask for it and name its blind spots -- a clean or rate-limited CodeRabbit round may never wake it, so the fallback is the user re-invoking `/git-pr` -- and say once that a standing-consent line ends the asking. Where neither exists, say plainly that the round is pending and unprocessed, and that re-invoking `/git-pr` processes it (`references/bot-review-waiting.md`).
8. **When CodeRabbit resolves the threads you replied to, the round is closed -- never request a review to confirm it**, nor ask whether to. Its chat answers re-checked each fix at HEAD or accepted each reason, spending no review. A later `Review skipped: incremental reviews are disabled` or `Review rate limited` on HEAD does not reopen it. Extra code the fixes added goes through the local CLI lane; on a large PR you may **offer** one `@coderabbitai full review`, posted only on a yes. This holds under "loop until clean" too: exit `7` is the clean exit (`references/bot-review-loop.md`, Fixes Confirmed in the Thread).
9. **Never merge a PR in a stack without asking how.** Deleting a parent's branch (`--delete-branch` or repo auto-delete) can close the child PR, and each merge into the default branch re-runs what a push there starts (deploys, releases). Run the check under Merge, tell the user both, list those pipelines, and ask: as one (top-down) or one by one (bottom-up) -- `references/stacked-prs.md`.

## Provider Detection

`git remote get-url origin`: `github.com` is GitHub (`gh`, "PR"); `gitlab.com` or a self-hosted GitLab is GitLab (`glab`, "MR"). Ambiguous or both: ask. The GitHub recipes are exercised against GitHub; the `glab` ones follow GitLab's docs untested, so check `glab <command> --help` before relying on one unattended, and prefer `-F json | jq` over assuming a field exists.

**Read-only** (safe to auto-approve): `view`, `list`, `status`, `diff`, `checks`, `search`. **Write** (needs approval): `create`, `edit`, `merge`, `close`, `reopen`, `comment`, `review`, `approve`. Patterns: `references/allowlist.md`.

## Queries

```bash
gh pr view --json number,title,state,isDraft,reviewDecision,mergeable,baseRefName,headRefName   # this branch; `gh pr view {number} …` for another
gh pr view --json reviews,reviewRequests,latestReviews
gh pr diff --name-only
gh pr list --json number,title,author,reviewDecision,updatedAt
```

GitLab equivalents, file stats, commits, search and approval queries: `references/review-queries.md`.

## Create PR/MR (Write -- Manual Approval)

| Action | GitHub | GitLab |
|---|---|---|
| Create draft | `gh pr create --draft --fill` | `glab mr create --draft --fill` |
| Create with title | `gh pr create --title "feat: ..." --body "..."` | `glab mr create --title "feat: ..." --description "..."` |
| Create + request Copilot | `gh pr create --title "..." --body "..." --reviewer @copilot` (gh >= 2.88) | n/a |

- **Title and body:** the title follows Conventional Commits (`git-commit` skill); the body is a few sentences or tight bullets on what changes and why -- no restating the diff, no sections beyond the repo's PR template.
- **Stacked PR** (GitHub): `gh pr create --base {parent_branch} ...`. CodeRabbit skips auto-review on a non-default base (a green `Review skipped: reviews are disabled for this base branch` check) unless `auto_review.base_branches` matches it, so post `@coderabbitai review` to start its round.
- **After creating a non-draft GitHub PR**, check `requested_reviewers` before requesting any bot: with automatic Copilot review one is already in flight. On a repo you know has no auto-review, request Copilot at creation (`--reviewer @copilot`); when unsure, create normally and let the detection decide.
- **A round in flight after creation is the next step, not the end of the turn** (Critical Rule 7): under standing consent, the turn that reports the new PR also starts `wait`.

## Merge (Write -- Manual Approval)

Check for a stack first (GitHub) -- PRs stacked on this one target its head branch:

```bash
gh pr list --base "$(gh pr view {pr} --json headRefName --jq .headRefName)" --json number,title,headRefName,isDraft
gh pr view {pr} --json baseRefName --jq .baseRefName                 # compare with the default branch:
gh repo view --json defaultBranchRef --jq .defaultBranchRef.name     # a different base means this PR is itself stacked
```

Any PR in the first result, or a base other than the default branch: stop and ask (Critical Rule 9). Recipes, the pipeline check and recovering a closed child: `references/stacked-prs.md`.

| Action | GitHub | GitLab |
|---|---|---|
| Squash merge | `gh pr merge --squash --delete-branch` | `glab mr merge --squash --remove-source-branch` |
| Rebase merge | `gh pr merge --rebase --delete-branch` | `glab mr merge --rebase --remove-source-branch` |

## Review Comment Handling

Two phases -- never mix them. Full workflow with every command: `references/pr-comment-workflow.md`.

**Phase 1: analyze and fix** (local; the fetches need no approval, `git commit`/`git push` stay a human checkpoint)
1. Fetch the unresolved threads (below), then the bot's review **bodies** (Critical Rule 5).
2. For each thread, read the file at its path and line and validate the comment against the codebase -- patterns, conventions, agent instructions, git log. Reviewers can be wrong.
3. Fix the valid ones, without code comments that narrate the fix.
4. Commit (as many commits as the change needs) and push **once** for the round. Messages describe the change, never the review: no "address review feedback", bot names or round numbers (`git-commit` skill).

**Phase 2: reply and resolve** (one batched command, one approval)

5. REST replies first, then one GraphQL mutation with aliases resolving every handled thread. Push before replying: never reply "Fixed" before the fix is pushed.
6. Leave "needs discussion" threads unresolved, and every CodeRabbit thread you replied to, rejected ones included: its answer re-checks the fix at HEAD or weighs your reason, then resolves the thread itself -- the confirmation that stands in for a re-review. Resolve one yourself only when no answer came within 10 minutes and no review on HEAD is running or just finished, and don't count it as confirmed.

### Fetch Unresolved Threads (Zero Approvals)

GitHub -- **generate as a single line**, with no `OWNER=…` / `REPO=…` assignments in front (both break allowlist matching):

```bash
gh api graphql -f query="{ repository(owner: \"$(gh repo view --json owner --jq '.owner.login')\", name: \"$(gh repo view --json name --jq '.name')\") { pullRequest(number: $(gh pr view --json number --jq '.number')) { reviewThreads(first: 100) { totalCount pageInfo { hasNextPage endCursor } nodes { id isResolved isOutdated path line startLine comments(first: 20) { nodes { id fullDatabaseId body author { login } } } } } } } }" --jq '.data.repository.pullRequest.reviewThreads | {total: .totalCount, nextCursor: (if .pageInfo.hasNextPage then .pageInfo.endCursor else null end), unresolved: [.nodes[] | select(.isResolved==false)]}'
```

`reviewThreads` does not paginate on its own: a non-null `nextCursor` means threads 101+ exist -- re-run with `reviewThreads(first: 100, after: \"{nextCursor}\")` and merge before deciding anything is handled.

| Field | Format | Use for |
|---|---|---|
| thread `.id` | `PRRT_...` (node ID) | `resolveReviewThread` mutation |
| comment `.fullDatabaseId` | `"2949637341"` (string) | REST reply endpoint (`databaseId` is deprecated) |
| comment `.id` | `PRRC_...` (node ID) | Rarely needed |

Using the wrong ID fails silently. GitLab's fetch, replies and resolves: `references/pr-comment-workflow.md`.

### Reply and Resolve (One Batched Command)

GitHub -- for human and Copilot threads. On CodeRabbit threads keep every reply but leave the threads out of the mutation (step 6); a round with only CodeRabbit threads is the replies alone.

```bash
gh api repos/{owner}/{repo}/pulls/{pr}/comments/{fullDatabaseId_1}/replies -f body="Fixed in {sha} -- {explanation}" && \
gh api repos/{owner}/{repo}/pulls/{pr}/comments/{fullDatabaseId_2}/replies -f body="Addressed in {sha}" && \
gh api graphql -f query="
mutation {
  t1: resolveReviewThread(input: {threadId: \"PRRT_thread1\"}) { thread { isResolved } }
  t2: resolveReviewThread(input: {threadId: \"PRRT_thread2\"}) { thread { isResolved } }
}"
```

## Code Review Policy (Convention)

Review preferences live in a `Code Review Policy` section of the agent instructions -- check for one before requesting any review. The repo's (AGENTS.md preferred: Copilot code review reads the root AGENTS.md too) wins over the user's global one (Claude Code: `~/.claude/CLAUDE.md`). **Both reviewers are optional**: detect what is actually available (CodeRabbit app installed or CLI authenticated, a Copilot ruleset or an observed auto-review), and never assume one exists, is paid for, or should be added. `Reviewer: none` is valid.

```markdown
## Code Review Policy
- Reviewer: coderabbit            # coderabbit | copilot | both | none
- CodeRabbit plan: team until 2026-10-20, then essentials   # free | essentials | team | advanced | enterprise
- Copilot billing: legacy         # legacy (premium requests) | credits
- Local review: coderabbit review --committed --base main   # run before every push; --agent for JSON lines, no --plain
- PR review rounds: ask           # ask | loop <= N
```

- **Declare the CodeRabbit plan -- no API reports it.** It caps the hourly allowance per developer (Free 1, Essentials 5, Team 8, Advanced 10; table in the `coderabbit` skill), and fair-usage throttling sets the real rate beneath it. Each posted review's run-configuration block, and a `@coderabbitai rate limit` comment (spends no review), report the live figure. The allowance decides how many PRs can be non-draft at once (`references/bot-review-limits.md`, Scheduling Several PRs Through One Bucket). Undeclared, `bot-review.sh coderabbit bucket` gives a floor: the completions in the trailing hour.
- **With no policy in either scope, be conservative:** process an auto-review round that fired (waiting per Critical Rule 7), then ask before any billable re-request, recommending from the round's findings -- mostly valid and substantive, another round likely pays off; mostly noise, stop. CodeRabbit after its first full review is Critical Rule 8. Never start billable reviews unprompted on repos without auto-review; loop only when asked.

## Bot Review Loop (GitHub)

Copilot and CodeRabbit are GitHub-only and asynchronous (minutes per review). Their reviews are `COMMENTED` and block nothing, unless CodeRabbit's Automatic Approvals is on (`references/review-bots.md`). Drive a round with the script in this skill's directory:

```bash
bash {skill_dir}/scripts/bot-review.sh <copilot|coderabbit> tick <PR>   # re-request only if needed, then one poll (returns within ~6 min)
```

| Exit | Meaning | Next |
|---|---|---|
| `0` | Clean | Done |
| `2` | Not clean | Review Comment Handling |
| `3` | Retry: still running, or accepted but unanswered (slow or silently unavailable) | Re-run |
| `4` | Failed; the tick already cooled down ~5 min and re-requested | Re-run to poll; escalate only when it repeats |
| `5` | Not applicable: not GitHub, the re-request errored, or the check says the review was skipped | Stop; on a stacked PR, post `@coderabbitai review` when its turn comes |
| `6` | Rate-limited | CodeRabbit: wait out the window (`references/bot-review-limits.md`). Copilot hard weekly limit: stop and report the reset date |
| `7` | Fixes confirmed in the thread (CodeRabbit) | Request nothing (Critical Rule 8) |

1. **Tick.** It handles unresolved bot threads first and never re-requests over them, a pending request, or a review already at HEAD; only then it re-requests (Copilot: `gh pr edit {N} --add-reviewer "@copilot"`; CodeRabbit: a `@coderabbitai review` comment) and polls. Where the host forbids polling, wait per Critical Rule 7.
2. **Validate, don't blind-fix.** Every unresolved comment and every body-only bucket; fix the valid ones (one push per round), and reply with a reason to the invalid ones and resolve them -- CodeRabbit's excepted (step 6). One loop per active bot; human threads go through the comment workflow.
3. **Stop** when the bot has no comments or **zero valid** ones; after ~3 consecutive failures (a repeating `4` is structural -- oversized PR, binary files, quota: escalate); on `5` or `7`; on Copilot's `6` (a CodeRabbit `6` waits out its window: `references/bot-review-limits.md`); at the round cap (default 5, or "loop 3"); or when HEAD has not changed since the last round.

**On auto-review repos a push is a round.** With several PRs in flight, keep the waiting ones as drafts and promote one at a time. Without an explicit loop instruction or a permissive policy, ask before re-requesting -- for CodeRabbit only when its threads did not close the round. Loop autonomously only when asked.

**Identity differs by surface:** a `[bot]`-suffixed login on REST, unsuffixed on GraphQL threads. Copilot: `copilot-pull-request-reviewer[bot]` / `copilot-pull-request-reviewer`, plus `Copilot` on REST inline comments and in `requested_reviewers`. CodeRabbit: `coderabbitai[bot]` / `coderabbitai`.

| When | Read |
|---|---|
| Looping rounds; one push per round; body-only findings; CodeRabbit closing a round in its threads | `references/bot-review-loop.md` |
| The host forbids polling; standing consent; the PR monitor | `references/bot-review-waiting.md` |
| Exit `6`; a `Review rate limited` verdict; several PRs sharing one bucket | `references/bot-review-limits.md` |
| How each bot posts reviews, failures and clean rounds; what `status` reads and in what order; per-bot setup; preconditions | `references/review-bots.md` |
| Copilot billing, auto-review rulesets, custom instructions, the Copilot CLI | `references/copilot-review-config.md` |

## Key `glab` vs `gh` Differences

| Aspect | `gh` | `glab` |
|---|---|---|
| MR description flag | `--body` | `--description` |
| Delete source branch | `--delete-branch` | `--remove-source-branch` |
| JSON output | `--json field1,field2` (filtered) | `-F json` (full resource) |
| jq filtering | `--jq '.expr'` (native) | pipe to `\| jq '.expr'` |
| Squash on create | `--squash` | `--squash-before-merge` |
| GraphQL | `gh api graphql -f query='...'` | Not supported (REST only) |
| Thread resolution | GraphQL mutation | `PUT /discussions/:id` with `resolved=true` |
| Approval model | Review states (APPROVED, CHANGES_REQUESTED) | Approval rules + approve/revoke |
| Pagination | `--paginate` (subcommands + api) | `--paginate` (api only), `-P` (subcommands) |

## References

> - `references/pr-comment-workflow.md` -- the full review-comment workflow
> - `references/line-comments.md` -- line comments: single line, ranges, replies, edits, batch reviews
> - `references/review-queries.md` -- review state, approvals, PR/MR metadata, both providers
> - `references/api-readonly.md` -- read-only REST and GraphQL endpoints, both providers
> - `references/stacked-prs.md` -- detecting and merging a stack
> - `references/bot-review-loop.md`, `bot-review-waiting.md`, `bot-review-limits.md`, `review-bots.md` -- bot review rounds (table above)
> - `references/copilot-review-config.md` -- Copilot billing, rulesets, custom instructions
> - `references/allowlist.md` -- auto-approval patterns for Claude Code `settings.json` or OpenCode
