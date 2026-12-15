# Managing Dependencies

> `bun <command> --help` is authoritative for flags. Concepts and behavior:
> `node_modules/bun-types/docs/pm/**/*.mdx`. `bun install`, the lockfile, CI caches and lifecycle
> scripts: `install-and-lockfile.md`. Workspaces, catalogs, linkers, overrides and
> `packageExtensions`: `workspaces-and-layout.md`. 1.4 changes: `migration-1.4.md`.

## bun add

Add one or more packages.

```bash
bun add [flags] pkg [@version] [pkg2...]
```

| Flag | Description |
|---|---|
| `-d, -D, --dev` | Add to devDependencies; moves a package another group lists (v1.4.4+; it stayed put before) |
| `--optional` | Add to optionalDependencies (moves, like `-d`) |
| `--peer` | Add to peerDependencies (moves, like `-d`) |
| `--save-prod` | Add to dependencies, moving it from another group (v1.4.4+) |
| `-g, --global` | Install globally; binaries land in `~/.bun/bin/` |
| `-E, --exact` | Pin the installed version: `pkg@7` writes `7.0.0` (v1.4.4+; 1.4.3 wrote `7`) |
| `--no-save` | Don't update package.json |
| `--trust` | Run lifecycle scripts for this package |
| `--verbose` | Verbose logging |
| `--cwd path` | Set working directory |
| `-F, --filter pattern` | Add in specific workspace(s) -- edits that workspace, not the root (v1.4+) |
| `--catalog[=NAME]` | Add the resolved version to the root catalog and depend on it as `catalog:` (v1.4+) |
| `--only-missing` | Skip packages already in package.json |

In a workspace whose default catalog already lists the package, a plain `bun add <pkg>` writes
`catalog:` rather than a version range (v1.4+).

A deprecated direct dependency prints `warn: deprecated rimraf@3.0.2: <message>` (v1.4.4+;
`--verbose` adds transitive ones). Resolution prefers non-deprecated versions, and `bun add pkg`
skips a deprecated `latest`; versions already in `bun.lock` change only on `bun update`
(release notes).

### Version Specifiers

```bash
bun add pkg                  # Latest
bun add pkg@1.2.3            # Exact
bun add pkg@^1.2.0           # Compatible
bun add pkg@~1.2.0           # Patch-level
bun add pkg@latest           # Latest tag
bun add pkg@next             # Next tag
bun add user/repo            # GitHub
bun add https://example.com/pkg.tgz  # Tarball URL
bun add ./local-pkg          # Local path
bun add file:./local-pkg     # Local path (explicit)
```

`"name": "link:./dir"` in `package.json` (v1.4.4+) symlinks a directory, relative to the
`package.json` that declares it, without registering it through `bun link`. The directory needs
no `package.json`, and its own dependencies are not installed -- use `file:` or a workspace for
that. Only the root, a workspace, a `file:` directory they depend on, or a top-level `overrides` /
`resolutions` entry may use a path; `bun install` fails when a registry, git, or tarball package
declares one. `link:name` without a path still means a package registered with `bun link`. Bun
1.4.3 failed a `link:` path with `failed to resolve`.

## bun remove

Remove one or more packages.

```bash
bun remove pkg [pkg2...] [flags]
```

| Flag | Description |
|---|---|
| `-g, --global` | Remove globally |
| `--cwd path` | Set working directory |
| `--filter pattern` | Remove from specific workspace(s) |

## bun update

Update packages to latest compatible versions.

```bash
bun update [pkg] [flags]
```

