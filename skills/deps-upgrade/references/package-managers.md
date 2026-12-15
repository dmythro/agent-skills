# Package Manager Command Matrix

Verified (versions: the `SKILL.md` pin line) by execution where the command runs outside its native project type, and against the tool's own help output otherwise. Where a manager lacks a capability the gap is stated rather than papered over with an approximation.

## Capability Matrix

Read down the project's column and use nothing else (`SKILL.md`, Critical Rule 1). Blank means the manager has no such command -- the workaround in the notes stays inside that manager.

| Capability | bun | npm | pnpm | yarn (berry) |
|---|---|---|---|---|
| Registry metadata | `bun info <pkg> [prop]` | `npm view <pkg> <field>` | `pnpm view <pkg> <field>` | `yarn npm info <pkg> -f <fields>` |
| Why installed | `bun why <pkg>` | `npm why <pkg>` | `pnpm why <pkg>` | `yarn why <pkg> --peers` |
| Installed tree | `bun pm ls --all` | `npm ls --all` | `pnpm list --depth Infinity` | `yarn info -A -R` |
| Peer validation | `scripts/peer-check.ts` (`dependency-audit.md`) | `npm ls --all --json` -> `.problems` | **`pnpm peers check`** | `yarn explain peer-requirements <hash>` |
| Advisories | `bun audit --json` | `npm audit --json` | `pnpm audit --json` | `yarn npm audit --json` |
| Outdated | `bun outdated` (table only) | `npm outdated --json` | `pnpm outdated --format json` | -- |
| Versions in a range | `bun info <pkg> versions` + `Bun.semver` | `npm view '<pkg>@<range>' version` | `pnpm view <pkg> versions --json` + filter | `yarn npm info <pkg> -f versions --json` + filter |
| Lockfile check | `bun install --frozen-lockfile --dry-run` | `npm ci --dry-run` | `pnpm install --frozen-lockfile --lockfile-only` | `yarn install --immutable` |
| Read package.json | `bun pm pkg get <field>` | `npm pkg get <field>` | `pnpm pkg get <field>` | read the file |
| Run a tool | `bunx <tool>` | `npx <tool>` | `pnpm dlx <tool>` | `yarn dlx <tool>` |

The range-filter recipes for each manager: `release-notes.md`, Step 1.

**`jq` ships with no manager.** These recipes use it (and `gh`, `release-notes.md`): check `command -v jq gh` before relying on them, and without `jq` parse with the project's own runtime.

## Yarn Classic (v1)

The yarn column is berry (v2+); Yarn Classic is a different CLI (`yarn.lock` with no `.yarnrc.yml`). Classic keeps the npm-style surface -- `yarn outdated`, `yarn info <pkg>`, `yarn audit --json`, `yarn why <pkg>` (no `--peers`), `yarn list`, `yarn upgrade-interactive`, and `yarn install --frozen-lockfile` rather than `--immutable`. Running berry's `yarn npm info` or `yarn dlx` against v1 simply fails.

## Interactive Upgrade (User-Driven)

The picking step belongs to the user; these are documented so the delta can be reproduced and described.

| Manager | Command | Notes |
|---------|---------|-------|
| bun     | `bun update -i -r` | `-i` interactive select, `-r` all workspaces, `--latest` ignores ranges, `--filter <glob>` targets workspaces |
| pnpm    | `pnpm update -i -r -L` | `-L`/`--latest` ignores ranges in `package.json` |
| yarn    | `yarn upgrade-interactive` | Built in from v4; v2/v3 need `yarn plugin import interactive-tools`. `yarn up -i` is the equivalent |
| npm     | none | `npm update` respects ranges only and has no interactive mode -- use `npx taze -I` or `npx npm-check-updates -i` |

Without `--latest` (bun, pnpm) a non-interactive update stays inside the ranges already declared. Interactive pickers show the latest available version alongside the in-range one, so a major can still be selected deliberately. When the delta contains a major nobody expected, the question to ask is which of the three happened: `--latest`, an interactive pick, or a hand edit to `package.json`.

## Frozen Install and Drift

The Lockfile check row validates that `package.json` and the lockfile agree. A failure means someone edited a version by hand without reinstalling: resolve that before validating anything downstream. What each one writes:

