# Running and Execution Reference

> `bun --help` and `bun run --help` are authoritative for flags. Concepts:
> `node_modules/bun-types/docs/runtime/` (`environment-variables.mdx`, `watch-mode.mdx`,
> `debugger.mdx`, `repl.mdx`, `bunfig.mdx`) and `docs/pm/bunx.mdx`.

## bun repl

Native REPL, built into the binary since v1.3.10 (it used to download an npm package on first
run). Syntax highlighting, persistent history at `~/.bun_repl_history`, tab completion,
multi-line continuation, `.help`/`.load`/`.save`/`.editor`, top-level `await`, and the `_` /
`_error` variables. Bare object literals need no wrapping parens.

```bash
bun repl
bun repl -e 'console.log(1 + 1)'      # evaluate
bun repl -p '{ a: 1, b: 2 }'          # evaluate and print
bun repl -p 'await fetch("https://bun.sh").then(r => r.status)'
```

`bun --interactive` starts a Node.js-compatible REPL instead.

## bun run

Run package.json scripts or files.

```bash
bun run [flags] <script|file> [args...]
```

| Flag | Description |
|---|---|
| `--watch` | Re-run on file changes |
| `--hot` | Hot reload (preserves application state) |
| `--smol` | Reduce memory usage at the cost of throughput |
| `--silent` | Don't echo script name to stderr |
| `--env-file path` | Load env file(s); repeatable, left takes priority. Pipes, FIFOs, and `/dev/stdin` are accepted (v1.4.1+) |
| `--no-ffi-cc` | Make `cc()` from `bun:ffi` throw `ERR_FFI_CC_DISABLED`; `--no-addons` disables it too (v1.4.1+) |
| `--check` | Type check first; nothing runs on a type error. A file checks itself and its imports; a `package.json` script checks the whole project (v1.4.3+) |
| `--disallow-code-generation-from-strings[=strict]` | Make `eval()` and `new Function()` throw `EvalError`; `=strict` also blocks `node:vm`, `data:` imports, and the other string-to-code paths -- see below (v1.4.3+) |
| `--shell bun\|system` | Which shell to use for scripts (macOS/Linux default: system; Windows: bun) |
| `--bun` | Force Bun runtime instead of Node.js for scripts whose shebang names `node` -- some tools (Next.js) run on Node even under `bun run`; `[run] bun = true` in `bunfig.toml` makes it the default |
| `--cwd path` | Set working directory |
| `--filter pattern` | Run in specific workspace(s) |
| `--if-present` | Don't error if script is missing |
| `--fetch-preconnect url` | Open a connection to a URL while the code loads (not implemented on Windows); there is no `--preconnect`, and `bun` ignores it silently |
| `--no-orphans` | Exit when the parent process dies, then SIGKILL every descendant (Linux/macOS, v1.3.14+) |

### Script Resolution Order

`bun run dev` and `bun dev` both work; the short form needs a name no Bun command uses.
`bun run <name>` tries, in order:
1. package.json `"scripts"`
2. A source file, extension optional (`bun run src/main` finds `src/main.ts`)
3. `node_modules/.bin/` binaries
4. System commands on `PATH` (`bun run` only)

Without `run`, a name with a JS/TS extension is the file even when a script has the same name:
`bun foo.ts` runs the file, `bun run foo.ts` the script. A path starting with `./` or `/` is
always the file.

### Watch vs Hot

- `--watch` -- Kills and restarts the process on file changes. Clean state.
- `--hot` -- Reloads modules in-place without restarting. Preserves global state, open connections, etc. Uses `module.hot` API for cleanup handlers.

Add `--check` (v1.4.3+) to type check before every restart: `bun --watch --check src/index.ts`.
After a type error Bun waits for the next change instead of running the file. `--hot --check`
restarts the process like `--watch`, so the check can run first.

### Pre/Post Scripts

Bun runs `pre<script>` and `post<script>` if they exist:
```json
{
  "scripts": {
    "predev": "echo 'before dev'",
    "dev": "bun run server.ts",
    "postdev": "echo 'after dev'"
  }
}
```

## Direct File Execution