| Flag | Description |
|---|---|
| `-L, --latest` | Update to latest, ignoring semver ranges |
| `-F, --filter pattern` | Update in specific workspace(s); repeatable, `!name` excludes (v1.4+) |
| `-r, --recursive` | Update every workspace and write each `package.json` (v1.4+) |
| `-i, --interactive` | Pick packages from a list (exits 1 with a non-TTY stdin) |
| `-d, --dev` | Only devDependencies |
| `--no-optional` | Skip optionalDependencies |
| `-E, --exact` | Write exact versions instead of ranges |
| `-p, --production` | Only `dependencies` and `optionalDependencies` (v1.4+ meaning) |
| `--depth 0` | Only the `package.json` entries of the workspace you run it in; transitive dependencies keep their locked versions, except one an updated direct dependency's new range no longer allows. `0` is the only accepted value (v1.4.4+) |
| `--cwd path` | Set working directory |

```bash
bun update                     # every dependency within its declared range
bun update --depth 0           # direct dependencies only, the pre-1.4 scope (v1.4.4+); a transitive one
                               # still moves if the updated direct dependency's range excludes its lock
bun update zod                 # every copy of zod, transitive ones included (v1.4+)
bun update '@types/*' --latest # glob patterns
bun update --recursive --latest
bun update --filter 'pkg-*' --filter '!pkg-c'
```

**Changed in 1.4:** `bun update` re-resolves transitive dependencies, not only what
`package.json` names, and `bun update <name>` **exits 1** when nothing depends on `<name>`
(it used to add the package). With no package names it also rewrites the root `catalog` and
`catalogs` entries, leaving `catalog:` references in workspace `package.json` files in place.

## bun outdated

Show packages with newer versions available.

```bash
bun outdated [pkg] [flags]
```

| Flag | Description |
|---|---|
| `-F, --filter pattern` | Check specific workspace(s); repeatable (v1.4+) |
| `--cwd path` | Set working directory |

Output columns: Package, Current, Update (semver-compatible), Latest, Workspace.

As of v1.4.4, `bun outdated a b` lists packages matching either pattern (1.4.3 required both),
`!pattern` excludes, and a dependency ahead of the `latest` tag is listed when `bun update` would
change it (release notes).

## bun audit

Check for known vulnerabilities.

```bash
bun audit [flags]
```

| Flag | Description |
|---|---|
| `--audit-level` | Minimum severity: `low`, `moderate`, `high`, `critical` (**not** `--level`) |
| `--ignore` | Ignore an advisory by GHSA or numeric ID (repeatable) |
| `--json` | JSON output |
| `-p, --production` | Skip packages only devDependencies need (alias `--prod`; v1.4.4+) |
| `--omit dev\|optional\|peer` | Skip packages only those dependency types need; repeatable (v1.4.4+) |
| `--cwd path` | Set working directory |

### bun audit fix (v1.4+)

Upgrades vulnerable packages to the lowest safe version that still satisfies every dependent's
range, then installs. `package.json` changes only when an exact pin has to move.

```bash
bun audit fix                  # apply fixes
bun audit fix --dry-run        # preview
bun audit fix --latest         # also apply fixes your declared ranges exclude, rewriting them
```

Fixes blocked by a dependent's range are reported rather than forced. As of v1.4.4 it also
reports and rewrites an `overrides` rule that pins a package to a vulnerable version (release
notes).

## bun dedupe (v1.4+)

Removes duplicate versions from `bun.lock` by re-resolving ranges onto versions already in the
lockfile, then installs. Never edits `package.json`.

```bash
bun dedupe
bun dedupe --check             # CI gate: exit 1 if removable duplicates exist, change nothing
bun dedupe --dry-run           # print what would be removed
bun dedupe --lockfile-only     # rewrite bun.lock without installing
bun dedupe --frozen-lockfile   # fail instead of rewriting
```

## bun prune (v1.4+)

Removes packages from `node_modules` that are no longer in `bun.lock`.

```bash
bun prune
bun prune --production         # also remove packages only devDependencies need (alias --prod)
bun prune --omit optional
bun prune --dry-run
bun prune --check                  # CI gate: exit 1 if anything is removable, delete nothing (v1.4.4+)
bun prune --os linux --cpu arm64   # prune for another platform
bun prune --filter 'pkg-*'         # only the matching workspaces' node_modules
```

