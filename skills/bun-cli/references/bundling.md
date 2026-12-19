# Bundling Reference

> `bun build --help` lists the common flags; every flag: `https://bun.com/docs/bundler`.
> Concepts: `node_modules/bun-types/docs/bundler/` (`index.mdx`, `loaders.mdx`, `plugins.mdx`,
> `macros.mdx`, `css.mdx`). Executables and bytecode: `executables.md`; `bun compile`:
> `aot-compiler.md`. What 1.5 changed: `migration-1.5.md`.

```bash
bun build ./src/index.ts --outdir ./dist                 # production build, not minified
bun build ./src/index.ts --outdir ./dist --production    # + minify
bun build ./app.tsx --outdir dist --watch --development  # development build (React dev, HMR transforms)
bun build "./pages/**/*.ts" --outdir dist                # glob entry points (v1.5+)
bun build ./src/index.ts --outdir dist --dts             # + .d.ts per reachable file (v1.5+)
bun build --library ./src/index.ts                       # publishable package in ./dist (v1.5+)
```

**Builds are production by default (v1.5+):** `process.env.NODE_ENV` is inlined as
`"production"` whatever `NODE_ENV` says, `--watch` included; `--development` or
`development: true` builds for development. CLI `--env=disable` leaves `process.env.NODE_ENV` in
the bundle (a browser throws on it) unless `--define` sets it. 1.4.x built for development when
`NODE_ENV` was unset, shipping React's development build. `--react-fast-refresh`,
`"jsx": "react-jsxdev"`, and `bun-plugin-svelte`'s dev mode need `--development`.

**`bun build` ignores unknown flags without a word** (1.5.0): check `--help` before trusting one.
It refuses to overwrite an input file unless `--allow-overwrite` (v1.5+).

## Flags

| Flag | Description |
|---|---|
| `--outdir path`, `--outfile path` | Output directory, or one file |
| `--target browser\|bun\|node` | Default `browser` (`node` with `--library`); `bun` and `node` keep their built-ins external, `browser` stubs `node:fs` and polyfills `node:path` |
| `--format esm\|cjs\|iife` | Default `esm`; `cjs` with `--bytecode` |
| `--production`, `--development` | Minify + production; development build (default: production, not minified) |
| `--check` | Type check first; nothing is written on an error (`type-checking.md`) |
| `--dts` | `.d.ts` per source file reachable from the entry, plus `<entry>.aot.ts` (the bundle with types); needs `--outdir`, implies `--check`, not with `--compile` (v1.5+) |
| `--library` | `--dts` build plus a `package.json` with `exports` (`aot`, `types`, `default`), `types`, `files`, in `--outdir` (default `dist`); `--format=cjs` for CommonJS. Publish: `cd dist && bun publish` (v1.5+) |
| `--splitting` | Code splitting (ESM); chunks that always load together merge |
| `--min-chunk-size N` | With `--splitting`, fold side-effect-free chunks under N source bytes into one more entries load; `16384` suits browser builds |
| `--no-module-preload` | With `--splitting --target browser`: no `<link rel="modulepreload">` |
| `--no-split-require` | With `--splitting --target bun`: keep a `require()`d ES module in the calling chunk |
| `--sourcemap linked\|inline\|external\|none` | Stylesheets get `.css.map` too; `--outfile` puts the map beside it |
| `--input-sourcemaps` | Follow the inputs' source maps back to original files (v1.5+) |
| `--minify`, `--minify-syntax`, `--minify-whitespace`, `--minify-identifiers` | Minify all, or one part |
| `--minify-restructure` | Also rewrite branches, loops and calls; not part of `--minify`; changes `fn.toString()` (v1.5+) |
| `--keep-names` | Keep function and class names when minifying (bundles grow 11-12%) |
| `--css-target list` | Oldest browsers for CSS, e.g. `chrome80,safari14`; `esnext` compiles nothing away (v1.5+) |
| `--drop-labels DEV,TEST` | Remove statements with these labels: `DEV: console.log(state)` (v1.5+) |
| `--drop console` | Remove calls such as `console.*` |
| `--legal-comments none\|inline\|eof\|linked\|external` | Where license comments go (v1.5+) |
| `--line-limit N` | Wrap minified lines after N bytes (v1.5+) |
| `--define K:V`, `--feature FLAG` | Constant replacement (also `a["b"]`, `a?.b`; wins over `--env`); `feature()` from `bun:bundle` |
| `--env disable\|inline\|PREFIX_*` | Inline `process.env.*`; values come from `.env.production` even with `NODE_ENV=test` -- choose another file with `--env-file` |
| `--loader .ext:loader` | Map an extension to a loader (Loaders below); the longest extension wins (`.module.css`) |
| `--jsx-runtime automatic\|classic\|preserve` | `preserve` leaves JSX for another tool (v1.5+) |
| `--jsx-import-source`, `--jsx-factory`, `--jsx-fragment` | Win over `tsconfig.json` (v1.5+; 1.4.x let `tsconfig.json` win) |
| `--tsconfig-override path`, `--tsconfig-raw json` | Use this tsconfig file; or this JSON in place of every `tsconfig.json` (v1.5+) |
| `--external pkg`, `--packages external\|bundle` | Keep imports out; `--external` also works on Node built-ins in browser builds (v1.5+) |
| `--conditions`, `--main-fields`, `--extension-order`, `--preserve-symlinks` | Resolution |
| `--entry-naming`, `--chunk-naming`, `--asset-naming` | `[name]`, `[ext]`, `[dir]`, `[hash]` (8 chars), `[hash9]`-`[hash13]` |
| `--public-path`, `--root` | Asset URL prefix; root for entry paths |
| `--banner`, `--footer` | Text around the output (`"use client"`) |
| `--abs-paths code,log,metafile` | Absolute paths there (v1.5+) |
| `--metafile path`, `--metafile-md path` | esbuild-format metadata (assets listed in `outputs`); Markdown module graph for reading or an LLM |
| `--react-compiler` | React Compiler without Babel |
| `--allow-unresolved glob`, `--reject-unresolved` | Unresolvable dynamic `import()` / `require()` |
| `--tree-shaking false` | Keep unused top-level code (default `true` unless `--no-bundle`) |
| `--no-bundle` | Transpile only; keeps the hashbang, applies `--banner`, writes a map with `--sourcemap`, copies asset entry points to `--outdir` |
| `--deprecated-namespace-object-setters` | Deprecated; see Output Semantics |