```bash
bun file.ts             # Run TypeScript
bun file.js             # Run JavaScript
bun file.jsx            # Run JSX
bun file.tsx            # Run TSX
bun file.mjs            # Run ESM JavaScript
bun file.cjs            # Run CommonJS JavaScript
bun file.md             # Render Markdown in the terminal (v1.3.12+)
```

Running a `.md` file renders it as ANSI-colored terminal output (via `Bun.markdown.ansi()`) with no JavaScript VM startup overhead -- a fast built-in Markdown viewer.

### Flags for Direct Execution

All flags available when running files directly:

| Flag | Description |
|---|---|
| `--watch` | Re-run on changes |
| `--hot` | Hot reload |
| `--smol` | Reduce memory usage |
| `--env-file path` | Load env file |
| `--preload module` | Preload modules before execution |
| `--inspect` | Enable debugger (WebKit Inspector Protocol, not Chrome DevTools): open the printed `debug.bun.sh` URL, or use the Bun VS Code extension |
| `--inspect-wait` | Wait for debugger before execution |
| `--inspect-brk` | Break on first line |
| `--cpu-prof` | CPU profiling |
| `--cpu-prof-md` | CPU profiling in Markdown format (v1.3.7+) |
| `--heap-prof` | Heap profiling |
| `--heap-prof-md` | Heap profiling in Markdown format (v1.3.7+) |
| `--conditions name` | Custom export conditions |
| `--tsconfig-override path` | Use specific tsconfig.json |
| `--define K=V` | Compile-time defines |
| `--loader .ext=type` | Custom file loaders |
| `--main-fields field1,field2` | Override package.json main fields |
| `--extension-order .ts,.js` | Override module resolution order |
| `--prefer-offline` | Prefer cached packages |
| `--prefer-latest` | Prefer latest packages |
| `--no-install` | Disable auto-install |
| `-e, --eval code` | Evaluate string as script |
| `--print code` | Evaluate and print result |
| `--experimental-http2-fetch` | Offer HTTP/2 (h2) in `fetch()` TLS ALPN (v1.3.14+) |
| `--experimental-http3-fetch` | Honor `Alt-Svc: h3` and upgrade `fetch()` to HTTP/3 (v1.3.14+) |
| `--use-system-ca` | Trust the system's certificate authorities (v1.3.14+) |

Linux `perf` integration: `BUN_JSC_logJITCodeForPerf=1 bun file.ts`.

## bunx

Execute package binaries, auto-installing if needed.

```bash
bunx [flags] <package[@version]> [args...]
```

| Flag | Description |
|---|---|
| `--bun` | Force Bun runtime |
| `--cwd path` | Run the tool in another directory (v1.4.4+) |
| `-p, --package pkg` | Install `pkg`, then run the command with `pkg`'s binaries first in `PATH`, like npx (v1.4.4 semantics) |
| `--env-file path` | Load environment variables for the tool (v1.4.4+) |
| `--minimum-release-age N` | Apply the release-age gate to what `bunx` downloads (v1.4.4+) |
| `--registry url`, `--ca`, `--cafile` | Registry and CA for the download (v1.4.4+) |
| `--trust` | Run lifecycle scripts of the package and all its dependencies (v1.4.4+) |
| `--ignore-scripts` | Run no lifecycle scripts while installing (v1.4.4+) |

Like the package manager commands, `bunx` rejects an unknown flag of its own as of v1.4.4
(`error: bunx has no --frobnicate flag. Flags for the package go after its name.`); 1.4.3
ignored it and ran the tool. Flags after the package name go to the tool.

### Resolution Order

1. Local `node_modules/.bin/`
2. Global cache
3. Auto-install from registry

### Examples

```bash
bunx prettier --write .
bunx --bun next dev
bunx create-react-app my-app
bunx tsc --noEmit
bunx -p typescript tsc --noEmit     # Install typescript, run tsc
bunx cowsay@1.0.0 "hello"          # Specific version
bunx claude                        # Built-in alias for @anthropic-ai/claude-code (v1.3.13+)
```

## bun exec

Run a shell command with Bun's shell (cross-platform).

```bash
bun exec "shell command here"
```

Uses Bun's built-in shell, which works consistently across macOS, Linux, and Windows.

## Zero-Config Frontend Development

Run HTML files directly with Bun for instant frontend development -- no bundler config, no dev server setup.

