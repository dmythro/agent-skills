# Bot Review Limits

**CodeRabbit's PR-side rate limit as a review round meets it: the check that records a refused round, waiting out a bounce, and sharing one bucket between PRs.** Plans, fair-usage throttling, trials and overage: the `coderabbit` skill (Rate Limits). Copilot's hard weekly limit: `review-bots.md`, Copilot.

## The Status Check Nobody Reads (CodeRabbit)

**A rate-limited auto-review is silent where you would look: no review, no threads, often no comment.** A push-triggered round has no trigger comment to answer (a manual `@coderabbitai review` always gets its ack). The docs say a rate-limit comment accompanies the check; in practice the notice is an edit to the summary comment, which a poll for new comments misses and a later walkthrough edit removes (observed: a push refused at 12:07 left no new comment, and no marker in the summary eight minutes later). What remains is the check CodeRabbit writes on the sha it processed, and nothing about it reads as a failure -- a checks list with no failures next to the CI jobs is exactly what an unreviewed PR looks like. Two shapes:

- **A check run from the `coderabbitai` app, named `CodeRabbit`** -- the default since CodeRabbit's review progress reports (`reviews.review_progress`, changelog 2026-07-22); it reached one observed repo between 2026-10-22 and 2026-10-27. The verdict is the first line of `output.summary`, `Result: <outcome> - <verdict>`, and the `conclusion`.
- **The legacy commit status, context `CodeRabbit`** -- written only where `reviews.commit_status` is on and review progress is off. The verdict is its `description`; its `state` is `success` for every finished outcome.

| Verdict | Check run: `conclusion`, `output.title` | Status `state` | `gh pr checks` state / bucket | Means |
|---------|-----------------------------------------|----------------|-------------------------------|-------|
| `Review in progress` | `status` not yet `completed` | `pending` | `PENDING` / `pending` | A review is running on this sha -- wait, never trigger over it |
| `Review completed` | `success`, `Finished` | `success` | `SUCCESS` / `pass` | The bot reviewed this sha; with zero unresolved threads, a genuine clean round |
| `Review rate limited` | `neutral`, `Review rate limited` | `success` | `NEUTRAL` / `skipping` (status: `SUCCESS` / `pass`) | The bucket was empty: **this sha was never reviewed**, and nothing is queued (Waiting Out a Bounce) |
| `Review skipped` | `skipped`, `Review skipped` | `success` | `SKIPPED` / `skipping` (status: `SUCCESS` / `pass`) | Config, not quota. Only the status names the reason (`Review skipped: <reason>`); observed `draft pull request` (`auto_review.drafts`), `reviews are disabled for this base branch` (`auto_review.base_branches`), `incremental reviews are disabled` (`auto_incremental_review: false`, pushes after the first review). The check run names none: infer it from the PR (a draft, a non-default base, a push after the first review). Nothing comes until the config or the PR changes: `status` exits `5`, or `7` when the threads confirmed the last round |

Sampled on the commit status across 25 PRs of one account (62 stamped rounds): 44 completed, **15 rate limited**, 2 skipped, 1 in progress. About one round in four was refused, each behind a green check -- the normal case, not an edge case. (Measured on a Pro+ trial, under adaptive throttling: read the ratio as the warning, not the rate as a plan figure.)

**Neither surface's state is the verdict; the verdict line is.** `gh pr checks` buckets a refused or skipped check run as `skipping`, not `pass` -- enough to know HEAD was not reviewed, not why: it lumps the two together and returns an empty `description` for a check run (a status's comes through `--json description`). Match the verdict loosely: the wording is short and CodeRabbit adds variants.

`bot-review.sh coderabbit check <PR>` reads both surfaces at HEAD -- every page, as each endpoint returns 30 records by default and a busy sha can push CodeRabbit's past the first -- and prints the newer as `<epoch>|<verdict>`, the check run's line stripped of `Result: <outcome> - ` to match the status words. An unfinished run reads `Review in progress`; one without a summary gives its title. Nothing printed: HEAD has no check yet; exit `2`: a lookup failed. By hand:

```bash
# Check run (default surface), HEAD-pinned
gh api repos/{owner}/{repo}/commits/"$(gh pr view {pr} --json headRefOid --jq .headRefOid)"/check-runs --paginate --slurp | jq '[.[].check_runs[] | select(.app.slug=="coderabbitai")] | max_by(.completed_at // .started_at) | if . == null then empty else {status, conclusion, title: .output.title, verdict: ((.output.summary // "") | split("\n")[0]), completed_at} end'

# Legacy commit status, HEAD-pinned
gh api repos/{owner}/{repo}/commits/"$(gh pr view {pr} --json headRefOid --jq .headRefOid)"/status --paginate --slurp | jq '[.[].statuses[] | select(.context|ascii_downcase|startswith("coderabbit"))] | max_by(.updated_at) | if . == null then empty else {state, description, updated_at} end'
```

