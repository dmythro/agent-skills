#!/usr/bin/env bash
# Usage: bot-review.sh <copilot|coderabbit> <command> [args...]
#        source bot-review.sh <copilot|coderabbit>   -- defines the config and the bot_* functions, runs nothing
#
# Commands, each the bot_* function of that name (sleep-until = bot_sleep_until):
#   status <PR>             read the round's outcome
#   tick <PR>               WRITES: re-request only if needed, then poll up to 5 min; after a failed review,
#                           cool down 5 min and re-request instead
#   wait <PR> [MINUTES]     read once a minute until the round has an outcome, at most MINUTES (30); posts nothing
#   check <PR>              the verdict of HEAD's newest check of this bot, as <epoch>|<verdict>
#   requested <PR>          exit 0 a review is in flight | 1 none is | 2 the lookup failed
#   bucket [LIMIT]          the newest verdicts across your open PRs (LIMIT PRs, default 50)
#   sleep-until <EPOCH>     sleep in 60s steps until EPOCH (run it in the background)
#   rerequest <PR> [full]   WRITES: request a review; "full" makes CodeRabbit's a full review
#   fail-diag <PR>          Copilot only: the hard rate limit the review run's log names, if any
#
# Exit codes are the functions' own: 0 clean | 2 not clean | 3 pending | 4 failed | 5 not applicable
#   | 6 rate-limited | 7 fixes confirmed in the thread; 64 a usage error.
# status, tick and wait end with a NAME=value line for each of these that the last read set:
#   BOT_WAIT_UNTIL=<epoch>  with CodeRabbit's 6: when to retry (sleep-until <epoch>); Copilot's 6 sets none -- stop
#   BOT_HEAD_LIMITED=full   HEAD's check says the round was refused: re-request with "rerequest <PR> full"
#   BOT_AWAIT_CHAT=1        with a 3: the bot's answers in its threads are due -- poll, never re-request
#   BOT_RETRIED=1           with tick's 4: a retry is in flight (tick cooled down and re-requested, or found one);
#                           without it nothing was requested
#   BOT_BOUNCES=<n>         consecutive bounces before the current one, and the current bounce's check time:
#   BOT_BOUNCE_AT=<epoch>   pass both back to the next read as --bounces <n> --bounce-at <epoch>; a read that
#                           prints neither has no bounce current (a review ran), so pass neither
# status, tick and wait take --bounces N and --bounce-at EPOCH (or BOT_BOUNCES / BOT_BOUNCE_AT from the environment):
# a bounce with a newer check time than EPOCH is a new one, and the count lengthens the backoff.
# Run it inside the repository's checkout: gh resolves {owner}/{repo} from it.

# Under another sh (dash) the sourced check below misfires and the script would exit 0, which reads as "clean".
[ -n "${BASH_VERSION:-}${ZSH_VERSION:-}" ] || { echo "bot-review.sh: run it with bash" >&2; return 64 2>/dev/null || exit 64; }
(return 0 2>/dev/null) && _br_sourced=1 || _br_sourced=

if [ "${1:-}" = copilot ]; then
  # --- Copilot --- (gh >= 2.88; does NOT auto re-review on push, so re-request every round.
  #     Auto-review repos request it on non-draft PR creation / draft->ready: it then sits in
  #     REST requested_reviewers as login 'Copilot' until the review lands -- NOT visible in
  #     gh pr view --json reviewRequests, which omits bot reviewers. On repos WITHOUT auto-review,
  #     round 1 can be seeded at creation: gh pr create --reviewer @copilot.)
  BOT_REVIEW_LOGIN='copilot-pull-request-reviewer[bot]'                  # REST /reviews author
  BOT_THREAD_PREFIX='copilot'                                           # GraphQL thread login starts with this
  BOT_FAIL_RE='unable to review this pull request|encountered an error'
  BOT_LIMIT_RE=''                                                       # posts no rate-limit notice
  BOT_CLEAN_RE=''                                                       # a clean review still submits a review object
  BOT_CHECK_LIMIT_RE=''                                                 # no status of this kind is used for
  BOT_CHECK_OK_RE=''                                                    # Copilot: its per-review evidence is the
  BOT_CHECK_RUNNING_RE=''                                               # 'Copilot' Actions run, and bot_requested
  BOT_CHECK_SKIP_RE=''                                                  # reads requested_reviewers
  BOT_CHAT_CONFIRM=''                                                   # never answers thread replies
  bot_rerequest() { gh pr edit "$1" --add-reviewer "@copilot"; }
  # The failure notice is generic and can mask a HARD RATE LIMIT (weekly model cap, separate
  # from the premium-request/credit budget -- which it doesn't even consult). Each review runs
  # as Actions workflow "Copilot" recording the PR head at review time as its headSha, so
  # --commit pins the current round's run; only that run's log names the real cause ("[SessionModelError]:
  # You've reached your weekly rate limit. Please wait for your limit to reset on <date> ...",
  # errorType rate_limit, HTTP 429) -- and the run concludes "success" even when the review
  # failed (the error is reported in-session, not to the runner). Don't grep bare "429": log
  # timestamps contain it. bot_status calls this before any retry. No match / unreadable log
  # falls through to the transient retry path -- deliberate fail-open: the loop keeps moving
  # and the 3-consecutive-failure cap bounds the waste.
  bot_fail_diag() { gh run view "$(gh run list --workflow Copilot --commit "$(gh pr view "$1" --json headRefOid --jq .headRefOid)" --limit 1 --json databaseId --jq '.[0].databaseId')" --log 2>/dev/null | grep -m1 -oE "SessionModelError.{0,20}reached your [a-z]+ rate limit\.[^.]*\."; }