- **bun and npm** give a true dry run: `bun install --frozen-lockfile --dry-run` and `npm ci --dry-run` fail on disagreement and touch nothing on disk. On Bun before v1.4.4 `--dry-run` still ran lifecycle scripts (1.4.3 ran `postinstall`; `bun-cli` skill), so it is not a safe unasked check there.
- **pnpm splits the job.** `pnpm install --dry-run` previews what an install would change while writing nothing; `--frozen-lockfile` is the validation and installs as a side effect, so pair it with `--lockfile-only` to check without linking `node_modules`.
- **yarn has no dry run here.** `yarn install --immutable` fails fast on drift and installs while doing it, so run it only where installing is acceptable.

The verification gate (`SKILL.md`, Phase 6) is the installing form: `bun install --frozen-lockfile`, `npm ci`, `pnpm install --frozen-lockfile`, `yarn install --immutable`.

## Binary Lockfile (bun.lockb)

`bun.lockb` produces no readable diff. Either snapshot the resolved tree before and after with `bun pm ls --all` and diff the snapshots, or convert the project once to the text lockfile that has been the default since Bun 1.2:

```bash
cp bun.lockb /tmp/bun.lockb.bak                                      # the only copy once converted
bun install --save-text-lockfile --frozen-lockfile --lockfile-only   # writes bun.lock, removes bun.lockb
```

`--frozen-lockfile --lockfile-only` keeps the conversion to a re-encoding: no resolution beyond what the lockfile already pins, and no touching `node_modules`. Without them the same command is free to resolve new versions, which changes the delta being measured.

**The conversion removes `bun.lockb` itself** (observed on Bun 1.4.5), so the backup is the only copy of the old resolution if the new `bun.lock` turns out wrong -- convert only on the user's yes, and keep the backup. Verify the converted file (`bun install --frozen-lockfile --dry-run` succeeds against it, and the resolved versions match the pre-conversion `bun pm ls --all` snapshot); removing the backup is the user's call. On an existing text lockfile the same `--frozen-lockfile --lockfile-only` pair writes nothing: exit `0` in sync, `1` when `package.json` changed.

## Outdated

| Manager | Command | Machine-readable |
|---------|---------|------------------|
| bun     | `bun outdated` | **No**. `--json` exits 1 on Bun 1.4.4 and 1.4.5 (`bun outdated has no --json flag.`); 1.3.x accepted and ignored it and printed the table |
| npm     | `npm outdated --json` | Yes. Add `--all` for transitive, `--long` for extra fields |
| pnpm    | `pnpm outdated --format json` | Yes. `--long` adds the repo link, `--compatible` limits to in-range, `-r` for workspaces |
| yarn    | none | Berry dropped `yarn outdated`; there is no replacement |

**Yarn is the only real gap**, and its in-ecosystem answer is `yarn dlx taze` or the interactive `yarn upgrade-interactive`. `yarn outdated` does not merely warn -- it falls through to `yarn run` and fails with `Couldn't find a script named "outdated"`.

Bun's table is machine-readable enough to parse: fixed columns, one row per package. Prefer that to invoking another manager, which may be absent and resolves by its own rules. (`npm outdated --json` does work against a bun or pnpm tree, since it reads only `package.json` and `node_modules` -- but it is a cross-manager call, so use it only in npm projects or as a deliberate exception. Yarn Plug'n'Play has no `node_modules` for it to read at all.)

```json
{
  "graphql": {
    "current": "16.8.0",
    "wanted": "16.8.0",
    "latest": "17.0.2",
    "dependent": "myapp",
    "location": "/path/node_modules/graphql"
  }
}
```

`current` is installed, `wanted` is the newest version the declared range allows, `latest` is the `latest` dist-tag. `current === wanted !== latest` means the range itself is the ceiling -- a pin or a caret below the next major -- not the resolver.

Bun's table carries the same three columns as `Current | Update | Latest`.

## Registry Metadata

| Manager | Command |
|---------|---------|
| npm     | `npm view <pkg> <field...> [--json]` |
| bun     | `bun info <pkg> [<property.path>] [--json]` |
| pnpm    | `pnpm view <pkg> <field...>` (npm-compatible) |
| yarn    | `yarn npm info <pkg> -f <fields> --json` |