Build with devDependencies and ship without them (`bun prune --production` in a Docker build
stage): `install-and-lockfile.md`, Build With devDependencies, Ship Without.

## bun why

Explains why a package is in the tree.

```bash
bun why react
bun why "@types/*" --depth 2
bun why "*-lodash" --top       # top-level dependents only
```

## bun info

Show package metadata from the registry.

```bash
bun info pkg                    # Show package info
bun info pkg versions           # List all published versions
bun info pkg version            # Show latest version
bun info pkg description        # Show description
bun info pkg dependencies       # Show dependencies
bun info pkg version license    # Several properties: version = "7.0.0" / license = "MIT" (v1.4.4+)
bun info pkg maintainers[0].name   # npm view paths (v1.4.4+)
```

Bun 1.4.3 printed only the first of several properties. As of v1.4.4, `bun info` works outside a
project, retries failed requests like `bun install`, and a missing dist-tag (`pkg@nope`) is an
error listing the available tags instead of a silent `latest` (release notes).

## bun link

Create/use local package links for development.

```bash
bun link               # Register current package as linkable
bun link pkg-name      # Symlink a registered package into node_modules; package.json is untouched
bun link --save pkg-name   # Also add "pkg-name": "link:pkg-name" to package.json
bun unlink             # Unregister current package
```

`bun link <name>` has never edited `package.json`; the 1.4.3 help wrongly listed `--save` as the
default. `--dry-run` takes effect on `bun link` and `bun unlink` as of v1.4.4 -- before, both
accepted it and still wrote (release notes). On 1.4.4 and 1.4.5 even a bare `bun link --dry-run` prints
`dry run: would link "<name>"` and registers nothing, although the shipped `snippets/cli/link.mdx`
says the flag has no effect on that form; check the output before relying on either. For a
directory in the repository, prefer a `link:./path` dependency (see Version Specifiers).

## bun patch

Patch installed packages (modifies in node_modules, persists via patchedDependencies).

```bash
bun patch pkg[@version]         # Start patching (extracts to temp dir)
bun patch --commit patch-dir    # Apply and record patch
```

Patches stored in `patches/` directory, recorded in package.json `patchedDependencies`.

## bun pm

Package manager utilities.

```bash
bun pm ls [--all]       # List installed packages (alias: bun list)
bun pm ls --trusted     # Only packages allowed to run lifecycle scripts (v1.4+)
bun pm ls react zod     # Every installed copy of these packages (v1.4.4+; also --prod, --omit, --depth=0)
bun pm why <pkg>        # Dependency tree explaining why a package is installed
bun pm bin [-g]         # Print the bin directory
bun pm hash             # Print lockfile hash (for CI caching)
bun pm hash-string      # Print the string used to hash the lockfile
bun pm hash-print       # Print the hash stored in the lockfile
bun pm cache            # Show global cache directory
bun pm cache rm         # Clear global cache, the global virtual store, and cached bunx packages
bun pm cache rm --dry-run          # What rm would delete (v1.4.4+)
bun pm cache prune [--max-age 30]  # Drop cached packages older than 30 days, or N with --max-age; --dry-run lists them (v1.4.4+)
bun pm cache pack <file>           # The cache entries bun.lock needs, as one file (v1.4.4+)
bun pm cache unpack <file>         # Restore them, adding only what is missing (v1.4.4+)
bun pm fetch            # Download every locked package into the cache only (v1.4.4+)
bun pm pack [--dry-run] [--destination dir] [--gzip-level 0-9]  # Create tarball
bun pm licenses         # Group dependencies by license (v1.4+)
bun pm diff <pkg>       # Diff two versions of a package (v1.4+)
bun pm scan             # Scan lockfile packages -- requires a security scanner in bunfig.toml
bun pm version [patch|minor|major|...]  # Bump package.json version and tag
bun pm pkg get|set|delete|fix           # Read/write package.json fields
bun pm view pkg version license         # Registry metadata; several properties (v1.4.4+)
bun pm whoami           # Current npm username
bun pm default-trusted  # Show default trusted dependencies
bun pm untrusted        # Show packages with blocked scripts
bun pm trust [pkg...] [--all]   # Trust packages (allow lifecycle scripts)
bun pm trust --all --dry-run    # Print the scripts that would run; change nothing (v1.4.4+)
bun pm migrate          # Migrate from npm/yarn/pnpm lockfile without installing
```

