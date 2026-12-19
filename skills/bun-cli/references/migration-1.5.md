# Bun 1.4 to 1.5: CLI, Package Manager, and Test Runner Changes

**For a repo or CI pipeline written against 1.4.x.** The topic references describe 1.5; this
file lists what changed under existing code and what to edit. Runtime and API changes
(`Bun.serve()` production default, `fetch`, sockets, Windows native addons): the `bun-api`
skill's `references/migration-1.5.md`. Coming from before 1.4.5: read `migration-1.4.md`, Version
Guide, first. Items marked (notes) are from the release notes and were not reproduced on 1.5.0.

## Added in 1.5

| Addition | Detail |
|---|---|
| `bun lint`: 1,048 rules, reads ESLint / oxlint config, `--fix`, type-aware rules | `linting.md` |
| `bun compile` / `--aot`: ahead-of-time machine code (experimental) | `aot-compiler.md` |
| `bun build --dts`, `--library`; loaders `binary`, `base64`, `dataurl`, `copy`, `empty`, `local-css`, `global-css`; `--css-target`, `--drop-labels`, `--legal-comments`, `--line-limit`, `--input-sourcemaps`; glob entry points; `import.meta.glob`, `import source`, `with { type: "bytes" }` | `bundling.md` |
| Vitest and `@jest/globals` imports without the package; `bun test --environment`, `--globals`, `--isolate=modules`, `--files-from`, `--reporter-junit-suites`; `vi.hoisted`, automock, `*Async` fake timers | `testing.md`, `test-api.md` |
| `bun check -i`, `--force`, `--no-follow-imports`, `@list.txt`, `--aot`, `--explain`, `--runExternalCode` | `type-checking.md` |
| `--compile --target windows-arm64`, `--trim` | `executables.md` |
| Happy Eyeballs connections in `bun install`; `bun upgrade` without `unzip` or PowerShell | `install-and-lockfile.md` |

## Most Likely to Bite

