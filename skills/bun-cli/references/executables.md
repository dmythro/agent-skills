# Standalone Executables and Bytecode

> `bun build --help` is authoritative for flags. Concepts:
> `node_modules/bun-types/docs/compiler/` (`executables.mdx`, `bytecode.mdx`, `size.mdx`; under
> `bundler/` before 1.5). Ahead-of-time compilation (`bun compile`): `aot-compiler.md`. Every
> other `bun build` flag: `bundling.md`.

## bun build --compile

Bundles the code with the Bun runtime into one executable that runs JavaScript on the JIT.
`bun compile` (v1.5+, experimental) compiles to machine code instead; `--no-aot` there equals
this.

```bash
bun build --compile ./cli.ts --outfile myapp
bun build --compile --trim ./cli.ts --outfile myapp          # drop unused Bun/Node APIs (v1.5+, experimental)
bun build --compile --target bun-linux-x64 ./cli.ts --outfile myapp-linux
```

Hello world on macOS arm64, Bun 1.5.0: 139.5 MB; `--trim` 71.5 MB; `bun compile` 53.5 MB;
`bun compile --trim` 20.2 MB. A 1.5 executable embeds the whole `bun` binary, so it is larger
than a 1.4.x one.

| Flag | Description |
|---|---|
| `--target bun-<os>-<arch>[-musl]` | Cross-compile: `linux-x64`, `linux-arm64`, `linux-x64-musl`, `linux-arm64-musl`, `darwin-x64`, `darwin-arm64`, `windows-x64`, `windows-arm64` |
| `--compile-executable-path path` | Use a local Bun binary for the target instead of downloading one |
| `--trim`, `--trim-locales en,de` | Remove the APIs the code never calls (v1.5+); calling one throws `ERR_FEATURE_REMOVED`, importing a removed module (`bun:sqlite`) throws `ERR_MODULE_NOT_FOUND`. `--trim-locales` implies `--trim`, no effect on macOS |
| `--asset path` | Embed a file or directory, keeping relative paths |
| `--compile-exec-argv args` | Prepend to the executable's `execArgv` |
| `--compile-autoload-dotenv` / `--no-...` | `.env` at run time: default on (off for `--aot`) |
| `--compile-autoload-bunfig` / `--no-...` | `bunfig.toml` at run time: default on (off for `--aot` and `--trim`) |
| `--compile-autoload-tsconfig`, `--compile-autoload-package-json` | Off by default |
| `--bytecode`, `--bytecode-depth N`, `--bytecode-order file`, `--compile-jit-policy N` | Startup tuning, below |
| `--disallow-code-generation-from-strings[=strict]` | `eval()` / `new Function()` throw; `strict` runs only the code inside the executable (`running-and-execution.md`) |
| `--windows-icon`, `--windows-title`, `--windows-publisher`, `--windows-version`, `--windows-description`, `--windows-copyright`, `--windows-hide-console` | Windows metadata |

- `process.env.NODE_ENV` is inlined as `"production"` unless `--development`.
- `child_process.fork("./worker.js")` runs that file (v1.5+); 1.4.x started the program again.
  To restart the program: `fork(process.argv[1])`.
- The Linux runtime sits in a `.bun` ELF section, so execute-only binaries work.

## Embedding Assets

A file the code reads by path is not in the executable unless embedded: `Bun.file()` finds
nothing at `import.meta.dir` (`/$bunfs/root`) otherwise.

```bash
bun build ./build/index.js --compile --asset ./build/client --asset ./build/prerendered --outfile server
```

```typescript
import dataPath from './data.json' with { type: 'file' }   // one file: embedded, yields its /$bunfs/ path
const data = await Bun.file(dataPath).json()
```

`node:fs` reads `/$bunfs/` like a directory tree (`existsSync`, `statSync`, `readdirSync`
recursive), so static servers that list a directory at startup run unmodified. Embedded files
are read-only. `Bun.isStandaloneExecutable` tells whether the code runs inside one, without
allocating.

## Startup Tuning

**Bytecode.** `--bytecode` stores precompiled bytecode (about 3x the source size). Without
`--compile` it writes `<out>.jsc` beside CommonJS output (`--target bun`); ES module bytecode
needs `--compile`. `--bytecode-depth N` precompiles only N nesting levels (`0` = top level);
`--no-optimize-bytecode` skips the build-time optimizer. Cross-compiled bytecode is
byte-identical on every target.

```bash
bun build ./index.ts --target=bun --bytecode --outdir=./dist            # dist/index.js + .jsc
bun build ./cli.ts --compile --bytecode --format=esm --outfile=mycli
```

**Profile-guided layout.** Record which functions a real run uses, rebuild with them first
(one CLI: cold start 1.01 s to 0.53 s):

```bash
bun build --compile --bytecode ./cli.ts --outfile myapp
BUN_BYTECODE_ORDER_OUT=myapp.order ./myapp --help      # run it as users do; written on exit
bun build --compile --bytecode --bytecode-order=myapp.order ./cli.ts --outfile myapp
```

Functions match by a hash of their syntax, so an old profile still applies: commit it. Several
files (`a.order,b.order`) cover several start modes, most common first; `%p` in
`BUN_BYTECODE_ORDER_OUT` becomes the process id. `bytecodeOrderStats()` from `bun:jsc` returns
`{ hot, cold, unknown, ... }` inside such an executable: a growing `cold` share means record
again. `Bun.build()`: `bytecode: true, compile: { outfile, bytecodeOrder }`.

**JIT policy.** `--compile-jit-policy N` (`compile: { jitPolicy: N }`) keeps run-once startup
code in the interpreter; call `Bun.unsafe.setJITPolicy(1)` once the app is interactive.

## Browser Target

`bun build --compile --target=browser ./index.html --outfile ./dist/app.html` writes one HTML file
with JS, CSS and file-loader assets inlined. The entry must be HTML: with `./app.tsx` Bun 1.5.0
silently builds a native executable instead.
