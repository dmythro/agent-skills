# Rate Limits

Plans and their names, trials and seats, overage billing, fair-usage throttling, and reading the live allowance. The per-plan allowance table is SKILL.md's (Rate Limits). What a PR-side round does when it meets the limit -- the check that records a refused round, waiting out a bounce, several PRs sharing one bucket -- is the `git-pr` skill's `references/bot-review-limits.md`. The [plans](https://docs.coderabbit.ai/management/plans) and [rate-limit](https://docs.coderabbit.ai/management/rate-limits) pages were last read on 2026-12-15, the [usage-based add-on](https://docs.coderabbit.ai/management/usage-based-addon) page on 2026-11-01. **Plans, seats, the add-on mode and spending caps are the user's to change, in the web app -- never the agent's.**

## Plans

[Plans](https://docs.coderabbit.ai/management/plans) were renamed in September 2026: Essentials was Pro, Team was Pro+, and Advanced is new. The run-configuration block prints the new name. **Grandfathered Pro+ subscriptions keep 10 reviews/hour** even though they now display as Team, and old Pro/Pro+ subscriptions keep their old throttling ladders.

**Paying per review** (2026-12-07, with the V2 Review Harness): an organization can switch from seats to usage-based pricing, where each review is billed in Carrots ($1 each) and, on GitHub Cloud, **no per-developer hourly PR quota applies** -- file and spending limits still do, and a limit CodeRabbit sets for the organization still shows as `Review rate limited`. Team merged into Essentials there; seat-based subscriptions keep V1 reviews and the table's limits, which is everything below. New organizations get it in their 14-day Advanced trial.

**Public repositories under 10 stars get no automatic reviews**: every round starts with `@coderabbitai review` (or `full review`), or the status comment's **Trigger review** button.

**Trials and seats.** A new organization starts on a 14-day Advanced trial (Advanced features and limits, 50 chats/hour) before it picks a plan or falls back to Free; any trial gets the selected plan's limits. During the initial subscription trial, over-limit PR reviews are free: CodeRabbit switches usage-based reviews on at the first over-limit review, unless an admin already chose `Off` or `On demand`. [Seats](https://www.coderabbit.ai/pricing), per developer per month: Essentials $24, Team $48, Advanced $72 billed annually ($30 / $60 / $90 month-to-month), and Enterprise is quoted. Developers who open pull requests are billed automatically, and admins can also assign purchased seats to specific developers.

**Chats are a separate allowance** (the Chats column): a reply in a CodeRabbit review thread gets a chat answer, which is not a review and does not draw from the PR review bucket (`git-pr` skill, `references/bot-review-loop.md`, Fixes Confirmed in the Thread).

## Overage: the Usage-Based Add-On

Past the included limit, the [usage-based add-on](https://docs.coderabbit.ai/management/usage-based-addon) decides what happens, and its admin-set mode decides which:

| Mode | Past the allowance |
|---|---|
| `Automatic` | Keeps reviewing and bills the overage |
| `On demand` | Pauses until a seat-holder authorizes each review (CLI: `--use-credits`, `review-command.md`) |
| `Off` | Stops until the included allowance resets |

Only `Automatic` is a release valve (plus the initial trial's free overage, above) -- and fair-usage spacing is a separate mechanism layered on top. The default monthly spending cap is **Unlimited** until an admin sets one.

It bills per reviewed file: $0.25 a file ($1 per credit, 4 files per credit). It also covers a GitHub PR over the plan's file limit, up to 300 files, even while hourly allowance remains: CodeRabbit skips the automatic review and offers a **Review on demand using usage pricing** action, and selecting it authorizes the charge.

## Fair-Usage Throttling

**The plan table is a CEILING, not the rate you get -- [fair-usage throttling](https://docs.coderabbit.ai/management/rate-limits#fair-usage-limits-policy) sets the effective PR-side allowance below it.** The refill rate comes from the developer's recent PR review count over a **rolling window of either the past 24 hours or the past 7 days**; the plan allowance itself is not changed. Documented ladders by reviews in the last 7 days:

| Plan | Full rate | Steps down to | 1/hr, one at a time |
|------|-----------|---------------|---------------------|
| Essentials | 0--29 -> 5/hr | 30--39 -> 4, 40--49 -> 3, 50--59 -> 2 | 60+ |
| Team | 0--39 -> 8/hr | 40--49 -> 6, 50--59 -> 4, 60--69 -> 2 | 70+ |
| Advanced | 0--49 -> 10/hr | 50--59 -> 8, 60--69 -> 4, 70--79 -> 2 | 80+ |
| Enterprise (enrolled) | 0--59 -> 12/hr | 60--69 -> 10, 70--79 -> 5, 80--89 -> 3 | 90+ (1/hr) |

Enterprise stays at 12/hr unless the contract enrolls in adaptive limits. The enrolled ladder applies only to new contracts that opt in. It counts delivered PR/MR reviews (CLI and IDE reviews never count), and its counter resets at the start of each billing period. Observed live on the old Pro plan, crossing a tier mid-loop: 4/hr at round 1, 3/hr two rounds later, then a bounce. On Team, 23 attempts in 7 days still gave the full 8/hr. (The run-configuration footer says "review **attempts** over the past 7 days", but the documented ladders count reviews; treat the footer's number, not its noun, as the fact.)

**A heavy review week throttles the next one** -- the binding window is days, not the hour, and capacity trickles back as old reviews age out instead of resetting on the hour.

**A bounce is free but pointless**: "a blocked push does not consume a review or delay when your next review becomes available" (docs), yet nothing is queued (`git-pr` skill, `references/bot-review-limits.md`, Waiting Out a Bounce). Verified live: after two bounces `@coderabbitai rate limit` still quoted a window closing 54 minutes after the last *completed* review, so the bounces moved nothing.

**A push during a running review supersedes it, and it is still spent** -- the [docs](https://docs.coderabbit.ai/management/rate-limits#superseded-reviews) put a review at over five minutes on most projects (`git-pr` skill, `references/bot-review-loop.md`, One Push Per Round).

## Reading the Live Allowance

**Only a posted review names the plan** -- its run-configuration block (below): read it before asking. `coderabbit usage` and the PR-side API never name the tier, so declare it in the **Code Review Policy** (`git-pr` skill), in the repo's AGENTS.md/CLAUDE.md or globally for every repo. It decides how many PRs can be non-draft at once, how many rounds to budget, and how much iteration belongs in the CLI lane instead. Re-plan when a trial lapses: a queue tuned for 10 reviews/hour stalls at 5. Undeclared, take the floor from observed behaviour (`bot-review.sh coderabbit bucket`, `git-pr` skill) rather than assuming the best case.

The live figures:

- **PR side**: the "Run configuration" block inside each posted review names the plan and the current reviews-per-hour figure -- read it off the most recent review before planning a loop. Asking `@coderabbitai reviews remaining?` reports the remaining allowance and next availability without spending a review -- the form the rate-limit page gives (2026-12-15); the older `@coderabbitai rate limit` left the command reference (`configuration.md`, PR-Side Commands). Ask before opening a loop, and after a bounce instead of probing with triggers. A person can also read the web Review Usage dashboard, which shows the adaptive limit CodeRabbit last observed for each developer.
- **`coderabbit usage`** (`--agent` for one JSON event; `coderabbit --usage` and `coderabbit review --usage` are aliases) -- since v0.8, **the included-review allowance for the current repository**: remaining vs limit over a rolling 1-hour window (`includedReviews.remaining`, `.limit`, `.rollingWindowMs`, and `.fullCapacityInMs`, the time until the bucket is full again). It also reports the billing period (`billingPeriod`): organization, whether usage billing (overage) is active (`usageBillingStatus`), your review count, the usage-based spend so far (`spendCents`), and the period reset date. Each block carries a `state` (`available` when the server answered). v0.9.1 adds the shared review spending cap (`billingPeriod.reviewSpendingCap`: `scope`, `limitCents`, `isActive`) and the credit balances (`reviewCredits.prepaid`, `.legacyCli`), and the event's `status` turns `partial` when any block cannot be read -- observed with both credit lookups `unavailable` (`reason: "lookup_failed"`) and everything else `available`, so judge each block by its own `state` (on v0.9.9, 2026-12-15, every block read `available` and `status` was `complete`). **Read it before a local loop**: it spends no review. It does not name the lane and gives no PR-side retry window.

## Where a Bounce Shows Up

**A depleted bucket passes for a clean result in every lane that ignores the lane's own signal.** Each lane does report it -- never as a failed run, and never in the field most checks look at:

| Lane | What a bounce looks like | The tell |
|------|--------------------------|----------|
| CLI (`--agent`) | Exit `1` with zero findings -- identical to a failure by exit status, and "no findings" reads as clean | An `error` event with `errorType: "rate_limit"` and `metadata.waitTime` (`agent-output.md`, Errors) |
| CLI (default output) | The run ends with a limit message and no findings | Read the message; do not treat the empty result as a passing review |
| PR-side | Often nothing at all, behind a `CodeRabbit` check that does not fail | The check's verdict, `Review rate limited` (`git-pr` skill, `references/bot-review-limits.md`, The Status Check Nobody Reads) |

**Only the PR itself can tell you when a PR-side round may retry** -- `coderabbit usage` cannot, CodeRabbit runs no CI log to read, and the quota notice on the PR is a per-PR estimate that the next summary edit can delete. Ask with `@coderabbitai reviews remaining?`, or read the newest `Review completed` across all your open PRs, since the bucket is per developer (`git-pr` skill, `references/bot-review-limits.md`, Waiting Out a Bounce).
