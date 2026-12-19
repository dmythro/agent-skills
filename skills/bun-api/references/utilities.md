# Utilities Reference

> Full API: `node_modules/bun-types/docs/runtime/utils.mdx`, `runtime/semver.mdx`,
> `runtime/diff.mdx`, `runtime/module-graph.mdx`.

## Quick Reference

| API | Returns / behavior |
|---|---|
| `Bun.which(cmd, { PATH?, cwd? })` | Absolute path or `null`; replaces the `which` package |
| `Bun.sleep(ms \| Date)` | `Promise<void>`; a `Date` sleeps until that time; `Bun.sleep(0)` yields |
| `Bun.nanoseconds()` | Nanoseconds since the process started |
| `Bun.randomUUIDv7()` | Time-ordered UUID -- prefer it to v4 for primary keys |
| `Bun.peek(p)`, `Bun.peek.status(p)` | A settled promise's value synchronously (the promise itself if pending); `'fulfilled' \| 'rejected' \| 'pending'` |
| `Bun.stringWidth(s, { countAnsiEscapeCodes? })` | Terminal columns: CJK and emoji count 2, ANSI escapes 0 |
| `Bun.wrapAnsi(s, cols)`, `Bun.sliceAnsi(s, a, b)` | ANSI- and grapheme-aware; replace `wrap-ansi`, `slice-ansi` |
| `Bun.resolveSync(spec, parentDir)` | Absolute path by Bun's resolver; throws when not found |
| `Bun.semver.satisfies(v, range)`, `.order(a, b)` | `boolean`; `-1 \| 0 \| 1`, usable as `versions.sort(Bun.semver.order)`; prereleases fail `*` |
| `Bun.inspect(v, { depth?, colors?, sorted?, compact? })` | `console.log` formatting as a string, multi-line by default; skips non-enumerable properties (v1.5+) |
| `Bun.env` | `process.env`, typed |
| `Bun.argv` | `process.argv`: `[bun, script, ...args]` |
| `Bun.main` | Absolute path of the entry point; `import.meta.main` is `true` in that file |
| `import.meta.dir` / `.file` / `.path` | Directory, basename, absolute path; `dirname` / `filename` are the Node.js aliases |
| `import.meta.resolve(spec)` | Resolved URL string |

## Bun.deepEquals()

```typescript
Bun.deepEquals({ a: 1, b: undefined }, { a: 1 })        // true
Bun.deepEquals({ a: 1, b: undefined }, { a: 1 }, true)  // false: strict also compares undefined properties, holes, classes
Bun.deepEquals(0, -0)                                   // false in either mode
Bun.deepEquals({ f: () => 1 }, { f: () => 1 })          // false: two functions are equal only if identical (v1.5+)
```

1.5 also compares the key material of `KeyObject` and `CryptoKey`. The same rules apply to
`toEqual()` and `node:assert`.

## Bun.color()

`Bun.color(input, format)`, where `format` is one of `css`, `ansi`, `ansi-16`, `ansi-256`,
`ansi-16m`, `number`, `rgb`, `rgba`, `hsl`, `lab`, `hex`, `HEX`, `{rgb}`, `{rgba}`, `[rgb]`, `[rgba]`.

```typescript
Bun.color('hsl(0, 100%, 50%)', 'hex')     // '#ff0000'
Bun.color('#ff0000', '[rgba]')            // [255, 0, 0, 255]
Bun.color('invalid', 'css')               // null
Bun.color('currentColor', 'hex')          // null: also system colors and light-dark() (v1.5+)
```

## Bun.diff (v1.5+)

Text and array diffs with the npm `diff` package's result shape; replaces `diff` / `jsdiff`.

```typescript
import { diff } from 'bun'

diff.lines(oldText, newText, { ignoreWhitespace: true })   // options optional
// [{ value: 'a\n', added: false, removed: false, count: 1 }, { value: 'b\n', removed: true, ... }, ...]
diff.words(a, b); diff.chars(a, b); diff.arrays([1, 2, 3], [1, 3, 4])
diff.hunks(oldText, newText, { context: 1 })   // [{ oldStart, oldLines, newStart, newLines, lines: [' c', '-d', '+X'] }]

const patch = diff.createPatch(oldText, newText, { oldFileName: 'a/f.ts', newFileName: 'b/f.ts', context: 3 })
diff.parsePatch(patch)        // [{ oldFileName, newFileName, oldHeader, newHeader, hunks }]
diff.applyPatch(oldText, patch)
```

