# Review Bots

**What Copilot and CodeRabbit post on a GitHub PR, what differs per bot, how `scripts/bot-review.sh` reads a round, and what it needs to run.** Bot identities and the `tick` exit table: SKILL.md (Bot Review Loop). The loop: `bot-review-loop.md`.

## How Bot Reviews Appear

- **Never detect a bot review through `reviewDecision`.** Reviews are `COMMENTED` (SKILL.md), except under CodeRabbit's Automatic Approvals (`reviews.auto_approvals.enabled`: off by default, Essentials and above): it then submits a request-changes review for actionable findings and approves once its conditions pass, an approval that counts toward required approvals (`coderabbit` skill, `references/configuration.md`). There a `CHANGES_REQUESTED` decision can be CodeRabbit's.
- **Filtering the wrong login returns nothing, silently** -- the most common detection bug. The script matches every login form in SKILL.md, Copilot's plain `Copilot` included, with one lowercase prefix (Per-Bot Setup).
- **A pending request shows only on REST `requested_reviewers`** (SKILL.md; verified: `gh pr view --json reviewRequests` stays `[]` meanwhile). The entry disappears when the review is submitted; until then a manual re-request collides with it, which `requested` guards against.
- **A review object at HEAD is not proof the bot reviewed HEAD.** Every inline reply, the bot's or yours, is wrapped in an empty-body `COMMENTED` review at the current HEAD, so a reply container can sit on a commit the bot never reviewed (e.g. while its incremental re-review bounced on quota). `status` ignores empty-body reviews.
- **A passing or neutral CodeRabbit check is not a completed review** (SKILL.md, Critical Rule 6; `bot-review-limits.md`, The Status Check Nobody Reads).

### Copilot

- Needs gh >= 2.88. It re-reviews on push only where the ruleset sets `review_on_push`; otherwise re-request every round. Auto-review covers round 1: it requests Copilot when a non-draft PR is created or a draft is marked ready, and the request sits in `requested_reviewers` until the review lands. Ruleset detection: `copilot-review-config.md`.
- **A failed review looks like "no comments".** A transient error, an exhausted quota and a hard weekly rate limit all post the same comment, `Copilot encountered an error and was unable to review this pull request. You can try again by re-requesting a review.` Never read it as clean.
- **The review run's Actions log is the ground truth.** Each review runs as workflow `Copilot` (event `dynamic`, job `copilot-pull-request-reviewer`) with the PR head at review time as its `headSha`, so `fail-diag` pins the round's run with `--commit` and greps its log; the run concludes `success` even when the review failed (the error is reported in-session, not to the runner). A `SessionModelError ... You've reached your weekly rate limit. Please wait for your limit to reset on <date> ...` line (errorType `rate_limit`, HTTP 429) is a hard per-model cap, separate from the premium-request or credit budget, which it never consults: `status` exits `6`. Never re-request before the reset -- each attempt fails the same way and still bills a round plus Actions minutes; report the date. Don't grep a bare `429`: log timestamps contain it.
- **No such line: treat the failure as transient.** `status` runs `fail-diag` before any retry and, when nothing matches or the log is unreadable, falls through to the retry path -- deliberately fail-open: the loop keeps moving, and the 3-failure cap bounds the waste. A re-request after a short cooldown usually succeeds (`tick` waits ~5 min). Retries that keep failing near the end of the month: check the quota (`copilot-review-config.md`) before blaming PR size.
- Its review summary reads `... generated K comments` (singular at `K==1`).

### CodeRabbit

- Once its app is installed it reviews new PRs and, with auto-review on (the default), every push -- **incrementally**, new changes only. With `auto_incremental_review: false` it reviews once per PR and stamps later pushes `Review skipped: incremental reviews are disabled`; there the thread answers verify each round of fixes (`bot-review-loop.md`, Fixes Confirmed in the Thread).
- On demand: `@coderabbitai review` (incremental) or `@coderabbitai full review` (from scratch, all files: after big rebases or refactors, or when early reviews predate significant context).
- **Every trigger comment gets an ack within about a minute -- read it before waiting on anything.** `Action performed / Review triggered.`: accepted and running -- poll, don't re-request. `Action not completed / Review rate limited.`: bounced, with a `Next review available in: N minutes` window, never queued (`bot-review-limits.md`, Waiting Out a Bounce). `Action performed / Review finished.` after a redundant request: these commits are already covered and no review will come -- a terminal "done", never a failure or rate limit. A push-triggered round has no comment to answer.
- **A clean review submits no review object.** The only evidence is the walkthrough comment, `No actionable comments were generated in the recent review` (`Actionable comments posted: 0` in a review body), edited in place on later reviews, or the `Review finished.` ack. A loop that ignores them waits forever, then re-requests a review that already happened and misreads the ack.
- **The quota notice is normally edited into the summary comment**, marked `<!-- This is an auto-generated comment: rate limited by coderabbit.ai -->` -- the reliable match, since the heading varies: `Review limit reached` (PR-review bucket), `Rate limit exceeded` (commits/files bucket). The window reads `Next review available in: N minutes` (bolded, and it can wrap onto the next line) or `Please wait N minutes and M seconds`; a bounced trigger's ack carries the same window.