## Loaders

`js`, `jsx`, `ts`, `tsx`, `json`, `jsonc`, `toml`, `yaml`, `xml`, `css`, `html`, `text`, `file`,
`napi`, `wasm`, and (v1.5+) `binary` (`Uint8Array`), `base64`, `dataurl`, `copy` (copy to the
output, keep the import), `empty` (leave the file out, e.g. CSS in a server bundle),
`local-css` (any stylesheet as a CSS module), `global-css` (scope only `:local` names).

```typescript
import logo from './logo.svg' with { type: 'dataurl' }   // bun build; --loader .svg:dataurl for all
import bytes from './model.bin' with { type: 'bytes' }   // Uint8Array, in bun run too
import source wasmModule from './add.wasm'                // compiled WebAssembly.Module (v1.5+)
const pages = import.meta.glob('./pages/*.ts', { eager: true })   // Vite's API, in bun run too (v1.5+)
```

`import.meta.glob` keys are paths; eager values are modules (`import: 'title'` picks one export),
lazy values are `() => import(...)`. Vite's `?inline`, `?init`, `?worker`, `?url` suffixes work.

## CSS

- Default targets (v1.5+): Chrome 111, Edge 111, Firefox 114, Safari 16.4 -- `oklch()`, logical
  properties and media query ranges stay as written. 1.4.x compiled for 2020-era browsers. Set
  `--css-target` / `cssTarget`; for HTML imports in `Bun.serve()`, `cssTarget` under
  `[serve.static]` in `bunfig.toml` (a prebuilt or compiled server ignores it: pass the flag).
- `light-dark()` and `:dir()` are never polyfilled, whatever the target.
- Build errors (v1.5+): a nested `@import`, a Sass-style `&-suffix`, an incomplete media query.
  Bun no longer adds `px` to a unitless length, merges `border` / `transition` / `font`
  longhands, or exports names used only inside `:global(...)` from a CSS module (it exports
  `@keyframes` names).

## Output Semantics

