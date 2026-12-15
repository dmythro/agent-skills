# Setup

Installing, authenticating and updating the CodeRabbit CLI, running it headless, and the environment variables it lists. The everyday install and login commands are SKILL.md's (Setup).

## Authentication

`auth login` also accepts `--api-key "<key>"` (store a key instead of OAuth), `--region us|eu`, `--self-hosted`, and `--no-browser` (print the URL for a browser that can reach the localhost callback). `auth org` switches the active organization interactively; since v0.9.0 `auth org --agent` only **lists** the organizations as JSON, so an agent cannot switch -- a person runs `coderabbit auth org`. Every `auth` subcommand takes `--agent` for JSON output.

**No paid plan required**: the Free plan includes CLI reviews (3/hour) after `coderabbit auth login` with a free account -- paid plans add org context, learnings, and higher limits (trials: `rate-limits.md`, Plans). **Org context needs matching access**: on a repo not linked to your CodeRabbit org, reviews run in limited free mode (no learnings or org context), so results differ from PR-side reviews on the same code.

## Headless and CI

Use an **Agentic API key** (a user API key is rejected) from an organization where that user holds a seat, passed per run as `--api-key "$CODERABBIT_API_KEY"` or stored once with `coderabbit auth login --api-key "$CODERABBIT_API_KEY"` in an earlier step of the same environment. Reviews draw on that user's plan allowance first, and on usage credits only where the usage-based add-on is on.

**Exporting `CODERABBIT_API_KEY` authenticates nothing** -- the CLI reads no API-key environment variable (v0.9.0 `--help`); the name is only the conventional secret name. A CI step that only exports it runs under whatever login is stored, or none.

`coderabbit api me` (v0.9.3, an internal preview of the Platform API) prints the stored key's owner and selected organization as JSON (`--org-id <id>` for a workspace key) -- a read-only check that the key resolves to the organization holding the seat. It needs a key stored with `auth login --api-key`: an OAuth login gets `unauthenticated` (exit `1`).

Failing the build on findings: `review-command.md`, Gating CI.

## Updating

`coderabbit update` updates an install-script install; **a Homebrew install updates only with `brew upgrade coderabbit`** (v0.9.0 `update --help`; `doctor` reports `Update policy: Managed by Homebrew`). Outside Homebrew the CLI also updates itself: `CODERABBIT_CLI_DISABLE_AUTO_UPDATE=true` holds the installed version, and `CODERABBIT_VERSION=X.Y.Z` on the install script pins one.

## Environment Variables

**v0.9.2 and v0.9.3 `--help` list no environment variables at all**; the [CLI command reference](https://docs.coderabbit.ai/cli/reference) documented every one below through its v0.9.1 edition and none since, and none was re-tested after v0.9.1.

- **Listed in v0.9.0 `--help`**: the two update switches above, `CR_CLI_TELEMETRY_DISABLED=true`, and `CODERABBIT_LOG_LEVEL=debug` with `CODERABBIT_LOG_TRANSPORT=console` to send logs to stderr instead of `~/.coderabbit/logs`.
- **Six more in v0.9.1 `--help`**: `CR_CLI_AGENT` (agent name such as `claude` or `codex`; can select the non-interactive agent output), `CODERABBIT_CLI_UPDATE_MANAGED=true` (organization-managed updates), `CODERABBIT_HOST_URL` (service URL; `--host-url` wins, and a custom host also needs `CR_CLI_ALLOW_UNTRUSTED_HOST_URL=true`), `CR_CLI_LOG_FILE`, and `CR_CLI_AUTH_TIMEOUT` (ms, default `30000`).
- **Proxies**: since v0.9.1 reviews also go through the standard proxy variables such as `HTTPS_PROXY` (changelog; not exercised here).

## Shell Completion

`coderabbit completion bash|zsh|fish|powershell` (v0.9.0) prints a completion script for both names (`coderabbit` and `cr`).