- **Read both surfaces.** On one observed repo a check-runs-only detector saw nothing through 2026-10-22 (status only; `check-runs` returned `total_count: 0`), and a status-only detector has seen nothing since. A repo can sit on either side of the switch, or set `reviews.commit_status` to keep the old one.
- **`gh pr view --json statusCheckRollup` drops the verdict on both surfaces**: for a `StatusContext` it returns `context`, `state`, `targetUrl` and `startedAt` only, and for a `CheckRun` the `conclusion` without the summary. Never diagnose a bot round from the rollup.
- **The check is pinned to a sha**, so it answers "was *this* HEAD reviewed?" without the timestamp reasoning the notices need. A check on an older sha says nothing about HEAD.
- **`gh pr checks` exits non-zero** while checks are pending (`8`) or when none are reported: branch on the JSON, not the exit code.

## Waiting Out a Bounce (CodeRabbit)

**A bounced request is never queued.** When the window reopens nothing runs until a fresh trigger is posted: post it at `BOT_WAIT_UNTIL` (a minute of slack is in it when it came from the notice's window, none when from the backoff), then read its ack too. Make it `@coderabbitai full review`: the bounce still stamped those commits as reviewed, so a plain `review` answers `Review finished.` and no round runs -- `tick` sends the full form itself (`BOT_HEAD_LIMITED=full`). A later push may recover on its own -- observed resuming its incremental range from the last completed review -- so read the review's "Commits" block before assuming the gap persists.

**The order on a `6`** (The Loop, `bot-review-loop.md`): at the fourth bounce in a row (`BOT_BOUNCES=3`) stop -- HEAD is unreviewed and retrying is the user's call; else `bucket` once: a sibling's completion newer than the bounce is worth asking `@coderabbitai reviews remaining?`, and on a confirmed slot one more `status` read, then `rerequest <PR> full` on `6` (`status` and `tick` answer `6` until the deadline; `7` means the round closed); else `sleep-until <BOT_WAIT_UNTIL>` in the background, then one fresh full-review trigger.

**Ask the bot when to retry.** `@coderabbitai reviews remaining?` (the docs' form since the older `@coderabbitai rate limit` left the command reference, 2026-12) answers with the remaining allowance and the next availability, within seconds even while limited, and consumes no review. It is a PR comment, so it needs write approval. Unattended, capture the deadline when you first see it: `status` prints `BOT_WAIT_UNTIL` with every `6`, while a later re-read can leave a limit you can no longer date -- the next walkthrough edit can remove the notice (observed: window text present, gone ~100 s later, while the sha's check still read `Review rate limited`).

| Deadline source | When it applies | Durability |
|---|---|---|
| A **sibling PR's** `Review completed`, newer than your bounce (`bucket`) | You have other open PRs | Capacity came back after your bounce, though that PR may have used it: confirm with `reviews remaining?` before retrying early |
| The notice's window (`review-bots.md`, What `status` Checks, step 4) | A notice is readable now | **None** -- the next walkthrough edit can remove it |
| The check's timestamp + the backoff | A silent bounce, or the notice is gone | Durable: the sha's check stays put |
| The rate-limited check's timestamp + the backoff, as a floor | The retry bounced again | The last stated window proved short -- lengthen it |

**The stated window is a per-PR estimate, not the bucket's clock.** Measured on one account inside nine minutes: two PRs bounced 104 seconds apart quoting **48** and **10 minutes**, and a third PR's review **completed** 8 minutes after the 48-minute notice was written. Waiting out the largest number idles through windows that already reopened: take the **minimum** visible across your PRs, and let a sibling completion override them all.

**The allowance is a rolling window, so capacity trickles back rather than switching on.** In the same trace reviews completed 4 and 8 minutes after a bounce: each hour-old review ages out and frees its slot, so the bucket is short by one or two slots for a few minutes, never closed until a set time, and the practical rate is neither the plan number nor an even spacing. Probes belong minutes apart, not window-lengths apart.

**The backoff** is 10 minutes, doubling per consecutive bounce (`10 x 2^N`, capped at 2 h), N being the earlier bounces in a row. `status` keeps the count itself: pass back the `BOT_BOUNCES` and `BOT_BOUNCE_AT` each read prints as `--bounces N --bounce-at EPOCH` (never an environment prefix, which breaks allowlist matching), and it counts a bounce only when the refused check is newer than the last one, so re-reading a bounce after its wait never doubles it; a review that runs clears both. On a first bounce it is only the fallback when no notice is readable; after a repeat bounce it is the floor, because the last stated window proved short. It is anchored to the bounce's timestamp, never to now -- a deadline measured from now slides forward on every poll and never opens. Once the deadline passes, `status` exits `3`, not `6`, so the next tick posts the fresh trigger. Probing early is cheap: [a blocked round consumes no review and moves no deadline](https://docs.coderabbit.ai/management/plans) -- capacity is set by earlier *completed* reviews -- so a probe costs one comment and its ack, while over-waiting costs the rest of the hour. A bounce buys nothing either, so never re-trigger inside a window you know is closed, and ask `@coderabbitai reviews remaining?` first: it answers instead of guessing.

**`bucket` shows the bucket itself.** `bot-review.sh coderabbit bucket [LIMIT]` lists the newest verdict -- check run and legacy status -- on each of your open PRs across repos (the 50 most recently updated, or LIMIT, e.g. `100`), newest first, since only the newest completion matters and a truncated or unsorted list can miss it. The first line is the bucket's state: a `Review completed` newer than your bounce means capacity came back, whatever window a notice quoted (confirm a slot is left before retrying early); a newer `Review rate limited` above it means it emptied again since. Every open PR on your account contends, including ones another agent or session opened minutes ago, so `bucket` also shows why a round bounced, which one PR's view never does.

**There is no CI log to consult.** CodeRabbit runs no Actions workflow: the legacy status has a `null` `target_url`, and the check run's summary holds a step table (prepare, analysis, feedback, publish, each timed) and a web-app link. The verdict, an ack if one was posted, and the clock are the whole picture.

**The wait never sits in one tool call** -- a Bash call is capped at 10 minutes, and these waits run to hours. Start `bot-review.sh coderabbit sleep-until <epoch>` with the harness's background facility, never as a foreground `sleep` (it sleeps in 60 s steps, so a foreground run fails fast instead of blocking a whole call), and when it exits re-run `tick` (where the host forbids self-polling, since `tick` polls: read `status` once and, unless HEAD was reviewed or a request went in meanwhile, `rerequest <PR> full` and a background `wait`): its fresh trigger is what starts the review. Where the host forbids self-polling, the user's standing consent covers this wait too; without it, the wait is the user's: give them the time, and have them re-invoke `/git-pr` after it (`bot-review-waiting.md`). Either way the fresh trigger after the window is a re-request, under The Loop's approval gate.

## Scheduling Several PRs Through One Bucket (CodeRabbit)

**The quota is per developer over rolling hourly windows** (CodeRabbit's docs): one bucket spans every PR in every repo, PRs being merged in parallel included -- their auto-reviews spend slots like re-requests. Several PRs in flight is a scheduling problem, not N independent loops.

**The plan sets how many PRs can honestly be non-draft at once** (allowances: SKILL.md, Code Review Policy; trials and throttling: the `coderabbit` skill), so re-plan when it changes -- a trial expiring into a lower tier halves the queue overnight. When the tier drops, drafts do the work the allowance used to.

| Plan | Non-draft PRs at once |
|---|---|
| Advanced (10/hour; a grandfathered Pro+, now shown as Team, keeps 10) | Two |
| Team (8/hour) | One or two |
| Essentials (5/hour, formerly Pro) | One, plus drafts; local CLI reviews carry the rest of the iteration |
| Free (private repos: 1/hour, summary only) | The PR lane is a final confirmation and nothing more. Public repos draw the OSS allowance instead, 1--10/hour with full reviews; under 10 stars nothing is reviewed until a `@coderabbitai review` comment asks |

1. **Drafts are the queue control.** Drafts are excluded from auto-review by default (`auto_review.drafts: false`) and cost nothing until triggered -- their check says `Review skipped`, the legacy status adding `: draft pull request`. With auto-review on, **marking one ready is the request**; with it off or gated, post `@coderabbitai review` after promoting. Promote one PR at a time, when it is its turn for the window. **Opening a non-draft PR spends a slot like a push**: a new PR gets no separate allowance (observed: two PRs refused 14 and 12 seconds after creation, on their first review ever, while incremental rounds on other PRs were refused in the same minutes), so PRs opened back-to-back mostly review the first one or two and bounce the rest.
2. **One window, one PR, one trigger.** Give the next window to the PR closest to merge. Parallel triggers race for the remaining allowance -- on a depleted bucket, a single slot -- and the losers bounce, unqueued, to be re-posted in a later window.
3. **Prep the waiting drafts with the CLI lane meanwhile.** Local CodeRabbit CLI reviews (`coderabbit` skill) draw from a separate hourly bucket -- included allowances only: usage-based overage credits, where enabled, are one shared org pool -- so a draft arrives at its PR round CLI-clean and usually needs one confirming window.
4. **Merge as soon as clean.** Bot-clean is not the merge bar by itself: the repo's requirements (CI, required approvals -- which bot reviews never satisfy, except a CodeRabbit approval under Automatic Approvals, `review-bots.md`) still apply. Once they pass, merge at once: a merged PR stops contending and frees the next window.