elif [ "${1:-}" = coderabbit ]; then
  # --- CodeRabbit --- (auto-reviews on push -- incrementally, new changes only, and EVERY push
  #     spends a review: batch a round's commits into one push, see One Push Per Round. A repo with
  #     auto_incremental_review: false reviews once per PR and stamps later pushes "Review skipped:
  #     incremental reviews are disabled" -- there the in-thread confirmation (BOT_CHAT_CONFIRM) is
  #     the normal way a round of fixes gets verified. Re-request
  #     on demand via a PR comment. "@coderabbitai review" = incremental; "@coderabbitai full review"
  #     = from-scratch on all files (after big rebases/refactors). Every trigger COMMENT gets an
  #     ACK within ~a minute -- read it before waiting on anything. (A push-triggered auto-review
  #     has no comment to answer: when THAT bounces, nothing is posted at all and only the commit
  #     status records it -- BOT_CHECK_LIMIT_RE below.)
  #       "Action performed / Review triggered."        -> accepted and running: poll, do not re-request
  #       "Action not completed / Review rate limited." -> bounced, with a "Next review available
  #         in: N minutes" window. A bounced request is NEVER queued: when the window reopens,
  #         nothing runs until a fresh trigger is posted -- schedule the re-trigger at
  #         BOT_WAIT_UNTIL (window + 60 s), then read ITS ack too. The re-trigger after a bounce must be
  #         "@coderabbitai full review": the bounce still marked the commits as reviewed, so a
  #         plain "review" answers "Review finished." without reviewing anything. A bounce costs
  #         nothing (it consumes no review and moves no deadline -- capacity is set by earlier
  #         COMPLETED reviews) but buys nothing either, so probe the window with
  #         "@coderabbitai reviews remaining?" -- remaining allowance + next availability, no review
  #         spent -- instead of retrying blind.
  #     Quota-limited per plan (hourly buckets): instead of a review it may post "Review limit
  #     reached ... Next review available in: N minutes" -- the quota refills over time. Auto-reviews
  #     also silently pause after 5 reviewed commits by default (auto_pause_after_reviewed_commits)
  #     -- resume with "@coderabbitai resume", not more review requests.)
  BOT_REVIEW_LOGIN='coderabbitai[bot]'
  BOT_THREAD_PREFIX='coderabbit'
  BOT_FAIL_RE=''                                                        # no distinct failure-review phrase
  # The quota notice is normally EDITED INTO the summary comment, where it carries an HTML marker
  # ("<!-- This is an auto-generated comment: rate limited by coderabbit.ai -->") -- the most
  # reliable match, since the visible heading varies ("Review limit reached" for the PR-review
  # bucket, "Rate limit exceeded" for the commits/files bucket). "review rate limited" matches the
  # bounced-trigger ack, which carries the same window. bot_status dates and honors all of them.
  BOT_LIMIT_RE='rate limited by coderabbit\.ai|review limit reached|rate limit exceeded|review rate limited'
  # A clean CodeRabbit review submits NO review object -- the only evidence is a comment: the
  # walkthrough saying "No actionable comments were generated in the recent review", or -- after
  # a redundant re-request -- the "Action performed / Review finished." ack, which means the
  # incremental system already covered HEAD and no new review will ever come. Terminal "done",
  # NOT a failure or rate limit. ("Actionable comments posted: 0" is the review-body variant of
  # the same signal, kept as a hedge; asterisk-tolerant since the count is bolded.)
  BOT_CLEAN_RE='no actionable comments were generated|actionable comments posted:[ *]*0|review finished'
  # The verdict on the reviewed sha, as bot_check reads it from the "CodeRabbit" check run (default)
  # or the legacy commit status: the ONLY signal a silently rate-limited round leaves -- no review, no
  # thread, and often no comment either. Neither surface's state is the verdict ("Review completed" vs
  # "Review rate limited"); see The Status Check Nobody Reads. Matched loosely: the wording is short and
  # CodeRabbit adds variants over time.
  BOT_CHECK_LIMIT_RE='rate limit'                                       # this sha was NOT reviewed
  BOT_CHECK_OK_RE='review completed'                                    # this sha WAS reviewed
  BOT_CHECK_RUNNING_RE='review in progress'                             # a review is running RIGHT NOW on this
                                                                        # sha (check run not completed, or status
                                                                        # pending) -- bot_requested reads it, so no
                                                                        # tick triggers over it
  # "Review skipped" is a CONFIG decision, not a quota problem. Only the legacy status names the reason
  # ("Review skipped: <reason>"); observed reasons are
  # "draft pull request" (auto_review.drafts), "reviews are disabled for this base branch"
  # (auto_review.base_branches) and "incremental reviews are disabled" (auto_incremental_review:
  # false -- on a push after the PR's first review). No review is coming until the config or the
  # PR changes, so the loop stops rather than triggering into it.
  BOT_CHECK_SKIP_RE='review skipped'
  # CodeRabbit answers a reply in its own review thread (a chat, separate allowance, NOT a review):
  # for a "fixed in {sha}" reply it re-checks the fix against HEAD and resolves the thread itself
  # when it agrees. bot_status reads that as exit 7 and waits for the answer instead of
  # re-requesting (Fixes Confirmed in the Thread). Requires BOT_CHECK_OK_RE/BOT_CHECK_RUNNING_RE.
  BOT_CHAT_CONFIRM=1
  # $2 = "full" forces "@coderabbitai full review". Required after a rate-limit bounce: the refused
  # round still stamped those commits as reviewed, so an incremental "review" answers
  # "Review finished." and no round ever runs (The Status Check Nobody Reads). bot_tick passes it
  # whenever HEAD's status says the sha was rate-limited; ordinary retries stay incremental.
  bot_rerequest() { gh pr comment "$1" --body "@coderabbitai ${2:+full }review"; }
else
  case "${1:-}" in
    -h|--help|help) awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]:-$0}"; _br_rc=0 ;;
    *) awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]:-$0}" >&2; _br_rc=64 ;;
  esac
  if [ -n "$_br_sourced" ]; then unset _br_sourced; return "$_br_rc"; fi
  exit "$_br_rc"
fi

