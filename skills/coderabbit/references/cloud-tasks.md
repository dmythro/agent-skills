# Cloud Coding Agent Tasks

Driving CodeRabbit's cloud Coding Agent from the CLI (`coderabbit code`) in agent mode: the commands, the record stream, what to do with each outcome, and which reruns are safe. Distilled from the [cloud task docs](https://docs.coderabbit.ai/cli/cloud-tasks) (checked 2026-12-15) and v0.9.9 `--help`; only the read-only `code ls` was exercised here (v0.9.2) -- the billed and pushing commands were not, so their handling comes from those docs and `--help`. Where the guide is silent (`goal`, `archive`, `permissions`, `settings`, `fix`, `resume --interactive`, `autofix recover`), the notes come from `--help` and the [CLI command reference](https://docs.coderabbit.ai/cli/reference), generated from v0.9.9 `--help`.

**Beta, v0.9.0** (`code handoff` and `code skills import` since v0.8.1; v0.9.1 renames Autopilot to Autofix and adds `goal` and `archive`; v0.9.2 adds `autofix recover`; v0.9.3 adds `permissions`; v0.9.6 `pin` and `ls --search`/`--pr-number`; v0.9.7 `diff` and `files`, and removes `code skills list`/`run`; v0.9.4--v0.9.9, untagged in the changelog, add the rest of the table). `coderabbit code` starts and follows **tasks** that CodeRabbit's Coding Agent runs in the cloud; each instruction runs as a **turn**. Tasks spend Agent credits ($1 each, replacing per-minute pricing by 2026-11-28; [estimates](https://docs.coderabbit.ai/code/access-and-billing#estimate-your-usage)), billed like web-app tasks. It is billed cloud work, not a review.

## Commands

| Command | Effect |
|---------|--------|
| `code ls`, `code show <task>`, `code autofix status <task>`, `code diff <task>`, `code files <task> [dir]` | Read only -- rerun freely. `ls` lists one page of your tasks (`--all`, `--status`, `--repo .`, `--search`, `--pr-number`, `--pinned`, `--include-archived`; `--cursor` pages). `diff` prints the stored patch (`--files` for paths; `\| git apply` brings it into the checkout), `files` lists the workspace or `--read <path>`s one file |
| `code plan <task>` | Shows the latest finalized plan; `--approve` records a reviewer approval (not on a task you started; it does not start implementation); **`--implement` starts a billed implementation turn** |
| `code fix <task> ci\|comments\|conflicts` | **Billed turn** repairing the task's existing PR; does not wait for it |
| `code queue <task>`, `side-chats`, `schedules`, `outputs`, `settings`, `notifications` | Read by default. Each also writes: `queue --resume --expected-pause-id` restarts paused billed work, `side-chats --close`, `schedules --delete --expected-revision --yes`, `outputs --save` (a local file, never overwritten), `settings --title`/`--mode`/`--review`, `notifications --all-events on\|off` (Slack, every task in the organization) |
| `code pin`, `unpin`, `unarchive <task>` | Personal pinned list; restore an archived task (no turn, schedules stay paused) |
| `code new "<prompt>"` | **Starts a billed task** from the branch on `origin` (Before Scripting). `--plan` asks for a plan before any code. v0.9.1: `--goal` starts in Goal mode with the prompt as the goal (`--goal-objective` sets it separately), `--private` hides the task from the rest of the organization, and `--access` sets repository access (Before Scripting) |
| `code goal <task>` (v0.9.1) | Reads or edits the goal; **editing a completed goal restarts it** (Outcomes by Command) |
| `code permissions <task>` (v0.9.3) | Reads or changes the task's repository access (Outcomes by Command) |
| `code resume <task>` | Follows a task; `-m` (with `--attach <path>` for files), `--steer` or `--answer` send into it and start or extend billed work; `--input-id` follows an earlier input by its receipt ID (Outcomes by Command) |
| `code ask <task> "<question>"` | **Billed** side question; never changes the task |
| `code cancel <task>` | Stops the running turn; **queued messages do not run** (Outcomes by Command) |
| `code archive <task>` (v0.9.1) | Hides the task and makes it read-only, canceling and deleting nothing (Outcomes by Command) |
| `code push <task>` | **Commits and pushes** the task's changes to its working branch; `--stacked` opens a pull request instead |
| `code autofix on <task>` (or `--pr <n>`) | Autofix (formerly Autopilot; `code autopilot` on v0.9.0, an alias since) publishes the changes when the agent finishes, then **pushes fixes on its own** for CodeRabbit findings, failing required CI and merge conflicts, each repair a billed turn (with `--pr`, `on` and `resume` can create a task for the PR); `off` stops it, `resume` restarts a paused one, `recover` (v0.9.2) resolves a delivery conflict (Outcomes by Command). The PR comment form: `configuration.md`, PR-Side Commands |
| `code handoff --summary <path>` | **Uploads** a session summary, an optional plan and the discovered Codex or Claude Code transcript into a new task. The v0.8.0 top-level `coderabbit handoff` survives only as a hidden alias |
| `code skills import [path]` | **Uploads** local skills to the cloud library (`--scope organization` shares them with the org) |

