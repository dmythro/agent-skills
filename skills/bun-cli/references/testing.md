# Testing Reference

> `bun test --help` is authoritative and matches the installed binary. Concepts:
> `node_modules/bun-types/docs/test/` (`index.mdx`, `discovery.mdx`, `configuration.mdx`,
> `code-coverage.mdx`, `reporters.mdx`). Writing tests, mocks, and timers: `test-api.md`.
> 1.4 changes: `migration-1.4.md`.

## bun test

Built-in test runner with Jest-compatible API.

```bash
bun test [flags] [file/dir patterns...]
```

### CLI Flags

| Flag | Description |
|---|---|
| `-t, --test-name-pattern regex` | **Filter by test name.** `--grep` is an alias (v1.3.6+) |
| positional args | Filter by **file path**, not test name (`bun test foo bar`) |
| `--filter pattern` | Extra **file path** filter, same as a positional arg -- see the warning below |
| `--timeout ms` | Per-test timeout in milliseconds (default: 5000) |
| `--bail [count]` | Stop after N failures (default: 1 if no count) |
| `--rerun-each N` | Re-run each test **file** N times |
| `--retry N` | Default retry count for all tests; per-test `{ retry: N }` wins (v1.3.3+) |
| `--only` | Only run tests marked with `.only` |
| `--todo` | Include `.todo` tests |
| `--only-failures` | Print failures and the summary only (v1.3.1+) |
| `--pass-with-no-tests` | Exit 0 when nothing matches (v1.3.1+) |
| `--concurrent` | Treat every test as `test.concurrent()` |
| `--max-concurrency N` | Max concurrent tests (default 20) |
| `--randomize` / `--seed N` | Randomize test order / fix the seed |
| `--watch` | Re-run on file changes |
| `--update-snapshots` | Update snapshot files. As of v1.4.4 a run that ends early (`--bail`) keeps the old contents; 1.4.3 emptied the file (release notes) |
| `--preload module` | Preload script before tests |
| `--check` | Type check the test files and everything they import first; no test runs on a type error (v1.4.3+). Missing from the help's flag list, shown in its examples |
| `--coverage` | Enable code coverage. Counts are stricter as of v1.4.4 -- see Coverage Configuration |
| `--coverage-reporter type` | `text` and/or `lcov` only -- **there is no `json`**. Implies `--coverage` (v1.4.3+; before, it ran the tests and wrote no report) |
| `--coverage-dir path` | Coverage output directory |
| `--reporter name` | `junit` (requires `--reporter-outfile`) or `dots` only -- **not** `default`, `spec`, `tap`, or `json` |
| `--reporter-outfile path` | Output file, required with `--reporter=junit` |
| `--dots` | Shorthand for `--reporter=dots` |
| `NO_COLOR=1` (environment) | Disable color output; unset `FORCE_COLOR`, which wins over it. `bun test` has no `--verbose`, `--silent`, or `--no-color`: it ignores them without a word (1.4.5), and a test's `console.log` still prints |
| `--env-file path` | Load env file |
| `--cwd path` | Set working directory |
| `--path-ignore-patterns pattern` | Exclude paths from test discovery (v1.3.11+) |
| `--isolate` | Run each test file in a fresh global environment within the same process -- the Jest/Vitest default (v1.3.13+) |
| `--no-isolate` | With `--parallel`, let each worker reuse one global across its files |
| `--parallel[=N]` | Distribute test files across N worker processes (default: CPU count). Implies `--isolate` (v1.3.13+) |
| `--parallel-delay ms` | How long the first worker must stay busy before the rest spawn (default 5) |
| `--shard=M/N` | Run shard M of N -- split test files across CI runners, round-robin (v1.3.13+) |
| `--timings path` | Read per-file durations to balance `--shard`/`--parallel` by wall time (v1.4+) |
| `--update-timings` | Write measured durations to the first `--timings` file (v1.4+) |
| `--changed[=ref]` | Only run test files your git changes reach, walking the import graph; optional ref (commit/branch/tag) (v1.3.13+) |

**`--filter` does not filter test names.** In `bun test`, `--filter <pattern>` is another
**file path** filter, identical to a positional argument; `-F` is rejected as an invalid
argument, and neither selects workspaces (workspace selection is a package-manager feature:
`bun run --filter '*' test`). Passing a test name usually matches no files, and `bun test`
exits **1** ("did not match any test files") -- the mistake fails the run rather than passing
it, but it still tested nothing. Use `-t`, `--test-name-pattern`, or `--grep`. Note that
`--pass-with-no-tests` converts that exit 1 to 0, so combining the two does hide it.

### Test File Discovery

Patterns searched (in order):
1. `*.test.{ts,tsx,js,jsx,mts,mjs}`
2. `*_test.{ts,tsx,js,jsx,mts,mjs}`
3. `*.spec.{ts,tsx,js,jsx,mts,mjs}`
4. `*_spec.{ts,tsx,js,jsx,mts,mjs}`
5. `__tests__/**/*.{ts,tsx,js,jsx,mts,mjs}`

## Parallelism & CI Sharding

Speed up large suites and split work across CI runners (v1.3.13+).