`bun pm licenses` takes `--json`, `--prod`, `--dev`, `--long`, and `--filter <pattern>`.

`bun pm fetch` and `bun pm cache pack` / `unpack` in Dockerfiles and CI, with what the fetch
layer must copy and how to keep registry tokens out of the image: `install-and-lockfile.md`,
Offline Installs and CI Caches.

**Changed in 1.4.4:** `bun pm pkg set` takes arrays and bracketed keys
(`keywords[]=cli`, `exports[./package.json]=./package.json`); `bun pm version <increment>` computes
what `npm version` does (`1.0.0-rc.1` plus `major` is `1.0.0`) and sets `$npm_old_version` /
`$npm_new_version` for its scripts; and `--dry-run` takes effect on `bun pm version`,
`bun pm cache rm`, `bun pm trust`, `bun pm pkg`, and `bun pm migrate`, which wrote their changes
regardless before (release notes).

`bun pm diff` (v1.4+) is not listed in `bun pm --help` but works. It leads with a summary --
files changed, new install scripts, and new imports of `child_process`, `fs`, `net`, or `vm` --
then the diff, with minified files expanded and formatting-only changes skipped:

```bash
bun pm diff react                     # lockfile version -> latest
bun pm diff react@18.2.0 19.0.0       # two published versions
bun pm diff ./vendored-pkg pkg@2.1.0  # a folder against a published version
bun pm diff react-dom@18.2.0 18.3.1 '*.min.js'
```

## bun publish

Publish package to npm registry.

```bash
bun publish [flags]
```

| Flag | Description |
|---|---|
| `--dry-run` | Preview without publishing |
| `--tag name` | Publish with dist-tag (default: latest) |
| `--access public/restricted` | Set package access level |
| `--otp code` | One-time password for 2FA |
| `--auth-type legacy/web` | Auth type |
| `--registry url` | Custom registry URL |
| `-r, --recursive` | Publish every workspace package not on the registry yet, dependencies first (v1.4.4+) |
| `-F, --filter pattern` | Publish only the matching workspace packages (v1.4.4+) |

There is no `--token` flag: 1.4.4 and later exit 1 with `bun publish has no --token flag`. The token comes from `NPM_CONFIG_TOKEN` or an `.npmrc` `_authToken` line (`pm/cli/publish.mdx`).

Since v1.3.14, `bun publish` auto-detects the package `README` and sends its contents as npm registry metadata.

```bash
bun publish --recursive --dry-run   # what each workspace would publish, in dependency order
bun publish --recursive --quiet     # skipped <name>: private / already on the registry
bun publish --filter '@acme/*'
```

`--recursive` packs every package before it publishes the first. Private packages are skipped,
and so -- per the release notes -- are versions already on the registry, so it is safe to re-run
after a partial failure.

**Changed in 1.4.4:**

- A prerelease version (`2.0.0-beta.1`) without `--tag` or `publishConfig.tag` fails with
  `prerelease needs a tag: 2.0.0-beta.1 would become "latest"`, as in npm 11. Pass `--tag next`,
  or `--tag latest` to mean it.
- `publishConfig.registry` and `publishConfig["@scope:registry"]` choose the registry, and
  `workspace:` / `catalog:` versions come from the `package.json` files rather than a possibly stale
  `bun.lock` (release notes).
- `--provenance`, `publishConfig.provenance`, and `NPM_CONFIG_PROVENANCE` are errors until Bun can
  generate provenance; 1.4.3 ignored them and published without it (release notes).

