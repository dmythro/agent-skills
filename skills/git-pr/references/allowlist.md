# Suggested Allowlist Patterns

Auto-approval patterns for Claude Code `settings.json`. Covers read-only `gh` and `glab` PR/MR operations.

**OpenCode**: Same commands work with picomatch format (`"command": "allow"`) in OpenCode config. See the previous version of this file for full OpenCode examples.

## Pattern Syntax

- `Bash(command:*)` -- colon-star matches command prefix with any arguments (including none). This is the current recommended syntax for both `gh` and `glab` commands.
- `*` cannot match shell operators (`&&`, `||`, `;`, `|`) -- pipe-inclusive patterns must spell out the pipe explicitly
- For `glab` commands piped to `jq`, use `Bash(glab ... | jq *)` because `*` cannot cross the pipe boundary
- **Variable assignments break matching** -- any `VAR=value` line before the command (inline or separate line) makes the command string start with `VAR=...`. Use `$(...)` command substitution directly in the command arguments instead, or gh's `{owner}/{repo}` placeholders on REST endpoints (gh fills them from the current repo, so no `owner=`/`repo=` lookup is needed)
- **Single-line commands recommended** -- `*` may not match across newlines (undocumented). Generate commands that need allowlist matching as a single line to be safe

---

## Recommended: Broad Patterns

Match any read-only subcommand variation regardless of `--json` fields or flags. These subcommands are inherently read-only -- no flag combination can cause writes.

### Claude Code

```json
{
  "permissions": {
    "allow": [
      "Bash(gh pr view:*)",
      "Bash(gh pr list:*)",
      "Bash(gh pr checks:*)",
      "Bash(gh pr diff:*)",
      "Bash(gh pr status:*)",
      "Bash(gh run list:*)",
      "Bash(gh run view:*)",
      "Bash(gh issue view:*)",
      "Bash(gh issue list:*)",
      "Bash(gh issue status:*)",
      "Bash(gh search prs:*)",
      "Bash(gh search issues:*)",
      "Bash(gh search code:*)",
      "Bash(gh search commits:*)",
      "Bash(gh label list:*)",
      "Bash(gh repo view:*)",
      "Bash(gh repo list:*)",
      "Bash(gh auth status)",
      "Bash(gh config list:*)",
      "Bash(gh config get:*)",
      "Bash(git remote get-url origin)",
      "Bash(glab mr view:*)",
      "Bash(glab mr diff:*)",
      "Bash(glab mr list:*)",
      "Bash(glab issue view:*)",
      "Bash(glab issue list:*)",
      "Bash(glab auth status)",
      "Bash(glab mr view -F json | jq *)",
      "Bash(glab mr view * -F json | jq *)",
      "Bash(glab mr list -F json | jq *)",
      "Bash(glab issue list -F json | jq *)"
    ]
  }
}
```

### Why Broad Patterns Are Safe

- `gh pr view`, `gh pr list`, `gh pr checks`, `gh pr diff`, `gh pr status` -- **read-only subcommands**, no `--json` field combination can cause writes
- `gh issue view`, `gh issue list`, `gh issue status` -- read-only
- `gh search *`, `gh label list`, `gh repo view` -- query-only
- `gh auth status`, `glab auth status` -- exact match (no `:*`) because `--show-token` flag would expose credentials. Since gh v2.103, `gh auth status` also renews and stores an expired or near-expiry token when the login uses refreshable credentials (`gh auth login --expiring`), unless `--no-refresh` is given. That is the same refresh every gh command's API client performs under such a login, so the pattern stays bare -- `--no-refresh` does not exist before v2.103. Renewal needs a valid refresh token: once the server rejects it, gh removes the stored credential and only `gh auth login` restores it (since v2.106 it first re-reads the store and keeps a credential another gh process renewed meanwhile). Where gh cannot save a renewed token it skips the refresh instead of spending the refresh token, and keeps presenting the current one: since v2.104 when its state directory is not writable, since v2.107 also when the keyring or `hosts.yml` cannot be written -- the usual case in a sandbox. Every gh command then warns on stderr and names the fix (a run outside the sandbox, or `gh auth login -h <host>`): a skipped refresh since v2.104, a failed, rejected or unsaved one since v2.106.1. Since v2.104 a failed check also prints its cause (`- Error: ...`: rate limit, server or network). For an expired access token, `--no-refresh` reports since v2.103.3 that the token `has expired` and names the fix (rerun without `--no-refresh`, or `gh auth login -h <host>` once the refresh token has expired too); v2.103.0 through v2.103.2 report a failed login (`The token in <source> is invalid`) and suggest re-authenticating, although a bare `gh auth status` renews the token while its refresh token is valid. Classic tokens are untouched
- `glab mr view`, `glab mr list`, `glab mr diff` -- read-only
- Shell operator awareness prevents injection (e.g., `gh pr view && rm -rf /` cannot match)