| Change | Symptom | Fix |
|---|---|---|
| **`bun build` builds for production** whatever `NODE_ENV` says, `--watch` included; `--env` inlines `.env.production` even with `NODE_ENV=test` | Dev-only React warnings, `jsxDEV` and `if (process.env.NODE_ENV !== "production")` branches vanish from dev and test bundles | `--development` / `development: true`; `--define process.env.NODE_ENV:'"test"'`; `--env-file` for another file. `--react-fast-refresh` and `"jsx": "react-jsxdev"` need `--development` (notes) |
| **`Bun.serve()` runs in production** unless `--hot` / `--watch`; `NODE_ENV=development` does not switch it | No error page, no HMR, minified HTML imports in `bun server.ts` | `"dev": "bun --hot server.ts"`; keep `NODE_ENV=production` on deploy for `.env` selection |
| **Async assertions return a promise**: `.resolves`, `.rejects`, async `toThrow()` | Code after an unawaited assertion runs first; ordering-dependent tests fail | `await expect(p).resolves.toBe(x)` |
| **`vi.mock()` / `jest.mock()` are hoisted** above imports, and the mock exports only what the factory returns | `No "x" export is defined on the mock`; a factory reading a top-level variable sees `undefined` | Spread `await importOriginal()` / `jest.requireActual()`; wrap shared values in `vi.hoisted()`. `mock.module()` is not hoisted |
| **Mocks, spies and fake timers end with their test file** | A mock set up in one file no longer applies in the next | Put shared setup in a `--preload` file |
| **`"vitest"` imports behave like Vitest**: first test parameter is the context, mocks cleared before each test, a function returned from `beforeEach` is teardown | A `done`-style test passes at return, and its late `expect` fails whichever test runs then; mock call counts reset; `beforeEach(() => fn.mockClear())` calls the mock | Return a promise, or import from `bun:test` for the old semantics; use a block body in hooks |
| **CSS targets Chrome 111, Edge 111, Firefox 114, Safari 16.4**; `light-dark()` and `:dir()` are never polyfilled | `oklch()`, logical properties and media ranges ship unconverted | `--css-target chrome80,safari14`, `cssTarget`, `[serve.static] cssTarget` (a pre-built server ignores bunfig: pass the flag) |
| **A top-level `await` that cannot settle exits 13** | A script kept alive by `await new Promise(() => {})` exits | `setInterval(() => {}, 60_000)` |
| **`bun check` is TypeScript 7.1**, default `target` `es2026`, writes `tsconfig.bun-check.tsbuildinfo` under `incremental` / `composite` | New errors (TS2344 in distributive conditional types, notes); a stray tsbuildinfo in `git status` | Fix or suppress; add `*.tsbuildinfo` to `.gitignore`; `--force` on untrusted code |
| **JSX options given to Bun win over `tsconfig.json`** (bunfig, `--jsx-*`, `Bun.build()`, HTML imports) | Output switches JSX runtime, e.g. React where tsconfig says Preact | Delete the option Bun used to ignore |
| **Bundled `import * as ns` objects are read-only** | `TypeError` on `ns.x = 1` at run time; a computed-key write is a build error | Stop writing through the namespace; `--deprecated-namespace-object-setters` is temporary |
| **Plugin `onResolve({ namespace })` matches the importer's namespace** | A `namespace: "file"` callback misses imports from virtual modules; `args.namespace` is not always `"file"` | Omit `namespace` to see every import |
| **`--compile` executables embed the full runtime** | 139.5 MB for hello world on macOS arm64 | `--trim` (71.5 MB), or `bun compile --trim` (20.2 MB) |
| **`fork("./worker.js")` in an executable runs that file** (notes) | A self-forking executable starts the worker file instead of itself | `fork(process.argv[1])` to start the program again |
| **A flag's value is never a command**: `bun --cwd build server.ts` runs `server.ts` | `bun --cwd publish install` fails with `Can't tell what to run` | `--cwd=publish` |
| **`bun build` refuses to overwrite an input file**; your own CSS with a nested `@import` or Sass-style `&-suffix` fails (notes) | `Refusing to overwrite input file` | `--allow-overwrite` / `allowOverwrite: true`; fix the CSS |

## Smaller Changes

### bun test

- Every file: `vi.fn()` / `vi.spyOn()` follow Vitest (`mockReset()` restores the original
  implementation; `jest.fn()` / `mock()` reset to `undefined`); two different functions are never
  `toEqual`; `expect.stringMatching("a.c")` is a RegExp; sync `advanceTimersByTime()` runs no
  promise callbacks between timers; `vi.mock(path)` without a factory automocks.
- Every file (notes): a non-top-level `vi.mock()` no longer replaces an already loaded package;
  libraries in `node_modules` see the real package, not one mocked with `vi.mock()` (use
  `mock.module()`); modules that import a mock are re-evaluated per file;
  `advanceTimersByTime(0)` keeps the clock; a second `useFakeTimers()` drops pending timers; fake
  timers skip `node:timers`; `runAllTimers()` with a `setInterval` throws after 100,000 timers
  (`jest`) or 10,000 (`vi`); `test.failing` fails on an uncaught exception; DOM elements compare
  with `isEqualNode()`; `toBeCloseTo()` keeps `Infinity` and `-Infinity` apart;
  `import.meta.env` is not `process.env`.
- Snapshots and `-t` filters (notes): `test.each` titles use Vitest's format under Vitest
  imports, `%o` prints no JSON, `%p` prints on one line, `expect.any(URL)` prints `Any<URL>`, no
  extra `Response {}`. Run `bun test --update-snapshots` once and review the diff.
- Under Vitest imports (notes): `afterEach` / `afterAll` run in reverse order, hook timeout 10 s,
  no `jest` global (Testing Library's `waitFor` needs `shouldAdvanceTime: true`),
  `vi.useFakeTimers()` fakes `setImmediate`.
- `@vitest-environment` / `@jest-environment` comments are honored; `bun test ./a .` and
  `bun test ../` include the current directory; `--parallel` workers honor runtime flags (notes).

### CLI

- `bun check`, `bun fmt`, `bun lint`, `bun compile` are built in; a script, file or binary of that
  name still wins (`type-checking.md`, A Script Named Like the Command Shadows It).
- `bun build --dts` was ignored; it now type checks and needs `--outdir`.
- `bun -c=<path>` loads that file (1.4.x ignored the path); `--use-openssl-ca` drops the bundled
  roots (1.4.x ignored it).
- The entry point starts once the last `--preload` has loaded, like `node --import`: `await`
  async setup inside the preload.
- `bun check` reports errors it missed for named files and under `isolatedDeclarations`.
- `bun fmt` keeps CRLF in TOML under `endOfLine = "auto"`; a Prettier plugin that only adds a
  language no longer stops other files from formatting.
- On macOS and Linux `\` is part of a file name (`require("./sub\\x.js")` no longer finds
  `sub/x.js`); more invalid JavaScript is a syntax error (`((a)) => 1`, `new a?.()`), even in
  code that never runs (notes).
- Bun's shell, and `package.json` scripts on Windows: `A=1 cmd` scopes `A` to that command; an
  unclosed quote is an error. Windows `bun run` / `bunx` quote bin arguments more strictly (notes).

### Bundler and Plugins (notes)

- Output bytes and hashed file names change; compressed bytes (`bun pm pack` shasum) change.
- `--keep-names` really keeps names (minified bundles grow 11-12%); `--define` wins over
  `--env`, also replaces `a["b"]` / `a?.b`, and an unquoted `this` / `import.meta` value is code.
- `--external` works on Node built-ins in browser builds; `--outfile --sourcemap` writes to the
  requested path; stylesheets add a `.css.map` to `outputs`; map `sources` are relative to the
  map; the metafile lists assets.
- `--no-bundle` keeps the hashbang, applies `--banner`, writes a source map, copies non-JS entry
  points to `--outdir`.
- The longest extension picks the loader (`.module.css` beats `.css`); one file imported with two
  `with { type }` values is two modules; entry directives (`"use client"`) print at the top,
  directives in imported files are dropped; top-level `this` in an ES module is `undefined`.
- Inside a dependency, an installed package beats a project file matched only through `baseUrl`
  or `"*"` in `paths`; the `module-sync` export condition applies.
- CommonJS entries with `--format=iife` and CommonJS scripts on an HTML page now run.
- A server bundle with `react-dom` but external `react` needs `NODE_ENV=production` at run time.
- Plugins: returned `errors` fail the build; CSS `url()` has `args.kind` `"url-token"`;
  `resolveDir` from `onLoad` is honored; a failing async `setup()` / `onStart()` rejects
  `Bun.build()`.
- Macros run on their own thread, load once per process, see no program globals, plugins,
  `process.env` edits or `Bun.build()` `define`; a macro returning an `Error` fails the build.

### CSS (notes)

`border`, `transition` and `font` longhands are no longer merged; CSS modules export `@keyframes`
names and not names only in `:global(...)`; `@media screen and {` is a build error; unitless
lengths (`width: 10`) no longer get `px`; declarations after a nested rule keep their position and
`@import` keeps `@layer` order (either can change which rule wins); `calc(100% / 3)` stays a
division.

### HTML Imports and the Dev Server (notes)

`process.env.NODE_ENV` in pages is the server's mode; pages use the process's `.env` values
(`--env-file` / `--no-env-file` apply); `server.reload()` cannot switch mode; the `app` option and
`{ dir, style }` routes throw outside development; a top-level `let` / `const` read before
initialization is `undefined` in the dev server.

### Package Manager

- Tarball URL dependencies get `.npmrc` credentials ahead of the URL's; some malformed tarballs
  no longer install; `.env` files are listed only with `--verbose`; `BUN_INSTALL` must be
  absolute for global directories; `--backend symlink` links the configured cache path, not its
  real path; `bun pm diff` labels fewer changes `formatting only` (notes).
- Connections try one address every 250 ms; `BUN_CONFIG_CONNECT_ATTEMPT_DELAY_MS=0` restores
  1.4's up-to-four-at-once (notes).
- Carried from 1.4.x and easy to miss (notes): Linux installs only your libc's native build
  (`--libc musl` or `'*'` for a copied `node_modules`); `file:` folders are hard-linked once
  (`link:./dir` for live edits); `"trustedDependencies": []` disables the default list;
  `--frozen-lockfile` fails on a direct dependency locked outside its range; `bun add <name>` links
  a same-named workspace; `bun patch` places hunks by context and fails on a hunk that does not
  apply; git dependencies need Git 2.24+.

## Known Issues in 1.5.0

Where 1.5.0 differs from its own docs, types or release notes, each reproduced on 1.5.0
(macOS arm64, 2026-12-19). On a new patch release, re-run each repro before re-pinning: drop a
fixed one here and in its topic file, and name the fix in the Version Guide row.

1. **`--compile` with `--target=node`, or `--target=browser` and a non-HTML entry, builds a native
   executable and exits 0.** Docs: both are unsupported. Repro:
   `bun build --compile --target=browser ./app.tsx --outfile app.html && file app.html` (Mach-O).
   Instead: an HTML entry (`executables.md`, Browser Target). Issue: none found.
2. **`mock.module()` and `jest.doMock()` on an already loaded module keep the exports the factory
   left out.** Docs: such an export is `undefined`. Repro: import `* as m`, then
   `mock.module('./m.ts', () => ({ a }))`; `m.b` is still the real one. Instead: return every
   export the test reads (`test-api.md`, Module Mocks). Issue: none found.
3. **`env: 'disable'` means three things.** `Bun.build({ env: 'disable' })` inlines `NODE_ENV`; CLI
   `--env=disable` leaves `process.env.NODE_ENV`, which throws in a browser; the CLI default,
   documented as `disable`, inlines it. Repro: `bun build a.ts` vs `bun build a.ts --env=disable`
   on `console.log(process.env.NODE_ENV)`. Instead: omit `--env=disable` for browser bundles
   (`bundling.md`). Issue: https://github.com/oven-sh/bun/issues/19508 (the API side).
4. **`--dts` on the default `browser` target drops `<entry>.aot.ts`** (a warning) when the entry
   imports a Node built-in: the stub fails the `.aot.ts` type check. Docs: one per entry.
   Instead: `--target=node` or `--library`. Related:
   https://github.com/oven-sh/bun/issues/51166 (the check ignores `types: ["node"]`).

## Fixed in 1.5.0

Upgrade rather than work around these (notes):

- **`bun check`**: false TS2322 (XState `snapshot.matches()`, mapped types over `NoInfer`), TS2345
  (ten or more nested conditional types), TS7022 / TS2358 (narrowing loops), TS2741 (spread
  intersection of classes), TS6133 (assignment inside `if`); missing TS7053 reported; TS2312 and
  circularity errors no longer depend on the thread count.
- **`bun fmt`**: no result-changing parentheses in `x || a + b as number * c`; import sorting
  keeps multi-line `//` license headers; no stylesheet truncation after an unclosed `(` in
  `@media`; no extra carriage returns in CRLF CSS.
- **`bun test`**: every `test.each` placeholder filled; a load error no longer drops the next
  file's tests; a late `done()` no longer passes a retried failure; hooks inside
  `AsyncLocalStorage.run()` no longer time out; `--parallel` honors `--config`; `toEqual()` is
  order-independent; `toBePositive()` / `toBeNegative()` / `toBeInteger()` exact;
  `jest.clearAllTimers()` works with real timers; `--changed --watch` handles more than nine
  files; lcov leaves no temp files.
- **Bundler**: `base64` / `dataurl` loaders no longer emit empty strings; `import Bun from "bun"`
  works with `--format=cjs|iife`; `export *` waits for a module with top-level `await`; `using` in
  loops; minified non-ASCII names before `of` / `instanceof`; JSX options kept when an `onResolve`
  plugin returns nothing; CSS rules with only custom properties no longer dropped.
- **Dev server**: circular imports no longer `null`; unchanged modules not re-run on hot update;
  standard decorators work; stylesheets survive a build error.
- **Package manager**: no `Truncated tar archive` failures; installs work on HFS+, exFAT, FAT32
  and a Windows drive root; no 100% CPU while lifecycle scripts queue; isolated installs exit
  non-zero when a download fails; `bun update <name> -r` updates `npm:` alias ranges;
  `bun run --parallel` stops the rest when one fails; `"workspaces"` accepts `packages\*`.