## Before Scripting

- **Run billed and state-changing commands only on the user's explicit request, and get their OK before** `push`, `plan --approve`, `autofix on`/`resume`/`recover`, `goal --set`/`--clear`, `permissions --set`, any write in the read-by-default rows, `archive`, `cancel`, or pushing what a failed or canceled turn left behind. Hand `authorize_github` URLs, login commands and sensitive questions to the user; never open or answer them yourself. Where PR-side auto-review is on, each Autofix or `push` commit to a PR branch is also a PR review request (`git-pr` skill).
- **A person signs in first**: `coderabbit auth login` (browser), then `coderabbit auth org` in an interactive terminal. There is no non-interactive path -- API-key, self-hosted and SSO-workspace logins fail with `unsupported_auth`, a missing organization fails with `organization_required`, and `auth org --agent` only lists organizations.
- **Coding Agent must be enabled for the organization**, and the first task starts its trial if it has not begun. `billing_required` means a person must start a trial or set up billing in the web app.
- **A task starts from the branch on `origin`** that the current branch tracks (or the same-named branch), never from the working tree: push first. A detached HEAD is refused, and `new` warns with `unpushed_commits`, `uncommitted_changes` or `branch_not_on_origin`.
- **`handoff` needs a clean checkout on a pushed branch.** Untracked files count as changes, so keep the summary and plan files outside the repository. Each run creates another task.
- **`--access`** (v0.9.1, on `new` and `handoff`): v0.9.1 and v0.9.2 request `manual|full` after creation, and `full` needs a GitHub authorization in the browser -- a person's step, like `authorize_github`. On v0.9.3 `new --access manual|full-access` (`full` an alias) sets that access from the first turn, and full access needs a verified personal GitHub grant; `handoff --access full` still requests it after creation. `code permissions` (v0.9.3) changes it on an existing task.
- **Pass `--agent` right after the command name** (`coderabbit code new --agent "<prompt>"`, before `--plan` on `new`). Every `code` command except `skills import` accepts it. Under a detected agent environment with piped stdout the CLI emits JSON anyway (observed under Claude Code), but only an explicit `--agent` turns argument errors into JSON.

## The Record Stream

One JSON object per line, each with a `type`. The first record is a `status` with `status: "beta_notice"`.

| `type` | Carries | Notes |
|--------|---------|-------|
| `status` | `status` | Progress. `resume`, `new --resume` and `ask` write `waiting` after 45 s of silence; `push` writes `delivery_waiting` |
| `trace` | `kind` (`agent_message`, `command`, `file_change`, `turn_end`) | `resume` only |
| `action_required` | `action`, `message`, and per action `command`, `url` or `answerTemplate` | A person, or a follow-up command, must act |
| `complete` | `status` | Success -- but `push_in_progress` and `cancel_pending` are not final |
| `error` | `status` (the error code) | Carries no `taskId`: keep it from earlier records |

**The last record decides.** Branch on its `type`, then its `status` or `action`; use the exit code only as a cross-check:

| Exit | Means |
|------|-------|
| `0` | `complete` |
| `1` | `error`, `action_required` for `authenticate` / `authorize_github`, or `diff` with its patch `omitted` (not a failure, below) |
| `3` | `action_required`: `answer_question` |
| `4` | `action_required`: `resume` (rerun `code resume --agent <task>`) or `read_answer` (never rerun `ask`) |
| `130`, `143` | Killed by a signal; no last record |