---

## GitHub API Read-Only Patterns

`gh api` calls require specific patterns because the same command can perform reads or writes. These restrict to known GET-only endpoints.

```text
"Bash(gh api graphql -f query=*{ repository*)",
"Bash(gh api repos/*/pulls/*/comments)",
"Bash(gh api repos/*/pulls/*/comments --paginate)",
"Bash(gh api repos/*/pulls/*/comments --jq *)",
"Bash(gh api repos/*/pulls/*/comments --paginate --jq *)",
"Bash(gh api repos/*/pulls/*/comments --paginate --slurp | jq *)",
"Bash(gh api repos/*/pulls/*/reviews)",
"Bash(gh api repos/*/pulls/*/reviews --paginate)",
"Bash(gh api repos/*/pulls/*/reviews --jq *)",
"Bash(gh api repos/*/pulls/*/reviews --paginate --slurp | jq *)",
"Bash(gh api repos/*/pulls/*/files *)",
"Bash(gh api repos/*/pulls/*/commits *)",
"Bash(gh api repos/*/pulls/*/requested_reviewers)",
"Bash(gh api repos/*/pulls/*/requested_reviewers --jq *)",
"Bash(gh api repos/*/issues/*/comments)",
"Bash(gh api repos/*/issues/*/comments --paginate)",
"Bash(gh api repos/*/issues/*/comments --jq *)",
"Bash(gh api repos/*/issues/*/comments --paginate --slurp | jq *)",
"Bash(gh api repos/*/issues/*/labels)",
"Bash(gh api repos/*/issues/*/labels --jq *)",
"Bash(gh api repos/*/issues/*/timeline *)",
"Bash(gh api repos/*/commits/*/status)",
"Bash(gh api repos/*/commits/*/status --jq *)",
"Bash(gh api repos/*/commits/*/check-runs)",
"Bash(gh api repos/*/commits/*/check-runs --jq *)",
"Bash(gh api repos/*/commits/*/check-runs --paginate --jq *)",
"Bash(gh api repos/*/commits/*/status --paginate --jq *)",
"Bash(gh api repos/*/commits/*/check-runs --paginate --slurp | jq *)",
"Bash(gh api repos/*/commits/*/status --paginate --slurp | jq *)",
"Bash(gh api repos/*/rules/branches/*)",
"Bash(gh api repos/*/rules/branches/* --jq *)",
"Bash(gh api repos/*/rulesets)"
```

**Pattern details:**

