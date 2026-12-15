# CodeRabbit Configuration

Tuning CodeRabbit for low-noise, high-signal reviews via `.coderabbit.yaml`, plus the PR-side commands that control review behavior. Optimized here for strongly-typed, well-linted projects where style/lint feedback is redundant and only high-level findings (logic, security, contracts) earn their place. The [review-command](https://docs.coderabbit.ai/reference/review-commands) page and the [changelog](https://docs.coderabbit.ai/changelog) were last read on 2026-12-15; how a PR-side round runs is the `git-pr` skill's.

## Config Precedence

From most to least authoritative:

1. **Global overrides** (org admins, CodeRabbit dashboard) -- enforced everywhere
2. **Repository `.coderabbit.yaml`** -- the copy on the **feature branch under review**; when present it replaces repo UI settings entirely (no per-key merge). On GitHub Cloud (2026-11-11) a repository's **Configuration source** setting can read it from the default branch or a named branch instead, so a PR cannot change its own review rules; `Auto` keeps the old behaviour
3. **Central configuration** -- `.coderabbit.yaml` in the organization's `coderabbit` repository
4. **Repository UI settings** (app.coderabbit.ai)
5. **Organization settings**
6. Built-in defaults

By default the highest-priority source wins whole (no merging); with `inheritance: true` parent-layer settings merge in -- global overrides still win either way.

Dump the fully resolved config (with per-setting source annotations) by commenting on any PR:

```text
@coderabbitai configuration
```

The CLI reads the same `.coderabbit.yaml`; `coderabbit review -c <files...>` adds extra instruction files (e.g. `CLAUDE.md`) for one run. They are read from disk even under `--committed`, which takes the reviewed content and the discovered `.coderabbit.yaml` from the Git snapshot -- so commit a config change before testing it with `--committed`. CLI discovery order: `.coderabbit.yaml`, `.coderabbit.yml`, `coderabbit.yaml`, `coderabbit.yml`, then `.coderabbit.config.ts` (v0.7.7+; TypeScript config with PR-aware conditions and shared fragments, typed via the optional `@coderabbitai/config` package). **YAML wins when both exist**, so adding a `.config.ts` next to a YAML file changes nothing.

### Generating Config with the CLI (v0.7.7+)

```bash
coderabbit config validate .coderabbit.yaml          # schema check, CI-friendly exit code; no upload
coderabbit config --agent                            # current state as JSON, no prompts
coderabbit config --agent --generate --profile chill # proposal only (chill | quiet | assertive | default)
coderabbit config apply proposal.yaml --base <hash> --dry-run   # preview, then --yes to write
```

Bare `coderabbit config` is an interactive guided flow; `--detailed` adds path instructions. Prefer the low-noise template below over a generated proposal for typed and linted projects, and hand-edit from there.

### Configuration V3 (2026-11-21)

On GitHub Cloud a repository opts in with `version: 3` at the top of `.coderabbit.yaml`, or a numeric `version: 3` in the object `.coderabbit.config.ts` exports: settings are regrouped by what they control (`reviews.behavior.profile`), and path instructions and custom pre-merge checks become Markdown files under `.coderabbit/`, one per rule (the `.coderabbit/` directory itself also works beside a V2 file since 2026-11-13; a nested one applies to its folder). **Never add `version: 3` to a V2 file alone**: many keys move, and V3 turns off some features, including the built-in title and description checks -- follow the [migration guide](https://docs.coderabbit.ai/configuration/guides/migrate-to-v3). Files without the line stay V2, like the template below; `config validate` reads V3 files against `schema.v3.json` (v0.9.9 `config --help`).

## Low-Noise Template (Typed + Linted Projects)

Copy-paste starting point. Assumes CI already runs the type checker and linters, so CodeRabbit should skip everything they cover:

```yaml
# yaml-language-server: $schema=https://coderabbit.ai/integrations/schema.v2.json
language: "en-US"
tone_instructions: >-
  Be brief and direct. Comment only on bugs, logic errors, security issues,
  data loss, and breaking API changes. Skip style, naming, formatting,
  imports, and documentation nits - linters and the type checker cover those.

reviews:
  profile: chill                  # quiet | chill | assertive; quiet = only the most important feedback
  high_level_summary: true
  poem: false
  review_status: false
  collapse_walkthrough: true
  sequence_diagrams: false
  changed_files_summary: false
  suggested_labels: false
  suggested_reviewers: false
  assess_linked_issues: false
  related_issues: false
  related_prs: false
  estimate_code_review_effort: false

  auto_review:
    enabled: true
    drafts: false                  # default; the review starts when marked ready
    auto_incremental_review: false # one automatic review per PR; fix pushes spend nothing

  path_filters:
    - "!**/dist/**"
    - "!**/*.min.js"
    - "!**/*.gen.ts"
    - "!**/*.snap"
    - "!bun.lock"
    - "!package-lock.json"
    - "!pnpm-lock.yaml"

  path_instructions:
    - path: "**/*.{ts,tsx}"
      instructions: >-
        This codebase uses strict TypeScript and a full lint suite in CI.
        Do not comment on type style, formatting, or lint-level issues.
        Focus on: logic correctness, edge cases, race conditions, error
        handling, security (injection, authz, secrets), and API contract
        or breaking behavior changes.

  tools:                          # CI already runs these; avoid duplicate findings
    eslint: {enabled: false}
    biome: {enabled: false}
    oxlint: {enabled: false}
    markdownlint: {enabled: false}
    yamllint: {enabled: false}
    languagetool: {enabled: false}
    # keep semgrep, gitleaks, actionlint, shellcheck enabled (default true)

  finishing_touches:              # docstrings retired 2026-11-11; its keys are ignored
    unit_tests: {enabled: false}

knowledge_base:
  learnings:
    scope: auto
```

Escalate `profile: chill` to `quiet` if reviews still feel noisy; `quiet` restricts output to only the most important feedback. `assertive` is explicitly nitpicky -- never use it for this goal.

## Noise Levers, Ranked by Impact

1. **`reviews.profile`** -- `quiet` < `chill` (default) < `assertive` in feedback volume.
2. **Disable CI-redundant tools** -- all ~50 `reviews.tools.*` default to `enabled: true`; CodeRabbit runs them on the diff and posts their output. If CI runs eslint/biome/tsc, CodeRabbit re-running them only duplicates CI. `languagetool` (grammar in comments/docs) is a common noise source. Keep security tools (`semgrep`, `gitleaks`) -- CI often lacks them.
3. **`tone_instructions`** -- max 250 chars, applies to reviews and chat.
4. **`path_instructions`** -- per-glob focus instructions (up to 20,000 chars each); `path: "**"` works for repo-wide instructions.
5. **`path_filters`** -- `!`-prefixed globs remove generated/vendored files from review entirely.
6. **Presentation toggles** -- `poem`, `sequence_diagrams`, `changed_files_summary`, `review_status`, `collapse_walkthrough` shrink each review's comment bulk without affecting findings. Where the verdict lands is separate: `reviews.review_progress` (the default since 2026-07-22) publishes it as a `CodeRabbit` check run, and `reviews.commit_status` brings back the legacy commit status, only while `review_progress` is off. `reviews.fail_commit_status` sets failure reporting on whichever surface is active. Keep the default unless a required check depends on the status; the `git-pr` detector reads both.
7. **Learnings** -- reply to an unwanted comment with `@coderabbitai` + why it should not be flagged; the learning persists to future reviews (manage at app.coderabbit.ai/learnings). `knowledge_base.code_guidelines` auto-ingests CLAUDE.md/.cursorrules-style files -- encode "no style nits" there too.

## Auto-Review Behavior

Key `reviews.auto_review` knobs:

| Key | Default | Effect |
|-----|---------|--------|
| `enabled` | `true` | Auto-review new PRs |
| `drafts` | `false` | Draft PRs are NOT reviewed until marked ready |
| `auto_incremental_review` | `true` | Re-review each push (incremental); `false` = one review per PR, and each later push is stamped `Review skipped: incremental reviews are disabled` |
| `auto_pause_after_reviewed_commits` | `5` | **Silently pauses** auto-reviews after 5 reviewed commits; `0` disables the pause |
| `ignore_title_keywords` | `[]` | Skip PRs by title keyword (e.g. `["wip"]`) |
| `labels` | `[]` | Label gate; `"!no-review"` = skip labeled PRs |
| `base_branches` | `[]` | Regex patterns for extra base branches to review. Since CLI v0.9.1 a single entry naming an existing branch is also the local review's default base (`review-command.md`, Defaults and the Base Branch) |

The `auto_pause_after_reviewed_commits` default is a common "CodeRabbit stopped reviewing" cause on long-running PRs -- it is a quota guard, not a failure. Resume with `@coderabbitai resume` or raise/zero the setting.

**With `enabled: true` + `auto_incremental_review: true` (the defaults), `git push` is a review request** of whatever the branch holds, and marking a draft ready is one too: push finished work once (`git-pr` skill, Critical Rule 3 and `references/bot-review-loop.md`, One Push Per Round).

**The template turns `auto_incremental_review` off: one full review per PR, then the threads.** The first review runs when the PR opens or is marked ready; later pushes are stamped `Review skipped: incremental reviews are disabled` and spend nothing, and the thread answers verify each round of fixes (`git-pr` skill, `references/bot-review-loop.md`, Fixes Confirmed in the Thread). CodeRabbit **may still check a skipped push against its earlier findings** and resolve a thread it confirms, editing the root comment to end `✅ Addressed in commit <sha>` ([docs](https://docs.coderabbit.ai/pr-reviews/when-reviews-run#review-new-pushes), 2026-12-15); a thread confirmed from a reply ends `✅ Confirmed as addressed by @<user>` instead (both observed 2026-12-14 on a repo with incremental reviews off). An open thread may still need work or a manual check.

## PR-Side Commands

Posted as PR comments (except `ignore`):

| Command | Effect |
|---------|--------|
| `@coderabbitai review` | **Incremental** review -- new changes since the last review only. `--use-credits` **bills** it past the allowance (user's explicit yes only); `--with-config` plus a fenced YAML block changes settings for that review alone; settings the block omits fall back to defaults, not the repository's, unless it sets `inheritance: true` |
| `@coderabbitai full review` | Full from-scratch review of all files in the PR |
| `@coderabbitai pause` / `resume` | Stop / restart automatic reviews on this PR |
| `@coderabbitai ignore` | In the PR **description**: permanently disable auto-review for the PR |
| `@coderabbitai resolve` | As a top-level PR comment: resolve **all** CodeRabbit review threads, including ones it left open because it still disagrees (with Automatic Approvals on it can also approve); with `reviews.auto_approvals.allow_author_approval: false` (top-level `reviews.allow_author_approval` is a deprecated alias) the PR author cannot post that form on their own PR. **As a reply in a CodeRabbit thread** (docs, 2026-12-15; top-level only on 2026-11-01): resolves only that thread, for any author. The whole comment must be the command |
| `@coderabbitai fix comments` | Fix comments: apply fixes for unresolved findings once, as a commit to the PR branch (`fix comments stacked pr`: on a new branch, as a stacked PR). Aliases `fix` and `fix-comments`; of the `autofix` forms only `autofix stacked pr` still means this. Needs write access, the Essentials plan or above, and `reviews.finishing_touches.autofix.enabled` (on by default) |
| `@coderabbitai autofix` / `autofix resume` / `autofix stop` | Turn Autofix (formerly Autopilot; the same self-pushing loop as the CLI's `code autofix`, `cloud-tasks.md`) on for the PR, restart it after a pause, or turn it off -- it keeps fixing CodeRabbit findings, failing required CI and merge conflicts until the PR is ready. Aliases `autopilot`, `auto-fix`, `auto fix`; a plain-language request such as "take this PR to completion" also turns it on (docs, 2026-11-01). **Each repair bills Agent credits** (it is declined without credits or Agent usage billing): the user's explicit yes only. **On 2026-10-27 the same page listed bare `autofix` as an alias of Fix comments** -- never post it expecting a one-off fix (`fix comments` is that), and name the exact command, not the feature, when asking the user to approve one |
| `@coderabbitai fix-ci` / `resolve merge conflict` / `simplify` | Write to the PR: fix failing CI (a stacked PR, or a commit with `fix-ci commit`; on GitLab Cloud merge requests too since 2026-11-02, not self-managed GitLab), resolve conflicts with the base branch as a commit, or apply simplifications. Each needs write access, its `reviews.finishing_touches.*` switch (`simplify` is off by default) and the Team plan or above (`simplify`: Essentials on public repos) |
| `@coderabbitai approve` | Resolve **all** CodeRabbit threads, like `resolve`, and approve the PR when [Automatic Approvals](https://docs.coderabbit.ai/pr-reviews/automatic-approvals) is on (`reviews.auto_approvals.enabled`: off by default, Essentials and above) -- with it off, the threads are still resolved. That approval counts toward the provider's required approvals, and the same setting makes CodeRabbit submit request-changes reviews for actionable findings. Top-level comment only; an author can run it on their own PR while `reviews.auto_approvals.allow_author_approval` stays on (the default) |
| `@coderabbitai rate limit` | Remaining PR review allowance + next availability -- **consumes no review** (aliases `rate-limit`, `limits`, `quota`). Answers within seconds, even while rate-limited: "Your next review will be available in N minutes". **Gone from the command reference by 2026-12-15**, whose rate-limit page now suggests a plain question such as `@coderabbitai reviews remaining?`, answered as a chat. Either is a PR comment, a write needing approval (`rate-limits.md`, Reading the Live Allowance) |
| `@coderabbitai track` / `fixed` | Thread replies on a thread a **person** started: track their comment as a finding re-checked on each later review, or ask now whether it is fixed (`fixed` on an untracked thread only asks for `track` first). In CodeRabbit's own threads they do nothing; those resolve as above |
| `@coderabbitai verify` | Runtime-tests the reviewed PR in a sandbox (Verify, beta since 2026-11-17): free during the beta and trials, otherwise an estimated 4--6 Agent credits a test -- the user's explicit yes only |
| `@coderabbitai configuration` | Dump the resolved config with per-setting sources |
| `@coderabbitai generate configuration` | Open a PR adding a `.coderabbit.yaml` |

Every review run -- automatic incremental on push, `@coderabbitai review`, or `full review` -- consumes one PR review from the hourly allowance; a reply in a review thread is a chat, not a review (`git-pr` skill, `references/bot-review-loop.md`, Fixes Confirmed in the Thread). After the first review, close rounds in the threads rather than with either trigger. When a re-review is worth a slot -- a large PR -- offer a `full review` and post it only on a yes (`git-pr` skill, Critical Rule 8): it reads the new commits in the context of the whole change; `review` only covers commits since the last review.

**`full review` is also the trigger after a rate-limit bounce** (`git-pr` skill, `references/bot-review-limits.md`, Waiting Out a Bounce): a bounced attempt still marks its commits as reviewed, so a plain `review` over unchanged commits answers that it "does not re-review already reviewed commits" and the round silently never happens. The same forcing form fixes a wedged **"Review queued"** (observed stuck 2+ hours): nudge after ~1 hour instead of waiting it out.

## Knowledge Base

```yaml
knowledge_base:
  opt_out: false                # true disables the knowledge base entirely
  code_guidelines:
    enabled: true               # auto-ingests CLAUDE.md, .cursorrules, .claude/rules/ (a rule's `paths` frontmatter scopes it), and since 2026-11-19 a SKILL.md in an agent skills folder at the root (.claude/skills/*/SKILL.md), etc.
    filePatterns: []            # add custom guideline files, e.g. "docs/STANDARDS.md"
  learnings:
    scope: "auto"               # local | global | auto (repo-local for public, org-wide for private)
    approval_delay: 0           # 0-30 days; >0 gates new learnings behind admin approval
```

Bulk-import standards as learnings: `@coderabbitai add a learning using docs/coding-standards.md`.
