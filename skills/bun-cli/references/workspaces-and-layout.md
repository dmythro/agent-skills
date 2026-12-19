# Workspaces and Install Layout

> `bun install --help` is authoritative for flags. Concepts:
> `node_modules/bun-types/docs/pm/` (`workspaces.mdx`, `catalogs.mdx`, `filter.mdx`,
> `overrides.mdx`, `package-extensions.mdx`, `isolated-installs.mdx`, `global-store.mdx`).

## Workspace Commands

```bash
bun install --filter 'pkg-name'     # Install in specific workspace
bun add --filter 'pkg-name' dep     # Add dep to specific workspace (the flag goes after a
                                    # package-manager command: `bun --filter x add` runs a script)
bun --filter '*' run build          # Run in all workspaces
bun --filter './apps/*' run dev     # Run with glob pattern
bun --filter '!pkg-name' test       # Exclude specific workspace
bun run --filter 'web...' build     # web and everything it depends on
bun run --filter '...web' build     # everything that depends on web
```

`add` / `remove --filter '*'` does not include the root workspace. Per-command `--filter` flags
on `add`, `remove`, `update` and `outdated`: `package-management.md`. Negated entries in
`workspaces` (`"!packages/legacy"`) exclude directories; extglob and `{1..3}` ranges work there
and in `--filter`, so match a literal parenthesis with `[(]`.

### Workspace Protocol in package.json

```json
{
  "dependencies": {
    "@scope/pkg": "workspace:*",
    "@scope/pkg2": "workspace:^1.0.0"
  }
}
```

### Catalogs

The `catalog:` protocol centralizes dependency versions across workspaces -- no `syncpack` or
`manypkg` needed. How `bun add` and `bun update` write catalog entries: `package-management.md`.

```json
// Root package.json
{
  "workspaces": ["packages/*"],
  "catalog": {
    "react": "^19.0.0",
    "typescript": "^5.7.0"
  }
}

// packages/app/package.json
{
  "dependencies": {
    "react": "catalog:"
  }
}
```

## Linker: Isolated or Hoisted

Two settings decide how `node_modules` is laid out -- the linker and the global virtual store
(next section). Both matter more than they look.

| | `hoisted` | `isolated` |
|---|---|---|
| Layout | npm-style flat `node_modules` | symlinks into `node_modules/.bun/` (pnpm-style) |
| Phantom dependencies | resolve silently | fail in workspace code, except a dependency the root declares; an installed package still resolves one through `node_modules/.bun/node_modules` unless `hoist = false` or the global store serves it (below) |

Isolated installs give each workspace package access to only its own and the root's declared dependencies,
preventing the monorepo pitfall where code works locally (a sibling workspace installed the
package) but breaks in production.

**It is the default only for _new_ workspace projects.** The default comes from the lockfile's
`configVersion`, not the Bun version:

| `configVersion` | Uses workspaces? | Default linker |
|---|---|---|
| `1` | yes | `isolated` |
| `1` | no | `hoisted` |
| `0` | either | `hoisted` |

Lockfiles created before Bun 1.3.2 are treated as `configVersion = 0`, so upgrading Bun never
changes an existing project's `node_modules` layout, and a project that has `node_modules/.bun`
keeps the isolated linker until you choose another. Migrating from pnpm yields
`configVersion = 1`; from npm or yarn, `0`. Override with `--linker` or `[install] linker`.

```bash
bun install --linker isolated
bun install --linker hoisted
bun add --filter 'my-package' missing-dep   # fix an undeclared import
```

```toml
[install]
linker = "isolated"        # or "hoisted"; quoted -- bunfig.toml is strict TOML
```

There is **no `hoistAll` setting.** Control hoisting with these keys, readable from both
`bunfig.toml` and `.npmrc`:

| Key | Effect |
|---|---|
| `linker` | `"isolated"` or `"hoisted"` |
| `publicHoistPattern` | Globs hoisted to the **root** `node_modules` so every workspace resolves them (`["@types*", "*eslint*"]`). Like pnpm's `public-hoist-pattern`. Default `[]` |
| `hoistPattern` | Globs hoisted into the virtual store's fallback `node_modules/.bun/node_modules`. Default is everything (`["*"]`) |
| `hoist` | `false` skips creating that fallback directory entirely, so an undeclared `require()` fails with `MODULE_NOT_FOUND` instead of resolving through it. Takes precedence over `hoistPattern` |

## Global Virtual Store

