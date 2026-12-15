# Review Command

Every `coderabbit review` option beyond the everyday scopes in SKILL.md: defaults and the base branch, checkpoints, depth, CI gating, billing past the allowance, remote reviews, and the flags `--help` no longer lists. Output and exit handling: `agent-output.md`.

## Defaults and the Base Branch

Defaults (CLI v0.8+): all tracked changes, base = repository default branch, plain-text output, the local review policy.

**Since v0.9.1 the default base is the one branch in the local `.coderabbit.yaml`'s `reviews.auto_review.base_branches` when it lists exactly one** -- observed on v0.9.2 (2026-11-01): a single entry naming an existing branch (`develop`) moved the base, while two entries, a single pattern (`.*`, `rel.*`) or a name with no local branch kept the default branch. A catch-all pattern added so PR-side auto-review covers stacked PRs (`git-pr` skill) leaves the local base alone, but a single named branch moves every local review that omits `--base`. Pass `--base` explicitly either way, and read `review_context.baseBranch` for the base a run actually used.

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

Exit `2` is a finished review that found something at or above the gate, not a failure; exit `1` means the gate could not be evaluated -- an incomplete review, never a pass. The `complete` event adds `gate` (`threshold`, `status`, `blockingFindings`). Read from `--help`, not exercised here. Authenticating the CI run: `setup.md`, Headless and CI.

## Billing Past the Allowance: `--use-credits`

`--use-credits` consents to bill this review as usage-based when it exceeds the included allowance (the add-on's `On demand` mode asks for it; add-on modes: `rate-limits.md`). **It spends money: never pass it without the user's explicit approval for that run.** Without it, an over-limit run in `On demand` mode charges nothing: in `--agent` mode it ends with an `action_required` record (`status: "awaiting_confirmation"`, the billable file count, the maximum price, and the exact `--use-credits` command) -- relay that to the user. The consent covers only that content; any change needs a fresh approval.

## Remote Reviews: `--remote` (v0.7.7)

```bash
coderabbit review --remote owner/repo --base main --source-branch <ref>
```

Reviews a GitHub repository server-side without a local checkout; the repo must be installed in the active org, under 300 changed files. `<ref>` is a branch or a full 40-character SHA, never a tag; local selectors (`--dir`, `--committed`, `--uncommitted`, `--include-untracked`, `--base-commit`), `--show-prompts` and local `--config` files do not apply, and nothing is stored for `review findings`.

## Per-Run Options

- `-c, --config <files...>` -- extra instruction files (e.g. `CLAUDE.md`) for one run; how they meet `--committed`: `configuration.md`, Config Precedence.
- `--api-key <key> --region us|eu` -- authenticate one run without storing the key (headless/CI: `setup.md`; why it defeats prefix patterns: `allowlist.md`, Review Runs (Opt-In), Caveat). `--region` applies only together with `--api-key`.

## Hidden and Removed Flags

**Never pass `--plain`.** No `--help` lists it, and what it does depends on the binary, so a script that carries it passes on one install and fails on the next:

| Version | `--plain` |
|---|---|
| v0.7 | Removed: `error: unknown option` plus the usage text, yet exit `0` -- a piped or tailed run looked clean while nothing was reviewed |
| v0.8, v0.9.0 | Rejected with exit `1` (v0.9.0 adds a `Remove --plain` hint) |
| v0.9.1 -- v0.9.3 | Accepted again as a hidden no-op |

Plain text is simply the default. `coderabbit review --help` on the installed binary is the supported surface; the hidden legacy aliases it omits still parse:

- `--type <all|committed|uncommitted>` was never removed: it still runs a real review, and errors next to `--committed`/`--uncommitted` (`cannot be used with option '-t, --type <type>'`). Scope with the listed flags instead.
- `--light` is gone from `--help` (v0.8) but still accepted as a **legacy alias for the default review** -- it no longer makes anything lighter, so drop it from scripts. `--deep` is the real depth switch.
- `--prompt-only`, removed, runs as `--agent` since v0.9.1.
