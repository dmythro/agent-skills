---
name: bun-cli
description: >-
  Bun's command line: install, add, update and lockfiles, workspaces and
  catalogs, bunfig.toml, bun run, bun test, bun check type checking, bun
  fmt, bun build bundling and executables, bunx, patch, audit and publish.
  Use when managing packages, fixing lockfile or CI-cache issues, running
  scripts or tests, type checking, formatting, bundling, a frontend dev
  server, or replacing npm, pnpm, yarn, tsc or Prettier with Bun. Not for
  Bun runtime APIs such as Bun.file or Bun.sql (bun-api)
---

# Bun CLI

**Bun's command line: package manager, script runner, test runner, bundler, type checker (v1.4.3+) and formatter (v1.4.4+) in one binary.** Bun runs TypeScript natively -- `bun file.ts`, no compile step, no `tsc` or `ts-node`. This file holds the rules and the everyday commands; the table at the end names the reference for each topic.

**Verified against Bun v1.4.5** (2026-11-19). Features are tagged with the version that
introduced them (`v1.4+`, `v1.4.1+`, `v1.4.2+`, `v1.4.3+`, `v1.4.4+`, `v1.4.5+`). Where a
release changed existing behavior, both behaviors are stated so this skill stays correct on
older projects -- run `bun --version` before relying on a version-tagged item.

## Version Guide: What Each 1.4.x Release Changes

| Release | Adds | Changes under existing projects | Upgrade to it when |
|---|---|---|---|
| **1.4.0** (2026-08-20) | `bun audit fix`, `bun dedupe`, `bun prune`, `bun why`, `bun pm licenses` / `diff`, `--filter` on `add` / `remove` / `update`, `--catalog`, `bun test --timings`, `--react-compiler`, `--asset` | `bun.lock` v2 / v3 (Bun 1.3 reads neither), strict-TOML `bunfig.toml`, `bun update` moves transitive dependencies, `resetAllMocks()` drops implementations | You want the 1.4 tooling -- check every CI Bun pin and `bunfig.toml` first |
| **1.4.1** (2026-09-04) | `--offline` / `--prefer-offline`, self-contained workspaces, `--min-chunk-size`, `--bytecode-depth`, `--env-file` from pipes, `--no-ffi-cc` | Fewer, smaller split chunks plus `modulepreload` links (build snapshots change) | Never as a target: its bundler can rename a nested `var` onto a `let`, so Elysia bundles fail to load -- go to 1.4.2 or later |
| **1.4.2** (2026-09-05) | Nothing (bugfix release) | -- | You are on 1.4.1, or `bun install` panics with `range end index out of range` |
| **1.4.3** (2026-10-10) | `bun check` / `--check`, `--bytecode-order`, `--compile-jit-policy`, `[hash9]`-`[hash13]` | Installs cache only what they place (an `--offline` cache needs a full warm-up install), `--disallow-code-generation-from-strings` enforced, `Bun.build({ tsconfig })` honored, `--coverage-reporter` implies `--coverage` | You want type checking without `tsc`, or large `--splitting` builds fail with `Multiple files share the same output path` |
| **1.4.4** (2026-10-22) | `bun fmt`, `bun pm fetch`, `bun pm cache pack` / `unpack` / `prune`, `bun publish --recursive`, `packageExtensions`, `link:./path`, `--libc`, `bun check --no-script`, Yarn Berry lockfile migration | Unknown package-manager flags exit 1 and npm/Yarn/pnpm flags are translated, pnpm-style peer resolution, stricter coverage counts, the hoisted linker removes dependencies dropped from `package.json` | You want a built-in formatter, a Berry migration, `bun install` retries that survive registry blips, or the fixes for 133 closed `bun install` issues -- run CI once to catch flag errors and `coverageThreshold` drops |
| **1.4.5** (2026-11-19) | Nothing (security release; every `--help` matches 1.4.4) | Installs refuse a private registry's root (`--cafile`, bunfig `cafile`, `NODE_EXTRA_CA_CERTS`) whose extensions forbid the chain: `INVALID_PURPOSE` or `PATH_LENGTH_EXCEEDED` `downloading package manifest` (`references/install-and-lockfile.md`) | Always: it fixes TLS, DNS, and HTTP/3 vulnerabilities -- run one install against a private-CA registry first |

