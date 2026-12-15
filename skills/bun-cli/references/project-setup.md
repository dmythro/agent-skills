# Project Setup and Bun's Own Docs

> Where Bun's version-matched docs live and how to read them, starting a project, and which
> packages and tools Bun replaces. Types setup (`bun-types`): `type-checking.md`, Setup.

## Bun's Own Docs

`bun <command> --help` is authoritative for flags and always matches the installed binary --
prefer it over any table in this skill when the two disagree.

For everything beyond flags, Bun ships its full docs inside `bun-types`, version-matched to
the runtime, in any project that has `bun-types` or `@types/bun` installed:

```text
node_modules/bun-types/docs/pm/**/*.mdx        # install, lockfile, workspaces, catalogs, linkers
node_modules/bun-types/docs/test/**/*.mdx      # test runner
node_modules/bun-types/docs/bundler/**/*.mdx   # bun build, executables, loaders, plugins
node_modules/bun-types/docs/runtime/bunfig.mdx
node_modules/bun-types/CLAUDE.md             # Bun's own agent rules
```

Each reference in this skill names the doc files for its topic at the top.

1. **Check the version first.** Compare `bun --version` with
   `node_modules/bun-types/package.json` before trusting either, and depend on
   `bun-types@$(bun --version)` (`type-checking.md`, Setup).
2. **Open by explicit path.** With the global virtual store enabled, `node_modules/bun-types`
   is a symlink, so `find node_modules -name '*.mdx'` and `rg <pattern> node_modules` return
   nothing. `find node_modules/bun-types/docs -name '*.mdx'` works
   (`workspaces-and-layout.md`, Global Virtual Store).
3. **Not installed?** The same path works online: `docs/pm/lockfile.mdx` is
   `https://bun.com/docs/pm/lockfile`.
4. **The docs can run ahead of the release.** `bun-types` 1.4.4 ships `docs/lint/**` and a
   `[lint]` section in `runtime/bunfig.mdx`, but `bun lint` exists only in canary builds: stable
   1.4.4 treats `bun lint` as `bun run lint`, so it runs the project's `lint` script or fails with
   `Script not found "lint"`. Keep the project's linter.

## Starting a Project

```bash
bun init                       # Initialize new project (creates package.json, tsconfig.json, index.ts)
bun init -y                    # Accept defaults, no template picker
bun init --react               # React template (also --react=tailwind, --react=shadcn)
bun init --minimal             # Type definitions only
bun create template-name       # Create from template
bun create next-app my-app     # Example: create Next.js app
```

`bun init` also writes a **`CLAUDE.md` of Bun's own agent rules** into the project root
(copied from `node_modules/bun-types/CLAUDE.md`) -- "use `bun` not `node`/`npm`", the API
substitution list, and the HTML-imports frontend pattern. Recommend running it in new Bun
projects: it gives every agent working in the repo the same baseline, and points at the
shipped docs.

**Changed in 1.4.3:** `bun init` adds a `"typecheck": "bun check"` script (`type-checking.md`,
Setup, for a project that has a `check` script), and the copied rules say `bun check` instead of
`tsc --noEmit`. It still adds `"@types/bun": "latest"` with `"types": ["bun"]`, which resolves to
the previous release for a day or more after each Bun release -- swap it for `bun-types`.

**Changed in 1.4:** `bun init` writes `typescript: ^7` (it wrote `^5`, or nothing in the React
templates), and with a non-TTY stdin (CI, a piped spawn) it behaves as `bun init -y` instead
of opening the template picker.

## Built-ins That Replace Packages and Tools

| Instead of | Use | Detail |
|---|---|---|
| `tsc`, `ts-node`, `tsx` to run TypeScript | `bun file.ts` -- the transpiler is built into the runtime | `running-and-execution.md` |
| `tsc --noEmit` | `bun check`, or `--check` on run, test, and build (v1.4.3+); keep `tsc` only to emit `.d.ts` | `type-checking.md` |
| `prettier`, `oxfmt`, `lint-staged`, and Prettier's import-sorting, Tailwind, `package.json`, and Svelte plugins | `bun fmt` (v1.4.4+), reading the existing Prettier or oxfmt config | `formatting.md` |
| `jest`, `vitest`, `mocha` | `bun test` -- Jest-compatible, with snapshots, mocking, and coverage | `testing.md` |
| `esbuild`, `webpack`, `rollup`, for many use cases | `bun build` -- code splitting, tree shaking, minification, standalone executables | `bundling.md` |
| A Vite/Webpack dev server, for simple projects | `bun ./index.html` -- auto-bundling, HMR, React Fast Refresh | `running-and-execution.md` |
| `concurrently`, `npm-run-all` | `bun run --parallel` / `--sequential` | `running-and-execution.md` |
| `syncpack`, `manypkg` | `catalog:` in workspaces | `workspaces-and-layout.md` |
| `experimentalDecorators` in `tsconfig.json` | TC39 standard ES decorators, supported natively (v1.3.10+) | -- |

Runtime packages Bun replaces (`better-sqlite3`, `execa`, `zx`, `glob`, `bcrypt`, `zlib` wrappers,
`semver`, `fs` reads and writes) and `Bun.s3`, `Bun.redis`, `Bun.Archive`, the parsers and `cron`:
the `bun-api` skill, Which API for What.

## Node.js Compatibility

Bun implements most Node.js APIs, but some edge cases differ. Check
https://bun.sh/docs/runtime/nodejs-apis before relying on one.