**`bun info` reads the registry from any directory on Bun 1.4.4 and 1.4.5.** Bun 1.3.14 required a `package.json` in the working directory and failed with `error: Bun could not find a package.json file to install from` otherwise, even for plain registry reads; there, use `npm view` for a lookup outside a project.

Two further `bun info` behaviors, before scripting it: a missing property is an error, not empty output (the `deprecated` case: `SKILL.md`, Phase 1), and a range resolves to one version, not the list (`release-notes.md`, Step 1).

Fields worth requesting:

```bash
npm view <pkg> repository.url homepage --json          # where the release notes live
npm view <pkg> dist-tags.latest                        # never the first dist-tag: some packages carry dozens of canary and experimental tags
npm view <pkg>@<version> engines peerDependencies --json   # upgrade blockers -- pin the version
npm view <pkg>@<version> deprecated                    # empty output means not deprecated
npm view <pkg> time --json                             # publish date per version
npm view '<pkg>@>=16.8.0 <17' version                  # every version in a range, one per line
```

**Pin the version on any field that varies between releases** -- `engines`, `peerDependencies`, `peerDependenciesMeta`, `deprecated`. Unversioned, they describe the `latest` release, which is neither what is installed nor necessarily what you are upgrading to, and the wrong range yields a confidently wrong verdict. For what is *installed*, skip the registry entirely and read `node_modules/<pkg>/package.json`. Version-independent fields (`repository`, `homepage`, `time`) are safe unpinned.

## Why Is This Installed

| Manager | Command | Notes |
|---------|---------|-------|
| bun     | `bun why <pkg>` | Also `bun pm why`. Supports globs (`bun why "@types/*"`), `--top`, `--depth N` |
| npm     | `npm why <pkg>` | Alias of `npm explain`. `--json` available |
| pnpm    | `pnpm why <pkg> --json` | `--depth N`, `-D` dev only |
| yarn    | `yarn why <pkg> --peers` | `--peers` shows peer-driven requirements, `-R` recursive |

Output names the dependents and the range each one asked for -- that range is the upgrade ceiling.

```text
graphql@16.8.0
  └─ myapp (requires 16.8.0)
```

## Peer Conflicts

The capability all four have, at four levels of quality -- do not assume one carries to another. pnpm and yarn are purpose-built: both name the requiring package, the wanted range and the installed version, and both report peer problems during install, so the install output is worth reading rather than discarding. npm has no dedicated command; bun has the weakest story. All output below is from the same deliberately broken tree: `graphql@17.0.2` installed against `graphql-tag@2.12.6`, which peers `^16.0.0` and below.

### pnpm -- purpose-built, exits non-zero

```bash
pnpm peers check
```

```text
Issues with peer dependencies found

✕ unmet peer graphql
  Installed: 17.0.2
  Wanted:
    "^0.9.0 || ... || ^16.0.0":
      graphql-tag@2.12.6
```

Exits `1` when problems exist, so it works directly as a verification gate. `pnpm install` also ends with `[WARN] Issues with peer dependencies found. Run "pnpm peers check" to list them.`

### yarn -- reported at install, explained by hash

`yarn install` prints the diagnosis inline and hands over a lookup key:

```text
YN0060: │ graphql is listed by your project with version 17.0.2 (p01e102), which doesn't satisfy
        │ what graphql-tag requests (~0.9.0 || ... || ^16.0.0).
YN0086: │ Some peer dependencies are incorrectly met; run yarn explain peer-requirements <hash>
```

The six-letter `p`-prefixed code is the hash:

```bash
yarn explain peer-requirements p01e102
```

It expands to the full dependent tree, each requested range, and the combined range the project fails to satisfy.

### npm -- no dedicated command

```bash
npm ls --all --json | jq '.problems'      # ["invalid: graphql@17.0.2 /path/node_modules/graphql"]
npm install --dry-run --no-audit --no-fund
```

`npm install --dry-run` prints the full requiring chain and writes nothing -- verified: no `package-lock.json` is created and an existing lockfile is untouched.

```text
npm error Conflicting peer dependency: graphql@16.14.2
npm error   peer graphql@"^0.9.0 || ... || ^16.0.0" from graphql-tag@2.12.6
npm error     graphql-tag@"2.12.6" from the root project
```

