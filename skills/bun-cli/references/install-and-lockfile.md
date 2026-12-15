# Installing, the Lockfile, and CI Caches

> `bun install --help` is authoritative for flags. Concepts and behavior:
> `node_modules/bun-types/docs/pm/` (`cli/install.mdx`, `lockfile.mdx`, `scopes-registries.mdx`,
> `npmrc.mdx`, `lifecycle.mdx`, `cli/pm.mdx`); moving a project over:
> `guides/install/from-npm-install-to-bun-install.mdx`. Linkers, workspaces, overrides:
> `workspaces-and-layout.md`. 1.4 changes: `migration-1.4.md`.

## bun install

Install all dependencies from package.json.

```bash
bun install [flags]
```

| Flag | Description |
|---|---|
| `--frozen-lockfile` | Error if lockfile is out of date (CI) |
| `--no-save` | Don't update package.json or lockfile |
| `--production` | Skip devDependencies |
| `--dry-run` | List what would be installed; writes nothing and, as of v1.4.4, runs no lifecycle scripts (1.4.3 ran the project's `postinstall`) |
| `--force` | Reinstall all packages |
| `--verbose` | Verbose logging; also lists deprecated transitive dependencies and out-of-range peers (v1.4.4+) |
| `--silent` | No logging |
| `--no-progress` | Disable progress bar |
| `--ignore-scripts` | Skip every lifecycle script -- the project's and trusted dependencies' alike |
| `--trust` | Run lifecycle scripts for new dependencies |
| `--concurrent-scripts N` | Max parallel lifecycle scripts |
| `--backend` | Install backend: `clonefile` (macOS default, macOS-only), `hardlink` (Linux/Windows default), `clonefile_each_dir` (macOS-only), `copyfile` (fallback when the others fail), `symlink` (mostly internal for `file:` deps; needs `--preserve-symlinks` at runtime) |
| `--linker hoisted\|isolated` | Dependency layout. The default comes from the lockfile's `configVersion`, not the Bun version: `isolated` only when `configVersion = 1` **and** the project uses workspaces; `hoisted` otherwise, including every pre-v1.3.2 lockfile (`workspaces-and-layout.md`) |
| `--cwd path` | Set working directory |
| `-g, --global` | Install globally |
| `--config path` | Load specific bunfig.toml |
| `--no-verify` | Skip checksum verification |
| `--no-cache` | Disable package cache |
| `--offline` | Never touch the network; every manifest and tarball must already be cached, a missing one fails by name (v1.4.1+). See Offline Installs and CI Caches |
| `--prefer-offline` | Use cached manifests regardless of age; download only packages not in the cache (v1.4.1+) |
| `--cache-dir path` | Custom cache directory |
| `--omit dev\|optional\|peer` | Exclude a dependency type |
| `--lockfile-only` | Write the lockfile without installing |
| `--minimum-release-age N` | Only install versions at least N old (supply-chain guard). A number is seconds; `90m`, `12 hours`, `3d`, `2 weeks` work as of v1.4.4 |
| `--minimum-release-age-excludes list` | Exempt packages (`typescript`) or single releases (`typescript@5.9.3`); replaces the bunfig list (v1.4.4+) |
| `--cpu`, `--os`, `--libc` | Override architecture / OS / libc (`glibc`, `musl`; `--libc` v1.4.4+) for optional dependencies (`*` for all) -- `--libc musl` installs the native packages of an Alpine image from a glibc machine |
| `--env-file path`, `--no-env-file` | Env files for lifecycle scripts and config; every package manager command takes them (v1.4.4+) |
| `--use-system-ca` | Trust the OS certificate store for registry requests (v1.4.4+ on package manager commands; `NODE_USE_SYSTEM_CA=1` before) |
| `--cafile path`, `--ca pem` | Trust a private registry's CA (also bunfig `cafile`, `NODE_EXTRA_CA_CERTS`). As of v1.4.5 a root that signs an intermediate despite `pathlen:0` or `CA:FALSE`, or carries a `clientAuth`-only extended key usage or an unknown critical extension, fails with `INVALID_PURPOSE downloading package manifest <pkg>` (or `PATH_LENGTH_EXCEEDED`, `UNHANDLED_CRITICAL_EXTENSION`); 1.4.4 trusted it. Reissue the root rather than disabling verification |
| `-a, --analyze` | Install every dependency reachable from the given files, via Bun's bundler |
| `--only-missing` | Only add to package.json if not already present |
| `--network-concurrency N` | Max concurrent network requests (default 64 as of v1.4.4; 48 before) |

Since v1.3.13, `bun install` streams tarballs to disk during download instead of buffering them in memory, so large installs use dramatically less memory.

### Other Package Managers' Flags (v1.4.4+)

`bun install`, `bun ci`, `bun add`, `bun remove`, and `bun update` translate a flag that has a
Bun equivalent, skip one that does not together with its value, and **exit 1 on a flag no package
manager has**, typos included (`error: bun install has no --frozen-lockfil flag.`). Bun 1.4.3 did
none of this: `bun add --save-dev zod` saved to `dependencies`, `bun install --immutable` updated
the lockfile, `--network-timeout 100000` tried to install a package named `100000`, and a mistyped
flag ran a plain install. A CI line carrying a flag 1.4.3 silently ignored can now exit 1.

| Flag | Bun equivalent |
|---|---|
| `--immutable` | `--frozen-lockfile` |
| `--package-lock-only` | `--lockfile-only` |
| `--save-dev`, `--save-exact`, `--save-optional`, `--save-peer` | `--dev`, `--exact`, `--optional`, `--peer` |
| `--save-catalog` | `--catalog` |
| `--no-optional`, `--ignore-optional` | `--omit=optional` |
| `--only=production` | `--omit=dev` |
| `--location=global` | `--global` |
| `--shamefully-hoist`, `--node-linker=hoisted`, `--install-strategy=hoisted` | `--linker=hoisted` |
| `--node-linker=isolated`, `--install-strategy=linked` | `--linker=isolated` |

### Retries (v1.4.4+)

A failed registry request -- a connection error, a 5xx, 429, or 408 -- is retried five times,
waiting 50, 100, 200, 400, and 800 ms with 20% jitter, and honoring `Retry-After` up to 60 s.
That rides out an outage of about 1.5 s; Bun 1.4.3 made all five attempts within about 5 ms.

```bash
BUN_CONFIG_HTTP_RETRY_BACKOFF=250 bun install   # first wait 250 ms: 250, 500, 1000, 2000, 4000
BUN_CONFIG_HTTP_RETRY_BACKOFF=0 bun install     # retry immediately, as before
BUN_CONFIG_HTTP_RETRY_COUNT=8 bun install       # more attempts (default 5)
```

`bun info`, `bun pm view`, `bun pm whoami`, and `bun audit` retry the same way. `bun publish`
never retries an upload (release notes and `pm/cli/install.mdx`).

### Peer Dependencies (Changed in 1.4.4)

Peers resolve much like pnpm. A peer that the project, the workspace, or any ancestor of the
package depends on uses that version, even out of range. Otherwise every package with that peer
shares one version that satisfies all of them, preferring an installed one, then the newest in the
registry; when none satisfies all, each package takes an installed version in its range, or else
shares the others' version rather than installing a second copy. Bun 1.4.3 gave the package
whatever an unrelated dependency installed: with `@modelcontextprotocol/sdk` (which depends on
`express@5`) and `@remix-run/express` (peer `express@^4.20.0`), 1.4.3 resolved `express@5` for both
and 1.4.4 nests `express@4` for the Remix adapter.

Versions already in `bun.lock` do not move -- remove and re-add the package that needs a peer to
re-resolve it -- and `--verbose` lists every peer that ended up out of range. `bun update --latest`
now moves a peer-only dependency in one run; 1.4.3 needed two (release notes).

## Lockfile

- `bun.lock` (text, JSONC format) -- default since Bun v1.2
- `bun.lockb` (binary) -- legacy format
- Don't mix either with `package-lock.json`
- Convert `bun.lockb`: back it up, then `bun install --save-text-lockfile --frozen-lockfile --lockfile-only`
  -- writes `bun.lock` from the pinned versions and removes `bun.lockb`. Deleting it first
  re-resolves from the `package.json` ranges
- `--save-text-lockfile` -- force text format
- `--frozen-lockfile` -- CI mode, errors if lockfile needs changes

**Versioning.** `bun.lock` carries two independent numbers:

| Field | Meaning |
|---|---|
| `lockfileVersion` | Lockfile format. `0` / `1` pre-1.4. A lockfile 1.4 creates -- new project, or converted from `bun.lockb` or another manager -- is **`2`**, and **`3`** once nested or version-scoped overrides exist. 1.4 keeps an existing `1` as `1` (`0` becomes `1`) until such an override appears |
| `configVersion` | Which install defaults apply. `1` for lockfiles created on v1.3.2+, `0` for older ones (and for lockfiles migrated from npm/yarn) |

**Bun 1.3 reads only `lockfileVersion` 0 and 1** and fails on 2 or 3 -- verify no CI job or
teammate is pinned to 1.3 before committing a lockfile 1.4 created or stamped `3`. Version 2 adds
two parse-time checks: an npm package resolved to a tarball outside the configured registry must
carry an integrity hash, and git dependency entries are validated against path traversal; a
`1` lockfile keeps loading without them.

`configVersion` is why upgrading Bun does not silently relayout an existing project: the linker
follows the lockfile, not the binary. `configVersion = 0` (any project) stays hoisted;
`configVersion = 1` is isolated for workspaces and hoisted for single-package projects.

Since v1.3.10, `bun.lock` records a SHA-512 hash for GitHub and tarball dependencies, the way
it always has for npm packages. Existing lockfiles pick the hashes up on the next install.

**Migration (v1.4.4).** `bun install` converts `npm-shrinkwrap.json`, `package-lock.json`
(`lockfileVersion` 2-4), `yarn.lock` -- Yarn v1 and, new in 1.4.4, Yarn 2+ "Berry" -- and
`pnpm-lock.yaml` into `bun.lock`, trying them in that order. The Berry migration is all or
nothing: if a pin cannot be kept (an `exec:` dependency, a registry set only in `.yarnrc.yml`),
Bun prints why and resolves from `package.json` (release notes). `--frozen-lockfile` / `bun ci`
on a project with only a foreign lockfile migrates it in memory and writes nothing; run
`bun install` or `bun pm migrate` to commit a `bun.lock`.

`bun install --frozen-lockfile --dry-run` validates `bun.lock` against `package.json` without
installing (no scripts run as of v1.4.4), and a frozen failure names the dependency that changed
(`is-odd was added`, `is-number changed from ^6.0.0 to ^7.0.0`). Edits that keep every locked
version -- `^1.0.0` to `>=1.0.0`, moving a dependency between groups -- do not fail a frozen
install.

## Offline Installs and CI Caches

`--offline` (v1.4.1+) suits CI jobs that restore `~/.bun/install/cache` and air-gapped machines --
a missing package fails by name (`no cached manifest for 'left-pad'`). `--prefer-offline` skips
the staleness check but still fetches uncached packages. Both have `bunfig.toml` forms:
`[install] offline = true` and `[install] prefer = "offline"`.

**Changed in 1.4.3 -- installs fetch only what they place.** Without a lockfile, `bun install`
and `bun add` skip the tarballs of packages that never land in `node_modules`: groups dropped by
`--production` or `--omit`, other platforms' optional packages, and bundled dependencies
(`npm@10.9.2` from a cold cache: 196 tarballs down to 1). The cache then holds only what was
placed, so a cache warmed by `bun install --production` fails a later full `--offline` install
with `--offline: "left-pad" is not in the cache`. Warm an `--offline` cache with an install
that places at least the same packages, on the same platform.

### Docker Layers: bun pm fetch (v1.4.4+)

`bun pm fetch` downloads every package `bun.lock` pins into the cache and nothing else -- no
`node_modules`, no scripts, no lockfile write -- so the download layer is rebuilt only when
`package.json` or `bun.lock` changes. With a lockfile it downloads only what the cache lacks;
`--dry-run` reports how many packages are missing, `--os` / `--cpu` fetch another platform's
packages, and `-g` fetches for global installs.

```dockerfile
COPY package.json bun.lock ./
RUN bun pm fetch
COPY . .
RUN bun install --offline --frozen-lockfile
```

In a monorepo the root `package.json` and the lockfile cover every workspace, even ones not on
disk yet -- with exceptions the fetch layer must also copy (`pm/cli/pm.mdx`):

- the registry settings in `bunfig.toml` and `.npmrc` -- cache entries are keyed by the
  registry's host, so without them the later `bun install` downloads everything again;
- patch files and local tarballs that the lockfile names;
- any workspace the root `package.json` depends on with `workspace:`.

**Keep registry tokens out of the image.** A copied `.npmrc` holding a literal `_authToken` stays
in the layer and the build cache. Write the token as `${NPM_TOKEN}` in `.npmrc` (`$NPM_TOKEN` in
`bunfig.toml`) and pass its value as a build secret (BuildKit, Dockerfile syntax 1.10+):

```dockerfile
COPY package.json bun.lock .npmrc ./    # .npmrc: //npm.pkg.github.com/:_authToken=${NPM_TOKEN}
RUN --mount=type=secret,id=npm_token,env=NPM_TOKEN bun pm fetch
```

### Moving the Cache Between Runners (v1.4.4+)

`bun pm cache pack <file>` writes the cache entries the lockfile needs into one file, and
`bun pm cache unpack <file>` restores them on another runner, adding only what is missing;
`unpack` rejects a corrupted pack entirely (release notes).

```bash
bun pm cache pack .ci/bun-cache.pack     # after an install
bun pm cache unpack .ci/bun-cache.pack   # next job, before bun install --frozen-lockfile
```

### Build With devDependencies, Ship Without

`bun prune --production` (v1.4+) fits the Docker build stage:

```dockerfile
COPY package.json bun.lock ./
RUN bun install --frozen-lockfile
COPY . .
RUN bun run build
RUN bun prune --production
```

## Lifecycle Scripts

Bun ignores dependencies' lifecycle scripts (`postinstall`, etc.) by default for security: they
run only for packages in `trustedDependencies`. `bun pm untrusted` lists the blocked ones, `bun pm ls --trusted`
the allowed ones, and `bun pm trust` allows them (`package-management.md`, bun pm).

```json
{
  "trustedDependencies": ["esbuild"],
  "nativeDependencies": ["esbuild", "my-custom-package"],
  "ignoreScripts": ["sharp", "another-package"]
}
```

- `trustedDependencies` -- allowlist for lifecycle scripts. Since v1.3.5 Bun's built-in default
  trusted list applies **only to packages from the npm registry**, so a `file:`, `link:`,
  `git:`, or `github:` dependency named `esbuild` inherits nothing from the real esbuild's
  entry -- list it yourself. Since v1.4 entries match the exact package name rather than a
  truncated hash.
- `nativeDependencies` (v1.3.2+) -- for packages shipping prebuilt binaries as per-platform
  `optionalDependencies` (esbuild and `@esbuild/darwin-arm64`), Bun links the right binary
  directly instead of running `postinstall`. Disable with
  `BUN_FEATURE_FLAG_DISABLE_NATIVE_DEPENDENCY_LINKER=1`.
- `ignoreScripts` (v1.3.2+) -- skip a package's lifecycle scripts entirely, even when it is also
  in `trustedDependencies`. Disable with `BUN_FEATURE_FLAG_DISABLE_IGNORE_SCRIPTS=1`.

> **Reference**: `node_modules/bun-types/docs/pm/lifecycle.mdx`