**Default to the newest patch.** Each patch fixes regressions from the ones before it (listed per
release in `references/migration-1.4.md`, `references/migration-1.4.3.md`, and `references/migration-1.4.4.md`), so
pinning an older "known good" 1.4.x keeps known bugs. Before moving a project up, read the
"Changes under existing projects" column for every release in between: those are the edits an
upgrade can force.

## When to Use

- Installing, adding, updating, auditing, or publishing packages; lockfile, workspace, catalog, and CI-cache questions
- Running scripts, files, and package binaries (`bun run`, `bunx`, `--watch`, `.env` loading)
- Type checking (`bun check`), formatting (`bun fmt`), testing (`bun test`), bundling and executables (`bun build`)
- Replacing npm, npx, yarn, pnpm, `tsc --noEmit`, or Prettier with Bun
- Upgrading a project or a CI pipeline across Bun releases

## Critical Rules

1. **In a Bun project, use `bun` for everything** -- never `node`, `npm`, `npx`, `yarn`, or `pnpm`, which do not understand Bun's workspace protocol, lockfile, or `trustedDependencies`. A project uses Bun when it has `bun.lock` / `bun.lockb`, `bunfig.toml` (`[run] bun = true` forces the Bun runtime for every script), `"packageManager": "bun@..."`, or a `"bun"` field in `package.json`.
2. **`bun <command> --help` beats any table here.** Bun's own docs, version-matched, are under `node_modules/bun-types/docs/`: open them by explicit path, since under the global virtual store `find` and `rg` over `node_modules` return nothing (`references/project-setup.md`).
3. **Never edit under `node_modules/`.** Under the global virtual store every project on the machine shares that file; use `bun patch` (`references/workspaces-and-layout.md`).
4. **Running never type checks.** Use `bun check` or `--check` (v1.4.3+), and depend on `bun-types@$(bun --version)` with `"types": ["bun-types"]`, not `@types/bun`, which lags each release (`references/type-checking.md`, Setup).
5. **A `check` or `fmt` script shadows the built-in** and receives its flags, from the shell and from other scripts alike. In scripts, hooks, and CI write `bun --check` or `bun check --no-script` (v1.4.4+; 1.4.3 hands `--no-script` to the script), and `bun fmt --no-script` (`references/type-checking.md`, `references/formatting.md`).
6. **`bun test -t <regex>` filters test names; positional arguments and `--filter` filter file paths.** A test name passed as a path matches no file and exits 1 -- unless `--pass-with-no-tests` turns that into a green run that tested nothing (`references/testing.md`).
7. **Dependencies' lifecycle scripts run only for `trustedDependencies`**, and Bun's default list covers npm-registry packages only (v1.3.5+). Trusting one is a write: ask first (`references/install-and-lockfile.md`, Lifecycle Scripts).
8. **CI installs with `bun install --frozen-lockfile`.** Before committing a `bun.lock`, check that no CI job pins Bun 1.3: it reads only `lockfileVersion` 0 and 1, and a lockfile 1.4 creates is `2`, or `3` with nested or version-scoped overrides (`references/install-and-lockfile.md`, Lockfile). `bunfig.toml` is strict TOML since 1.4: `linker = "isolated"`, quoted (`references/configuration.md`).
9. **The linker follows the lockfile, not the Bun version**: isolated only when `configVersion = 1` and the project uses workspaces. The global virtual store is off by default and ignored under `hoisted` (`references/workspaces-and-layout.md`).
10. **Package manager commands reject unknown flags (v1.4.4+)**, typos included, and translate npm/Yarn/pnpm ones (`--save-dev`); a CI line that 1.4.3 silently ignored can now exit 1 (`references/install-and-lockfile.md`, Other Package Managers' Flags). `bun build`, `bun test`, and `bun <file>` still ignore an unknown flag without a word (1.4.4, 1.4.5): check `--help` before trusting one.

## Everyday Commands

| Task | Bun | Instead of |
|---|---|---|
| Install from `package.json` | `bun install`; CI: `bun install --frozen-lockfile` | `npm install`, `npm ci` |
| Add a dependency | `bun add pkg` (`-d` dev, `--exact`, `--filter <workspace>` v1.4+, `-g` global) | `npm install [-D \| -g] pkg` |
| Remove one | `bun remove pkg` | `npm uninstall pkg` |
| Update within ranges | `bun update` (`--latest` ignores ranges, `--depth 0` direct only v1.4.4+) | `npm update` |
| Run a script | `bun run dev` (or `bun dev`) | `npm run dev` |
| Run a file | `bun file.ts`, `bun --watch file.ts` | `node file.js`, `node --watch file.js` |
| Run a package binary | `bunx tool`, `bunx tool@version` | `npx tool` |
| Run scripts in parallel or in order | `bun run --parallel build lint`, `bun run --sequential clean build` | `concurrently`, `npm-run-all` |
| Test | `bun test`, `bun test -t "name"` | `npm test`, `npx jest`, `node --test` |
| Type check | `bun check` (v1.4.3+) | `tsc --noEmit` |
| Format | `bun fmt --no-script`, `bun fmt --no-script --check` (v1.4.4+) | `prettier --write .`, `prettier --check .` |
| Bundle, or build an executable | `bun build ./src/index.ts --outdir ./dist`, `bun build ./src/cli.ts --compile` | `esbuild`, `webpack` |
| Inspect | `bun info pkg`, `bun outdated`, `bun audit`, `bun why pkg`, `bun pm ls` | `npm info`, `npm outdated`, `npm audit`, `npm ls` |
| Pack, publish, link | `bun pm pack`, `bun publish`, `bun link` | `npm pack`, `npm publish`, `npm link` |

**Read-only, safe to run unasked:** `bun --version`, `bun info`, `bun why`, `bun outdated`, `bun audit` (not `audit fix`), `bun pm ls`, `bun pm untrusted`, `bun pm licenses`, `bun pm diff`, `bun dedupe --check`, `bun prune --check` / `--dry-run`, `bun install --frozen-lockfile --dry-run` (v1.4.4+; older releases ran lifecycle scripts), `bun --check` (type checks the project and exits, never runs a script), `bun fmt --no-script --check` (v1.4.4+). `bun check` and `bun fmt --check` run a project script when one exists. Permission patterns: `references/allowlist.md`.

## References

| When | Read |
|---|---|
| Upgrading Bun or a CI pin; what a release changed or fixed | `references/migration-1.4.md` (1.3 to 1.4.0, 1.4.1, 1.4.2), `references/migration-1.4.3.md`, `references/migration-1.4.4.md` |
| `bun install` flags, other managers' flags, retries, peers; `bun.lock` versions and migration; offline installs, Docker layers, CI caches; lifecycle scripts | `references/install-and-lockfile.md` |
| `bun add`, `remove`, `update`, `outdated`, `audit`, `dedupe`, `prune`, `why`, `info`, `link`, `patch`, `publish`, and `bun pm` | `references/package-management.md` |
| Workspaces and `--filter`, catalogs, isolated vs hoisted linker, global virtual store, self-contained workspaces, overrides, `packageExtensions` | `references/workspaces-and-layout.md` |
| `bun run`, script resolution, `--watch` / `--hot`, `bunx`, `bun repl`, `.env` loading, `bun ./index.html`, `--parallel`, debugging, `--disallow-code-generation-from-strings` | `references/running-and-execution.md` |
| `bun check`, `--check`, output formats, TypeScript 7 defaults, monorepos | `references/type-checking.md` |
| `bun fmt`, `[fmt]`, Prettier and oxfmt configs, git hooks, CI | `references/formatting.md` |
| `bun test` flags, discovery, parallelism, sharding, coverage | `references/testing.md` |
| Writing tests: matchers, hooks, mocks, fake timers | `references/test-api.md` |
| `bun build` flags, code splitting, naming, `Bun.build()`, plugins | `references/bundling.md` |
| `--compile`, bytecode, startup tuning, embedded assets, cross-compiling | `references/executables.md` |
| `bunfig.toml` keys | `references/configuration.md` |
| Bun's docs in `bun-types`, `bun init`, which packages and tools Bun replaces | `references/project-setup.md` |
| Permission allowlists for Claude Code or OpenCode | `references/allowlist.md` |