## Per-Bot Setup

The script sets one block of variables per bot at its top; the values live there.

| Variable | Meaning | Copilot | CodeRabbit |
|---|---|---|---|
| `BOT_REVIEW_LOGIN` | Author of its REST `/reviews` | set | set |
| `BOT_THREAD_PREFIX` | Lowercase prefix of every login form, the check-run app slug and the status context | `copilot` | `coderabbit` |
| `BOT_FAIL_RE` | Failure notice, in a review body or a PR comment | set | empty: no failure phrase |
| `BOT_LIMIT_RE` | Rate-limit notice: the marker, both headings, the bounced ack | empty: its limits hide behind the failure notice (`fail-diag`) | set |
| `BOT_CLEAN_RE` | Clean-review notice: the walkthrough text, `Actionable comments posted: 0` (a hedge; asterisk-tolerant, as the count is bolded), `Review finished` | empty: a clean review still submits a review object | set |
| `BOT_CHECK_LIMIT_RE`, `BOT_CHECK_OK_RE`, `BOT_CHECK_RUNNING_RE`, `BOT_CHECK_SKIP_RE` | HEAD's check verdict: refused, reviewed, running now, skipped by config -- matched loosely, as the wording is short and gains variants | empty: its per-review evidence is the `Copilot` Actions run, and `requested` reads `requested_reviewers` | set |
| `BOT_CHAT_CONFIRM` | Answers replies in its threads: enables exit `7` and `BOT_AWAIT_CHAT`; needs `BOT_CHECK_OK_RE` and `BOT_CHECK_RUNNING_RE` | empty: never answers | `1` |

`rerequest <PR> [full]` runs `gh pr edit {N} --add-reviewer "@copilot"` for Copilot, which ignores `full`, and posts `@coderabbitai review` for CodeRabbit, `@coderabbitai full review` with `full` -- which `tick` passes whenever HEAD's check says the round was refused; ordinary retries stay incremental. `fail-diag` is Copilot's alone.

## What `status` Checks

**"Done" is zero unresolved threads from this bot, gated on the bot having reviewed HEAD** -- no unresolved *threads*, not no findings (`bot-review-loop.md`, Findings That Never Become Threads). The reads, in order:

1. **Unresolved bot threads, PR-wide, whatever commit they sit on** -- outstanding comments always win, since a review requested over them only repeats the points. CodeRabbit: every open thread ending in your own reply with its answer due is `3` with `BOT_AWAIT_CHAT=1` (`bot-review-loop.md`, Fixes Confirmed in the Thread). Otherwise `2`, listing them. Over 100 threads it reports inconclusive (`2`): the query fetches 100, and threads 101+ could hide outstanding comments.
2. **A review by `BOT_REVIEW_LOGIN` at HEAD with a non-empty body**, the latest across all pages: `0`, unless the body matches `BOT_FAIL_RE`.
3. **A failure** -- that review, or a PR comment matching `BOT_FAIL_RE` newer than the last commit (a force-push that rewrites committer dates can delay this a tick). `fail-diag` first: a hard limit is `6`. A retry already requested is `3`, and once it lands it is judged instead. Otherwise `4`, "cool down ~5 min, then re-request".
4. **The newest quota notice** (`BOT_LIMIT_RE`) gives a deadline: its timestamp + its window + 60 s. The timestamp is `updated_at`, the edit that wrote it (`created_at` never moves on an edited comment), and the newest is picked by timestamp, not by position in the ID-ordered REST list, which edits decouple from recency. The window sums every number-and-unit pair (`h`, `m`, `s`): a minutes-only parse reads "1 hour and 5 minutes" as 5 minutes and triggers into a closed window. Unparsable means 30 min. The notice is filtered neither by the last commit date nor by HEAD: the quota is per developer and wall-clock, so a window opened before your newest push still binds, and an expired one is harmless. The cost: an unrelated edit to a summary comment that keeps the block moves `updated_at`, and the loop waits once too long -- bounded, since the next completed review rewrites that slot, and cheaper than triggering blind.
5. **A clean-review notice** (`BOT_CLEAN_RE`), in two grades. *Names HEAD*: the summary comment's clean text with HEAD's sha in its commit range -- terminal, outranking any quota notice, since a later bounced request cannot un-review HEAD. *Dated only*: the `Review finished.` ack, without a sha -- dated by `updated_at` like every edited comment, and trusted only when newer than both the last commit and the newest quota notice, or an ack from before a blocked round would mask the round that never ran.
6. **HEAD's check**, through `check` (`bot-review-limits.md`, The Status Check Nobody Reads) -- the verdict only, never the state.

Then the first match wins:

