# Running and Execution Reference

> `bun --help` and `bun run --help` are authoritative for flags. Concepts:
> `node_modules/bun-types/docs/runtime/` (`environment-variables.mdx`, `watch-mode.mdx`,
> `debugger.mdx`, `repl.mdx`, `bunfig.mdx`) and `docs/pm/bunx.mdx`.

## bun run

```bash
bun run [flags] <script|file> [args...]
```

| Flag | Description |
|---|---|
| `--watch`, `--hot` | Restart the process on change; or reload modules in place, keeping state (`module.hot` cleanup) |
| `--check` | Type check first; nothing runs on an error. A file checks itself and its imports, a `package.json` script the whole project. `bun --watch --check file.ts` re-checks before each restart |
| `--aot` | The checks `bun compile` runs, then run from source with built-ins read-only (v1.5+, experimental; `aot-compiler.md`) |
| `--smol` | Less memory, more GC |
| `--env-file path` | Load env file(s); repeatable, left wins; pipes, FIFOs and `/dev/stdin` work |
| `--no-env-file` | No automatic `.env` loading; explicit `--env-file` still applies |
| `-r, --preload module` | Load first (`--import`, `--require` are aliases); the entry starts once the last preload has loaded, like `node --import` (v1.5+): `await` async setup inside it |
| `--shell bun\|system` | Shell for scripts (macOS/Linux default `system`, Windows `bun`) |
| `--bun` | Bun runtime for scripts whose shebang names `node` (Next.js); `[run] bun = true` makes it the default |
| `--cwd path` | Working directory. `bun --cwd build server.ts` runs `server.ts` in `build/` (v1.5+); when the value is also a command name, write `--cwd=publish` or Bun stops with `Can't tell what to run` |
| `--filter pattern`, `--workspaces` | Run in workspace packages; all output is printed, `--elide-lines N` shortens it |
| `--parallel`, `--sequential`, `--no-exit-on-error` | Several scripts (below) |
| `--if-present` | No error when the script or file is missing |
| `--no-orphans` | Exit when the parent dies, then kill every descendant |
| `--no-addons`, `--no-ffi-cc` | `process.dlopen` / `bun:ffi` `cc()` throw |
| `--disallow-code-generation-from-strings[=strict]` | Below |
| `--use-system-ca`, `--use-openssl-ca`, `--use-bundled-ca` | Trust store; `--use-openssl-ca` leaves out the bundled roots (v1.5+; 1.4.x ignored it) |
| `--fetch-preconnect url` | Open a connection while the code loads (not on Windows); there is no `--preconnect` |
| `--inspect`, `--inspect-wait`, `--inspect-brk` | WebKit Inspector Protocol: open the printed `debug.bun.sh` URL or use the VS Code extension |
| `--cpu-prof[-md]`, `--heap-prof[-md]` | Profiles; `-md` writes Markdown for reading or an LLM |
| `-e, --eval code`, `-p, --print code` | Evaluate; print the result |
| `--install auto\|fallback\|force`, `--no-install`, `-i` | Auto-install (below) |
| `--experimental-http2-fetch`, `--experimental-http3-fetch` | Offer h2 / honor `Alt-Svc: h3` in `fetch()` |
| `-c, --config path` | Another `bunfig.toml` |

**`bun <file>` ignores flags it does not know, without a word** (1.5.0): check `--help` first.

**A top-level `await` that can never settle exits 13** with `Warning: Detected unsettled
top-level await at file:line` (v1.5+; 1.4.x waited forever); not under `--watch` / `--hot`. A
listening server or a timer keeps the process alive; a signal listener does not. Keep-alive
code: `setInterval(() => {}, 60_000)`, not `await new Promise(() => {})`.

### Script Resolution

`bun run dev` and `bun dev` both work; the short form needs a name no Bun command uses.
`bun run <name>` tries `package.json` `scripts`, then a source file (extension optional), then
`node_modules/.bin/`, then `PATH`. `bun foo.ts` runs the file even when a script has that name;
`bun run foo.ts` runs the script. A path starting with `./` or `/` is always the file. A
`check`, `fmt`, `lint` or `compile` script shadows the built-in command
(`type-checking.md`, A Script Named Like the Command Shadows It). `pre<name>` and `post<name>`
scripts run around `<name>`.

Scripts run through Bun's shell on Windows (`--shell bun`): `A=1 cmd` sets `A` for that command
only (`export A=1` for the rest), and an unclosed quote (`echo Don't`) is an error (v1.5+).

