# Standalone Executables and Bytecode

> `bun build --help` is authoritative for flags. Concepts:
> `node_modules/bun-types/docs/bundler/` (`executables.mdx`, `bytecode.mdx`,
> `standalone-html.mdx`). Every other `bun build` flag: `bundling.md`. 1.4 changes:
> `migration-1.4.md`.

## Standalone Executables (--compile)

Create self-contained executables that include Bun runtime.

```bash
bun build --compile [flags] <entrypoint>
```

### Compile-Specific Flags

| Flag | Description |
|---|---|
| `--compile` | Create standalone executable (implies `--production`) |
| `--target platform` | Cross-compile target (see below) |
| `--outfile name` | Output executable name |
| `--minify` | Minify bundled code |
| `--asset path` | Embed a file or directory, preserving relative paths (v1.4+) |
| `--bytecode`, `--bytecode-depth N` | Embed the bytecode cache in the executable (see Bytecode below); ESM bytecode requires `--compile` |
| `--bytecode-order file[,file]` | Lay the bytecode out by the order file(s) a run wrote via `BUN_BYTECODE_ORDER_OUT`; requires `--compile --bytecode` (v1.4.3+) |
| `--compile-jit-policy N` | Start the executable with JIT tier-up thresholds scaled by `N` (default `1`, normal); pair with `Bun.unsafe.setJITPolicy(1)` (v1.4.3+) |
| `--compile-exec-argv args` | Prepend arguments to the executable's `execArgv` |
| `--compile-executable-path path` | Use a local Bun binary instead of downloading one when cross-compiling (v1.3.6+) |
| `--compile-autoload-tsconfig` | Re-enable runtime `tsconfig.json` loading (**off by default since v1.3.4**) |
| `--compile-autoload-package-json` | Re-enable runtime `package.json` loading (**off by default since v1.3.4**) |
| `--no-compile-autoload-dotenv` | Disable `.env` autoloading (on by default) |
| `--no-compile-autoload-bunfig` | Disable `bunfig.toml` autoloading (on by default) |
| `--windows-icon`, `--windows-title`, `--windows-publisher`, `--windows-version`, `--windows-description`, `--windows-copyright`, `--windows-hide-console` | Windows executable metadata |

**Changed in v1.3.4:** compiled binaries no longer auto-load `tsconfig.json` or `package.json`
from the runtime working directory, so a binary can no longer pick up unrelated config from
wherever it happens to run. `.env` and `bunfig.toml` still auto-load.

**Changed in v1.4.4 -- `=strict` executables run only the code they embed.** Built with
`--compile-exec-argv="--disallow-code-generation-from-strings=strict"`, an executable refuses to
`import()`, `require()`, or start a `Worker` from a JavaScript or TypeScript file on disk -- even a
file it just wrote, which 1.4.3 ran -- and exits on `--preload` in `BUN_OPTIONS`. JSON, TOML, YAML,
and SQLite files on disk still load; `.txt` and `.md` imports from disk are refused -- read text
with `Bun.file()`, and bundle any code that must run into the executable
(`running-and-execution.md`).

### Startup Tuning (v1.4.3+)

`--compile --bytecode` executables start faster in 1.4.3 on their own: ESM builds embed a
pre-resolved module graph and load every bundled module in one pass (a ~2,300-module CLI: 698 ms
to 579 ms to its first prompt). Two opt-in steps go further.

**Profile-guided bytecode layout.** Record which functions a real run uses, then rebuild so that
bytecode sits together at the front of the file, and the executable reads and decodes less of
itself (one large CLI: cold start 1.01 s to 0.53 s):

```bash
bun build --compile --bytecode ./cli.ts --outfile myapp
BUN_BYTECODE_ORDER_OUT=myapp.order ./myapp --help      # run it the way users do; written on exit
bun build --compile --bytecode --bytecode-order=myapp.order ./cli.ts --outfile myapp
```

```typescript
await Bun.build({
  entrypoints: ['./cli.ts'],
  bytecode: true,
  compile: { outfile: './myapp', bytecodeOrder: './myapp.order' },   // false/null = no profile
})
```

- Functions are matched by a hash of their syntax, not by name or position, so an older
  profile still applies -- commit or cache it. Changed functions go right after the recorded
  ones, and one profile works for every `--target`.