**Plain `npm ls` at depth 0 shows the same broken tree as clean at exit `0`** -- `--all --json` is required.

### bun -- a warning that names nobody

```text
warn: incorrect peer dependency "graphql@17.0.2"
```

Non-fatal, absent from `bun outdated`, `bun pm ls` and any machine-readable output, and it never says which package wanted the range. Run the skill's `scripts/peer-check.ts` (`dependency-audit.md`, Whole-Tree Peer Check), which reproduces what `pnpm peers check` reports.

## Audit

| Manager | Command |
|---------|---------|
| bun     | `bun audit --json [--audit-level high] [--ignore <CVE>]` |
| npm     | `npm audit --json [--audit-level=high] [--omit=dev]` |
| pnpm    | `pnpm audit --json [--audit-level <sev>]` |
| yarn    | `yarn npm audit --json [--severity high] [-R] [--no-deprecations]` |

`bun audit --json` emits an object keyed by package name. bun writes its banner to stderr and data to stdout, so piping to `jq` needs no stripping:

```bash
bun audit --json | jq -r 'to_entries[] | "\(.key): \(.value | map(.severity) | join(","))"'
bun audit --json | jq 'to_entries[] | {pkg: .key, advisories: [.value[] | {severity, title, vulnerable_versions}]}'
```

Advisory objects carry `id`, `url` (the GHSA page), `title`, `severity`, `vulnerable_versions` and `cvss`. `vulnerable_versions` is the field that matters when deciding whether the upgrade in hand actually resolves the advisory. The other managers answer the same question with their own output shapes -- read the shape before writing a filter.

`bun pm scan` scans the lockfile for vulnerabilities without needing an installed tree.

## Workspaces

| Manager | Recursive | Filtered |
|---------|-----------|----------|
| bun     | `-r` / `--recursive` | `--filter <pattern>` |
| pnpm    | `-r` / `--recursive` | `--filter <pattern>` |
| yarn    | `yarn workspaces foreach -A` | `yarn workspace <name> <cmd>` |
| npm     | `--workspaces` | `-w <name>` |

A dependency upgraded in one workspace and not another is a duplicate-major risk, not a cosmetic inconsistency.

## Supply-Chain Cooldowns

All four managers now support declining freshly published versions, which is why a resolver may refuse a version that exists -- held back deliberately, not broken:

| Manager | Flag |
|---------|------|
| bun     | `--minimum-release-age=<val>`: a number is seconds; units such as `3d` or `90m` as of v1.4.4 (`bun-cli` skill) |
| npm     | `--min-release-age <days>`, `--min-release-age-exclude <pkg\|glob>`, `--before <date>` |
| pnpm    | `minimumReleaseAge` config setting, re-applied to lockfile entries on install unless `--trust-lockfile` is passed; pairs with `--trust-policy` |
| yarn    | Time gate applied by default on `yarn up`; `--no-time-gate` disables it |

When an expected version does not appear in a resolution, check the publish date (`npm view <pkg> time --json`, `bun info <pkg> time --json`) before concluding the registry is wrong. A same-day publish deserves a second look.

## Manager-Agnostic Tools

Useful where a manager has a gap, and worth naming explicitly since they detect the manager themselves. Launch them through the project's own runner -- `bunx` / `npx` / `pnpm dlx` / `yarn dlx` -- not through whichever one you happen to know:

| Tool | Use | Currency |
|------|-----|----------|
| `taze` | Cross-manager outdated and interactive upgrade (`<runner> taze -I`), monorepo aware. The practical answer to yarn's missing `outdated` | 21.x, active |
| `npm-check-updates` | Range rewriting in `package.json` (`<runner> npm-check-updates -i`) | 23.x, active |
| `knip` | Unused dependencies, exports and files | 6.x, active |
| `depcheck` | Unused dependencies | Last published 2025-08 -- prefer knip |

`knip` and `depcheck` report peer-required packages as unused (`dependency-audit.md`, Step 4).

## Deno

The one manager not verified in this matrix. `deno outdated` lists outdated dependencies across `deno.json` and `package.json` imports and applies them with `--update`; `deno info <specifier>` inspects the resolved module graph. Confirm flags against `deno outdated --help` before relying on them. Everything else in this skill -- release notes, migrations, verification gates -- applies unchanged.
