# Bun 1.3 to 1.4: CLI, Package Manager, and Test Runner Changes

**What changed under existing projects.** Bun's shipped docs describe the current state only --
this file is for upgrading a repo or a CI pipeline written against 1.3.x, plus the 1.4.1 and
1.4.2 changes at the end; 1.4.3 and 1.4.4 are in `migration-1.4.3.md` and `migration-1.4.4.md`.
Runtime and API changes live in the `bun-api` skill's `references/migration-1.4.md`.

Run `bun --version` first. On 1.3.x the pre-1.4 behavior still holds. Upgrading to 1.5: `migration-1.5.md`.

## Version Guide: 1.4.x

| Release | Adds | Changes under existing projects | Upgrade to it when |
|---|---|---|---|
| **1.4.0** (2026-08-20) | `bun audit fix`, `bun dedupe`, `bun prune`, `bun why`, `bun pm licenses` / `diff`, `--filter` on `add` / `remove` / `update`, `--catalog`, `bun test --timings`, `--react-compiler`, `--asset` | `bun.lock` v2 / v3 (Bun 1.3 reads neither), strict-TOML `bunfig.toml`, `bun update` moves transitive dependencies, `resetAllMocks()` drops implementations | You want the 1.4 tooling -- check every CI Bun pin and `bunfig.toml` first |
| **1.4.1** (2026-09-04) | `--offline` / `--prefer-offline`, self-contained workspaces, `--min-chunk-size`, `--bytecode-depth`, `--env-file` from pipes, `--no-ffi-cc` | Fewer, smaller split chunks plus `modulepreload` links (build snapshots change) | Never as a target: its bundler can rename a nested `var` onto a `let`, so Elysia bundles fail to load -- go to 1.4.2 or later |
| **1.4.2** (2026-09-05) | Nothing (bugfix release) | -- | You are on 1.4.1, or `bun install` panics with `range end index out of range` |
| **1.4.3** (2026-10-10) | `bun check` / `--check`, `--bytecode-order`, `--compile-jit-policy`, `[hash9]`-`[hash13]` | Installs cache only what they place (an `--offline` cache needs a full warm-up install), `--disallow-code-generation-from-strings` enforced, `Bun.build({ tsconfig })` honored, `--coverage-reporter` implies `--coverage` | You want type checking without `tsc`, or large `--splitting` builds fail with `Multiple files share the same output path` |
| **1.4.4** (2026-10-22) | `bun fmt`, `bun pm fetch`, `bun pm cache pack` / `unpack` / `prune`, `bun publish --recursive`, `packageExtensions`, `link:./path`, `--libc`, `bun check --no-script`, Yarn Berry lockfile migration | Unknown package-manager flags exit 1 and npm/Yarn/pnpm flags are translated, pnpm-style peer resolution, stricter coverage counts, the hoisted linker removes dependencies dropped from `package.json` | You want a built-in formatter, a Berry migration, `bun install` retries that survive registry blips, or the fixes for 133 closed `bun install` issues -- run CI once to catch flag errors and `coverageThreshold` drops |
| **1.4.5** (2026-11-19) | Nothing (security release; every `--help` matches 1.4.4) | Installs refuse a private registry's root (`--cafile`, bunfig `cafile`, `NODE_EXTRA_CA_CERTS`) whose extensions forbid the chain: `INVALID_PURPOSE` or `PATH_LENGTH_EXCEEDED` `downloading package manifest` (`install-and-lockfile.md`) | Always: it fixes TLS, DNS, and HTTP/3 vulnerabilities -- run one install against a private-CA registry first |

**Default to the newest patch.** Each patch fixes regressions from the ones before it (listed per
release in this file, `migration-1.4.3.md`, and `migration-1.4.4.md`), so
pinning an older "known good" 1.4.x keeps known bugs. Before moving a project up, read the
"Changes under existing projects" column for every release in between: those are the edits an
upgrade can force.

## Most Likely to Bite