| Evidence | Exit |
|---|---|
| A clean notice names HEAD | `0` |
| Every thread of the newest review that opened bot threads was resolved by the bot, with or without a chat answer, and HEAD's check shows no completed or running review | `7` |
| The check says rate limited | `BOT_HEAD_LIMITED=full` and the bounce state (`BOT_BOUNCES`, `BOT_BOUNCE_AT`); `6` with `BOT_WAIT_UNTIL` until the deadline (`bot-review-limits.md`, Waiting Out a Bounce), then `3`: post a fresh full-review trigger |
| The check says skipped | `5` |
| The check says reviewed | `0` |
| The check says running | `3` |
| A dated ack newer than the newest quota notice | `0` |
| A quota window still open | `6` with `BOT_WAIT_UNTIL` |
| Anything else | `3`: "already in flight" when `requested` says so, else "not requested" |

- **`7` beats a skipped or rate-limited check** -- the review it saves is the one not to request -- and loses to a completed or running review of HEAD. The round comes from the threads, not the newest review: a later review with only body-only findings opens no thread, and keying on it found nothing and sent a closed round on to a re-request. Commits newer than the answers keep it `7` (without auto-review they would never get a PR round anyway); the message names them for the local CLI lane.
- **"Reviewed" and the dated ack outrank the quota timer**: an open window cannot un-review a sha already stamped as reviewed. Checked the other way, an hour-long window opened before the review would report rate-limited for an hour on a clean HEAD.
- **A running review outranks the dated ack and the quota timer**: the summary comment it rewrites can still carry the last round's clean text, dated after the push. `requested` reports it in flight too, so no `tick` triggers over it. A running or completed review also clears the bounce state.

### `requested` and `tick`

`requested` exits `0` a review is in flight, `1` none is, `2` a lookup failed. It reads REST `requested_reviewers` (Copilot as `Copilot`); CodeRabbit is comment-triggered and never listed there, so its evidence is HEAD's check reading `Review in progress` (a check run not yet `completed`, or a `pending` status) -- without it a tick during a running review would post a redundant trigger. Either signal reporting a review in flight wins; "none" needs every lookup to answer.

Call `tick` only past The Loop's approval gate, since it may re-request. It returns `5` off GitHub, else runs `status` and returns any outcome (`0`, `2`, `6`, `7`) as is. On `4` it cools down 5 minutes so the fault clears, then re-requests only if `requested` exits `1` (a request that appeared meanwhile -- a human, draft to ready -- is never doubled; on `2` it requests nothing and returns `3`), and returns `4` with `BOT_RETRIED=1` so the loop counts consecutive retries; the next tick polls the retry. A failure first seen while it polls returns `4` without it: nothing was requested, and the retry is the loop's next request, under its approval gate. On `3` it re-requests only when `requested` exits `1` and no answer is due (`BOT_AWAIT_CHAT`: the answers may make the review unnecessary) -- a full review after a refused round -- then polls `status` every 30 s for 5 minutes; still pending is `3`, safe to re-run. A re-request that errors is `5` (the bot is not enabled, or the command is wrong). One re-request and one bounded poll at most, no internal retry loop: a call stays well under the 10-minute Bash cap, and the agent's loop owns retries and escalation.

## Preconditions

- **GitHub only** -- `tick` checks the remote and exits `5`.
- **The bot must be enabled.** Copilot code review needs a paid plan that includes it plus org or enterprise and repo settings (Settings > Copilot > Code review); CodeRabbit needs its GitHub App on the repo. Only the Copilot ruleset is readable (`copilot-review-config.md`; a 403 means unknown): neither bot's availability nor the personal auto-review setting has a read-only endpoint. A re-request that errors (`5`) is the signal; one accepted with no review arriving is `3` -- slow, or silently unavailable. A bot may also be auto-requested: a pending `requested_reviewers` entry or an unrequested bot review on a fresh PR is the tell -- never request on top of it.
- **Allowlist** -- the script's pattern and the by-hand patterns are in `allowlist.md`.

## Autonomy & allowlisting

- **One script call is one permission check**, covering the whole `bash <skill-dir>/scripts/bot-review.sh ...` command, not the `gh` calls inside: in prompt mode you approve once per call, and the script's `allowlist.md` pattern makes the loop hands-off. `tick` (its one re-request) and `rerequest` are its only writes.
- **Inside, every command matches the by-hand patterns too**: gh's `{owner}/{repo}` placeholders and inline `$(...)`, never `owner=` / `repo=` / `head=` assignments (a `VAR=` prefix stops matching), and REST paths left unquoted. For the same reason the bounce count is the `--bounces N` flag, not a `BOT_BOUNCES=` prefix.
- **The per-round writes stay behind the host's permission prompt.** Replies, thread resolution, `git commit` and `git push` are not auto-approved by default. The skill does them without asking in chat on a PR you opened or were asked to handle (SKILL.md, Critical Rule 7); the prompt is the user's own gate. Allow them too, or use an auto-approve mode, for end-to-end autonomy.