A last record whose `status` or `action` is not covered here: stop and ask a person. `agentMinutes` on the last record of a turn is gross agent minutes, not billed minutes, and `null` when the run did not see the turn end.

## Commit Points and Safe Reruns

**Never rerun a command after it wrote one of these records** -- the rerun creates a second task, message or billed question: `task_submitted` (`new`, carries `taskId` and `url`), `creating_task` (`handoff`), `message_sent`, `steer_sent`, `answer_sent`, `question_sent`. Save them as they arrive and follow the task with `coderabbit code resume --agent <task>` instead. Pass explicit task IDs, never `--last`, which can change between runs.

- `message_dropped` and `steer_not_delivered` mean the send did not land: send again.
- No last record (killed, or exit `130`/`143`) and no commit point seen from `new` or `handoff`? A task may still exist: check `coderabbit code ls --agent --repo .` before rerunning.
- After `-m`, keep `clientOperationId` from `message_sent`: the turn is yours when its `turn.queueItemId` matches. Never resend `-m`.
- **Safe to rerun**: `ls`, `show`, `diff`, `files`, `plan` without `--approve` or `--implement`, `goal` without `--set` or `--clear`, `permissions` without `--set`, `archive` (a repeat succeeds), and `push` with identical flags -- unless its last record was `delivery_failed`, `delivery_conflicts` or `push_rejected`. Never rerun `cancel` to wait: it stops whatever turn runs then, and queued messages do not run after it.

## Outcomes by Command

### new

| Last record | Next step |
|-------------|-----------|
| `complete` `task_submitted` | Done; keep `taskId` and `url`. With `--resume` the stream continues as for `resume` |
| `error` after a `task_submitted` record | The task exists: use that `taskId`, don't rerun |
| `error` `operation_conflict` | A task may be being created: run `code ls --agent --repo .` and let the user decide |
| `error` `new_failed`, no `task_submitted` | The request may have arrived: check `ls`/`show` before running `new` again |
| `error` `task_rejected` with `branch_not_on_origin` | Push the branch, then retry |

### resume

Watch with no send option, or send at most one of `-m`, `--steer`, `--answer` (all need `--agent`; `-` reads stdin). The run follows the turn until it ends, the agent asks a blocking question, or 9 minutes pass.

`--interactive` (v0.9.1, with `--agent`) keeps one bidirectional NDJSON session open on piped stdin instead: `message`, `steer`, `answer`, `cancel`, `show` and `close` requests go in, correlated responses and live trace events come out, and EOF detaches without stopping the task. Opening the session alone bills nothing, but a `message`, `steer` or `answer` sent through it starts billed work like `-m`; the request shapes are not documented yet, so prefer one send per `resume` run.

| Last record | Next step |
|-------------|-----------|
| `complete` `turn_completed` | Report `turn.finalReply` |
| `error` `turn_failed`, `turn_canceled`, `turn_interrupted` | Report it; a leftover patch is pushed only with the user's OK |
| `action_required` `answer_question` | With an `answerTemplate`: fill it in and run `code resume --agent <task> --answer '<json>'` -- never the record's `command`, which holds a placeholder. With a `null` template the question is sensitive: give the user the interactive `command`, never answer it yourself |
| `action_required` `resume` | Not final: rerun without a send option |
| `error` `turn_not_running` | Send with `-m` |
| `error` `turn_active`, `pending_queue_exists`, `task_busy`, `task_stopping` | Wait, then retry |
| `error` `resume_failed` after a `*_sent` record | The send probably landed: follow, don't resend |

### ask

Billed from `question_sent` on. A task holds 3 open side chats and an idle one expires after 24 hours: continue with `--follow-up <turnId>`, or list and close one with `code side-chats` (after v0.9.3; closing can finish after the command returns).

| Last record | Next step |
|-------------|-----------|
| `complete` `question_answered` | Report `answer`; keep `turnId` |
| `error` after `question_sent` (`answer_failed`, `answer_interrupted`, `side_chat_closed`) | Report it; never ask again |
| `action_required` `read_answer` | No answer within 15 minutes, but it is billed and still coming: read it in the web app, don't rerun |
| `error` `ask_failed` | Billing unknown: treat it as billed and hand the task ID and question to a person |
| `error` `side_chat_limit_reached` | Use `--follow-up` |