1. **A `bun.lock` that 1.4 creates is `lockfileVersion: 2`**, and **`3`** when the project uses
   nested or version-scoped overrides. **Bun 1.3 reads neither** -- only 0 and 1. Check any CI
   job or teammate pinned to 1.3 before committing one. An existing v1 lockfile stays v1 under
   1.4 until such an override appears (`install-and-lockfile.md`, Lockfile).
2. **`bunfig.toml` is strict TOML** and throws `SyntaxError` at startup on unquoted string
   values, missing newlines between key/value pairs, and integers past
   `Number.MAX_SAFE_INTEGER`. `linker = isolated` must become `linker = "isolated"`.
3. **Bun invoked as `node` no longer loads `.env`.** Under `bun --bun`, `bunx --bun`, or a
   `node` symlink, `.env`, `.env.local`, and `.env.{development,production,test}` are skipped,
   matching Node. `bun file.js` still loads them. A `package.json` script that calls `node`
   under `bun --bun run` sees those variables as `undefined` -- pass `--env-file` to `node`.
4. **Node.js 26 is the compatibility target.** `process.versions.modules` is `147`, so any
   package that picks a prebuilt native addon by `NODE_MODULE_VERSION` needs a `147` build.
5. **`bun update` moves transitive dependencies.** It re-resolves every copy of a package,
   including ones your dependencies depend on. `bun update <name>` now **exits 1** when nothing
   depends on `<name>`; it used to add the package.

## Package Manager

- **`--production`/`--prod` on `update`** means "only update `dependencies` and
  `optionalDependencies`". `-i` updates only the interactive selection.
- **`bunfig.toml` overrides `.npmrc`** for the same key. `.npmrc`-only settings such as
  `//host/:_authToken` still attach to registries declared in `bunfig.toml`.
- **`bun install <pkg> --filter x` edits workspace `x`**, not the root. `bun add y --filter x`
  no longer installs a package named `x`, and `add`/`remove --filter '*'` excludes the root.
- **A plain `bun add x` writes `catalog:`** when the workspace's default catalog already lists
  `x`. `bun audit fix` may rewrite exact pins. `--frozen-lockfile --lockfile-only` writes
  nothing when `package.json` changed (exit 1; converting `bun.lockb` with `--save-text-lockfile`
  still writes `bun.lock`), and override or catalog changes fail a frozen install.
- **One-time lockfile churn** on the first install after upgrading for projects with `catalog:`
  peers, dead `pkg@range` override rows, or nested optional-peer placements that differ from a
  fresh resolve.
- **`trustedDependencies` and `--trust` match the exact package name**, not a truncated hash,
  so a package that only collided with an entry's hash no longer runs lifecycle scripts. Entries
  loaded from a legacy `bun.lockb` still match by hash.
- **`bun install --registry <url>` no longer leaks credentials** to a different host, or when
  the URL downgrades from `https://` to `http://`.
- **`workspace:` ranges are honored only in root and workspace `package.json` files.** Inside a
  downloaded package they now fail to resolve like any other unknown range; they used to create
  a workspace package.
- **`patchedDependencies` cache keys are a SHA-1 of the whole patch file**, not a Wyhash of the
  first 16 KiB. Two projects sharing a cache can no longer pick up each other's patched package.
  Existing `node_modules` are re-patched once.
- **`bun init` writes `typescript: ^7`** (was `^5`, or nothing in the React templates), and with
  a non-TTY stdin behaves as `bun init -y` instead of opening the picker. `bun update -i` with a
  non-TTY stdin exits 1 -- use `bun update` or `bun outdated`.
- **`bun feedback` is removed.**

### New Commands and Flags

`bun audit fix` (`--dry-run`, `-L/--latest`, `--ignore`), `bun dedupe` (`--check`, `--dry-run`,
`--lockfile-only`), `bun prune` (`--production`, `--omit`, `--os`, `--cpu`, `--filter`),
`bun pm licenses`, `bun pm diff`, `bun pm scan`, `bun pm ls --trusted`, `bun why`,
`bun add --catalog`, `bun update --recursive`, repeatable `--filter` (with `!` to exclude) on
`update` and `outdated`, `bun install --minimum-release-age`, `--cpu`, `--os`.