- Assigning through a bundled `import * as ns` object throws `TypeError` (v1.5+; 1.4.x ignored
  it); a computed `ns[key] = v` fails the build. `--deprecated-namespace-object-setters` does
  not restore the 1.4 behavior on 1.5.0 (the plain assignment becomes a build error).
- Top-level `this` in an ES module is `undefined`. The `"module-sync"` export condition is
  honored, as in Node: `require("react-router")` gets its ES module.
- A directive such as `"use client"` in an entry point prints first in its output; directives in
  imported files are dropped. CommonJS entries in `--format=iife` builds and CommonJS scripts on
  an HTML page run.
- Output bytes change across releases, so content hashes in file names change on upgrade.
- A server bundle that includes `react-dom` but keeps `react` external: run it with
  `NODE_ENV=production`.

## Bun.build()

```typescript
const result = await Bun.build({
  entrypoints: ['./src/index.ts'],
  outdir: './dist',
  target: 'browser',
  format: 'esm',
  development: false,          // default; true = --development
  splitting: true,
  minChunkSize: 16 * 1024,
  minify: { syntax: true, whitespace: true, identifiers: true, keepNames: true },  // or true
  sourcemap: 'linked',
  cssTarget: 'chrome111,safari16.4',
  dropLabels: ['DEV'],
  legalComments: 'eof',
  dts: true,                   // outputs of kind 'declaration' and 'aot-source' (v1.5+)
  check: true,                 // type check first
  tsconfig: './tsconfig.build.json',   // replaces every tsconfig.json the build finds
  external: ['react'],
  define: { __VERSION__: '"1.2.3"' },
  naming: { entry: '[dir]/[name].[ext]', chunk: '[name]-[hash].[ext]', asset: '[name]-[hash].[ext]' },
  loader: { '.svg': 'dataurl' },
  reactCompiler: true,
  optimizeImports: ['antd'],   // prune barrel files; automatic for "sideEffects": false packages
  files: { '/virtual/a.ts': 'export const a = 1' },   // bundle from memory; wins over disk
  metafile: true,
  allowOverwrite: false,
  plugins: [myPlugin],
  throw: false,
})
if (!result.success) {
  for (const log of result.logs) console.error(log)
  process.exit(1)               // throw: false returns instead of rejecting: fail the script yourself
}
for (const o of result.outputs) console.log(o.path, o.kind, o.size)   // kind: 'entry-point' | 'chunk' | 'asset' | 'sourcemap' | 'bytecode' | 'declaration' | 'aot-source'
```

## Plugins

```typescript
import type { BunPlugin } from 'bun'

const plugin: BunPlugin = {
  name: 'alias-react',
  setup(build) {
    build.onResolve({ filter: /^react$/ }, (args) =>
      build.resolve('preact/compat', { kind: args.kind, resolveDir: args.resolveDir }))  // v1.5+
    build.onResolve({ filter: /^virtual:/ }, (args) => ({ path: args.path, namespace: 'virtual', pluginData: { from: args.importer } }))
    build.onLoad({ filter: /.*/, namespace: 'virtual' }, (args) => ({
      contents: `export default ${JSON.stringify(args.pluginData)}`,
      loader: 'js',
      resolveDir: process.cwd(),        // relative imports inside the virtual module resolve here
    }))
    build.onDispose(() => { /* cleanup after the build (v1.5+) */ })
  },
}
```

- `onResolve`'s `namespace` matches the **importer's** namespace, as in esbuild (v1.5+): with
  `namespace: 'file'` it no longer sees imports from virtual modules, and `args.namespace` is not
  always `'file'`. Omit `namespace` to run for every module.
- `args.with` holds the import attributes; `args.kind` is `'url-token'` for CSS `url()`.
- Returned `errors` fail the build; `warnings` go to the log. A failing async `setup()` or
  `onStart()` rejects `Bun.build()`.
- Macros run on their own thread, load once per process (edits need a restart), and never see
  program globals, plugins, `define`, or changes to `process.env`: pass inputs as arguments. A
  macro returning an `Error` fails the build.

```typescript
import { feature } from 'bun:bundle'
if (feature('SUPER_SECRET')) { /* removed unless --feature=SUPER_SECRET; bun build, run and test */ }
```