```bash
bun ./index.html                   # Start dev server for HTML file
bun --hot ./index.html             # With hot module replacement
```

Bun automatically:
- Serves the HTML file with a local dev server
- Transpiles linked JavaScript, TypeScript, JSX, and TSX files
- Processes CSS imports
- Enables Hot Module Replacement (HMR) and React Fast Refresh
- Resolves `node_modules` imports in `<script>` tags

### Example HTML

```html
<!DOCTYPE html>
<html>
<head>
  <link rel="stylesheet" href="./styles.css">
</head>
<body>
  <div id="root"></div>
  <script type="module" src="./app.tsx"></script>
</body>
</html>
```

Running `bun ./index.html` serves this with all linked assets automatically bundled and served. TypeScript and JSX are transpiled on the fly. No `vite.config.ts`, `webpack.config.js`, or any configuration needed.

`--port 3000` and `--host 0.0.0.0` work with a space as of v1.4.4; Bun 1.4.3 ignored them unless
written `--port=3000`, and served on port 3000 regardless.

## Parallel and Sequential Script Execution

Run multiple scripts concurrently or in strict order:

```bash
bun run --parallel build lint typecheck    # Run all three concurrently
bun run --parallel 'build:*'               # Glob-match script names
bun run --parallel --filter '*' build      # Fan out across every workspace
bun run --parallel --no-exit-on-error --filter '*' test   # Keep going past failures
bun run --sequential clean build deploy    # One at a time, same prefixed output
```

Replaces `concurrently` and `npm-run-all`. Each output line is prefixed with the script name,
or `package:script` under `--filter`, and `pre*`/`post*` hooks stay grouped with their main
script so dependency order is preserved.

The flag may also precede `run` (`bun --parallel run build lint`) -- both forms work, but
`bun run --parallel` is the documented one.

## Auto-Install

On by default when there is no `node_modules`: `install.auto` defaults to `"auto"`, so a script run
without one installs its imports on the fly. Values: `"auto"`, `"force"` (even with `node_modules`),
`"fallback"` (local first, then install what is missing), `"disable"`:

```toml
# bunfig.toml -- where downloads must never happen
[install]
auto = "disable"
```

Or per-run: `bun --install=fallback file.ts`

## Environment Loading

Bun auto-loads these files in order of **increasing** precedence -- each one overrides the
values above it:

1. `.env`
2. `.env.{NODE_ENV}` (`.env.production`, `.env.development`, `.env.test`)
3. `.env.local` (not loaded when `NODE_ENV=test`)
4. `.env.{NODE_ENV}.local` (`.env.production.local`, and so on)

Override with `--env-file`:
```bash
bun --env-file .env.staging file.ts
```

Multiple files (left takes priority):
```bash
bun --env-file .env.local --env-file .env file.ts
```

Feed variables from a secret manager without writing them to disk (v1.4.1+). An explicit
`--env-file` accepts process substitution, named pipes, and `/dev/stdin`; the default `.env*`
lookup still skips non-regular files:

```bash
echo A=1 | bun --env-file=/dev/stdin app.ts
bun --env-file=<(op inject -i .env.tpl) app.ts   # 1Password CLI renders .env.tpl to dotenv lines
```

As of v1.4.4, `--env-file`, `--no-env-file`, and `env = false` also work with every package
manager command and `bunx` -- `bun install --env-file ci.env` hands the variables to lifecycle
scripts; 1.4.3 read `ci.env` as a package name and failed with a 404. With `NODE_ENV=development`
or `test`, `bun install` now reads the same `.env` files as `bun run`, not `.env.production`
(release notes).

Disable automatic loading entirely (v1.3.3+) -- useful in production and CI, where variables
come from the environment and a stray `.env` should be ignored. Explicit `--env-file` arguments
are still honored.

```bash
bun --no-env-file server.ts
```

```toml
# bunfig.toml
env = false
```