- `--bytecode-order=interactive.order,oneshot.order` covers several ways of starting the app,
  most common first. `%p` in `BUN_BYTECODE_ORDER_OUT` becomes the process id; Workers are
  recorded too.
- Only the layout changes: the program behaves the same and builds stay reproducible.
  `bytecodeOrderStats()` from `bun:jsc` returns `{ hot, cold, unknown, ... }` inside such an
  executable (`null` anywhere else) -- a growing `cold` share means record again.

**JIT policy.** Run-once startup code rarely pays back JIT compilation. `--compile-jit-policy N`
(`compile: { jitPolicy: N }`) scales the tier-up thresholds so that code stays in the
interpreter; restore the normal policy once the app is interactive:

```typescript
await renderFirstScreen()
Bun.unsafe.setJITPolicy(1)   // a finite number >= 1; RangeError below 1
```

### Embedding Assets

A file the code reads by path is not in the executable unless the build embeds it -- `Bun.file()`
finds nothing at `import.meta.dir` (`/$bunfs/root`) otherwise. `--asset` (v1.4+) embeds a file or
a whole directory with original filenames, so `path.join(import.meta.dir, ...)` resolves the same
as on disk.

```bash
bun build ./build/index.js --compile \
  --asset ./build/client --asset ./build/prerendered \
  --outfile server
```

For one file, import it: `with { type: 'file' }` embeds it and yields its `/$bunfs/` path.

```typescript
import dataPath from './data.json' with { type: 'file' }
const data = await Bun.file(dataPath).json()
```

`node:fs` treats `/$bunfs/` as a real directory tree -- `existsSync`, `statSync`, `lstatSync`,
`accessSync`, `readdirSync`, and `fs.promises.readdir` (including `withFileTypes` and
`recursive`) all work on embedded paths. Static file servers that enumerate a directory at
startup run unmodified inside the binary.

Check whether you are inside one with `Bun.isStandaloneExecutable` (v1.4+) -- unlike
`Bun.embeddedFiles.length > 0`, reading it allocates nothing.

### Cross-Compilation Targets

```bash
bun build --compile --target bun-linux-x64 ./app.ts
bun build --compile --target bun-linux-arm64 ./app.ts
bun build --compile --target bun-darwin-x64 ./app.ts
bun build --compile --target bun-darwin-arm64 ./app.ts
bun build --compile --target bun-windows-x64 ./app.ts
```

On Linux (v1.3.12+), the runtime is embedded via a dedicated `.bun` ELF section instead of being read from `/proc/self/exe`, which allows execute-only (non-readable) standalone binaries.

Cross-compiling with `--bytecode` works for every target as of v1.4.1, `bun-windows-x64` from
macOS or Linux included. The bytecode cache format is identical on all platforms, so builds are
byte-identical.

Bun's runtime also ships native first-party builds for FreeBSD and Android (v1.3.14+), alongside Linux, macOS, and Windows -- these are runtime platforms, not `--compile` targets.

### Browser Target (v1.3.10+)

Compile to a self-contained HTML file that runs in the browser:

```bash
bun build --compile --target=browser ./app.tsx --outfile ./dist/app.html
```

Produces a single HTML file with all JS/CSS inlined -- useful for distributing single-file web apps. As of v1.3.13, file-loader assets (images, fonts) are also inlined as data URIs, so the output is truly self-contained.

## Bytecode

| Flag | Description |
|---|---|
| `--bytecode` | Write a `.jsc` bytecode cache next to the output (`--target bun`); CommonJS output by default and needs no `--compile`. ES modules (`--format=esm`) need `--compile`, since v1.3.9 -- enabling top-level await, `import.meta`, dynamic imports, and code splitting, where bytecode used to force CommonJS. About 3x the source size as of v1.4.1 |
| `--bytecode-depth N` | Compile only the top N nesting levels ahead of time; `0` is top-level only, deeper functions compile on first call. `bytecodeDepth` in `Bun.build()` with `bytecode: true` (v1.4.1+) |
| `--no-optimize-bytecode` | Skip JavaScriptCore's build-time optimization passes over the generated bytecode. `optimize: { bytecode: false }` in `Bun.build()` (v1.4.3+) |

```bash
bun build ./index.ts --target=bun --bytecode --outdir=./dist          # dist/index.js + dist/index.js.jsc
bun build ./cli.ts --compile --bytecode --format=esm --outfile=mycli  # ESM bytecode: --compile required
```