### push

| Last record | Next step |
|-------------|-----------|
| `complete` `task_pushed` | Done; `alreadyPushed: true` when nothing new was sent |
| `complete` `push_in_progress` | Not final: rerun with identical flags (it joins the running push) or poll `code show --agent <task>`. Never toggle `--stacked` between runs |
| `action_required` `authorize_github` | Give the `url` to a person, never open it yourself; rerun `command` after they approve |
| `error` `task_busy`, `turn_active`, `pending_queue_exists` | Nothing was pushed: wait, then rerun |
| `error` `delivery_failed`, `delivery_conflicts`, `push_rejected` | Report it; fix the cause (conflicts: on the task page) before pushing again |

### cancel, plan, diff, autofix, goal, permissions, archive

- **`cancel`**: `complete` `cancel_pending` is not final -- poll `code show --agent <task>` until `task.turnStatus` is not `in_progress` and `task.cancellationPending` is false. Queued messages do not run afterwards: CodeRabbit pauses them where queue pause has rolled out (`code queue <task>` lists them and the pause ID; resuming them restarts billed work, so only on the user's OK), and automated tasks such as pull request monitoring drop them.
- **`plan`**: `plan_shown`/`plan_approved` carry `plan`; `plan_stale` -- show the plan again and get approval again; `plan_not_found` -- no finished plan yet, and a code-mode task never has one.
- **`diff`**: `complete` `diff_shown` exits `1` when the patch was too large to print (`omitted`), which means use `--files`, not a failure; no stored patch exits `0` and proves no lack of changes.
- **`autofix`** (v0.9.1; `autopilot` on v0.9.0, an alias since): the records keep the `autopilot` field and `autopilot_*` status codes. `autopilot_paused` (`on` only) -- run `code autofix resume --agent` on the same target; `billing_required` -- a person acts. A successful `on` or `resume` does not confirm that a repair turn started, and a failed task may need retrying or continuing before `resume`: check `code autofix status --agent <task>` (or `--pr <n>`). `recover` (v0.9.2) resolves a pending delivery conflict while keeping unpublished work; run `resume` once it finishes. Like `on` and `resume` it checks Coding Agent billing, and its records are not documented yet, so stop on any last record not covered here.
- **`goal`** (v0.9.1): reads the goal by default. `--set <objective>` (1--4,000 characters, `-` for stdin) keeps a paused or limited state but restarts a completed goal; `--clear` removes it.
- **`permissions`** (v0.9.3): reads the task's saved and active-turn repository access by default. `--set manual|full-access` (`full` an alias) applies to later turns through the existing revocation policy and never restarts or resends work; full access needs the user's verified GitHub grant and does not bypass branch protection. Its records are not documented yet, so stop on any last record not covered here.
- **`archive`** (v0.9.1): hides the task from `ls` (`show` still reads it), makes it read-only and pauses its schedules; it can be unarchived later, and a repeat succeeds. Running, starting or stopping turns must finish first, and it neither cancels turns nor deletes the task.

### Any command

`action_required` `authenticate` -- a person runs the login `command`. `unsupported_auth`, `organization_required` -- a person signs in or picks an organization. `invalid_arguments` -- fix the call. Workspace tasks are read-only (`task_read_only`), tasks on the previous runtime fail `resume` and `cancel`, and automation tasks fail with `unsupported_task`: continue those in the web app.

## Limits

| Command | Limit |
|---------|-------|
| `resume --agent` | Follows for up to 9 minutes, then exits `4` |
| `ask` | Up to 3 minutes for the task's environment, then 15 for the answer |
| `push` | Waits up to 15 minutes for delivery; the push continues afterwards |
| `cancel` | Up to 60 seconds for the turn to stop |
| `show` | Up to 20 seconds for pull request health, then warns and still succeeds |
| Prompts, messages, steers, questions | 65,536 characters; stdin 262,144 bytes |

`cancel`, `handoff`, `plan`, `autofix`, `ls` and `show` write no keep-alive records -- size CI idle timeouts from this table.
