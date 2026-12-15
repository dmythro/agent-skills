# Review Command

Every `coderabbit review` option beyond the everyday scopes in SKILL.md: defaults and the base branch, checkpoints, depth, CI gating, billing past the allowance, remote reviews, and the flags `--help` no longer lists -- plus `coderabbit verify`, which shares the scope flags. Output and exit handling: `agent-output.md`.

## Defaults and the Base Branch

Defaults (CLI v0.8+): all tracked changes, plain-text output, the local review policy. The base is the first that applies ([CLI docs](https://docs.coderabbit.ai/cli#comparison-base), 2026-12-15):

1. `--base <branch>` -- which the CLI also **saves as the repository's `coderabbit.baseBranch` Git config** (seen in `git config --get-regexp '^coderabbit\.'`)
2. Since v0.9.1, the one branch in `reviews.auto_review.base_branches` of the `.coderabbit.yaml`/`.yml` found in the review directory, then the repo root -- read from the **working tree**, so an uncommitted edit applies even to `--committed`
3. The saved `coderabbit.baseBranch`
4. Automatic detection, starting with the default branch

Step 2 needs exactly one entry, a literal name (a `.` or `*` makes it a pattern, skipped) that exists locally or as `origin/<branch>`; observed on v0.9.2 (2026-11-01): `develop` moved the base, two entries or `.*` did not. A catch-all pattern added so PR-side auto-review covers stacked PRs (`git-pr` skill) leaves the local base alone, but a single named branch moves every local review that omits `--base`, and a run that omits it can also inherit whatever an earlier `--base` saved. Pass `--base` explicitly, pass the same one to `review findings` (it picks its base the same way and saves nothing), and read `review_context.baseBranch` for the base a run actually used.

**v0.9.9** (changelog): reviews handle a comparison commit that exists only locally, and `--base-commit <sha>` works when no base branch can be found -- on v0.9.8 and older, push the base commit or name a base branch.

`--include-untracked` combines with `--uncommitted` but not with `--committed`, and contradictory scopes are rejected before a review starts.

## Checkpoints and Repeat Runs

**Local reviews keep a checkpoint (v0.7.7+).** Each review saves context for its scope -- review directory, branch, and base -- that later runs in the same scope reuse; a `--dir src` run and a whole-repository run keep separate checkpoints, changing the base resets it, and a failed review keeps the last successful one.

The docs call this incremental, but it does not narrow what gets reported: observed on this repo (2026-09-30), a second `--committed --base main` run on the same branch reported six findings in commits the first run had passed with zero. Treat every run as a review of the whole scope, and a clean pass as one sample, not proof: budget for that, and let the PR-side round have the final say where it exists. `--fresh` (v0.8.2) discards the checkpoint and reviews the scope without the saved context.

## Depth: `--deep` (v0.8)

`--deep` runs the **full pull request review policy** locally -- the closest the CLI gets to what the PR-side review will say. It stays under the CLI's own limits and billing, but it does not attach to an open PR or read its description and discussion, so its findings can still differ from the PR-side round. Use it for the final pre-PR pass on repos where the CLI is the only lane (no PR-side auto-review); keep the default policy for the iterate-and-fix loop. `--deep "<focus>"` (focus text) is early access only. `--deep` needs a compatible server; if it is refused, report that the CLI needs updating rather than falling back to a default review silently.

## Gating CI: `--gate` (v0.9.1)

`--gate <severity>` exits `2` when the review finds anything at or above `critical`, `major`, `minor`, `trivial` or `info`; the run also reviews the selected diff fresh, without the saved checkpoint. Without it the exit code ignores findings, so this is the flag for a CI or pre-push gate:

```bash
coderabbit review --committed --base main --agent --gate major
```

Exit `2` is a finished review that found something at or above the gate, not a failure; exit `1` means the gate could not be evaluated -- an incomplete review, never a pass. The [agent-mode docs](https://docs.coderabbit.ai/cli/agent-mode#gate-a-review-on-finding-severity) count a run as `incomplete` also when the server reused an earlier review (`reused: true`) or some findings could not be verified; a scope with no changes passes. It cannot be combined with `--show-prompts` or `--usage`, and the fresh review spends more of the allowance than an incremental rerun. The `complete` event adds `gate` (`threshold`, `status`: `passed`, `incomplete` or `blocked`, `blockingFindings`). Read from `--help` and the docs, not exercised here. Authenticating the CI run: `setup.md`, Headless and CI.

## Billing Past the Allowance: `--use-credits`

`--use-credits` consents to bill this review as usage-based when it exceeds the included allowance (the add-on's `On demand` mode asks for it; add-on modes: `rate-limits.md`). **It spends money: never pass it without the user's explicit yes in chat for that run** -- not on a standing instruction, and not on your own initiative to get past a bounce. Without it, an over-limit run in `On demand` mode charges nothing: in `--agent` mode it ends with an `action_required` record (`status: "awaiting_confirmation"`, the billable file count, the maximum price, `confirmationHeadCommitId`, and the exact `--use-credits` command) -- relay the price to the user and stop. The consent covers only that content; any change needs a fresh approval. The PR-side twin, `@coderabbitai review --use-credits`, bills the same way.

## Remote Reviews: `--remote` (v0.7.7)

```bash
coderabbit review --remote owner/repo --base main --source-branch <ref>
```

Reviews a GitHub repository server-side without a local checkout; the repo must be installed in the active org, under 300 changed files. `<ref>` is a branch or a full 40-character SHA, never a tag; local selectors (`--dir`, `--committed`, `--uncommitted`, `--include-untracked`, `--base-commit`), `--show-prompts` and local `--config` files do not apply, and nothing is stored for `review findings`.

## Per-Run Options

- `-c, --config <files...>` -- extra instruction files (e.g. `CLAUDE.md`) for one run; how they meet `--committed`: `configuration.md`, Config Precedence.
- `--context <path...>` (v0.9.6) -- read-only supporting files or folders, such as a sibling service's schema (`coderabbit review --dir service-a --context service-b/schema.ts`). Paths resolve from the shell's directory, their **full working-tree text is uploaded**, unstaged edits included, and findings still target only the selected changes. Up to 128 KiB encoded since v0.9.8 (16 KiB on v0.9.6--v0.9.7, and on a self-hosted server not yet updated; the CLI warns before sending more).
- `--api-key <key> --region us|eu` -- authenticate one run without storing the key (headless/CI: `setup.md`; why it defeats prefix patterns: `allowlist.md`, Review Runs (Opt-In), Caveat). `--region` applies only together with `--api-key`.

## Hidden and Removed Flags

**Never pass `--plain`.** No `--help` lists it, and what it does depends on the binary, so a script that carries it passes on one install and fails on the next:

| Version | `--plain` |
|---|---|
| v0.7 | Removed: `error: unknown option` plus the usage text, yet exit `0` -- a piped or tailed run looked clean while nothing was reviewed |
| v0.8, v0.9.0 | Rejected with exit `1` (v0.9.0 adds a `Remove --plain` hint) |
| v0.9.1 -- v0.9.3 | Accepted again as a hidden no-op |
| v0.9.4 -- v0.9.9 | Still absent from `--help`; behaviour not re-tested |

Plain text is simply the default. `coderabbit review --help` on the installed binary is the supported surface; the hidden legacy aliases it omits still parsed on v0.9.3 (not re-tested since):

- `--type <all|committed|uncommitted>` was never removed: it still runs a real review, and errors next to `--committed`/`--uncommitted` (`cannot be used with option '-t, --type <type>'`). Scope with the listed flags instead.
- `--light` is gone from `--help` (v0.8) but still accepted as a **legacy alias for the default review** -- it no longer makes anything lighter, so drop it from scripts. `--deep` is the real depth switch.
- `--prompt-only`, removed, runs as `--agent` since v0.9.1.

## Runtime Tests: `verify` (v0.9.7)

`coderabbit verify` (beta) tests local changes against the running app in a hosted sandbox, with no push or PR -- the [CLI docs](https://docs.coderabbit.ai/cli#test-local-changes-with-verify), 2026-12-15, and v0.9.9 `--help`; not exercised here. It is not a review: run `coderabbit review` separately for findings.

```bash
coderabbit verify --committed --base main --agent
```

- **Scope**: by default committed plus uncommitted tracked changes; `--committed`, `--uncommitted`, `--include-untracked`, `--base`, `--base-commit` and `--dir` select as for `review` (`-t, --type` is listed here too). The selection is captured once, so later edits are excluded. Captures stop at 100 MiB raw or 16 MiB compressed; submodules and working-tree symlinks are unsupported, and an uncommitted file with a `working-tree-encoding`, `filter`, `ident` or `eol` attribute must be committed and run with `--committed`.
- **Prerequisites**: the browser login and its organization, or a Platform API key with `verify:read` and `verify:write` (`--api-key`, `--region`); a checkout whose remote is connected in that organization; a published Verify setup. `verify setup start|exec|configure|secret|publish|discard` edit a hosted sandbox and its secrets: run them only on the user's explicit request. A missing anchor commit means fetch the remote and retry.
- **Result**: progress records are `type: "verify"`; the last is `complete` with `command: "verify"` and `status` `passed` (exit `0`), `failed` (`2`), `incomplete` (`1`, as are admission and availability errors) or `skipped` (`0`: no changes, not a pass). Interrupting cancels only a run this invocation confirmed it started; after a lost connection the hosted run may go on. The receipt in the CLI's `verify/` storage holds the last known state and never refreshes.
- **Billing**: free during the trial, then each run bills Carrots, the organization's usage credits ([access and billing](https://docs.coderabbit.ai/verify/access-and-billing); SKILL.md, Critical Rule 7).