On macOS and Linux, `\` is part of a file name, as in Node: `require("./sub\\x.js")` does not find
`sub/x.js` (v1.5+). An `import()` of a `file:` URL keeps its query: `?t=1` and `?t=2` are two
modules (v1.5+).

### Several Scripts at Once

```bash
bun run --parallel build lint typecheck      # concurrently; output prefixed with the script name
bun run --parallel 'build:*'                 # glob script names
bun run --parallel --filter '*' build        # every workspace; prefix is package:script
bun run --parallel --no-exit-on-error --filter '*' test   # keep going past failures
bun run --sequential clean build deploy      # in order
```

Replaces `concurrently` and `npm-run-all`. An early failure stops the remaining scripts unless
`--no-exit-on-error`; `pre*` / `post*` hooks stay with their script.

## Direct Execution

`bun file.ts` (also `.js`, `.jsx`, `.tsx`, `.mjs`, `.cjs`); `bun file.md` renders Markdown in the
terminal without starting a JavaScript VM. `bun ./index.html` starts the dev server: it
transpiles linked scripts, bundles CSS, and enables HMR and React Fast Refresh
(`bun ./index.html --port 3000 --host 0.0.0.0`). Linux `perf`:
`BUN_JSC_logJITCodeForPerf=1 bun file.ts`.

`bun repl` is built in (history in `~/.bun_repl_history`, top-level `await`, `.load`, `.save`);
`bun repl -e code` / `-p code` evaluate; `bun --interactive` starts a Node-compatible REPL.
`bun exec "cmd"` runs a command with Bun's cross-platform shell.

## bunx

```bash
bunx prettier --write .
bunx --bun next dev                 # force the Bun runtime
bunx cowsay@1.0.0 "hello"           # a version
bunx -p typescript tsc --noEmit     # install a package, run a binary it provides
bunx claude                         # alias for @anthropic-ai/claude-code
```

Lookup: `node_modules/.bin/`, then the global cache, then the registry. Own flags go before the
package name (`--cwd`, `-p`, `--env-file`, `--minimum-release-age`, `--registry`, `--ca`,
`--cafile`, `--trust` for lifecycle scripts, `--ignore-scripts`); after it they go to the tool. An
unknown flag of its own exits 1: `bunx has no --frobnicate flag`.

## Auto-Install

With no `node_modules`, `install.auto = "auto"` (default) installs imports on the fly. Values:
`"auto"`, `"force"` (even with `node_modules`), `"fallback"` (local first, then what is missing;
`-i`), `"disable"`. Where downloads must never happen: `[install] auto = "disable"`.

## Environment Loading

Loaded in increasing precedence: `.env`, `.env.{NODE_ENV}`, `.env.local` (not when
`NODE_ENV=test`), `.env.{NODE_ENV}.local`. Package manager commands and `bunx` read the same files
and honor `--env-file`, `--no-env-file` and `env = false`; they list what they loaded only with
`--verbose` (v1.5+).

```bash
bun --env-file .env.staging file.ts
bun --env-file .env.local --env-file .env file.ts   # left wins
echo A=1 | bun --env-file=/dev/stdin app.ts
bun --env-file=<(op inject -i .env.tpl) app.ts      # secrets without a file on disk
bun --no-env-file server.ts                         # production/CI: ignore a stray .env
```

**Bun running as `node` loads no `.env`** (`bun --bun`, `bunx --bun`, a `node` symlink), matching
Node; `bun file.js` loads them. A script calling `node` under `bun --bun run` needs
`node --env-file=.env`.

## Blocking Code Generation From Strings

> `node_modules/bun-types/docs/runtime/code-generation-from-strings.mdx`

```bash
bun --disallow-code-generation-from-strings server.ts          # eval() and the Function constructors throw EvalError
bun --disallow-code-generation-from-strings=strict server.ts   # only static code runs (Bun only)
```

`=strict` lets the engine run only Bun's built-ins, the modules the loader reads from where the
program is stored, and the program given to `bun -e` or stdin.

| Code compiled from a string | Flag | `=strict` |
|---|---|---|
| `eval()`, `new Function()`, async/generator function constructors | refused | refused |
| `node:vm` (`Script`, `runIn*Context`, `compileFunction`, `SourceTextModule`) | allowed | refused |
| `import()` / `require()` of a `data:` or `blob:` URL holding code; `new Worker(code, { eval: true })` | allowed | refused |
| `module._compile()`, so `ts-node` / `@babel/register` | allowed | refused |
| A plugin `onLoad` returning `contents`; macros; `Bun.serve({ app })` | allowed | refused |
| The inspector (`--inspect*` exits, `inspector.open()` throws) | allowed | refused |

A `data:` URL holding JSON and a plugin returning an `exports` object still load under
`=strict`. Inside a `--compile` executable built with `=strict`, only code in the executable runs:
a JavaScript file on disk is refused (even one the program wrote), `--preload` in `BUN_OPTIONS`
exits, `.txt` / `.md` / `{ type: "text" }` imports from disk are refused (use `Bun.file()`),
while JSON, TOML, YAML, XML and SQLite files load.

- **Nothing turns it off.** Every `Worker`, `ShadowRealm` and `Bun.ModuleGraph` inherits it; a
  `Worker` given the flag in its own `execArgv` throws `ERR_WORKER_INVALID_EXEC_ARGV`.
- **Still works:** file imports, `new Worker(file)`, `JSON.parse()`, WebAssembly, native addons,
  `bun:ffi`. A library probing with `try { new Function("") } catch {}` takes its fallback.
- **In an executable:** `bun build --compile --disallow-code-generation-from-strings=strict`, or
  `--compile-exec-argv="--disallow-code-generation-from-strings=strict"` -- with `=`: a space
  makes `strict` a separate argument and the executable runs at the lower level. The embedded
  level is a floor `BUN_OPTIONS` can raise, not lower.
- **Assert it:** `process.execArgv.includes("--disallow-code-generation-from-strings=strict")`.