# bot_check <PR>   (read-only)
# Exit: 0 with the verdict, or nothing when HEAD has no check yet | 2 a lookup failed (nothing printed)
# An unfinished check run reads "Review in progress"; a run without a summary falls back to its title.
bot_check() {
  bc_runs="$(gh api repos/{owner}/{repo}/commits/"$(gh pr view "$1" --json headRefOid --jq .headRefOid)"/check-runs --paginate --jq "[.check_runs[] | select((.app.slug // \"\" | ascii_downcase) | startswith(\"$BOT_THREAD_PREFIX\"))] | max_by(.completed_at // .started_at) | if . == null then empty elif .status != \"completed\" then \"\(.started_at | fromdateiso8601)|Review in progress\" else \"\((.completed_at // .started_at) | fromdateiso8601)|\(((.output.summary // \"\") | split(\"\\n\")[0] | sub(\"^Result:[^-]*- *\"; \"\")) as \$v | if \$v == \"\" then (.output.title // \"\") else \$v end)\" end" 2>/dev/null)" || return 2
  bc_stat="$(gh api repos/{owner}/{repo}/commits/"$(gh pr view "$1" --json headRefOid --jq .headRefOid)"/status --paginate --jq "[.statuses[] | select((.context | ascii_downcase) | startswith(\"$BOT_THREAD_PREFIX\"))] | max_by(.updated_at) | if . == null then empty else \"\(.updated_at | fromdateiso8601)|\(.description // \"\")\" end" 2>/dev/null)" || return 2
  printf '%s\n%s\n' "$bc_runs" "$bc_stat" | grep . | sort -n | tail -1
}

# bot_status <PR_NUMBER>   (read-only)
# Exit: 0 clean (no unresolved threads; HEAD covered by a review object or, where BOT_CLEAN_RE /
#       BOT_CHECK_OK_RE are set, by a clean-review notice or a "reviewed" verdict from bot_check)
#       | 2 not clean | 3 pending
#       4 failed, no retry pending | 5 not applicable (the status says this PR is being SKIPPED:
#       draft, disabled base branch -- no review is coming until the config or PR state changes)
#       | 6 rate-limited (CodeRabbit: HEAD's check (bot_check) says the round was refused, or the
#       newest notice's own timestamp + its parsed window has not elapsed; Copilot: hard limit
#       found in the review run's CI log -- never retry). Every CodeRabbit 6 sets BOT_WAIT_UNTIL, and any
#       rate-limited HEAD sets BOT_HEAD_LIMITED=full (bot_tick's recovery trigger) and the bounce state
#       (BOT_BOUNCES, BOT_BOUNCE_AT); a review completed or running on HEAD clears that state.
#       | 7 fixes confirmed in the thread (BOT_CHAT_CONFIRM: every thread of the newest review that
#       opened bot threads resolved BY THE BOT, with a chat answer or without one; HEAD not reviewed,
#       and no review is running. Commits newer than the thread's last comment are named, not
#       re-reviewed -- the local CLI lane covers them). A 3 with BOT_AWAIT_CHAT=1 means the only open threads
#       end in your own reply from the last 10 min, or any age while a review on HEAD runs or finished
#       under 10 min ago -- the bot's answer is due; poll, never re-request.
# Uses gh's {owner}/{repo} placeholders + inline $(...) so each command matches the allowlist
# patterns on its own -- no owner=/repo=/head= assignments (a VAR= prefix breaks matching).
bot_status() {
  pr="$1"
  BOT_HEAD_LIMITED=""                        # set to "full" below when HEAD's status says the sha was
                                             # refused: bot_tick passes it to bot_rerequest so the
                                             # recovery trigger forces a from-scratch review.
  BOT_AWAIT_CHAT=""                          # set to 1 below while the bot's thread answers are due:
                                             # bot_tick then polls without re-requesting.
  BOT_WAIT_UNTIL=""

  # 1) Unresolved bot threads, PR-wide: outstanding comments always win. Handle them before
  #    any re-request -- a new review on top of them just duplicates the points. `last` (the
  #    newest comment), `resolvedBy` and the root's review id feed the thread-confirmation checks.
  threads="$(gh api graphql -f query="{ repository(owner: \"$(gh repo view --json owner --jq .owner.login)\", name: \"$(gh repo view --json name --jq .name)\") { pullRequest(number: $pr) { reviewThreads(first: 100) { totalCount nodes { isResolved resolvedBy { login } path line comments(first: 1) { nodes { author { login } body createdAt pullRequestReview { fullDatabaseId } } } last: comments(last: 1) { nodes { author { login } createdAt } } } } } } }" --jq '.data.repository.pullRequest.reviewThreads')"
  unresolved="$(printf '%s' "$threads" | jq --arg p "$BOT_THREAD_PREFIX" '[.nodes[] | select(.isResolved==false and ((.comments.nodes[0].author.login // "") | ascii_downcase | startswith($p)))]')"
  n="$(printf '%s' "$unresolved" | jq 'length')"
  if [ "${n:-0}" -gt 0 ] && [ -n "$BOT_CHAT_CONFIRM" ]; then
    # Every open bot thread ends in YOUR reply (the authenticated gh user -- a teammate's comment
    # is not an answer the bot owes you), and either the replies are under 10 min old, or a review
    # on HEAD is running or finished under 10 min ago: the bot's answer is due. A chat answer lands
    # within ~a minute, but while the fix push's own review runs (often 10+ min) the answers wait
    # for it and follow within ~a minute of its end. Waiting, not "not clean" -- and never a reason
    # to re-request. Past both windows with no answer, it falls through to 2: resolve or chase
    # those threads yourself.
    due="$(printf '%s' "$unresolved" | jq -r --arg me "$(gh api user --jq .login)" --argjson now "$(date +%s)" 'if all(.[]; ((.last.nodes[0].author.login // "") | ascii_downcase) == ($me | ascii_downcase)) then (if all(.[]; $now - (.last.nodes[0].createdAt | fromdateiso8601) < 600) then "fresh" else "stale" end) else "no" end')"
    if [ "$due" = "stale" ]; then
      chk="$(bot_check "$pr")"; chk_at="${chk%%|*}"
      if printf '%s' "${chk#*|}" | grep -iqE "$BOT_CHECK_RUNNING_RE" || [ $(( $(date +%s) - ${chk_at:-0} )) -lt 600 ]; then due=review; fi
    fi
    if [ "$due" = "fresh" ] || [ "$due" = "review" ]; then
      BOT_AWAIT_CHAT=1; echo "$n $BOT_THREAD_PREFIX thread(s) await the bot's answer to your reply$([ "$due" = review ] && echo ' (a review on HEAD is running or just finished; the answers follow it)') -- polling, no re-request"; return 3
    fi
  fi
  if [ "${n:-0}" -gt 0 ]; then
    echo "Unresolved $BOT_THREAD_PREFIX threads ($n):"
    printf '%s' "$unresolved" | jq -r '.[] | "  \(.path):\(.line)  \(.comments.nodes[0].body | gsub("\n";" ") | .[0:90])"'
    return 2
  fi
  # Zero unresolved is trustworthy only if we saw every thread: reviewThreads(first: 100) does
  # not paginate, and threads 101+ could hide outstanding comments (which must block a re-request).
  [ "$(printf '%s' "$threads" | jq '.totalCount')" -gt 100 ] && { echo "Inconclusive: >100 threads exceed the 100 fetched"; return 2; }

  # 2) No outstanding comments -- trust "clean" only from a review of the current HEAD.
  #    --paginate applies -q/--jq PER PAGE, so use --slurp (an array of pages) | jq and
  #    flatten with .[][] to pick the overall latest. Empty-body review objects are reply
  #    containers, not reviews: every inline reply (the bot's or yours) submits one at the
  #    current HEAD, so without the body-length filter a reply shell reads as "reviewed HEAD".
  review="$(gh api repos/{owner}/{repo}/pulls/$pr/reviews --paginate --slurp | jq -c --arg login "$BOT_REVIEW_LOGIN" --arg head "$(gh pr view "$pr" --json headRefOid --jq .headRefOid)" '[.[][] | select(.user.login==$login and .commit_id==$head and ((.body|length) > 0))] | last')"
  if [ -n "$review" ] && [ "$review" != "null" ]; then
    if [ -n "$BOT_FAIL_RE" ] && printf '%s' "$review" | jq -r '.body' | grep -iqE "$BOT_FAIL_RE"; then
      # The failure notice is generic -- consult the review run's CI log before treating it as
      # transient: a hard rate limit outlives every re-request (each still burning a billable
      # round + Actions minutes for a guaranteed failure).
      if type bot_fail_diag >/dev/null 2>&1; then
        lim="$(bot_fail_diag "$pr")" && [ -n "$lim" ] && { echo "$BOT_THREAD_PREFIX review FAILED: hard rate limit, not transient -- $lim -- never re-request before the reset; report it to the user"; return 6; }
      fi
      # A later re-request supersedes the failed review: while it is pending this is "waiting",
      # not "failed" -- and once the retry lands it becomes `last` and is judged instead.
      bot_requested "$pr" && { echo "$BOT_THREAD_PREFIX review FAILED on current HEAD -- retry already requested, waiting"; return 3; }
      echo "$BOT_THREAD_PREFIX review FAILED on current HEAD -- cool down ~5 min, then re-request"; return 4
    fi
    BOT_BOUNCES=""; BOT_BOUNCE_AT=""
    echo "No unresolved $BOT_THREAD_PREFIX threads -- clean."; return 0
  fi

  # 3) No review at HEAD. If the bot signals failures via a PR comment (BOT_FAIL_RE set), tell
  #    "failed" apart from "still pending". (A force-push that rewrites committer dates can delay
  #    this a tick.)
  if [ -n "$BOT_FAIL_RE" ]; then
    failed="$(gh api repos/{owner}/{repo}/issues/$pr/comments --paginate --slurp | jq --arg since "$(gh pr view "$pr" --json commits --jq '.commits[-1].committedDate')" --arg p "$BOT_THREAD_PREFIX" --arg fail "$BOT_FAIL_RE" '[.[][] | select((.user.login|ascii_downcase|startswith($p)) and (.created_at > $since) and (.body|test($fail;"i")))] | length')"
    if [ "${failed:-0}" -gt 0 ]; then
      if type bot_fail_diag >/dev/null 2>&1; then
        lim="$(bot_fail_diag "$pr")" && [ -n "$lim" ] && { echo "$BOT_THREAD_PREFIX review FAILED: hard rate limit, not transient -- $lim -- never re-request before the reset; report it to the user"; return 6; }
      fi
      bot_requested "$pr" && { echo "$BOT_THREAD_PREFIX review FAILED (error notice) -- retry already requested, waiting"; return 3; }
      echo "$BOT_THREAD_PREFIX review FAILED (error notice in PR comments) -- cool down ~5 min, then re-request"; return 4
    fi
  fi

  # 4) Quota notice (BOT_LIMIT_RE set): instead of a review the bot answers with a limit notice.
  #    CodeRabbit normally EDITS it into the summary comment (HTML marker "rate limited by
  #    coderabbit.ai"); a bounced trigger posts it as an ack. Two window shapes exist, so the
  #    parse sums EVERY <number><h|m|s> pair in the phrase instead of grabbing one number:
  #      "**Next review available in:** **21 minutes**"    (PR-review bucket; bolded, and the
  #                                                         value can wrap onto the next line)
  #      "Please wait **13 minutes and 58 seconds** ..."   (commits/files-per-hour bucket)
  #    A minutes-only regex reads "1 hour and 5 minutes" as 5 minutes and re-triggers into a
  #    still-closed window; unparsable -> 30 min. Deadline = the notice's own timestamp
  #    (updated_at -- the edit that wrote it; created_at never moves on an edited comment) +
  #    window + 60s slack, and the newest match is picked by timestamp (max_by), not list
  #    position: the REST list is ID-ordered, which edits decouple from recency.
  #    NOT filtered by the last commit date -- the window is wall-clock, so a notice that
  #    predates your newest push still binds, and an expired one is harmless (the deadline
  #    decides). Nor is the notice matched against HEAD: the quota is per developer and
  #    wall-clock, so a window opened before your newest push is still closed after it, and
  #    dropping the notice there would report "pending" and trigger into a live limit. The one
  #    cost of trusting it is a block the summary comment keeps through a later unrelated edit:
  #    updated_at moves, so its deadline inflates and the loop waits once too long -- bounded,
  #    since the next completed review rewrites that slot, and far cheaper than triggering blind.
  lim_at=0; lim_until=""
  if [ -n "$BOT_LIMIT_RE" ]; then
    lim="$(gh api repos/{owner}/{repo}/issues/$pr/comments --paginate --slurp | jq -r --arg p "$BOT_THREAD_PREFIX" --arg lim "$BOT_LIMIT_RE" '[.[][] | select((.user.login|ascii_downcase|startswith($p)) and (.body|test($lim;"i"))) | {t:((.updated_at // .created_at)|fromdateiso8601), w:((.body|ascii_downcase|(capture("(?:please wait|available in)[^0-9]{0,12}(?<d>[0-9][0-9a-z ,*]{0,40})";"i")? // {d:""})).d | [scan("([0-9]+)[ *]*([hms])")] | map((.[0]|tonumber) * (if .[1]=="h" then 3600 elif .[1]=="m" then 60 else 1 end)) | add // 1800)}] | max_by(.t) | if . == null then empty else "\(.t + .w + 60) \(.t)" end')"
    [ -n "$lim" ] && { lim_until="${lim%% *}"; lim_at="${lim##* }"; }
  fi

  # 5) Clean-review notice (BOT_CLEAN_RE set): no review object is coming -- a clean CodeRabbit
  #    review never creates one, so a comment is the only evidence, in two grades:
  #      names HEAD -- the summary comment's clean text WITH the current head sha in its commit
  #                    range: that review ran and covered HEAD. Terminal, and it outranks any
  #                    quota notice (a later bounced re-request cannot un-review HEAD).
  #      dated only -- the "Review finished." ack, which carries no sha: trusted when it
  #                    postdates both the last commit and the newest quota notice. Ordering
  #                    matters -- an ack from before a blocked round would otherwise mask the
  #                    round that never ran.
  #    Without this check a clean round looks pending forever and the tick re-requests a review
  #    that already happened.
  clean_head=0; clean_at=0
  if [ -n "$BOT_CLEAN_RE" ]; then
    clean="$(gh api repos/{owner}/{repo}/issues/$pr/comments --paginate --slurp | jq -r --arg p "$BOT_THREAD_PREFIX" --arg clean "$BOT_CLEAN_RE" --arg head "$(gh pr view "$pr" --json headRefOid --jq .headRefOid)" --arg since "$(gh pr view "$pr" --json commits --jq '.commits[-1].committedDate')" '[.[][] | select((.user.login|ascii_downcase|startswith($p)) and (.body|test($clean;"i")))] | "\([.[] | select(((.body|ascii_downcase|(capture("between +[0-9a-f]{7,40} +and +(?<h>[0-9a-f]{7,40})")? // {h:""})).h) as $h | $h != "" and (($head|startswith($h)) or ($h|startswith($head))))] | length) \([.[] | select((.updated_at // .created_at) > $since) | ((.updated_at // .created_at)|fromdateiso8601)] | max // 0)"')"
    clean_head="${clean%% *}"; clean_at="${clean##* }"
  fi

  # 6) HEAD's check (BOT_CHECK_* set): the sha-pinned record of what happened to THIS HEAD -- and
  #    the only one a silent bounce leaves (The Status Check Nobody Reads). bot_check reads the
  #    check run or the legacy commit status, whichever is newer; only the verdict is read, never
  #    a state. "Review in progress" matches neither regex and falls through to the pending path,
  #    where bot_requested reports it as in flight -- so no tick triggers over a running review.
  chk_desc=""; chk_at=0
  if [ -n "$BOT_CHECK_LIMIT_RE$BOT_CHECK_OK_RE" ]; then
    chk="$(bot_check "$pr")"
    [ -n "$chk" ] && { chk_at="${chk%%|*}"; chk_desc="${chk#*|}"; }
  fi

  [ "${clean_head:-0}" -gt 0 ] && { BOT_BOUNCES=""; BOT_BOUNCE_AT=""; echo "No unresolved $BOT_THREAD_PREFIX threads -- clean (clean-review notice names HEAD; no review object expected)."; return 0; }

  # 7) Fixes confirmed in the thread (BOT_CHAT_CONFIRM set): HEAD was not reviewed, but every
  #    thread of the newest review that OPENED bot threads was resolved BY THE BOT: after a chat
  #    answer that re-checked the fix or accepted the reason, or silently on the fix push
  #    (observed 2026-12-15 with auto_incremental_review off: no answer, the push's own review
  #    skipped). The thread's last comment, answer or reply, dates what was confirmed. Beats a skipped
  #    or rate-limited status (no re-request: that review is exactly what this saves); loses to a
  #    review of HEAD that completed or is running, which is read below as usual. The round is
  #    taken from the threads, not from the newest review: a later review whose findings are all
  #    body-only (outside-diff, nitpicks) opens no thread, and keying on it found nothing and sent
  #    a closed round on to a re-request. Its body findings are the completeness check's job
  #    (The Loop, exit 7). Commits pushed AFTER the answers do not undo the confirmation either --
  #    without auto-review they would never get a PR round anyway -- so the verdict stays 7 and
  #    names them for the local CLI lane.
  if [ -n "$BOT_CHAT_CONFIRM" ] && ! printf '%s' "$chk_desc" | grep -iqE "$BOT_CHECK_OK_RE|$BOT_CHECK_RUNNING_RE"; then
    round_id="$(printf '%s' "$threads" | jq -r --arg p "$BOT_THREAD_PREFIX" '[.nodes[] | select((.comments.nodes[0].author.login // "") | ascii_downcase | startswith($p)) | .comments.nodes[0] | select(.pullRequestReview.fullDatabaseId != null) | {at: .createdAt, id: .pullRequestReview.fullDatabaseId}] | max_by(.at) | .id // empty')"
    if [ -n "$round_id" ]; then
      confirmed="$(printf '%s' "$threads" | jq -r --arg p "$BOT_THREAD_PREFIX" --arg rid "$round_id" --arg since "$(gh pr view "$pr" --json commits --jq '.commits[-1].committedDate')" '[.nodes[] | select((.comments.nodes[0].pullRequestReview.fullDatabaseId // "" | tostring) == $rid)] | if length > 0 and all(.[]; .isResolved and ((.resolvedBy.login // "") | ascii_downcase | startswith($p))) then (if all(.[]; .last.nodes[0].createdAt > $since) then "head" else "older" end) else "no" end')"
      case "$confirmed" in
        head)  echo "$BOT_THREAD_PREFIX resolved every thread of its last round itself, confirming the fixes; HEAD itself was not re-reviewed${chk_desc:+ ($chk_desc)} -- no re-request"; return 7 ;;
        older) echo "$BOT_THREAD_PREFIX resolved every thread of its last round itself, but commits landed after the threads' last comments${chk_desc:+ ($chk_desc)} -- cover them with the local CLI lane; no re-request"; return 7 ;;
      esac
    fi
  fi

  # HEAD's own status says the round was refused: HEAD is UNREVIEWED, never clean. The deadline
  # comes from the notice window when one is still readable -- but the notice is EDITED INTO the
  # summary comment and the next walkthrough edit can remove it again (observed: window text
  # present, gone ~100s later, while the sha's status kept saying "Review rate limited"), and a
  # bounced auto-review never posts one at all. So the fallback is the status's own timestamp
  # plus BOT_BACKOFF (10 min, doubling per consecutive bounce, capped at 2 h): the allowance is a
  # rolling window that trickles capacity back as hour-old reviews age out, so the first probe
  # belongs minutes later, and only a retry that bounces AGAIN justifies a longer wait. Every 6 exports BOT_WAIT_UNTIL (epoch) -- schedule from that, because by the time the
  # retry comes round the notice it was parsed from may no longer exist. Once the deadline has
  # passed the answer is not "wait longer": a bounced round is never queued, so return 3 and let
  # the tick post a fresh trigger.
  if [ -n "$chk_desc" ] && [ -n "$BOT_CHECK_LIMIT_RE" ] && printf '%s' "$chk_desc" | grep -iqE "$BOT_CHECK_LIMIT_RE"; then
    BOT_HEAD_LIMITED=full                    # this sha reads as reviewed but was not: only a full review revisits it
    # A bounce is its check's timestamp: re-reading the same bounce after its wait is not a new one,
    # and counting it as one doubled the backoff before the first fresh trigger was ever posted.
    if [ -n "${BOT_BOUNCE_AT:-}" ] && [ "$BOT_BOUNCE_AT" != "$chk_at" ]; then BOT_BOUNCES=$(( ${BOT_BOUNCES:-0} + 1 )); fi
    BOT_BOUNCE_AT="$chk_at"; BOT_BOUNCES="${BOT_BOUNCES:-0}"; now="$(date +%s)"
    back=$(( 600 * (1 << BOT_BOUNCES) )); [ "$back" -gt 7200 ] && back=7200
    until_ts="${lim_until%.*}"; [ -z "$until_ts" ] && until_ts=$(( chk_at + back ))
    # After a repeat bounce, never wait less than the backoff -- the last stated window proved
    # short. Anchored to the BOUNCE (chk_at), never to now: a deadline measured from now slides
    # forward on every poll, so the window never opens and the loop waits forever.
    [ "$BOT_BOUNCES" -gt 0 ] && [ "$until_ts" -lt "$(( chk_at + back ))" ] && until_ts=$(( chk_at + back ))
    if [ "$now" -lt "$until_ts" ]; then
      BOT_WAIT_UNTIL="$until_ts"
      echo "$BOT_THREAD_PREFIX rate-limited at HEAD (status: $chk_desc) -- next review available in ~$(( (until_ts - now) / 60 + 1 )) min (BOT_WAIT_UNTIL=$until_ts, earlier bounces=$BOT_BOUNCES)"
      return 6
    fi
    echo "$BOT_THREAD_PREFIX status says HEAD was NOT reviewed ($chk_desc); window elapsed -- a bounced round is never queued, post a fresh FULL-review trigger"
    return 3
  fi
  # Configured to skip this PR: no review is coming for any sha here until the config or the PR
  # changes, so this is "not applicable" (5), not something to wait for or trigger into.
  if [ -n "$chk_desc" ] && [ -n "$BOT_CHECK_SKIP_RE" ] && printf '%s' "$chk_desc" | grep -iqE "$BOT_CHECK_SKIP_RE"; then
    echo "$BOT_THREAD_PREFIX is skipping this PR ($chk_desc) -- change the config or the PR state (e.g. mark ready), or trigger manually; no review is queued"
    return 5
  fi
  # "Reviewed" on HEAD's own status outranks the generic quota timer, exactly as a clean notice
  # naming HEAD does: a notice whose window is still open cannot un-review a sha the bot has
  # already stamped as reviewed. Checked in this order, an hour-long window opened before the
  # review would otherwise report rate-limited for an hour on an already-clean HEAD.
  if [ -n "$chk_desc" ] && [ -n "$BOT_CHECK_OK_RE" ] && printf '%s' "$chk_desc" | grep -iqE "$BOT_CHECK_OK_RE"; then
    BOT_BOUNCES=""; BOT_BOUNCE_AT=""
    echo "No unresolved $BOT_THREAD_PREFIX threads -- clean (HEAD's check reports it reviewed: $chk_desc)."; return 0
  fi
  # A review running on HEAD outranks the dated ack and any quota window below: the summary
  # comment it rewrites can still carry the previous round's clean text, dated after the push.
  if [ -n "$chk_desc" ] && [ -n "$BOT_CHECK_RUNNING_RE" ] && printf '%s' "$chk_desc" | grep -iqE "$BOT_CHECK_RUNNING_RE"; then
    BOT_BOUNCES=""; BOT_BOUNCE_AT=""
    echo "$BOT_THREAD_PREFIX review of HEAD is running ($chk_desc) -- waiting, no re-request needed"; return 3
  fi
  # Same precedence for the dated ack: it is only trusted when it POSTDATES the newest notice
  # (clean_at > lim_at), so an ack that arrived after the window opened means the round ran
  # anyway -- checking it after the timer would report rate-limited on an already-clean HEAD
  # until an obsolete notice expired.
  [ "${clean_at:-0}" -gt "${lim_at:-0}" ] && { BOT_BOUNCES=""; BOT_BOUNCE_AT=""; echo "No unresolved $BOT_THREAD_PREFIX threads -- clean (trigger ack covers HEAD; no review object expected)."; return 0; }
  now="$(date +%s)"
  if [ -n "$lim_until" ] && [ "$now" -lt "${lim_until%.*}" ]; then
    BOT_WAIT_UNTIL="${lim_until%.*}"
    echo "$BOT_THREAD_PREFIX rate-limited -- next review available in ~$(( (${lim_until%.*} - now) / 60 + 1 )) min (BOT_WAIT_UNTIL=$BOT_WAIT_UNTIL)"
    return 6
  fi
  if bot_requested "$pr"; then
    echo "$BOT_THREAD_PREFIX review already in flight (requested, or HEAD's check says it is running) -- waiting, no re-request needed"
  else
    echo "No $BOT_THREAD_PREFIX review yet for current HEAD (not requested)"
  fi
  return 3
}

# bot_requested <PR_NUMBER>   (read-only)
# Exit: 0 a review for this bot is in flight | 1 none is | 2 the lookup failed, so it is unknown.
#       bot_tick requests a review only on 1, and bot_wait keeps waiting on 2.
bot_requested() {
  rq="$(gh api repos/{owner}/{repo}/pulls/$1/requested_reviewers --jq "[.users[].login | ascii_downcase] | any(startswith(\"$BOT_THREAD_PREFIX\"))")"; rq_rc=$?
  [ "$rq" = "true" ] && return 0
  if [ -n "$BOT_CHECK_RUNNING_RE" ]; then
    rq_chk="$(bot_check "$1")" || rq_rc=2
    printf '%s' "$rq_chk" | cut -d'|' -f2- | grep -iqE "$BOT_CHECK_RUNNING_RE" && return 0
  fi
  # Either signal says "in flight" whatever became of the other; "none" needs every lookup to answer.
  [ "$rq_rc" -eq 0 ] && return 1
  return 2
}

# bot_tick <PR_NUMBER>   (WRITES: the one re-request)
# Exit: 0 clean | 2 not clean | 3 pending/timed out | 5 unavailable (non-GitHub or re-request failed)
#       4 failed: with BOT_RETRIED=1 it cooled down ~5 min and a retry is in flight (re-run to poll);
#       without it the review failed while polling and nothing was requested | 6 rate-limited
#       | 7 fixes confirmed in the thread (HEAD not re-reviewed; nothing requested)
bot_tick() {
  pr="$1"; BOT_RETRIED=""
  case "$(git remote get-url origin 2>/dev/null)" in
    *github.com*) : ;;
    *) echo "GitHub-only: origin is not github.com"; return 5 ;;
  esac
  bot_status "$pr"; rc=$?
  if [ "$rc" -eq 4 ]; then
    # Transient bot failure: cool down 5 min so the fault clears, then one re-request. The next
    # bot_tick polls it -- returning 4 here lets the caller count failures and cap the retries.
    sleep 300
    # A request may have appeared during the cooldown (a human, draft->ready) -- never double-request.
    # Only a definite "none" (1) re-requests: on 2 the lookup failed and a retry may be running.
    bot_requested "$pr"; tk_rq=$?
    if [ "$tk_rq" -eq 2 ]; then
      echo "Could not tell whether a retry is already in flight -- nothing requested; re-run tick"; return 3
    fi
    if [ "$tk_rq" -eq 1 ] && ! bot_rerequest "$pr" >/dev/null 2>&1; then
      echo "Re-request after failed review did not go through"; return 5
    fi
    BOT_RETRIED=1; echo "Retry requested after failed review -- re-run tick to poll it"; return 4
  fi
  [ "$rc" -ne 3 ] && return "$rc"            # already have an outcome (0 / 2 / 6 / 7)

  # Re-request only when no request is pending -- auto-review (non-draft PR creation,
  # draft->ready) or an earlier tick may already have one in flight -- and no thread answer is
  # due (BOT_AWAIT_CHAT: the answer may confirm the fixes, making the review unnecessary).
  # BOT_HEAD_LIMITED (set by bot_status) makes this a "full review" after a bounce -- an
  # incremental one would answer "Review finished." on commits the refused round already stamped.
  # Only a definite "none" (1) re-requests: on 2 the lookup failed, a round may be running, and
  # the poll below reads on without a trigger.
  if [ -z "$BOT_AWAIT_CHAT" ]; then
    bot_requested "$pr"; tk_rq=$?
    if [ "$tk_rq" -eq 1 ] && ! bot_rerequest "$pr" "$BOT_HEAD_LIMITED" >/dev/null 2>&1; then
      echo "Re-request failed -- bot not enabled here, or wrong command (see Per-Bot Setup)"; return 5
    fi
  fi
  deadline=$(( $(date +%s) + 300 ))          # 5 min; one invocation stays well under the 10-min Bash cap
  while [ "$(date +%s)" -lt "$deadline" ]; do
    sleep 30; bot_status "$pr"; rc=$?
    [ "$rc" -ne 3 ] && return "$rc"
  done
  echo "No review within this tick -- re-run tick (safe: it re-checks before re-requesting)"; return 3
}

# bot_wait <PR_NUMBER> [MINUTES]   (read-only). Run in the BACKGROUND: its exit re-invokes the session.
# Exit: bot_status's code once the round has an outcome (0 / 2 / 4 / 5 / 6 / 7; 0, 5 and 7 only
#       after the 3-minute hold) | 3 when nothing is in flight to wait for (the round needs a
#       trigger) or MINUTES (default 30) ran out.
bot_wait() {
  pr="$1"; mins="${2:-30}"; log="$(mktemp)"
  start="$(date +%s)"; grace=$(( start + 180 )); deadline=$(( start + mins * 60 )); idle=0
  while :; do
    # "In flight" is read BEFORE the verdict: a round that ends between the two reads is then
    # judged by a verdict taken after it, never by an earlier round's. Two "none" reads in a row
    # count as idle; a round in flight or a lookup that failed (2) starts the count again.
    bot_requested "$pr"; case $? in 1) idle=$(( idle + 1 )) ;; *) idle=0 ;; esac
    bot_status "$pr" > "$log" 2>&1; rc=$?      # a redirect, not $(...): BOT_AWAIT_CHAT must survive
    # One clock read per pass: with two, a verdict held back just before the grace ended could be
    # reported a moment later as "nothing in flight".
    now="$(date +%s)"
    # Clean, skipped and confirmed-in-the-threads can be an EARLIER round's verdict on this HEAD.
    # They end the wait only when the PR is idle, and not in the first 3 minutes, when a round
    # just requested may not show yet.
    case "$rc" in 0|5|7) if [ "$idle" -lt 2 ] || [ "$now" -lt "$grace" ]; then rc=3; fi ;; esac
    [ "$rc" -ne 3 ] && break
    # A fresh PR's check takes a moment to appear, so "not requested" only counts after 3 minutes.
    if [ -z "$BOT_AWAIT_CHAT" ] && [ "$idle" -ge 2 ] && [ "$now" -ge "$grace" ]; then
      echo "Nothing in flight to wait for -- the round needs a trigger (The Loop's approval gate)" >> "$log"; break
    fi
    if [ "$now" -ge "$deadline" ]; then
      echo "Still in flight after $mins min -- report it; waiting longer is the user's call" >> "$log"; break
    fi
    sleep 60
  done
  cat "$log"; rm -f "$log"; return "$rc"
}

# bot_bucket [LIMIT]   (read-only) -- what the shared per-developer bucket did recently, across
# every PR you have open, newest first. The FIRST line is the bucket's real state: a "Review
# completed" newer than your own bounce means retry NOW, regardless of any window a notice quoted;
# a newer "Review rate limited" above it means the bucket emptied again since.
bot_bucket() {
  gh search prs --author=@me --state=open --sort updated --order desc --limit "${1:-50}" --json repository,number --jq '.[] | "\(.repository.nameWithOwner) \(.number)"' | while read -r r n; do
    gh api repos/$r/commits/"$(gh pr view "$n" --repo "$r" --json headRefOid --jq .headRefOid)"/status --paginate --jq "[.statuses[] | select(.context|ascii_downcase|startswith(\"$BOT_THREAD_PREFIX\"))] | max_by(.updated_at) | if . == null then empty else \"\(.updated_at) $r#$n \(.description // \"\")\" end" 2>/dev/null
    gh api repos/$r/commits/"$(gh pr view "$n" --repo "$r" --json headRefOid --jq .headRefOid)"/check-runs --paginate --jq "[.check_runs[] | select((.app.slug // \"\" | ascii_downcase) | startswith(\"$BOT_THREAD_PREFIX\"))] | max_by(.completed_at // .started_at) | if . == null then empty elif .status != \"completed\" then \"\(.started_at) $r#$n Review in progress\" else \"\(.completed_at // .started_at) $r#$n \(((.output.summary // \"\") | split(\"\\n\")[0] | sub(\"^Result:[^-]*- *\"; \"\")) as \$v | if \$v == \"\" then (.output.title // \"\") else \$v end)\" end" 2>/dev/null
  done | sort -r
}

# bot_sleep_until <EPOCH>   -- run it in the BACKGROUND, then re-run tick when it exits.
# Sleeps in 60s steps so a foreground misuse fails fast instead of blocking a whole tool call.
bot_sleep_until() { while [ "$(date +%s)" -lt "$1" ]; do sleep 60; done; echo "window open ($(date +%H:%M)) -- post a fresh trigger"; }

if [ -n "$_br_sourced" ]; then unset _br_sourced; return 0; fi

# gh >= 2.105 follows PR reads with a multi-line "gh event listen" hint on stderr whenever it
# detects an agent, and no setting turns it off; every status read repeated it. Run, not sourced:
# drop that block and keep gh's stdout, its exit code and every other stderr line.
gh() {
  { command gh "$@" 2>&1 1>&3 3>&- | awk '/^hint: .*(wait for this|instead of polling)/ { skip = 1; next } skip && /^(    gh event listen|  - )/ { next } { skip = 0; print }' >&2; } 3>&1
  return "${PIPESTATUS[0]}"
}

_br_cmd="${2:-}"
shift; [ $# -gt 0 ] && shift
_br_fail() { echo "bot-review.sh: $1 (bot-review.sh --help)" >&2; exit 64; }
# A whole number without a leading zero: bash arithmetic rejects 08 as octal.
_br_num() { case "$1" in ''|*[!0-9]*|0?*) return 1 ;; esac; }
# --bounces N and --bounce-at EPOCH may sit anywhere after the command; the rest keep their order.
_br_n=$#
while [ "$_br_n" -gt 0 ]; do
  _br_a=$1; shift; _br_n=$((_br_n - 1))
  case "$_br_a" in
    --bounces|--bounce-at)
      # With nothing left unread, $1 is an argument already moved to the end.
      [ "$_br_n" -gt 0 ] && _br_num "$1" || _br_fail "$_br_a needs a whole number"
      if [ "$_br_a" = --bounces ]; then BOT_BOUNCES=$1; else BOT_BOUNCE_AT=$1; fi
      shift; _br_n=$((_br_n - 1)) ;;
    *) set -- "$@" "$_br_a" ;;
  esac
done
_br_num "${BOT_BOUNCES:-0}" || _br_fail "--bounces needs a whole number"
[ -z "${BOT_BOUNCE_AT:-}" ] || _br_num "$BOT_BOUNCE_AT" || _br_fail "--bounce-at needs a whole number"
case "$_br_cmd" in
  status|tick|check|requested|fail-diag|wait|rerequest)
    _br_num "${1:-}" || _br_fail "$_br_cmd needs a PR number" ;;
  sleep-until)
    _br_num "${1:-}" || _br_fail "sleep-until needs an epoch in seconds" ;;
  bucket) ;;
  -h|--help|help) awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"; exit 0 ;;
  '') _br_fail "no command given" ;;
  *) _br_fail "unknown command: $_br_cmd" ;;