`bun audit`'s severity flag is `--audit-level`, not `--level`.

### Install Layout

- **New monorepos default to the isolated linker** and record `configVersion: 1` in `bun.lock`.
  Existing lockfiles are treated as `configVersion: 0` and keep the hoisted linker, so your
  `node_modules` layout does not change on upgrade. Pin `linker = "hoisted"` to opt out.
- **`install.hoist = false`** (v1.4+) disables the isolated linker's hidden
  `node_modules/.bun/node_modules` fallback, so an undeclared `require()` fails with
  `MODULE_NOT_FOUND` instead of resolving through it. Matches pnpm's `hoist`.
- **`publicHoistPattern` and `hoistPattern`** are read from both `bunfig.toml` and `.npmrc`.
- There is **no `hoistAll` setting** -- use `linker`, `hoist`, `hoistPattern`, and
  `publicHoistPattern`.
- The **global virtual store** (`globalStore = true`, requires `linker = "isolated"`) makes
  `node_modules` a tree of symlinks into `~/.bun/install/cache/links/`. See
  `workspaces-and-layout.md`, Global Virtual Store, for the four consequences; the one that
  catches agents is that `find`/`rg` over `node_modules` stop finding anything.

## Test Runner

- **`jest.resetAllMocks()` / `vi.resetAllMocks()` drop mock implementations**, not just call
  history, matching Jest. A `jest.fn(() => 42)` returns `undefined` afterwards and a `spyOn()`
  spy returns `undefined` until `mockRestore()`. Use `clearAllMocks()` for history only.
- **`expect().toContain()` compares with `===`**, not `Object.is`. `expect([-0]).toContain(0)`
  passes; `expect([NaN]).toContain(NaN)` fails. `toBe()` and `toContainEqual()` are unchanged.
- **`--parallel` implies `--isolate`.** Pass `--no-isolate` to let each worker reuse one global
  and module registry across the files it runs.
- New: `--timings` / `--update-timings`, `--parallel-delay`, `--only-failures`,
  `--pass-with-no-tests`, `--path-ignore-patterns`, `--grep` (alias for `-t`), `--retry N`,
  `--concurrent`, `--randomize`/`--seed`, `--max-concurrency`, `--dots`.
- `bun test --isolate` had several 1.3 stability bugs fixed in 1.4: leaked fake timers,
  module-scope subprocesses outliving the file, `process.chdir()` bleeding into the next file,
  leaked handles pinning the previous global, N-API addons pointing at the old global, and a GC
  crash during the swap between files.

## Bundler

- **`bun build --compile` no longer auto-loads `tsconfig.json` or `package.json`** from the
  runtime working directory. Opt back in with `--compile-autoload-tsconfig` and
  `--compile-autoload-package-json`. `.env` and `bunfig.toml` still auto-load.
- **`"jsx": "react-jsx"` emits the production runtime** (`jsx`/`jsxs` from `<pkg>/jsx-runtime`)
  instead of `jsxDEV`. Set `"jsx": "react-jsxdev"` to keep the development runtime.
- **`useDefineForClassFields: false` is now honored**, moving instance field initializers into
  the constructor and dropping declaration-only fields, as tsc does.
- **`--target browser` honors a package's `browser` field for Node builtins** (`"crypto": false`
  or a remap) before falling back to Bun's polyfill.
- **A bundled `import * as ns` namespace enumerates exports in sorted order** -- update
  snapshots that pinned the old order.
- **`--minify` no longer emits a bare `$` identifier**, which shadowed jQuery in classic scripts.
- **`--metafile` sets a bundled import's `path` to the imported file's `inputs` key**, so
  `metafile.inputs[path]` now matches; it was the raw specifier or an absolute path before.
- **An unresolvable `require()`/`require.resolve()`/`await import()` inside `catch`** bundles as
  a runtime throw instead of failing the build with `Could not resolve`.
