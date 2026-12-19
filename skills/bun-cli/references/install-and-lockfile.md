# Installing, the Lockfile, and CI Caches

> `bun install --help` is authoritative for flags. Concepts:
> `node_modules/bun-types/docs/pm/` (`cli/install.mdx`, `lockfile.mdx`, `scopes-registries.mdx`,
> `npmrc.mdx`, `lifecycle.mdx`, `cli/pm.mdx`); moving a project over:
> `guides/install/from-npm-install-to-bun-install.mdx`. Linkers, workspaces, overrides:
> `workspaces-and-layout.md`.

## bun install

| Flag | Description |
|---|---|
| `--frozen-lockfile` | Fail if `bun.lock` would change (CI); also when a direct dependency is locked outside its range. `bun ci` is the same. **With no lockfile at all it installs from `package.json`, writes none, and exits 0**: check in CI that `bun.lock` exists |
| `--dry-run` | Write nothing, run no lifecycle scripts |
| `--production`, `--omit dev\|optional\|peer` | Skip devDependencies; skip a dependency type |
| `--lockfile-only` | Write the lockfile, install nothing |
| `--no-save` | Leave `package.json` and the lockfile alone |
| `--force` | Reinstall everything |
| `--ignore-scripts` | No lifecycle scripts at all, the project's included |
| `--trust` | Run lifecycle scripts of new dependencies |
| `--concurrent-scripts N`, `--network-concurrency N` | Parallel lifecycle scripts; network requests (default 64) |
| `--linker hoisted\|isolated` | Layout; default from the lockfile's `configVersion` (`workspaces-and-layout.md`) |
| `--backend clonefile\|hardlink\|clonefile_each_dir\|copyfile\|symlink` | How files land: `clonefile` (macOS default), `hardlink` (Linux/Windows default), `copyfile` (fallback); `symlink` links to the configured cache path and needs `--preserve-symlinks` at run time |
| `--offline`, `--prefer-offline` | Never touch the network (a missing required package fails by name; an uncached optional one is skipped); or cached manifests regardless of age |
| `--minimum-release-age 3d` | Only versions at least this old (`90m`, `12 hours`, `2 weeks`; a number is seconds) |
| `--minimum-release-age-excludes list` | Exempt names, or one `name@version`; replaces the bunfig list |
| `--cpu`, `--os`, `--libc glibc\|musl\|*` | Another platform's optional dependencies: `--libc musl` installs an Alpine image's native packages from a glibc machine |
| `--cafile path`, `--ca pem`, `--use-system-ca` | Trust for registry requests (also bunfig `cafile`, `NODE_EXTRA_CA_CERTS`) |
| `--env-file path`, `--no-env-file` | Env for config and lifecycle scripts; every package manager command takes them |
| `-a, --analyze file` | Install what the given files import, found with the bundler |
| `--only-missing` | Add to `package.json` only if absent |
| `--verbose` | Also deprecated transitive dependencies, out-of-range peers, loaded `.env` files |
| `-g`, `--cwd`, `--config`, `--cache-dir`, `--no-cache`, `--no-verify`, `--silent`, `--no-progress` | As named |

- **Unknown flags exit 1**, typos included (`bun install has no --frozen-lockfil flag.`), on
  `install`, `ci`, `add`, `remove`, `update` and `bunx`. Flags of other package managers with a
  Bun equivalent are translated; ones without are skipped with their value:

  | Flag | Bun equivalent |
  |---|---|
  | `--immutable` | `--frozen-lockfile` |
  | `--package-lock-only` | `--lockfile-only` |
  | `--save-dev`, `--save-exact`, `--save-optional`, `--save-peer`, `--save-catalog` | `--dev`, `--exact`, `--optional`, `--peer`, `--catalog` |
  | `--no-optional`, `--ignore-optional`; `--only=production` | `--omit=optional`; `--omit=dev` |
  | `--location=global` | `--global` |
  | `--shamefully-hoist`, `--node-linker=hoisted`, `--install-strategy=hoisted` | `--linker=hoisted` |
  | `--node-linker=isolated`, `--install-strategy=linked` | `--linker=isolated` |

- **Retries:** a connection error, 5xx, 429 or 408 is retried five times after 50, 100, 200,
  400 and 800 ms (20% jitter, `Retry-After` honored up to 60 s); `bun publish` never retries an
  upload. Tune with `BUN_CONFIG_HTTP_RETRY_BACKOFF=250` (first wait, ms; `0` = immediate) and
  `BUN_CONFIG_HTTP_RETRY_COUNT=8`.
- **Connections** try each resolved address 250 ms apart and remember the one that worked
  (v1.5+); `BUN_CONFIG_CONNECT_ATTEMPT_DELAY_MS=0` restores 1.4's up-to-four-at-once attempts.
- **Private CA:** a root that signs an intermediate despite `pathlen:0` or `CA:FALSE`, or has a
  `clientAuth`-only extended key usage or an unknown critical extension, fails with
  `INVALID_PURPOSE` (or `PATH_LENGTH_EXCEEDED`, `UNHANDLED_CRITICAL_EXTENSION`)
  `downloading package manifest <pkg>`. Reissue the root rather than disabling verification.