- **`createPatch` is `(oldText, newText, options)`**, not npm `diff`'s
  `(fileName, old, new, oldHeader, newHeader, options)` -- a port that keeps the npm call throws
  `ERR_INVALID_ARG_TYPE` `options must be an object`. Without file names the patch has no
  `---` / `+++` lines; `oldHeader` / `newHeader` need a file name.
- `applyPatch` tolerates moved lines, mixed line endings, and Markdown-fenced patches; when a
  hunk does not apply it throws `ERR_PATCH_DOES_NOT_APPLY` with the reason
  (`Hunk 1 does not apply: expected "a" at line 1, found "zzz"`).
- A non-string to the text functions, or a non-array (typed arrays too) to `arrays()`, throws
  `ERR_INVALID_ARG_TYPE`.

## Promise.allKeyed() (v1.5+)

`Promise.all` over an object, by name (TC39 Stage 3):

```typescript
const { user, posts } = await Promise.allKeyed({ user: getUser(id), posts: getPosts(id) })
const results = await Promise.allSettledKeyed({ a: p1, b: p2 })   // { a: { status, value | reason }, ... }
```

The result has a `null` prototype. `allKeyed` rejects with the first rejection, like `Promise.all`.

## import.meta.glob (v1.5+)

Vite's glob import, in `bun run`, `bun test`, `bun build`, and the dev server. The pattern must
be a literal.

```typescript
const pages = import.meta.glob('./pages/*.ts')                     // { './pages/a.ts': () => import(...) }
const mods = import.meta.glob('./pages/*.ts', { eager: true })     // modules
const titles = import.meta.glob('./pages/*.ts', { eager: true, import: 'title' })   // one export each
```

`?inline`, `?url`, and `?worker` import suffixes work at runtime as in Vite.

## Explicit Resource Management

`using` / `await using` release a value with `Symbol.dispose` / `Symbol.asyncDispose` at scope
exit -- `Bun.cron()` jobs, `Bun.WebView`, and `Bun.ModuleGraph` are disposable:

```typescript
{
  await using view = new Bun.WebView()         // view.close() runs at scope exit
  await view.navigate('https://bun.sh')
}
```

## Bun.ModuleGraph (experimental)

Runs many instances of one app in a single process -- per-tenant module state without a Worker
per tenant. Each graph evaluates the modules it imports afresh (top-level state, its own
`require.cache` and `import.meta`) while sharing parsed code and bytecode with the host and
other graphs.

```typescript
const graph = new Bun.ModuleGraph({
  // free identifiers in the graph's modules: here a tenant-specific `process`
  globals: { process: Object.create(process, { env: { value: { TENANT: 'a' }, enumerable: true } }) },
  onError: (error, kind) => console.error('tenant a', kind, error),   // instead of the process-wide handlers
})

const app = await graph.import('./app.ts')           // the first import is the graph's main module
const res = await graph.run(() => app.handle(req))   // what handle() opens belongs to the graph
graph.dispose()                                      // or: using graph = new Bun.ModuleGraph(...)
```

- **Call into the graph through `run()`.** A function runs in its caller's context:
  `app.start()` from the host opens host-owned timers and sockets, while
  `graph.run(() => app.start())` opens graph-owned ones. `Bun.ModuleGraph.current` is the graph
  the caller runs in, `undefined` in the host.
- **`dispose()` acts like `worker.terminate()`.** It closes the graph's timers, servers, sockets,
  `fetch()` requests, child processes, and workers, settles no pending promise, and makes
  `graph.import()` / `graph.run()` throw `ERR_INVALID_STATE`. A host that may dispose while
  awaiting `graph.run(...)` must race it against a promise of its own.
- **Not a sandbox.** `globalThis`, `process` (unless replaced through `globals`), plugins,
  native addons, and `http.globalAgent` are shared; synchronous calls run to completion; and
  `node:fs` descriptors and `node:quic` endpoints survive `dispose()`. Use it to separate
  instances of code you trust.

## JavaScriptCore Options

`BUN_JSC_*` variables set engine options for debugging only. 1.5 renamed
`BUN_JSC_useSharedArrayBuffer` to `BUN_JSC_alwaysUseSharedArrayBuffer`; with the old name set,
Bun exits 1 at startup (`invalid JSC environment variable`).
