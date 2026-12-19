# Ahead-of-Time Compiler (bun compile)

> `bun compile --help` is authoritative. Docs: `https://bun.com/docs/compiler/aot`,
> `compiler/compatibility`, `compiler/types`, `compiler/size` (also under
> `node_modules/bun-types/docs/compiler/`). JIT executables (`bun build --compile`):
> `executables.md`.

`bun compile` (v1.5+, **experimental**) is `bun build --compile --aot`: it type checks, then
compiles JavaScript and TypeScript to machine code and writes one executable that runs without
Bun installed. Types make the code faster (typed object layouts become direct memory loads);
a value that breaks its type takes a slower path with the same result. Gains are largest at
startup and in memory: hello world is 53.5 MB (macOS arm64) against 139.5 MB for
`bun build --compile`; after warm-up, untyped server code can be slower than the JIT (Express
11%, Fastify 20%, release notes).

```bash
bun compile ./server.ts                    # writes ./server; entry defaults to "bin", "module", "main", index.ts
bun compile --outfile my-app ./cli.ts
bun compile rollup                         # the CLI of an installed package
bun compile --explain ./server.ts          # slow-path code, worst first, with a fix for each
bun compile --trim ./server.ts             # drop unused Bun/Node APIs (experimental)
bun compile --no-aot ./server.ts           # JIT executable instead: compare speed, or cross-compile
bun check --aot src/index.ts               # compile errors without building
bun test --aot                             # compile the tests, run the compiled code
bun run --aot src/index.ts                 # the compile checks, then run from source, built-ins read-only
```

```typescript
await Bun.build({ entrypoints: ['./server.ts'], compile: { aot: true, outfile: './server', trim: true } })
```

A `"compile"` script in `package.json` shadows the command; `--no-script` runs the compiler.

## Before Shipping: Differences From bun run

| Area | Compiled program |
|---|---|
| Types | A type error fails the build (exit 1, no executable); JavaScript files are not checked |
| Platform | Builds only for the machine it runs on (Linux, macOS, Windows; x64, arm64); cross-compile with `--no-aot --target ...` |
| Mode | Production unless `--development`; `NODE_ENV`, `BUN_ENV`, `process.platform` and `process.arch` are build-time constants |
| Config at run time | No `.env`, no `bunfig.toml` unless `--compile-autoload-dotenv` / `--compile-autoload-bunfig` |
| Files read at run time | Paths beside the source (`import.meta.dir`, `new URL('./x', import.meta.url)`) fail with `ENOENT` unless embedded with `--asset` (read-only); working-directory and absolute paths read the disk |
| `import()` / `require()` | Only code in the build; a non-constant path compiles every matching file; else `--aot-allow-code-from-disk` (larger, slower) |
| `eval`, `new Function`, `node:vm` | Work, interpreted (slow); `EvalError` when the build cannot see the path to `Function` |
| Built-ins | Most built-in methods cannot be replaced (`TypeError`, build error `TS100014`); module loader hooks do not work |
| Unsupported | Macros, breakpoints, stepping and `debugger` (`--compile-inspector` gives only the console, heap snapshots and CPU profiles: debug the source with `bun --inspect-brk ./app.ts`), `--preload` / `preload`, ShadowRealm, `?raw` / `?url` imports, over 32 GB of objects per thread without `--aot-huge-heap` |
| Packages that do not work | Module-loader hooks: `module-alias`, `tsconfig-paths`, `pirates`, `@babel/register`, `require-in-the-middle`, OpenTelemetry auto-instrumentation; also `core-js` 2, `es5-shim`, `zone.js`, `nock`, `ses`, `tar` 6. `express`, `pino`, `typescript`, `jest-worker` need help finding files (`compiler/libraries`) |
| Errors | `fn.toString()` has no types; `const` read before declaration throws; stack paths are relative to the build folder |

Next.js, Nuxt, Astro and SvelteKit apps compile (`compiler/libraries`, Frameworks). Stay on the
JIT (`--no-aot`) for untyped hot code, `new Function` hot paths, runtime WebAssembly, or a build
on one platform for another.

## Flags

| Flag | Effect |
|---|---|
| `--explain[=json\|guards\|guards-json\|trim\|allocations]` | Report slow paths (default), type guards that can fail, what `--trim` kept and why (`blocked by eval`, `dynamic-import`, ...) |
| `--trim`, `--trim-locales en,de-AT` | Remove unused APIs; a removed one throws `ERR_FEATURE_REMOVED`. `Bun.build()`: `trim: { allow: ['color'], remove: ['sqlite'] }` |
| `--no-compile-runtime` | Write only the compiled program (0.6 MB hello world); run it with `bun --aot-program-file ./app` (first argument, same Bun version). Ten servers share one runtime: 65 MiB against 228 MiB |
| `--no-compile-function-source` | `fn.toString()` returns `[native code]`; smaller |
| `--obfuscate` | Strip function names and source locations into `<outfile>.map`; every `name` is empty |
| `--sourcemap=external` | Keep source locations out of the executable |
| `--aot-record-order`, `--aot-order file` | Profile-guided layout: build a recorder, run it (`BUN_AOT_ORDER_OUT`), rebuild with the file |
| `--compile-in-place` | Load what was not compiled from its path on disk; runs only on the build machine |
| `--aot-harden proof-checks,bounds-checks` | Contain compiler bugs at a speed cost |
| `--disallow-code-generation-from-strings[=strict]` | `eval` / `new Function` throw; also removes the interpreter, shrinking `--trim` output |
| `--asset path`, `--compile-exec-argv`, `--development`, `--outfile` | As in `bun build --compile` |

## Types That Change Code

```typescript
import type { int32 } from 'bun'

function sum(xs: Int32Array): int32 {
  let total: int32 = 0
  for (const x of xs) total = (total + x) | 0   // the build must prove the value fits: `| 0`
  return total
}
```

`int32` is a 4-byte integer in compiled code and a plain `number` everywhere else. It applies
only as the whole type of a variable, field, parameter or return value (inside `int32[]` it is a
`number`); an unprovable store fails the build with `TS100031`.