esac
case "$_br_cmd" in
  wait) [ -z "${2:-}" ] || _br_num "$2" || _br_fail "wait takes MINUTES as a whole number" ;;
  bucket) [ -z "${1:-}" ] || _br_num "$1" || _br_fail "bucket takes LIMIT as a whole number" ;;
  rerequest) case "${2:-}" in ''|full) ;; *) _br_fail "rerequest takes only \"full\" after the PR" ;; esac ;;
  fail-diag) type bot_fail_diag >/dev/null 2>&1 || _br_fail "fail-diag is Copilot-only" ;;
esac

unset BOT_WAIT_UNTIL BOT_HEAD_LIMITED BOT_AWAIT_CHAT BOT_RETRIED
case "$_br_cmd" in
  status) bot_status "$@" ;;
  tick) bot_tick "$@" ;;
  wait) bot_wait "$@" ;;
  check) bot_check "$@" ;;
  requested) bot_requested "$@" ;;
  bucket) bot_bucket "$@" ;;
  sleep-until) bot_sleep_until "$@" ;;
  rerequest) bot_rerequest "$@" ;;
  fail-diag) bot_fail_diag "$@" ;;
esac
_br_rc=$?

# A separate process loses the variables a read sets, so they are printed for the caller.
case "$_br_cmd" in
  status|tick|wait)
    [ -n "${BOT_WAIT_UNTIL:-}" ] && echo "BOT_WAIT_UNTIL=$BOT_WAIT_UNTIL"
    [ -n "${BOT_HEAD_LIMITED:-}" ] && echo "BOT_HEAD_LIMITED=$BOT_HEAD_LIMITED"
    [ -n "${BOT_AWAIT_CHAT:-}" ] && echo "BOT_AWAIT_CHAT=$BOT_AWAIT_CHAT"
    [ -n "${BOT_RETRIED:-}" ] && echo "BOT_RETRIED=$BOT_RETRIED"
    [ -n "${BOT_BOUNCE_AT:-}" ] && echo "BOT_BOUNCES=${BOT_BOUNCES:-0}" && echo "BOT_BOUNCE_AT=$BOT_BOUNCE_AT"
    ;;
esac
exit "$_br_rc"