- **Tarball URL dependencies** get the credentials configured in `.npmrc`, ahead of any in the
  URL (v1.5+). Tarballs are read like npm reads them, so some malformed ones no longer install.
- Linux installs only the native build for your libc; for a `node_modules` copied into another
  image, pass `--libc musl` or `--libc '*'`.

## Peer Dependencies

Peers resolve like pnpm. A peer that the project, the workspace or an ancestor of the package
depends on uses that version, even out of range. Otherwise all packages with that peer share one
version satisfying all of them, installed one first, then the newest; when none satisfies all,
each takes an installed version in its range, or shares the others' rather than adding a copy.
Versions in `bun.lock` stay: remove and re-add a package to re-resolve its peer. `--verbose`
lists peers that ended out of range.

## Lockfile

- `bun.lock` (text, JSONC) is the default; `bun.lockb` is legacy binary. Do not keep either next
  to `package-lock.json`.
- Convert `bun.lockb` keeping the pins: back it up, then
  `bun install --save-text-lockfile --frozen-lockfile --lockfile-only` (writes `bun.lock`,
  removes `bun.lockb`). Deleting it first re-resolves from the ranges.
- `bun install` migrates `npm-shrinkwrap.json`, `package-lock.json` (v2-4), `yarn.lock` (Yarn 1
  and Berry; all or nothing, with the reason printed) and `pnpm-lock.yaml`, in that order.
  `--frozen-lockfile` on a project with only a foreign lockfile migrates in memory and writes
  nothing: run `bun install` or `bun pm migrate` to commit a `bun.lock`.
- `bun install --frozen-lockfile --dry-run` validates the lockfile without installing; a failure
  names the dependency (`is-odd was added`, `is-number changed from ^6.0.0 to ^7.0.0`). Edits that
  keep every locked version (`^1.0.0` to `>=1.0.0`, moving between groups) pass.

| Field | Meaning |
|---|---|
| `lockfileVersion` | Format: `2` for a lockfile Bun 1.4+ creates, `3` once nested or version-scoped overrides exist; an existing `1` stays `1` until then. **Bun 1.3 reads only `0` and `1`**: check every CI pin before committing |
| `configVersion` | Install defaults: `1` for lockfiles created on Bun 1.3.2+ or migrated from pnpm, `0` for older ones and npm or yarn migrations. The linker follows it, not the Bun version, so an upgrade never relayouts a project |

GitHub and tarball dependencies carry a SHA-512 hash like npm packages. Lockfile v2 also requires
an integrity hash for an npm package resolved outside the configured registry and validates git
entries against path traversal.

## Offline Installs and CI Caches

`--offline` fits CI jobs that restore `~/.bun/install/cache` and air-gapped machines. Installs
fetch only what they place (not `--production`-skipped groups or other platforms' optional
packages), so warm an `--offline` cache with an install that places the same packages on the same
platform; otherwise `--offline: "left-pad" is not in the cache`. An uncached optional package (a
platform's native build) is skipped without an error, so the install passes without it.

```dockerfile
COPY package.json bun.lock ./
RUN bun pm fetch                         # download what bun.lock pins; no node_modules, no scripts
COPY . .
RUN bun install --offline --frozen-lockfile
```

`bun pm fetch` takes `--dry-run`, `--os` / `--cpu`, `-g`. The fetch layer must also copy the
registry settings (`bunfig.toml`, `.npmrc`: the cache is keyed by registry host), patch files and
local tarballs the lockfile names, and workspaces the root depends on with `workspace:`.

**Keep tokens out of the image:** write `.npmrc` as `//npm.pkg.github.com/:_authToken=${NPM_TOKEN}`
and pass the value as a build secret:

```dockerfile
COPY package.json bun.lock .npmrc ./
RUN --mount=type=secret,id=npm_token,env=NPM_TOKEN bun pm fetch
```

Between CI runners: `bun pm cache pack .ci/bun-cache.pack` after an install,
`bun pm cache unpack .ci/bun-cache.pack` before the next (adds what is missing; rejects a corrupt
pack). Ship without devDependencies: `bun install --frozen-lockfile`, build, then
`bun prune --production`.

## Lifecycle Scripts

Dependencies' lifecycle scripts (`postinstall`, ...) run only for `trustedDependencies`.
`bun pm untrusted` lists the blocked ones, `bun pm ls --trusted` the allowed ones, `bun pm trust`
allows one (a write: ask first).

```json
{
  "trustedDependencies": ["esbuild"],
  "nativeDependencies": ["esbuild"],
  "ignoreScripts": ["sharp"]
}
```

- `trustedDependencies`: exact names. Bun's built-in default list covers npm-registry packages
  only, so a `file:`, `link:`, `git:` or `github:` dependency named `esbuild` inherits nothing.
  `[]` disables the default list; an aliased package is trusted by its real name.
- `nativeDependencies`: for packages shipping per-platform binaries as `optionalDependencies`,
  Bun links the right binary instead of running `postinstall`
  (`BUN_FEATURE_FLAG_DISABLE_NATIVE_DEPENDENCY_LINKER=1` turns it off).
- `ignoreScripts`: never run this package's scripts, even when trusted
  (`BUN_FEATURE_FLAG_DISABLE_IGNORE_SCRIPTS=1` turns it off).
