# Project Setup and Bun's Own Docs

> Where Bun's version-matched docs live, starting a project, and which packages and tools Bun
> replaces. Types setup (`bun-types`): `type-checking.md`, Setup.

## Bun's Own Docs

`bun <command> --help` is authoritative for flags and matches the installed binary -- prefer it
over any table in this skill. For everything else, `bun-types` ships Bun's full docs,
version-matched, in any project with `bun-types` or `@types/bun` installed:

```text
node_modules/bun-types/docs/pm/**/*.mdx         # install, lockfile, workspaces, catalogs, linkers
node_modules/bun-types/docs/test/**/*.mdx       # test runner, Vitest imports, DOM
node_modules/bun-types/docs/bundler/**/*.mdx    # bun build, loaders, plugins, CSS
node_modules/bun-types/docs/compiler/**/*.mdx   # bun compile, executables, bytecode (bundler/ before 1.5)
node_modules/bun-types/docs/lint/**/*.mdx       # bun lint and every rule
node_modules/bun-types/docs/format/index.mdx    # bun fmt
node_modules/bun-types/docs/runtime/bunfig.mdx
node_modules/bun-types/CLAUDE.md                # Bun's own agent rules
```

1. **Check the version first.** Compare `bun --version` with
   `node_modules/bun-types/package.json`, and depend on `bun-types@$(bun --version)`.
2. **Open by explicit path.** Under the global virtual store `node_modules/bun-types` is a
   symlink: `find node_modules -name '*.mdx'` and `rg <pattern> node_modules` return nothing;
   `find node_modules/bun-types/docs -name '*.mdx'` works.
3. **Not installed?** The same path works online: `docs/pm/lockfile.mdx` is
   `https://bun.com/docs/pm/lockfile`.
4. **The docs can run ahead of the binary.** A command or flag the docs describe but `--help`
   lacks is not in the installed release: trust `--help`.

## Starting a Project

```bash
bun init -y                    # package.json, tsconfig.json, index.ts; no prompts (also when stdin is not a TTY)
bun init --react               # also --react=tailwind, --react=shadcn
bun init --minimal             # type definitions only
bun create next-app my-app     # from a template or create-* package
```

`bun init` writes a **`CLAUDE.md` of Bun's agent rules** (from `node_modules/bun-types/CLAUDE.md`)
and a `"typecheck": "bun check"` script, and adds `"@types/bun": "latest"` with
`"types": ["bun"]` and `"typescript": "^7"`. Swap `@types/bun` for `bun-types`
(`type-checking.md`, Setup), and make the script `bun --check` if the project has a `check`
script.

## Built-ins That Replace Packages and Tools

| Instead of | Use | Detail |
|---|---|---|
| `tsc`, `ts-node`, `tsx` to run TypeScript | `bun file.ts` | `running-and-execution.md` |
| `tsc --noEmit` | `bun check`, or `--check` on run, test and build | `type-checking.md` |
| `tsc --declaration`, `tsup`, `unbuild` for a library | `bun build --dts`, `bun build --library` (v1.5+) | `bundling.md` |
| `eslint`, `oxlint`, and most ESLint plugins | `bun lint` (v1.5+), reading the existing config | `linting.md` |
| `prettier`, `oxfmt`, Prettier's import-sorting, Tailwind, `package.json` and Svelte plugins | `bun fmt`, reading the existing config | `formatting.md` |
| `lint-staged` | `bun lint --staged --fix && bun fmt --staged` | `linting.md` |
| `vitest`, `jest`, `mocha` | `bun test`; `"vitest"` and `"@jest/globals"` imports work without the package (v1.5+) | `test-api.md` |
| `jsdom` / `happy-dom` setup files | `--environment` / `[test] environment` (v1.5+; the package stays installed) | `testing.md` |
| `esbuild`, `webpack`, `rollup` for many builds | `bun build` | `bundling.md` |
| `pkg`, `nexe`, Node SEA | `bun build --compile`, or `bun compile` for machine code (v1.5+, experimental) | `executables.md`, `aot-compiler.md` |
| A Vite/Webpack dev server, for simple projects | `bun ./index.html` | `running-and-execution.md` |
| `concurrently`, `npm-run-all` | `bun run --parallel` / `--sequential` | `running-and-execution.md` |
| `syncpack`, `manypkg` | `catalog:` in workspaces | `workspaces-and-layout.md` |

Runtime packages Bun replaces (`better-sqlite3`, `execa`, `zx`, `glob`, `bcrypt`, `diff`, `semver`,
zip and tar libraries, `fs` reads and writes) and `Bun.s3`, `Bun.redis`, the parsers and `cron`:
the `bun-api` skill, Which API for What. Node.js compatibility, API by API:
`node_modules/bun-types/docs/runtime/nodejs-compat.mdx`.
