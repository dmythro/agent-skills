# Setup

Installing, authenticating and updating the CodeRabbit CLI, running it headless, the Platform API commands, and the environment variables it reads. The everyday install and login commands are SKILL.md's (Setup).

## Installing

The [CLI docs](https://docs.coderabbit.ai/cli) (2026-12-15) list four methods. Prefer a package manager: it installs a verified release, with no fetched script piped into a shell (npm's `postinstall` does run, to download and verify the binary):

| Method | Install | Links | Updates with |
|---|---|---|---|
| Homebrew cask (macOS, Linux) | `brew install coderabbit` | `coderabbit` only | `brew upgrade coderabbit` |
| npm | `npm install -g coderabbit` (Node.js 24.6+ from v0.9.9; its `postinstall` downloads and verifies the binary) | `coderabbit`, `cr` | `npm update -g coderabbit` |
| Install script (macOS, Linux) | `https://cli.coderabbit.ai/install.sh` | `coderabbit`, `cr` (`~/.local/bin`) | `coderabbit update` |
| Windows | `https://cli.coderabbit.ai/install.ps1` ([guide](https://docs.coderabbit.ai/cli/windows)) | `coderabbit`, `cr` | `coderabbit update` |

**Never run the docs' piped form** (`curl -fsSL .../install.sh | sh`, `irm .../install.ps1 | iex`): it executes code nobody has read. Where only the script fits, save it outside the repository, read it, and run that file on the user's yes:

```bash
f=$(mktemp) && curl -fsSL -o "$f" https://cli.coderabbit.ai/install.sh
less "$f"     # read it; run nothing yet
sh "$f"       # only once the user says yes
```

The script takes `CODERABBIT_INSTALL_DIR` (an absolute path; a quoted `~/` is not expanded), `CODERABBIT_VERSION=X.Y.Z` (no leading `v`) and `CODERABBIT_DOWNLOAD_URL` (a mirror), and needs `openssl`. If it offers browser sign-in without asking for a region, an EU account skips that and runs `coderabbit auth login --region eu`.

## Authentication

`auth login` also accepts `--api-key "<key>"` (store a key instead of OAuth), `--region us|eu`, `--self-hosted`, and `--no-browser` (print the URL for a browser that can reach the localhost callback). `auth org` switches the active organization interactively; since v0.9.0 `auth org --agent` only **lists** the organizations as JSON (or `workspace_billing` for an SSO workspace login), so an agent cannot switch -- a person runs `coderabbit auth org`. v0.9.7 removed `auth org --id`. Every `auth` subcommand takes `--agent` for JSON output.

**Sign-in state** (v0.9.7): `auth status --agent` can add `reviewCredentialStatus` -- `reauthentication_required` means a person must sign in again, `refresh_unavailable` that a refresh failed and can be retried. `authenticated: true` can appear alongside either, and the field is optional, so its absence proves nothing ([agent-mode docs](https://docs.coderabbit.ai/cli/agent-mode#agent-friendly-authentication)); a healthy v0.9.9 OAuth login omitted it.

**No paid plan required**: the Free plan includes CLI reviews (3/hour) after `coderabbit auth login` with a free account -- paid plans add org context, learnings, and higher limits (trials: `rate-limits.md`, Plans). **Org context needs matching access**: on a repo not linked to your CodeRabbit org, reviews run in limited free mode (no learnings or org context), so results differ from PR-side reviews on the same code.

## Headless and CI

Use an **Agentic API key** (a user API key is rejected) from an organization where that user holds a seat, passed per run as `--api-key "$CODERABBIT_API_KEY"` or stored once with `coderabbit auth login --api-key "$CODERABBIT_API_KEY"` in an earlier step of the same environment. Reviews draw on that user's plan allowance first, and on usage credits only where the usage-based add-on is on.

**Exporting `CODERABBIT_API_KEY` authenticates nothing** -- the CLI reads no API-key environment variable (v0.9.0 `--help`); the name is only the conventional secret name. A CI step that only exports it runs under whatever login is stored, or none.

Failing the build on findings: `review-command.md`, Gating CI.

## Platform API: `coderabbit api`

JSON from the CodeRabbit API, one line per response ([API from the CLI](https://docs.coderabbit.ai/api/cli), 2026-12-15; all of it needs v0.9.8+). **It needs an API key** -- an agentic key stored with `auth login --api-key` (the CLI saves no other kind), or `coderabbit api --api-key-file <path> <command>` for that command only, the one way to pass a user key (a missing or empty file fails with `invalid_request`, never falling back). A browser login gets `unauthenticated` (exit `1`); since v0.9.8 a rejected key reads `unauthenticated` and a missing permission `forbidden`.

- `api me` (v0.9.3) -- the key's owner and selected organization: a check that a CI key resolves to the organization holding the seat. A workspace key selects one with `--org-id` or (after v0.9.3) `--org-name`.
- `api repositories list|get|effective-config` and `api pull-requests list|get|review-status` (after v0.9.3) read only. `<repository-id>` is the provider's ID that `repositories list` returns. `effective-config` (v0.9.8, GitHub Cloud) exports the settings saved in CodeRabbit, not uncommitted config edits; `repositories saved-instructions` (v0.9.8) needs an Enterprise user key, so `--api-key-file`, and reads a snapshot, not the current commit. `pull-requests get --include threads` also returns review threads (`git-pr` skill for thread handling).
- **`api request <path>`** (after v0.9.3) calls any operation, and `-X POST|PUT|PATCH|DELETE` or `--input` makes it a write: run a non-GET only on the user's explicit request (`allowlist.md`, Not Included).

With a key file the CLI calls the US region; for EU set `CODERABBIT_HOST_URL=https://app.eu.coderabbit.ai` (the app address, not the API's) or pass `--host-url`.

## Updating

`coderabbit update` updates an install-script install. **On a Homebrew install it installs nothing**: it prints the new version and the `brew upgrade coderabbit` command, then exits `0`, so a zero exit is no proof of an update ([command reference](https://docs.coderabbit.ai/cli/reference#update)); `doctor` reports `Update policy: Managed by Homebrew`. Outside Homebrew the CLI also updates itself: `CODERABBIT_CLI_DISABLE_AUTO_UPDATE=true` holds the installed version.

**Release verification**: the install script and the updater check a signed release manifest (Linux since v0.9.0). v0.9.9 adds an ML-DSA-65 post-quantum signature beside the P-256 one, and the install script, the npm installer and the v0.9.9 updater require both for releases from v0.9.9 on; a failed check stops the install and leaves the old CLI in place. An older CLI uses its own rules for its first update. A mirror must also serve `SHA256SUMS.sig`, `SHA256SUMS.ml-dsa-65.sig`, `VERSION` and each platform's `coderabbit-<os>-<arch>.verify`.

## Environment Variables

**`--help` has listed no environment variables since v0.9.2** (v0.9.9 included); the [CLI command reference](https://docs.coderabbit.ai/cli/reference) documented every one below through its v0.9.1 edition, and none was re-tested after v0.9.1. The install-script variables are under Installing.

- **Listed in v0.9.0 `--help`**: the update switch above, `CR_CLI_TELEMETRY_DISABLED=true`, and `CODERABBIT_LOG_LEVEL=debug` with `CODERABBIT_LOG_TRANSPORT=console` to send logs to stderr instead of `~/.coderabbit/logs`.
- **Six more in v0.9.1 `--help`**: `CR_CLI_AGENT` (agent name such as `claude` or `codex`; can select the non-interactive agent output), `CODERABBIT_CLI_UPDATE_MANAGED=true` (organization-managed updates), `CODERABBIT_HOST_URL` (service URL; `--host-url` wins, and a custom host also needs `CR_CLI_ALLOW_UNTRUSTED_HOST_URL=true`; the API docs of 2026-12-15 still use it for the EU region), `CR_CLI_LOG_FILE`, and `CR_CLI_AUTH_TIMEOUT` (ms, default `30000`).
- **Proxies**: since v0.9.1 reviews also go through the standard proxy variables such as `HTTPS_PROXY` (changelog; not exercised here).

## Shell Completion

`coderabbit completion bash|zsh|fish|powershell` (v0.9.0) prints a completion script for both names (`coderabbit` and `cr`). By v0.9.9 it also completes the task IDs this computer listed or opened with `coderabbit code`, with no network call on Tab.