- New: `--react-compiler`, `--asset`, `--metafile-md`, `--allow-unresolved`,
  `--reject-unresolved`, `--compile-executable-path`, `optimizeImports` and `files` in
  `Bun.build()`, and `--windows-*` executable metadata flags.
- Landed earlier in the 1.3 line but easy to miss: `--bytecode` gained ES module support in
  **v1.3.9** (`--bytecode --format=esm`, requires `--compile`).

## Platform

- **x64 releases ship only the baseline build.** The `-march=haswell` build is gone; the
  `-baseline` download URLs and npm packages still exist and contain the same binary, so install
  scripts and `bun upgrade` keep working. The `CPU lacks AVX support` warning is removed.
- Minimum glibc on Linux drops to 2.17 (RHEL/CentOS 7, Amazon Linux 1); documented minimum
  kernel is 3.10.
- Native FreeBSD (x86_64, aarch64) and Windows ARM64 builds; experimental Android builds. These
  are runtime platforms, not `bun build --compile` targets.
- On Linux, Bun no longer sets `prctl(PR_SET_THP_DISABLE)` at startup, so child processes
  inherit the system transparent-huge-pages setting instead of Bun's.

## 1.4.1

### Package Manager

- **`bun install --offline`** (`[install] offline = true`) makes no network requests and fails
  naming the first uncached package. **`--prefer-offline`** (`[install] prefer = "offline"`)
  uses cached manifests regardless of age and downloads only what is missing.
- **Self-contained workspaces**: `"workspaces": { "packages": [...], "selfContained": [...] }`
  in the root `package.json`, or Yarn's `"installConfig": { "hoistingLimits": "workspaces" }`
  in the workspace, give that workspace a complete, copy-based `node_modules` under the hoisted
  linker. Not recorded in the lockfile; no effect under the isolated linker.
- A no-op install in a monorepo with a shared dependency whose peer is unprovided dropped from
  about 13 s to 20 ms. `bun dedupe`, `bun prune --production`, and `bun pm licenses` print
  clearer output. `bun pm pkg set`, `bun pm version`, `bun pack`, and `bun publish` no longer
  rewrite large integers in exponent form.

### Bundler

- **Code splitting emits fewer, smaller chunks.** Code shared between an entry and its lazy
  routes stays in the entry's chunk (a 40-route test: 219 files to 151), and bindings shared
  between chunks get one bundle-wide name (about 19% smaller). Snapshot tests of build output
  will change.
- **`<link rel="modulepreload">` is emitted by default** with `--splitting --target browser`,
  and each `import()` preloads its transitive chunks. `--no-module-preload` /
  `modulePreload: false` restores plain `import()` calls.
- **`--min-chunk-size=N`** (`minChunkSize`) folds side-effect-free chunks smaller than N source
  bytes into the chunk that loads them. Default `0` (off); `16384` is a good browser value.
- **`require()` of an ES module is a chunk boundary** with `--splitting --target bun`; the call
  stays synchronous. `--no-split-require` / `splitRequire: false` keeps the old inlined output.
- **`export * as` and dynamic `import()` tree-shake.** Unused exports behind namespace
  re-exports and `const { x } = await import(...)` are dropped: `zod` 4.5 shrinks from 375 KB to
  77 KB minified, `effect` 3.22 from 369 KB to 164 KB. A namespace that escapes (passed to a
  function, spread, `Object.keys(ns)`, computed access) keeps everything.
- **Namespace object setters are deprecated.** Bundled `import * as ns` / `export * as ns`
  objects accept `ns.x = 1` silently today and will become getter-only. Opt in now with
  `--no-deprecated-namespace-object-setters` / `deprecatedNamespaceObjectSetters: false`.
- **Nested classes and functions keep their names.** A class `Model` returned from a factory
  reported `.name === "Model2"` when a top-level `Model` existed; it is now `"Model"`.
  `--minify` output is unchanged.
