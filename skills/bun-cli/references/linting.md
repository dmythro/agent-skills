# Linting (bun lint)

> `bun lint --help --all` is authoritative; a rule's docs: `bun lint --explain <rule>`. Guides:
> `node_modules/bun-types/docs/lint/` (`index.mdx`, `rules/`), and online
> `guides/lint/migrate-from-eslint`, `migrate-from-oxlint`.

`bun lint` (v1.5+) is a linter built into Bun: 1,048 rules from ESLint, typescript-eslint,
unicorn, React and React Hooks, import, jsx-a11y, Jest, Vitest, `bun:test`, Next.js, promise,
n, JSON, Markdown and Prettier, run natively on every core. It reads an existing ESLint or
oxlint config, honors `eslint-disable` comments, and keeps ESLint's messages, exit codes and
output formats. It replaces `eslint` and `oxlint`; it has no language server yet.

```bash
bun lint --no-script                        # the project; exit 1 on an error
bun lint --no-script src test/a.test.ts     # files, directories or globs
bun lint --no-script --fix                  # safe fixes only
bun lint --no-script --staged --fix         # pre-commit; then: bun fmt --no-script --staged
bun lint --no-script --changed              # files differing from the default branch (or --changed=ref)
bun lint --no-script --type-aware           # + the rules that need types (no-floating-promises, ...)
bun lint --no-script --type-aware --type-check   # + type errors, one run
bun lint --no-script -f json -o lint.json   # report to a file
bun lint --doctor                           # which rules run natively, which packages to remove
bun lint --explain no-floating-promises     # rule documentation
bun lint --no-script --init                 # add a [lint] section to bunfig.toml
```

**A `lint` script shadows the command**, as with `check` and `fmt`: `bun lint` runs the
`package.json` `lint` script with your flags appended; inside that script `bun lint` is the
linter, so `"lint": "bun lint"` works. `--no-script` always runs the linter; `--help`,
`--doctor` and `--explain` always reach it. An unparseable `package.json` with a `lint` script
lints nothing and exits 2.

## Exit Codes

| Code | When |
|---|---|
| `0` | No errors; warnings alone pass unless `--max-warnings N` / `maxWarnings` is exceeded |
| `1` | An error, or more warnings than `--max-warnings` (`--deny-warnings`: any warning) |
| `2` | Bad setup: unknown `[lint]` key or rule, a config feature Bun cannot run (`--allow-unsupported` turns it into a warning), `--staged --fix` on a file with unstaged changes that needs a fix, or a JavaScript plugin rule needing more type information than Bun gives |

## Rules and Config

- **Config lookup:** `.oxlintrc.json` wins over `eslint.config.*` (`Using .oxlintrc.json.
  eslint.config.js is ignored.`; `--config` or `--flavor eslint|oxlint` picks); `oxlint.config.ts` is read too; ESLint 8 files (`.eslintrc.*`,
  `eslintConfig`, `.eslintignore`) work without `eslint.config.*`. `[lint]` in the nearest
  `bunfig.toml` applies on top, a key overriding the config file as its flag would.
- **No config:** ESLint and typescript-eslint recommended, React Hooks and `jsx-key` when
  `react` is in `package.json`, and `bun:test` rules (`test.only` left in, `expect()` without a
  matcher). Likely bugs are errors; unused code and style are warnings.
- **Natively run:** ESLint core, `@typescript-eslint`, `react`, `react-hooks`, `import`,
  `prettier`, `json`, `markdown`, part of `n`. Other ESLint plugins load from `node_modules` and
  run in JavaScript on several threads, without type information. Vue, Svelte and other custom
  languages are handed to the project's `eslint`. Not run: `semi`, `quotes`, `indent` and
  ESLint's other deprecated formatting rules -- formatting is `bun fmt`.
- **Type-aware rules** (62) need `--type-aware` or `typeAware = true`; one can also be switched
  on alone in `[lint.rules]`. Types come from the same checker as `bun check`, in-process.

```toml
[lint]
typeAware = true
plugins = ["./lint/plugin.js"]

[lint.rules]
"no-console" = "warn"
"eqeqeq" = ["error", "smart"]
"unicorn/*" = "off"
```

Other keys: `categories` (`correctness`, `suspicious`, `pedantic`, `perf`, `style`,
`restriction`, `nursery`, `all`), `[[lint.overrides]]` (`files`, `excludeFiles`, `rules`,
`globals`, `settings`), `ignorePatterns`, `globals`, `settings`, `typeCheck`, `tsconfig`,
`maxWarnings`, `denyWarnings`, `format`, `fixType`, `nativePluginRules`, `threads`.
One-off: `--rule 'eqeqeq: [error, smart]'`, `--rule 'unicorn/*: off'`.

## Fixes

| Flag | Applies |
|---|---|
| `--fix` | Fixes that keep behavior and comments; never writes a file that no longer parses |
| `--fix-suggestions` | Also suggestions, which can change behavior |
| `--fix-dangerously` | Every fix and suggestion |
| `--fix-dry-run` | Nothing written; `-f json` carries the fixed code |
| `--fix-type problem,suggestion,layout,directive` | Only fixes from rules of these types |

A rule's docs (`--explain`) say which flag its fix needs. Review `--fix-suggestions` and
`--fix-dangerously` diffs before committing.

## Output

| Format (`-f`) | Use |
|---|---|
| `pretty` (default in a terminal) | Source excerpt per problem; above 50, identical ones are grouped (`--all`) |
| `agent` (default when `AGENT=1` or `CLAUDECODE=1`) | Tagged blocks: `<error file=".." line=".." column=".." rule="..">` with `<source>` and `<help>` |
| `github` | `::error` / `::warning` lines; in GitHub Actions they follow the default report automatically |
| `json`, `json-with-metadata`, `stylish`, `unix`, `checkstyle`, `junit`, `gitlab`, `sarif` | ESLint's formats; `-o file` writes to a file |

`--quiet` reports errors only. ESLint's `--cache*`, `--stats` and `--debug` are accepted with no
effect; `--max-warnings`, `--rulesdir`, `--env` and the other ESLint 8 flags work.

## Migrating

Change the script, not the config: `"lint": "eslint ."` or `"oxlint"` becomes `"bun lint"`,
then run `bun lint --doctor` to see which plugins and `eslint` itself can be removed.
Suppressions files (`eslint-suppressions.json`, `--suppress-all`, `--prune-suppressions`) work.