```bash
# Distribute test files across worker processes (default: CPU count)
bun test --parallel
bun test --parallel=8

# Fresh global environment per test file, same process (isolation without workers)
bun test --isolate

# Split test files across CI runners (round-robin) -- run on each runner:
bun test --shard=1/3
bun test --shard=2/3
bun test --shard=3/3

# Only run test files affected by your git changes
bun test --changed
bun test --changed=main          # since a branch/tag/commit
bun test --changed --watch       # re-run affected tests on save
```

`--shard=M/N` matches the syntax used by Jest, Vitest, and Playwright, and is 1-based. An
empty shard exits 0 rather than failing. Works alongside `--changed` and `--randomize`.

### Balancing by Time (v1.4+)

Sharding by file count leaves fast runners idle. `--timings` reads per-file durations recorded
by a previous run and partitions by wall time instead.

```bash
bun test --parallel --timings=timings.json --update-timings   # record
bun test --parallel --shard=1/3 --timings=timings.json        # use, per CI machine
```

Several timings files are merged, so one per CI shard works. `--parallel` starts each worker on
its slowest file first, and files sharing imports stay together so the module cache stays warm.
The file is written slowest-first, so it doubles as a slow-test report.

### What `--isolate` Actually Does

It fixes "passes alone, fails in the suite". Between files, Bun creates a new `globalThis`, clears the ESM and CommonJS module registries,
closes servers/sockets/watchers/subprocesses the file left open, cancels its timers, restores
fake timers, and re-runs `--preload` scripts. Transpiled source and bytecode are cached at the
process level and shared across globals, so the second file to import a module skips reading,
transpiling, and parsing it -- only top-level code re-runs.

Workers expose their 1-indexed slot as `JEST_WORKER_ID` and `BUN_TEST_WORKER_ID`, so Jest
setups keying a database or port off `JEST_WORKER_ID` work unchanged. Preload scripts with
top-level `await` complete before any worker starts. Coverage and JUnit output are merged
across workers, and `--bail` stops every worker.

Bun 1.4 fixed several 1.3-era `--isolate` bugs: leaked fake timers, module-scope subprocesses
outliving the file, `process.chdir()` bleeding into the next file, leaked handles pinning the
previous global in memory, N-API addons pointing at the old global, unresolved debugger
breakpoints, and a GC crash during the swap between files. If `--isolate` was ruled out on
1.3.x, it is worth retrying on 1.4.

1.4.1 closes the remaining leak: files using `mock()`, `spyOn()`, `mock.module()`, or
`Bun.plugin()` kept the previous module graph alive, so memory grew with every file (80 mocked
files: 1.6 GB, now 215 MB). `process.env.TZ`, proxy, and TLS settings also stop carrying into
later files, and `--parallel --coverage` no longer under-reports function coverage for files
split across workers.

## Coverage Configuration

In `bunfig.toml`:
```toml
[test]
coverage = true
coverageReporter = ["text", "lcov"]
coverageDir = "./coverage"

# Fractions 0-1, PLURAL keys. Singular keys (line/function) are silently ignored -- the
# gate never fires. `statements` is accepted but not enforced. A bare number
# (coverageThreshold = 0.8) sets lines and functions at once.
coverageThreshold = { lines = 0.8, functions = 0.8 }

# Ignore patterns for coverage
coveragePathIgnorePatterns = ["node_modules", "test", "**/*.test.ts"]
```

Or via CLI:
```bash
bun test --coverage --coverage-reporter lcov --coverage-dir ./coverage
```

### Coverage Counts Changed in 1.4.4

Code that never ran stops counting as covered, so `% Lines` can drop below `coverageThreshold`
on upgrade without any code change -- re-baseline the threshold rather than pinning 1.4.3:

- the untaken side of `||`, `&&`, `??`, or `?:` written on its own line;
- code skipped by `?.`, `||=`, `&&=`, `??=`, or an unused default value, and an untaken `break`;
- lines after an `await` or `yield` that the function never resumed past.

`% Funcs` no longer counts implicit constructors, class field initializers, `static` blocks, or
the bodies of generators and async functions as separate functions, so it can rise: a fully
tested class could show 50% before. `Uncovered Line #s` ranges for functions that never ran are
exact, and `lcov.info` `DA:` lines carry real hit counts (release notes for these two). Measured on
one file: 100% lines / 83.33% funcs on 1.4.3, 66.67% / 100% on 1.4.4.

## Test Configuration in bunfig.toml

```toml
[test]
# Test runner options
root = "./"                     # Root directory for test discovery
preload = ["./setup.ts"]        # Scripts to run before tests
timeout = 5000                  # Default test timeout (ms)
bail = 0                        # Stop after N failures (0 = no limit)
rerunEach = 1                   # Run each test N times
smol = false                    # Reduce memory usage

# Coverage
coverage = false
coverageReporter = ["text"]     # "text" and/or "lcov" -- "json" is rejected
coverageDir = "./coverage"
coveragePathIgnorePatterns = []

# Discovery
pathIgnorePatterns = ["**/e2e/**"]   # Exclude test files by glob (v1.3.11+)
```

`bunfig.toml` is strict TOML as of v1.4 -- every string value must be quoted, or Bun fails at
startup with a `SyntaxError`.