Package files are extracted once into `~/.bun/install/cache/links/` and symlinked into each
project, instead of being copied per project. Warm installs run roughly 7x faster and
`node_modules` drops from hundreds of MB to a few MB of links.

**Off by default, and requires the isolated linker** -- with `linker = "hoisted"` the
`globalStore` flag is silently ignored.

```toml
[install]
linker = "isolated"      # prerequisite
globalStore = true
```

```bash
BUN_INSTALL_GLOBAL_STORE=1 bun install --linker isolated   # per invocation
bun pm cache rm      # ask first: deletes links/, so every project on the store breaks until its next bun install
```

Store entries are keyed by `(package, version, resolved dependency closure)`, so two projects
share an entry only when their transitive resolutions match.

**Never globally stored** (these fall back to a per-project `node_modules/.bun/<storepath>/`):
patched packages, packages in `trustedDependencies`, and anything depending on a `workspace:`,
`file:`, or `link:` dependency. Ineligibility propagates up the graph, so a monorepo keeps a good
share of the tree local regardless.

### Consequences

1. **`node_modules` is mostly symlinks.** `find node_modules -name '<pattern>'` and
   `rg <pattern> node_modules` return nothing, and `du -sh node_modules` reports ~`0B` --
   it measures the symlinks, not their targets. The tree really is only a few MB of links;
   `du -sh -L` follows them and reports the target sizes, counted once per link. Address
   files by explicit path; `find -L` follows links but double-counts through the layers.
   Tools that scan `node_modules` without following symlinks behave differently -- the same
   caveat as any pnpm-style layout.
2. **Projects share the same inode.** Editing a file under `node_modules/` changes it for every
   project on the machine. Use `bun patch`.
3. **True phantom dependencies stop resolving**, because packages realpath into the cache and
   the hidden `node_modules/.bun/node_modules/` layer is no longer on their resolution path.
   Declare the dependency, or set `globalStore = false`.
4. **The store grows** as new versions and peer-dependency combinations land. `bun pm cache rm`
   clears it, and breaks every project linked into it until each runs `bun install` again: ask
   first, and never run it to refresh stale registry metadata (`bun update <pkg>` does that).

> **Reference**: `node_modules/bun-types/docs/pm/global-store.mdx` and `pm/isolated-installs.mdx`

## Self-Contained Workspaces (Hoisted Linker)

Under the hoisted linker, shared dependencies live in the root `node_modules`. Tools that
walk, prune, and repackage one workspace's `node_modules` (Electron packagers, serverless
bundlers) expect every dependency under it. Mark the workspace self-contained from the root
`package.json`, or with Yarn's key in the workspace's own file:

```json
{
  "workspaces": {
    "packages": ["apps/*", "packages/*"],
    "selfContained": ["apps/desktop"]
  }
}
```

```json
{ "name": "desktop", "installConfig": { "hoistingLimits": "workspaces" } }
```

Entries are workspace paths or package names. `bun install` then hoists nothing that
workspace depends on, directly or transitively, above `apps/desktop/node_modules`, and
materializes those packages as real copies instead of cache hardlinks, so a tool rewriting
them cannot touch the cache. Other workspaces keep hoisting to the root. The lockfile does not
record the setting -- Bun reads it from `package.json` on every install, `--frozen-lockfile`
included -- and it has no effect under the isolated linker.

## Dependency Overrides

npm's nested form, yarn's `a/b`, and pnpm's `a>b` all work, and an override can be scoped to a
version range. Lockfiles using nested or version-scoped overrides are written as
`lockfileVersion: 3`, which **Bun 1.3 cannot read** (`install-and-lockfile.md`, Lockfile).

```json
{
  "overrides": {
    "express": { "qs": "6.13.0" },
    "lodash@<4.17.21": "4.17.21"
  }
}
```

> **Reference**: `node_modules/bun-types/docs/pm/overrides.mdx`

## Package Extensions

Some packages import a dependency they never declare, which fails under the isolated linker.
`packageExtensions` in the root `package.json` adds the missing entry instead of patching or
forking the package -- the same format pnpm and Yarn use, and Bun carries the setting over when it
migrates a `pnpm-lock.yaml` or `yarn.lock`:

```json
{
  "packageExtensions": {
    "legacy-plugin@2": { "dependencies": { "lodash": "^4.17.21" } },
    "react-redux@7": { "peerDependencies": { "react": "*" } }
  }
}
```

The key is a package name with an optional version range; the extension is recorded in `bun.lock`,
and the extended package lists the added dependency there as if it had declared it.

> **Reference**: `node_modules/bun-types/docs/pm/package-extensions.mdx`
