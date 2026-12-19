# Testing Reference

> `bun test --help` is authoritative. Concepts: `node_modules/bun-types/docs/test/`
> (`discovery.mdx`, `configuration.mdx`, `parallel.mdx`, `dom.mdx`, `code-coverage.mdx`,
> `reporters.mdx`). Writing tests, mocks, Vitest imports, timers: `test-api.md`.

## Flags

| Flag | Description |
|---|---|
| `-t, --test-name-pattern regex` | **Filter by test name.** `--grep` is an alias (not in `--help`) |
| positional args, `--filter` | Filter by **file path**, not test name (`bun test foo bar`) -- see below |
| `--files-from list.txt` | Test file paths from a file, one per line (v1.5+); extra positional args must be paths (`./t/b.test.ts`): a filter (`foo`, `t/b.test.ts`) is an error |
| `--timeout ms` | Per-test timeout (default 5000) |
| `--bail[=N]` | Stop after N failures (default 1) |
| `--retry N` | Default retry count; a test's `{ retry: N }` wins |
| `--rerun-each N` | Run each test **file** N times |
| `--only`, `--todo` | Only `.only` tests; include `.todo` tests |
| `--only-failures` | Print failures and the summary only |
| `--pass-with-no-tests` | Exit 0 when no file matches |
| `--concurrent`, `--max-concurrency N` | Every test as `test.concurrent()`; cap (default 20) |
| `--randomize`, `--seed N` | Random order; fix the seed |
| `--watch` | Re-run on file changes |
| `-u, --update-snapshots` | Rewrite snapshots; a run that ends early (`--bail`) keeps the old contents |
| `--preload module` | Run before the test files; the files start once it has loaded, so `await` async setup in it |
| `--check` | Type check the test files and their imports first; nothing runs on a type error |
| `--aot` | Compile the tests and their imports, then run the compiled code (v1.5+, experimental; `aot-compiler.md`) |
| `--environment node\|jsdom\|happy-dom` | DOM for every file (v1.5+); a missing package fails the file. Per file: `// @vitest-environment jsdom` |
| `--globals bun\|vitest` | Where `test`/`expect` globals come from (v1.5+): `bun` (default) uses `vitest` semantics in files that import from `"vitest"` |
| `--react-compiler` | Run components and hooks through the React Compiler (test files, preloads and `node_modules` untouched) |
| `--coverage` | Coverage report; code that never ran, skipped branches included, counts as uncovered |
| `--coverage-reporter text\|lcov` | **No `json`.** Implies `--coverage` |
| `--coverage-dir path` | Coverage output directory (default `coverage`) |
| `--reporter junit\|dots` | **Not** `default`, `spec`, `tap` or `json`; `junit` needs `--reporter-outfile`. JUnit includes retries (`<flakyFailure>`), load errors and unhandled errors |
| `--reporter-junit-suites nested\|flat` | `flat` prefixes test names with their `describe` names instead of nesting suites (v1.5+) |
| `--dots` | `--reporter=dots` |
| `--cpu-prof`, `--heap-prof` | Profiles; with `--parallel`, one per worker (v1.5+) |
| `--path-ignore-patterns glob` | Exclude paths from discovery |
| `--changed[=ref]` | Only test files your git changes reach through the import graph |
| `--isolate[=modules]`, `--no-isolate`, `--parallel[=N]`, `--parallel-delay ms`, `--shard M/N`, `--timings`, `--update-timings` | Parallelism and Sharding, below |
| `NO_COLOR=1` (environment) | No color; unset `FORCE_COLOR`, which wins |

**`bun test` ignores flags it does not know, without a word** (1.5.0 too): `--verbose`,
`--silent`, `--no-color`, a typo. Check `--help` before trusting one.

**`--filter` does not filter test names.** It is another file path filter, like a positional
argument; `-F` is rejected, and neither selects workspaces (`bun run --filter '*' test` does).
A test name passed as a path matches no file and exits **1** -- unless `--pass-with-no-tests`
turns that into a green run that tested nothing. Use `-t`.

`bun test ./a .` and `bun test ../` include the current directory (v1.5+; 1.4.x skipped it).

## Discovery

`*.test.*`, `*_test.*`, `*.spec.*`, `*_spec.*` (`ts`, `tsx`, `js`, `jsx`, `mts`, `mjs`), and
every such file under `__tests__/`.

## Parallelism and Sharding

```bash
bun test --parallel                 # workers = CPU count; implies --isolate
bun test --parallel=8
bun test --isolate                  # fresh global object per file, one process
bun test --isolate=modules --parallel   # fresh modules per file, one shared global (v1.5+)
bun test --shard=2/3                # this runner's third of the files; 1-based; empty shard exits 0
bun test --changed=main --watch     # files the diff against main reaches
bun test --parallel --timings=t.json --update-timings   # record per-file durations
bun test --parallel --shard=1/3 --timings=t.json        # balance shards by time, not count
```

| Mode | Per file | Shared |
|---|---|---|
| default | nothing: one global and one module registry for all files | everything |
| `--isolate` | new `globalThis`, module registries, `--preload` re-run; servers, sockets, timers and subprocesses the file left are closed | transpiled source and bytecode (only top-level code re-runs) |
| `--isolate=modules` (v1.5+) | modules, mocks, preloads, DOM window; changes to `globalThis`, built-in prototypes, `process.env` and the working directory are undone | one global object, JIT code (faster); built-in modules such as `node:fs` -- changes to their exports carry over |

Module mocks, spies and fake timers end with their file in every mode (v1.5+; 1.4.x leaked them
into the next file): put setup every file needs in a `--preload` script.

Workers expose their 1-based slot as `JEST_WORKER_ID` and `BUN_TEST_WORKER_ID`. They honor
runtime flags such as `--unhandled-rejections` (v1.5+). Coverage and JUnit output are merged
across workers, and `--bail` stops every worker. Several `--timings` files (one per CI shard)
are merged; the file is written slowest-first, so it doubles as a slow-test report.

## bunfig.toml

```toml
[test]
root = "./src"                      # discovery root
preload = ["./setup.ts"]            # Vitest's setupFiles
pathIgnorePatterns = ["**/e2e/**"]
environment = "happy-dom"           # v1.5+: "node" (default), "jsdom", "happy-dom"
globals = "vitest"                  # v1.5+: "bun" (default) or "vitest"
restoreMocks = true                 # v1.5+; also clearMocks, mockReset, unstubEnvs, unstubGlobals
coverage = true
coverageReporter = ["text", "lcov"] # "json" is rejected
coverageDir = "coverage"
coveragePathIgnorePatterns = ["**/*.test.ts"]
# Fractions 0-1, PLURAL keys; singular keys (line/function) are ignored and the gate never
# fires; a bare number sets lines and functions at once
coverageThreshold = { lines = 0.8, functions = 0.8 }
```

Other keys: `smol`, `randomize`, `seed`, `retry`, `rerunEach`, `onlyFailures`,
`concurrentTestGlob`, `coverageSkipTestFiles`, `reactCompiler`, `reporter.junit`,
`reporter.junitSuites`. There is no `timeout` key: it is ignored; use `--timeout`.
`bun test` does not read `vitest.config.ts`: move its options here. `bunfig.toml` is strict
TOML -- quote every string.
