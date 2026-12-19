# Managing Dependencies

> `bun <command> --help` is authoritative for flags. Concepts:
> `node_modules/bun-types/docs/pm/**/*.mdx`. `bun install`, the lockfile, CI caches and lifecycle
> scripts: `install-and-lockfile.md`. Workspaces, catalogs, linkers, overrides and
> `packageExtensions`: `workspaces-and-layout.md`.

## bun add / remove

```bash
bun add zod                       # latest; also pkg@1.2.3, pkg@^1.2.0, pkg@next
bun add -d typescript             # devDependencies; moves a package another group lists
bun add -E zod@4                  # exact: writes 4.x.y, not 4
bun add --filter api zod          # in the matching workspaces, not the root
bun add --catalog react           # resolved version into the root catalog, depend on "catalog:"
bun add user/repo                 # GitHub; also https://.../pkg.tgz, ./local-pkg, file:./local-pkg
bun add -g serve                  # global; binaries in ~/.bun/bin/
bun remove zod --filter api
```

Other flags: `--optional`, `--peer`, `--save-prod` (each moves the package into that group),
`--no-save`, `--trust` (run its lifecycle scripts), `--only-missing`. In a workspace whose default
catalog lists the package, a plain `bun add <pkg>` writes `catalog:`. `bun add <name>` links a
workspace of that name instead of downloading. A deprecated direct dependency warns
(`warn: deprecated rimraf@3.0.2: ...`), and resolution prefers non-deprecated versions.

**`"name": "link:./dir"`** symlinks a directory relative to the declaring `package.json`, without
`bun link`; the directory needs no `package.json` and its dependencies are not installed (use
`file:` or a workspace for that). Only the root, a workspace, a `file:` directory they depend on,
or a top-level `overrides` / `resolutions` entry may use a path. `link:name` without a path is a
package registered with `bun link`. `file:` folders are hard-linked and installed once: use
`link:` for live edits.

## bun update / outdated

```bash
bun update                       # every dependency within its range, transitive ones included
bun update --depth 0             # direct dependencies only (a transitive one moves if its lock leaves the new range)
bun update zod                   # every copy of zod; exits 1 when nothing depends on it
bun update '@types/*' --latest   # ignore ranges, rewrite them
bun update -r --latest           # every workspace's package.json (npm: aliases too)
bun update --filter 'pkg-*' --filter '!pkg-c'
bun update -i                    # pick from a list; exits 1 without a TTY
bun outdated                     # Package, Current, Update, Latest, Workspace
bun outdated zod 'eslint*' '!eslint-plugin-x' --filter api
```

`bun update` flags: `-d` (devDependencies only), `-p` (`dependencies` and
`optionalDependencies` only), `--no-optional`, `-E`. With no names it also rewrites the root
`catalog` / `catalogs` entries, leaving `catalog:` references in place. `bun outdated a b` lists
packages matching either pattern and shows a dependency ahead of `latest` when `bun update` would
change it.

## bun audit

```bash
bun audit
bun audit --audit-level high      # NOT --level
bun audit --prod --json           # skip what only devDependencies need; --omit dev|optional|peer
bun audit --ignore GHSA-xxxx-xxxx-xxxx
bun audit fix --dry-run           # preview
bun audit fix                     # lowest safe version every dependent's range allows, then install
bun audit fix --latest            # also fixes the declared ranges exclude, rewriting them
```

`audit fix` changes `package.json` only when an exact pin must move, reports fixes a dependent's
range blocks, and rewrites an `overrides` rule that pins a vulnerable version.

## bun dedupe / prune / why / info

```bash
bun dedupe --check                # CI gate: exit 1 if duplicates are removable; changes nothing
bun dedupe                        # re-resolve onto versions in bun.lock, install; never edits package.json
bun prune --check                 # CI gate: exit 1 if node_modules holds packages bun.lock lacks
bun prune --production            # also what only devDependencies need (--omit, --os/--cpu, --filter)
bun why react                     # why a package is installed; "@types/*" --depth 2; --top
bun info zod version license      # registry metadata, several properties; npm view paths (maintainers[0].name)
bun info zod versions
```

`bun info` works outside a project, retries like `bun install`, and fails on a missing dist-tag
with the available tags listed.

## bun link / patch

```bash
bun link                  # register the current package
bun link pkg-name         # symlink a registered package; package.json untouched (--save adds link:pkg-name)
bun unlink
bun patch zod             # prepare node_modules/zod for editing
bun patch --commit node_modules/zod   # write patches/zod@x.y.z.patch, record patchedDependencies
```

A patch hunk is placed by its context; a hunk that does not apply fails the install. For a
directory in the repository, prefer a `link:./path` dependency over `bun link`.

## bun pm

```bash
bun pm ls [--all] [--trusted] [--prod]  # tree; bun pm ls react zod: every installed copy
bun pm bin [-g]
bun pm hash                       # lockfile hash for CI cache keys
bun pm cache [rm|prune] [--dry-run]     # path; clear; drop packages unused for 30 days (--max-age N)
bun pm cache pack|unpack <file>   # CI cache transfer (install-and-lockfile.md)
bun pm fetch                      # download what bun.lock pins, install nothing
bun pm pack [--dry-run] [--destination dir] [--gzip-level 0-9] [--quiet]
bun pm licenses [--json] [--prod|--dev] [--long] [--filter p]
bun pm diff react@18.2.0 19.0.0   # also: pkg (locked -> latest), ./folder pkg@2.1.0, axios@1.6.0:lib 1.6.1
bun pm version patch              # npm version semantics; sets $npm_old_version/$npm_new_version
bun pm pkg get|set|delete|fix     # set takes keywords[]=cli and exports[./package.json]=./package.json
bun pm view pkg version           # prefer bun info
bun pm untrusted | default-trusted | trust <names> [--all] [--dry-run]
bun pm migrate                    # another manager's lockfile to bun.lock, no install
bun pm scan                       # needs install.security.scanner in bunfig.toml
bun pm whoami
```

`bun pm diff` leads with a summary (files changed, new install scripts, new imports of
`child_process`, `fs`, `net`, `vm`), expands minified files and skips formatting-only changes;
`--stat`, `--name-only`, `-U n`, `--json`. `--dry-run` works on `cache rm`, `trust`, `version`,
`pkg` and `migrate`. Packed tarballs and their shasum change across Bun releases (new compressor,
v1.5+).

## bun publish

```bash
bun publish --dry-run
bun publish --tag next                 # required for a prerelease such as 2.0.0-beta.1
bun publish --access public            # with 2FA, Bun opens npm's web login (--auth-type web) for the user
bun publish --recursive --dry-run      # every workspace package, dependencies first
bun publish --filter '@acme/*'
cd dist && bun publish                 # after bun build --library (bundling.md)
```

- No `--token` flag (exit 1): the token comes from `NPM_CONFIG_TOKEN` or an `.npmrc`
  `_authToken` line.
- **Never ask for a one-time password or pass `--otp` yourself.** A 2FA publish is the user's
  step: they run `bun publish` (Claude Code: `! bun publish`) and finish the web login.
- `--recursive` packs everything before publishing anything, skips private packages and versions
  already on the registry, so a re-run after a partial failure is safe.
- `publishConfig.registry` / `publishConfig["@scope:registry"]` choose the registry; `workspace:`
  and `catalog:` versions come from the `package.json` files. The README goes up as metadata.
- `--provenance`, `publishConfig.provenance` and `NPM_CONFIG_PROVENANCE` are errors: Bun cannot
  generate provenance yet.