- **GraphQL `*{ repository*`**: matches single-line read queries containing `{ repository`. The `{` prefix prevents matching `repositoryId` or similar strings in mutations. The command should be a single line -- `*` may not match across newlines reliably. Use `$(...)` substitution for owner/repo inline
- **`/files` and `/commits`**: trailing `*` allows any flags -- safe because these are GET-only endpoints
- **`/comments`, `/reviews`, `/requested_reviewers`**: bare pattern (no trailing `*`) blocks POST/DELETE. Explicit `--paginate`, `--jq *`, and `--paginate --slurp | jq *` variants are added separately for read-only flag support
- **`--paginate --slurp | jq *`** (reviews, PR comments, issue comments): the bot review loop slurps all pages into one array and pipes to a separate `jq`, because `--paginate` applies `-q/--jq` per page (and `--slurp` cannot combine with `-q/--jq`). The pipe is spelled out because `*` cannot cross it. The PR-comments variant also serves the finding-count reconciliation in `bot-review-loop.md`, which counts top-level bot threads across all pages
- **Why not trailing `*` on `/comments`**: `gh api repos/.../comments -f body="text"` would match -- that's a POST. Enumerating safe flags (`--paginate`, `--jq`, `--slurp | jq`) is safer
- **`/commits/{sha}/status`**: the combined commit status for a sha -- where CodeRabbit's legacy status carries its `Review completed` / `Review rate limited` verdict, read by the bot review script's `check` and by hand (`bot-review-limits.md`, The Status Check Nobody Reads). GET-only: writing a status is a POST to the different `/repos/{owner}/{repo}/statuses/{sha}` route, so the trailing wildcards cannot reach a write. The sha comes from an inline `$(gh pr view ... --jq .headRefOid)` substitution, which the `*` covers
- **`/commits/{sha}/check-runs`**: the check runs on a sha -- where CodeRabbit writes that verdict by default since its review progress reports (the script's `check` reads both). Both endpoints return 30 records a page, so the reads paginate: the script sorts the per-page results, and the by-hand reads slurp the pages into one `jq` (the `--paginate --slurp | jq *` variants). GET-only: creating or updating a check run goes to the different `/repos/{owner}/{repo}/check-runs` routes, so the trailing wildcards cannot reach a write
- **`/rules/branches/` and `/rulesets`**: read-only detection of the Copilot auto-review rule (`copilot_code_review`, see `copilot-review-config.md`). `/rules/branches/` is a GET-only route, so its trailing wildcards are safe; `/rulesets` accepts POST (creates rulesets), so only the **bare** pattern is listed -- no `--jq *` variant, because a trailing `*` after `--jq` could absorb `-X POST -f ...`. Filter ruleset JSON with a separate `| jq` or approve the flagged call manually; ruleset writes stay manual
- **Billing usage endpoints are not allowlisted**: the quota-check commands in `copilot-review-config.md` use `$(...)` username substitution inside a quoted URL (query params contain `&`), which does not match simple patterns -- they are occasional diagnostics, approve manually
- **`gh run list` / `gh run view`**: read-only subcommands powering the Copilot failure diagnosis (`bot-review.sh copilot fail-diag`, `review-bots.md`) and the pre-merge check of what a push to the default branch starts (`stacked-prs.md`); broader CI patterns live in the `git-ci` skill
- **`/deployments` is not allowlisted**: the same route accepts POST (it creates a deployment), so, as with `/rulesets`, no wildcard pattern is safe. The stack-merge check in `stacked-prs.md` that lists deployment environments is approved manually. The stack detection itself (`gh pr list --base ...`, `gh repo view --json ...`) is covered by the broad patterns

---

## Bot Review Script (Opt-In Write)

The bot review loop runs `scripts/bot-review.sh` (`references/bot-review-loop.md`, Run It). A permission check covers the whole `bash ...` command, not the `gh` calls inside it, so one pattern covers every command of the script:

```json
{
  "permissions": {
    "allow": [
      "Bash(bash <path-to-skill>/scripts/bot-review.sh:*)"
    ]
  }
}
```

- **`<path-to-skill>` is where the `git-pr` skill is installed**, spelled exactly as the agent invokes the script: e.g. `/Users/me/.agents/skills/git-pr` for an install under `~/.agents/skills/`, or the agent's own skills folder (`/Users/me/.claude/skills/git-pr`). Another spelling of the same path -- a `~`, a symlink, a relative path -- does not match.
- **Two commands write**: `tick` may post the round's one re-request, and `rerequest` posts one -- a Copilot reviewer request, or a `@coderabbitai review` / `@coderabbitai full review` comment. Neither merges or closes the PR, and every other command only reads. To keep the writes manual, allow the read-only commands one by one instead: `Bash(bash <path-to-skill>/scripts/bot-review.sh coderabbit status:*)`, the same for `wait`, `check`, `requested`, `bucket` and `sleep-until`, for each bot, plus `copilot fail-diag`.
- Pass the bounce state as `--bounces N --bounce-at EPOCH`: a `BOT_BOUNCES=` prefix puts an assignment first, which no pattern matches.

---

## Bot Re-Request (Opt-In Write)

The same re-requests issued by hand, outside the script. With the script's pattern above, these and the script's `tick` / `rerequest` are the **only writes** this skill suggests auto-approving -- a Copilot reviewer request, or a CodeRabbit `@coderabbitai review` comment. Neither merges or closes the PR, but both patterns key on the command *ending* (a `*` wildcard precedes it; see Caveat), so review them before trusting. A by-hand `@coderabbitai full review` (the recovery after a bounce) has no pattern and stays manual. The read-only by-hand reads (`gh api .../reviews`, `gh pr view --json headRefOid`, the GraphQL `reviewThreads` query) are covered by the patterns above.

### Claude Code

```json
{
  "permissions": {
    "allow": [
      "Bash(gh pr edit * --add-reviewer \"@copilot\")",
      "Bash(gh pr comment * --body \"@coderabbitai review\")"
    ]
  }
}
```

- **Issue each in its canonical form**: Copilot `gh pr edit {N} --add-reviewer "@copilot"` (quoted, flag last); CodeRabbit `gh pr comment {N} --body "@coderabbitai review"`. The script issues these exact forms; by hand, reordering or dropping quotes will prompt.
- **Scope**: each matches only commands **ending** in the shown flag/body. A command where it isn't last (e.g. `--add-reviewer "@copilot" --title X`) is not matched and stays manual. The CodeRabbit pattern is scoped to the exact trigger text, so it can't auto-approve arbitrary `gh pr comment` bodies.
- **Caveat**: because matching keys on the *ending*, extra flags placed before it (e.g. `--title`, `--body` on `gh pr edit`) would also be auto-approved and **could modify PR content**. The script issues only the bare canonical forms; for zero latitude, omit these and approve manually.
- Removal/cleanup commands (`gh pr edit --remove-reviewer "@copilot"`) are not allowlisted -- not part of the loop.

---

## Not Included (Manual Approval Required)

- **GraphQL mutations** -- `resolveReviewThread`, `addPullRequestReviewComment`, etc. use `mutation {` which does not match the `*{ repository*` allowlist pattern
- **REST writes** -- POST/PUT/DELETE on `/comments`, `/reviews`, `/requested_reviewers`
- **Write subcommands** -- `gh pr create`, `gh pr merge`, `gh pr review`, `glab mr create`, `glab mr merge`, `glab mr approve`
- **PR edits** -- `gh pr edit` (title, body, base, reviewers) stays manual, except the narrowly-scoped bot re-requests documented above under "Bot Re-Request (Opt-In Write)"
- **Comment operations** -- replies, line comments, review submissions
- **Thread resolution** -- GraphQL mutations, `glab api --method PUT`
- **Event subscriptions** -- `gh event listen` (gh >= 2.105) creates or reuses a 24-hour subscription, a write; the hint gh prints after PR reads in agent sessions suggests it, and `bot-review.sh` drops that hint

**Batching for speed**: All replies and resolves should be combined into a single `&&`-chained command so the user approves once. See `references/pr-comment-workflow.md` for the batched pattern.

---

## Alternative: Strict Exact Patterns

For maximum restriction, use exact command strings. These only auto-approve the specific `--json` field sets listed below and prompt for any variation. Useful when you want to control exactly which data the agent can query.

### Tier 1: Current-Branch (No Wildcards)

```text
"Bash(gh pr view --json number,title,state,isDraft,reviewDecision,mergeable,baseRefName,headRefName)",
"Bash(gh pr view --json reviews,reviewRequests,latestReviews)",
"Bash(gh pr view --json files)",
"Bash(gh pr view --json commits)",
"Bash(gh pr view --json labels,milestone)",
"Bash(gh pr view --json closingIssuesReferences)",
"Bash(gh pr view --json mergeable,reviewDecision,statusCheckRollup,isDraft,mergeStateStatus)",
"Bash(gh pr diff --name-only)",
"Bash(gh pr list --json number,title,author,reviewDecision,updatedAt)",
"Bash(gh pr status)",
"Bash(gh issue list --json number,title,state,author,labels)",
"Bash(gh label list)",
"Bash(gh repo view --json name,owner,defaultBranchRef)",
"Bash(gh auth status)"
```

### Tier 2: By-Number (Single `*` for PR/MR Number)

```text
"Bash(gh pr view * --json number,title,state,isDraft,reviewDecision,mergeable,baseRefName,headRefName)",
"Bash(gh pr view * --json reviews,reviewRequests,latestReviews)",
"Bash(gh pr view * --json files)",
"Bash(gh pr view * --json commits)",
"Bash(gh pr view * --json mergeable,reviewDecision,statusCheckRollup,isDraft,mergeStateStatus)",
"Bash(gh pr checks * --json name,state,bucket,description)",
"Bash(gh pr diff * --name-only)",
"Bash(gh issue view * --json number,title,state,body,labels)",
"Bash(gh pr list --search * --json number,title,url)",
"Bash(gh search prs *)",
"Bash(gh search issues *)",
"Bash(gh search code *)"
```