- **Default imports of CommonJS compile to a plain variable** when every export is visible
  (`React.createElement` becomes `$createElement`), including through
  `module.exports = require("./impl")` redirects.
- **1.4.0 regressions fixed:** a default import of a CommonJS `.js`/`.ts` file returned all of
  `module.exports` instead of matching `bun run`; `onResolve` returning `undefined` dropped code
  from `sideEffects: false` packages; unused classes with a computed key (`[TypeId]`) were not
  tree-shaken; `--compile` without `--outfile`/`--outdir` wrote next to the entrypoint instead
  of the working directory; `--compile` from a WSL2 `/mnt/c` path failed with `EACCES`.

### Executables (`--compile`)

- **Bytecode is about 3x the source size instead of 9x**, and compiled executables start about
  20% faster. `--bytecode-depth=N` (`bytecodeDepth`) compiles only the top N nesting levels
  ahead of time; `0` is top-level code only, and functions past the limit compile on first call.
- **Cross-compiling with `--bytecode` works for every target**, including
  `--target=bun-windows-x64` from macOS or Linux. The cache format is identical on all
  platforms, so builds are byte-identical.
- Text imports (`with { type: "text" }`) are embedded once, pre-encoded: a 3 MB text import
  cost about 12 MB of peak memory and now costs about 1 MB.
- `import addon from "./x.node"` no longer throws `__require is not defined` in ESM bundles.
- Compiled executables ignore `NODE_COMPILE_CACHE`.

### Runtime Flags

- **`--env-file` reads pipes, FIFOs, and `/dev/stdin`**: `echo A=1 | bun --env-file=/dev/stdin app.ts`,
  or `bun --env-file=<(op inject -i .env.tpl) app.ts` with a secret-manager CLI that prints
  dotenv lines. The default `.env*` lookup still skips non-regular files.
- **`--no-ffi-cc`** disables `cc()` from `bun:ffi` (`ERR_FFI_CC_DISABLED`); `--no-addons`
  disables it too. Workers inherit both; bake it into an executable with
  `--compile-exec-argv="--no-ffi-cc"`.
- `bun run --filter`, `--workspaces`, `--parallel`, and `--sequential` honor an auto-discovered
  `bunfig.toml`; before 1.4.1 they required `--config`.
- `bun run` re-transpiles a file of 4 KiB or more after `[define]` or `--drop` changes; it
  reused a stale cache before.

### Test Runner

- **`--isolate` no longer leaks between files** that use `mock()`, `spyOn()`, `mock.module()`,
  or `Bun.plugin()`: 80 such files went from 1.6 GB to 215 MB. `process.env.TZ`, proxy, and
  TLS settings no longer carry into later files.
- `jest.useFakeTimers({ now })` and `setSystemTime()` move `performance.timeOrigin` together
  with `Date.now()`.
- Piped stdout (`bun test | pbcopy`) no longer receives ANSI colors when only stderr is a TTY.

## 1.4.2

A bugfix release; no new flags or bunfig keys. Two 1.4.1 regressions are fixed -- upgrade
rather than work around them:

### Bundler

- **`bun build` renamed a nested `var` onto a `let` in the same block** (1.4.1 only). A
  function with `{ let exports2 = {}; var exports = exports2 }` in an inner block came out as
  `var exports2 = exports2`, and the bundle failed to load with
  `SyntaxError: Cannot declare a var variable that shadows a let/const/class variable`. Any
  build importing Elysia hit it. The same renamer bug could also give a `let` the name of a
  function parameter or `catch` binding, which loads but computes wrong values -- so a 1.4.1
  bundle that loads is not proof it is correct. Verified fixed on 1.4.2: the inner binding is
  renamed instead.

### Package Manager

- **`bun install` and `bun add` could panic with `range end index out of range`** when a
  `bun.lockb` or a cached registry manifest stored a package-name hash that did not match the
  name. Fixed in 1.4.2; on an older runtime, delete the cached manifest (`bun pm cache rm`) or
  migrate the binary lockfile to `bun.lock`.

