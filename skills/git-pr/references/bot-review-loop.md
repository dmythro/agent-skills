# Bot Review Loop

**Iterate a GitHub review bot's rounds on a PR until no *valid* comment remains, driven by `scripts/bot-review.sh`.** The rules, the `tick` exit table and the stop conditions are SKILL.md's (Bot Review Loop); per-comment evaluate, fix and reply mechanics are `pr-comment-workflow.md`'s. On an auto-review repo round 1 needs no request: `status` reports outstanding comments first and `tick` never re-requests while a review is pending, so the first tick finds or waits for the automatic round; without auto-review the same tick falls through to one ordinary re-request.

## Run It

Run the script inside the repository's checkout -- `gh` fills `{owner}/{repo}` from it: `bash <skill-dir>/scripts/bot-review.sh <copilot|coderabbit> <command> [args]`. `--help` prints the interface.

| Command | Does |
|---|---|
| `status <PR>` | Reads the round's outcome once |
| `tick <PR>` | **Writes**: re-requests only if needed, then polls up to 5 min; after a failed review, cools down 5 min and re-requests instead |
| `wait <PR> [MINUTES]` | Reads once a minute until the round has an outcome, at most MINUTES (30); posts nothing |
| `check <PR>` | The verdict of HEAD's newest check of this bot, as `<epoch>\|<verdict>` |
| `requested <PR>` | Exit `0` a review is in flight, `1` none is, `2` the lookup failed |
| `bucket [LIMIT]` | The newest verdicts across your open PRs (LIMIT PRs, default 50) |
| `sleep-until <EPOCH>` | Sleeps in 60 s steps until EPOCH |
| `rerequest <PR> [full]` | **Writes**: requests a review; `full` makes CodeRabbit's a full review |
| `fail-diag <PR>` | Copilot only: the hard rate limit the review run's log names, if any |

Detail: `review-bots.md` for `status`, `tick`, `requested`, `rerequest` and `fail-diag`; `bot-review-limits.md` for `check`, `bucket` and `sleep-until`; `bot-review-waiting.md` for `wait`.

**Exit codes** are SKILL.md's table, plus `64` for a usage error. `status`'s and `wait`'s `4` is a failed review with nothing retried; `tick`'s `4` says which with `BOT_RETRIED`. `wait` passes `status`'s codes through.

**`status`, `tick` and `wait` end with a `NAME=value` line for each value the last read set** -- a separate process keeps no shell variables:

- `BOT_WAIT_UNTIL=<epoch>`, with CodeRabbit's `6` (Copilot's hard limit sets none: it is a stop): when to retry (`sleep-until <epoch>`). Schedule from it, not from a later re-read: the notice it came from can be edited away.
- `BOT_HEAD_LIMITED=full`, on a rate-limited HEAD: the round was refused; re-request with `rerequest <PR> full` (`tick` does).
- `BOT_AWAIT_CHAT=1`, with a `3`: the bot's answers in its threads are due -- poll, never re-request (Fixes Confirmed in the Thread).
- `BOT_RETRIED=1`, with `tick`'s `4`: a retry is in flight. Without it nothing was requested.
- `BOT_BOUNCES` and `BOT_BOUNCE_AT`: the bounce state, below.