**Changed in 1.4 -- Bun as `node` skips `.env`.** Under `bun --bun`, `bunx --bun`, or a `node`
symlink to Bun, none of the four files above are loaded -- `.env`, `.env.{NODE_ENV}`,
`.env.local`, `.env.{NODE_ENV}.local` -- matching Node.js. This lets tools with their own
mode-aware resolution (Vite's `loadEnv`) pick the right file instead of seeing Bun's
pre-populated values as shell overrides. `bun file.js` still loads them. A `package.json` script calling
`node` under `bun --bun run` now sees those variables as `undefined`:

```json
{
  "scripts": {
    "check": "node --env-file=.env ./check.js"
  }
}
```

## Blocking Code Generation From Strings (v1.4.3+)

`--disallow-code-generation-from-strings` makes `eval()` and the `Function` constructors throw a
catchable `EvalError`, for the whole process; `=strict` extends that to every way a string
becomes code. Bun 1.4.2 and earlier accepted the flag and ignored it.

**Changed in 1.4.4 -- `=strict` decides by origin.** 1.4.3 blocked a fixed list of APIs. 1.4.4
lets the engine run only static code -- Bun's built-ins, the modules the loader reads from where
the program is stored, and the program given to `bun -e` or stdin -- and refuses everything else
wherever it comes from. In a `--compile` executable only the executable counts, so a JavaScript
file on disk no longer runs, even one the program just wrote.

```bash
bun --disallow-code-generation-from-strings server.ts          # eval() and the Function constructors, as in Node
bun --disallow-code-generation-from-strings=strict server.ts   # every way a string becomes code (Bun only)
```

| Code compiled from a string | Flag | `=strict` |
|---|---|---|
| `eval()`, `new Function()`, and the async/generator function constructors | refused | refused |
| `node:vm`: `Script`, `runIn*Context`, `compileFunction`, `SourceTextModule` | allowed | refused |
| `import()` / `require()` of a `data:` or `blob:` URL holding code, `new Worker(code, { eval: true })` | allowed | refused |
| `module._compile()`, so `require.extensions` transpilers (`ts-node`, `@babel/register`) | allowed | refused |
| A plugin `onLoad` returning `contents` -- any loader as of v1.4.4; only `js`/`jsx`/`ts`/`tsx` on 1.4.3 | allowed | refused |
| Macros, and `Bun.serve()` with the experimental `app` option (v1.4.4+) | allowed | refused |
| The inspector: `--inspect*` exits at startup, `inspector.open()` throws | allowed | refused |

A `data:` URL holding JSON loads under `=strict` as of v1.4.4 (1.4.3 refused it), and so does a
plugin that returns an `exports` object instead of `contents`.

Inside a `--compile` executable built with `=strict` (v1.4.4+):

| At run time | Result |
|---|---|
| `import()`, `require()`, `new Worker()` of a file in the executable | works |
| The same for a JavaScript or TypeScript file on disk | refused, even a file the program just wrote (1.4.3 ran it) |
| `--preload`, `--import`, or `--require` in `BUN_OPTIONS` | refused: Bun prints the error and exits |
| `.json`, `.jsonc`, `.json5`, `.toml`, `.yaml`, `.xml` files, and `{ type: "sqlite" }` imports, on disk | work |
| `.txt` / `.md` files or `{ type: "text" }` imports on disk | refused -- read them with `Bun.file()` |

- **Nothing turns it off.** Every `Worker`, `ShadowRealm`, and `Bun.ModuleGraph` gets the
  process's level. A `Worker` given the flag in its own `execArgv` throws
  `ERR_WORKER_INVALID_EXEC_ARGV`, so `new Worker(file, { execArgv: process.execArgv })` throws in
  a process that has the flag.
- **Still works:** importing files, `new Worker(file)`, `JSON.parse()`, WebAssembly, native
  addons, and `bun:ffi`. A library that probes with `try { new Function("") } catch {}` takes its
  fallback path.
- **Bake it into an executable** with
  `--compile-exec-argv="--disallow-code-generation-from-strings=strict"`. Write the value with
  `=`: with a space, `strict` becomes a separate argument and the executable silently runs at
  the lower level. The embedded level is a floor -- `BUN_OPTIONS` can raise it, not lower it. A
  literal `import("data:...")` is bundled at build time and still loads.
- **Assert it at startup**:
  `process.execArgv.includes("--disallow-code-generation-from-strings=strict")`.

> **Reference**: `node_modules/bun-types/docs/runtime/code-generation-from-strings.mdx`