**Bounce state.** On a rate-limited HEAD, `status`, `tick` and `wait` print `BOT_BOUNCES` (earlier bounces in a row) and `BOT_BOUNCE_AT` (the refused check's time). Pass both to the next read as `--bounces N --bounce-at EPOCH`, anywhere after the command -- or neither, when a read printed neither (a review ran). Only a newer check is a new bounce (`bot-review-limits.md`, Waiting Out a Bounce). A `BOT_BOUNCES=` prefix, though read, breaks allowlist matching.

**Background runs.** A `tick` returns within about 6 minutes: run it in the background or with a Bash timeout of at least 420000 ms, and re-run it on `3`. That is polling -- where the host forbids it, wait as `bot-review-waiting.md` says. `wait` and `sleep-until` always run in the background: their exit is the wake-up.

## The Loop

The agent drives the rounds; a `tick` is one mechanical round. **Validate every comment** -- bots can lack context or work from outdated knowledge, so judge each on its merits and never blind-fix. `R` is `bash <skill-dir>/scripts/bot-review.sh <bot>`.

```text
INPUT: PR N; MAX_ROUNDS = from the request ("loop 3" -> 3), else the Code Review Policy, else 5
GATE:  a billable request needs an explicit loop instruction or a permissive policy. Without one,
       READ is `R wait N` in the BACKGROUND, which posts nothing; on its 4, or a 3 that says
       nothing is in flight (round 1 without auto-review, Copilot after a push, after a bounce
       or a failure), ASK "the next review request bills -- proceed?"
       (recommend from the last round's finding quality; for CodeRabbit after its first full
       review, recommend against unless the PR is large). No answer or a decline: STOP "awaiting
       approval for the billable review request". A yes runs `R tick N` once: it posts that one
       request and reports a failure it sees later without retrying it. A CodeRabbit round closed
       in its threads (7) gets no ask and no offer, except the large-PR full-review offer under 7
READ:  `R tick N` with that instruction or policy, else as GATE says; each read passes on the
       BOT_BOUNCES and BOT_BOUNCE_AT the last one printed (--bounces, --bounce-at)
prev_head = ""; round = 0; fails = 0
repeat:
  round += 1; if round > MAX_ROUNDS: STOP "hit round cap -- escalate"
  head = gh pr view N --json headRefOid --jq .headRefOid
  if round > 1 and head == prev_head: STOP "no code change -- a re-review would resurface the same points"
  prev_head = head
  READ:
    0 -> completeness check (Findings That Never Become Threads): every body-only finding has a
         recorded verdict -- they stay in the body after triage -- AND the claimed count
         reconciles. Then STOP "clean -- no unresolved comments"
    7 -> HEAD itself not re-reviewed: request nothing, ask nothing. Code the fixes added beyond the
         findings, or commits after the answers (the output names them): cover in the local lane
         (coderabbit review --committed --base {base} --agent). Then the completeness check, and
         STOP "clean -- fixes confirmed in the thread; HEAD not re-reviewed" (say both halves). On
         a large PR, end with an offer of one "@coderabbitai full review", posted on a yes
    5 -> STOP, report the reason, never trigger: a non-GitHub remote, the bot not enabled, or its
         check SKIPS this PR (a draft, a disabled base branch, incremental reviews off). A
         disabled base is a stacked PR, whose round is an explicit @coderabbitai review in its
         turn (stacked-prs.md). Incremental reviews off is the configured flow, where the thread
         answers verify the fixes (7): request no review and ask about none
    3 -> pending: READ again within this round, not via the round header, so the unchanged-HEAD
         guard (meant for after a processed outcome) never aborts a wait. After a couple of
         timeouts STOP "timed out / maybe unavailable"
    4 -> a review failed. With BOT_RETRIED=1 tick cooled down ~5 min and a retry is in flight:
         fails += 1; at 3 STOP "keeps failing -- likely structural: oversized PR, binary/minified
         files, quota; fix the cause"; else READ again to poll it. Without it nothing was
         requested: the retry is the next request (GATE); tick cools down before posting it.
         No round consumed
    6 -> HEAD is UNREVIEWED: say so plainly; never report it reviewed or clean.
         Copilot (hard weekly limit): STOP, report the cause and reset date -- days away, and
         every re-request until then fails the same way yet bills a round + Actions minutes.
         CodeRabbit: another review bot active here? STOP this loop and rely on that one. At
         BOT_BOUNCES=3 (the fourth bounce in a row): STOP "four bounces in a row -- HEAD
         unreviewed; retrying is the user's call". Else `R bucket` once: a "Review
         completed" on any open PR newer than this bounce means the bucket is open -- skip the
         wait (an older one under a newer bounce proves nothing). Else `R sleep-until
         <BOT_WAIT_UNTIL>` in the BACKGROUND (slack included). The next READ posts a fresh FULL-review
         trigger (GATE first), unless the threads closed the round meanwhile (7); read its ack
         first. A repeat bounce means a short window, not a broken bot. No round consumed
         (bot-review-limits.md, Waiting Out a Bounce)
    2 -> fails = 0. On the ">100 threads" inconclusive case, paginate before trusting clean.
         Validate each unresolved comment (pr-comment-workflow.md) AND the body-only findings
         of the reviews behind them (Findings That Never Become Threads):
           valid   -> fix; after the push reply "Fixed in {sha}" (CodeRabbit: leave the thread
                      open -- its answer verifies the fix and resolves it, which 7 reads)
           invalid -> reply with the reason. Resolve it yourself only for a bot that never
                      answers (Copilot); CodeRabbit resolves its own, and 7 needs that
         NONE valid: CodeRabbit -- READ again within this round to collect its answers (no
               request while they are due). A thread it keeps open with a new argument goes
               back to validation: fix it, or reply once more with the reason; the same point a
               second time is the user's call -- leave it open and say so. Then STOP "zero valid
               comments -- re-requesting would only resurface them"
         else: commit every fix, then ONE push once the pre-push gate passes (One Push Per
               Round); the message is the change, never the bot or round. CodeRabbit re-reviews
               the push unless auto-paused or auto_incremental_review is off (then the thread
               answers verify); Copilot only where the ruleset sets review_on_push (off by
               default). The next READ requests only when HEAD has no review and nothing is
               pending (an explicit @coderabbitai review works even while auto-paused)
```

**It always terminates.** A round continues only when a valid comment was fixed, advancing HEAD; an all-rejected round stops at the zero-valid exit, with the unchanged-HEAD guard as a backstop. Failures stop after 3 retries in a row, rate limits after the fourth bounce in a row or by deferring to another bot, unavailability stops at once, and `MAX_ROUNDS` caps the whole. To clear every reviewer, run the loop once per active bot: each bot's `status` counts only its own threads.

## One Push Per Round

**With `auto_review.enabled` and `auto_incremental_review` on, each push is a review of whatever sits on the branch** (SKILL.md, Critical Rule 3), from the same per-developer bucket as a manual `@coderabbitai review`. Three commits pushed one at a time are three reviews of an unfinished change; pushed together, one review of the finished one. A push to save progress or check one fix spends a scarce window on code you were about to rewrite.

**Pre-push gate -- every line true before `git push`:**

| Check | Why |
|-------|-----|
| Every task of this round is done -- no "the rest lands in the next commit" | A partial branch gets a full review, and the leftovers get reviewed again next push |
| Every valid finding fixed; every rejected one has a recorded verdict (threads **and** body-only) | An unaddressed finding resurfaces in the next incremental review as a repeat round |
| Local checks pass -- type check, lint, tests, and the local `coderabbit review --committed` lane (`coderabbit` skill, separate bucket) | Anything a local check would have caught costs a PR window if the bot catches it instead |
| Docs, config and tests the change implies are updated in the same push | Otherwise the follow-up commit is another push, another review |
| Everything is committed -- `git status` clean, nothing stashed for later | A forgotten file is the most common cause of an unplanned second push |

A false line means the branch is not ready: keep working, or park the PR as a draft (`auto_review.drafts: false` -- pushes to it cost nothing).

1. **Commit as often as the change needs; push once.** Conventional commits (`git-commit` skill) are free; `git push` spends the quota.
2. **A wasted push costs more than a wasted trigger.** A bounced trigger consumes no review and moves no deadline; a push mid-round consumes a real review of incomplete work.
3. **Never push while a review is running.** A push during `Review in progress` supersedes that review: its result never reaches the PR, but it is spent ([docs](https://docs.coderabbit.ai/management/rate-limits#superseded-reviews): three pushes in ten minutes spend three reviews and return one). GitHub's **Update branch** and **Resolve conflicts** buttons and its web editor each write a commit, so each is a push.
4. **Expect the silent pause anyway.** `auto_pause_after_reviewed_commits` (default 5) counts reviewed *commits*, so batching saves review slots but does not postpone it: a long PR stops being auto-reviewed, which reads as a broken bot. It needs `@coderabbitai resume`; more review requests only burn quota.

## Findings That Never Become Threads (CodeRabbit)

**Only findings CodeRabbit counts as actionable become threads; `Actionable comments posted: N` counts those alone.** The rest go into the **review body** -- no thread, no resolve button, nothing in `reviewThreads` -- so a thread-only workflow drops them silently and the user has to point them out: the most common "you missed comments" failure.

| Body-only bucket                  | Why it isn't inline                                                  |
|-----------------------------------|----------------------------------------------------------------------|
| `Nitpick comments (N)`            | Folded into the body by `profile: chill` (and `quiet`) to keep the diff clean |
| `Outside diff range comments (N)` | "Some comments are outside the diff and can't be posted inline due to platform limitations" |
| `Duplicate comments (N)`          | Repeats of an earlier finding on the same code -- handle the original thread |
| `Comments failed to post (N)`     | Inline posting failed; the finding exists only here                   |

Each is a collapsed `<details>` section whose summary is icon-prefixed when rendered -- match the words, not the icon. List the buckets of every review with the read-only command in `pr-comment-workflow.md` (Bot Findings That Are Not Threads). With CodeRabbit CLI v0.8+ authenticated, `coderabbit pullrequest {pr} --show-prompts` is a cross-check, not a replacement: one fix prompt across the PR's reviews, with `Inline comments:` and **`Outside diff comments:`** sections and no quota spent -- not verified to carry nitpicks or failed-to-post comments.

Triage each item of a non-zero bucket like a thread, from that review's full body -- fix it or reject it with a reason. Nothing can be resolved afterwards, so **record the verdicts** in a reply on a related thread or in one PR comment; otherwise the only trace is your commit, and the user cannot tell them from work you skipped.

**Reconcile before declaring done.** This count of top-level bot comments (the `in_reply_to_id` filter drops the bot's replies, which are not findings) must equal the sum of `Actionable comments posted: N` across the bot's reviews; fewer means some failed to post, and those are in the review body:

```bash
gh api repos/{owner}/{repo}/pulls/{pr}/comments --paginate --slurp | jq --arg p coderabbit '[.[][] | select((.user.login|ascii_downcase|startswith($p)) and (.in_reply_to_id == null))] | length'
```

## Fixes Confirmed in the Thread (CodeRabbit)

**A reply in a CodeRabbit review thread gets a chat answer, and a chat is not a review.** It answers every reply in its own threads, no `@coderabbitai` needed, from the chat allowance (Team: 75/hour per developer); the [docs](https://docs.coderabbit.ai/management/rate-limits) list chat messages among the actions that never draw down the review allowance. To "Fixed in {sha}" it re-reads the fix at the current HEAD, often running scripts against it; to a reason for not changing something, or for changing only part of it, it weighs the reason. Then it agrees and **resolves the thread itself**, or explains why the finding stands and leaves it open. An accepted reason is withdrawn and recorded as a **learning** later reviews apply -- state it as a fact about the codebase, not a preference.

Observed with `auto_incremental_review: false` (2026-09-29, 2026-10-08): fix pushes stamped `Review skipped: incremental reviews are disabled`, one manual trigger bounced on an empty bucket, yet every reply -- fixes, a decline, partial takes -- got its answer within a minute, each point verified, withdrawn or kept as a learning, and every thread `resolvedBy: coderabbitai[bot]`, with no review spent.

**Where incremental reviews are on, the fix push's own review can close the threads first.** Observed 2026-10-10: both addressed threads were `resolvedBy: coderabbitai[bot]` while that review still ran, and neither "Fixed in" reply got a chat answer. `status` then reads the completed review at HEAD (`0`, not `7`), whose body still needs triage: it carried an outside-diff finding.

| | Thread confirmation | Incremental review of the fix push |
|---|---|---|
| Checks | Whether that one finding is fixed -- or its rejection sound -- against HEAD | All new code in the push, as code |
| Costs | One chat per reply | One PR review from the hourly bucket |
| Leaves behind | A learning for each accepted reason | Findings on the new code |
| Misses | Anything else the fix commits changed | Earlier findings: it does not revisit its old threads |

**So after the first full review, close each round in the threads** (SKILL.md, Critical Rule 8); a declined point stays settled for later reviews too. New surface the fixes add -- a config key, an env var, a code path -- goes to the local lane, `coderabbit review --committed --base {base} --agent` (separate CLI bucket). A large PR is more than a few hundred changed lines, as a rule of thumb; there the full review you may offer can find what the threads cannot, as each answer judges only its own finding (observed: one after a fix push returned three new findings in what the push added).

**The confirmation only counts if CodeRabbit resolves the thread -- every thread, rejected ones included.** Resolving one yourself, as `pr-comment-workflow.md` does for other reviewers, makes you `resolvedBy`: a verified fix looks unverified, `7` never fires, and the learning is lost. Reply and leave it open: "Fixed in {sha}", "Partly taken in {sha}: ...", or the reason. A thread that is yours to resolve (the last case below) takes `resolveReviewThread` on itself alone (`pr-comment-workflow.md`) -- never `@coderabbitai resolve`, which closes every CodeRabbit thread on the PR, those it still disputes included. `status` reads the outcome:

- **Every open bot thread ends in your own reply** (the authenticated `gh` user; a teammate's comment is no answer the bot owes you) from the last 10 minutes, or of any age while a review on HEAD runs or finished under 10 minutes ago: `3` with `BOT_AWAIT_CHAT=1` -- the answer is due; `tick` polls without re-requesting. An answer lands within a minute, but waits for a running review of the fix push (often 10+ minutes) and follows a minute after it (observed 2026-10-27: none during a 12-minute review, the first a minute after it).
- **Every thread of the newest review that opened bot threads is resolved by the bot**, its answer the newest comment, and HEAD has no completed or running review: `7`. A later review with only body-only findings opens no thread and does not reopen the round (its findings go through the completeness check). Commits after the answers are named for the local CLI lane; still `7`, still no re-request.
- **The bot answered but left a thread open**: `2` -- it disagrees; weigh its argument (The Loop, NONE valid).
- **No answer after 10 minutes**, and no review on HEAD running or finished in the last 10: `2`, listing those threads. Resolve them yourself, and don't count them as confirmed.
