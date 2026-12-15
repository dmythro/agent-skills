# Utilities Reference

> Full API: `node_modules/bun-types/docs/runtime/utils.mdx`, `runtime/semver.mdx`.

## Bun.which()

Find the path to an executable in PATH.

```typescript
Bun.which(command: string): string | null
Bun.which(command: string, options: { PATH?: string; cwd?: string }): string | null
```

```typescript
Bun.which('node')         // '/usr/local/bin/node'
Bun.which('nonexistent')  // null

// Custom PATH
Bun.which('tool', { PATH: '/custom/bin:/usr/bin' })

// Search relative to cwd too
Bun.which('./local-tool', { cwd: '/project' })
```

## Bun.inspect()

Format a value as a human-readable string (like `console.log` but returns a string).

```typescript
Bun.inspect(value: any): string
Bun.inspect(value: any, options?: InspectOptions): string
```

```typescript
interface InspectOptions {
  depth?: number              // Max nesting depth (default: 2)
  colors?: boolean            // ANSI colors (default: false)
  sorted?: boolean            // Sort object keys
  compact?: boolean           // Compact output
}
```

```typescript
Bun.inspect({ a: 1, b: [2, 3] })
// '{ a: 1, b: [ 2, 3 ] }'

Bun.inspect(obj, { depth: 10, colors: true })
```

## Bun.resolveSync()

Resolve a module specifier to an absolute file path using Bun's module resolution.

```typescript
Bun.resolveSync(specifier: string, parent: string): string
```

```typescript
Bun.resolveSync('./utils', '/project/src')
// '/project/src/utils.ts'

Bun.resolveSync('react', '/project/src')
// '/project/node_modules/react/index.js'

// Throws if module not found
try {
  Bun.resolveSync('nonexistent-pkg', import.meta.dir)
} catch (e) {
  // ResolveMessage: Module not found
}
```

## Bun.deepEquals()

Structural deep equality comparison.

```typescript
Bun.deepEquals(a: any, b: any): boolean
Bun.deepEquals(a: any, b: any, strict: boolean): boolean
```

```typescript
Bun.deepEquals({ a: 1 }, { a: 1 })          // true
Bun.deepEquals([1, 2], [1, 2])               // true
Bun.deepEquals(new Map([['a', 1]]), new Map([['a', 1]]))  // true

// Strict mode also compares undefined properties, sparse arrays and class instances:
Bun.deepEquals({ a: 1, b: undefined }, { a: 1 })        // true
Bun.deepEquals({ a: 1, b: undefined }, { a: 1 }, true)  // false (strict)
Bun.deepEquals(0, -0)                                   // false, in either mode
```

## Bun.sleep()

Async sleep.

```typescript
Bun.sleep(ms: number | Date): Promise<void>   // a Date sleeps until that time
```

```typescript
await Bun.sleep(1000)    // Sleep 1 second
await Bun.sleep(0)       // Yield to event loop
```

## Bun.nanoseconds()

High-resolution timer.

```typescript
Bun.nanoseconds(): number   // Nanoseconds since Bun process started
```

```typescript
const start = Bun.nanoseconds()
// ... operation ...
const elapsed = Bun.nanoseconds() - start
console.log(`Took ${elapsed / 1e6}ms`)
```

## Bun.randomUUIDv7()

Generate a time-ordered UUID v7 (sortable by creation time).

```typescript
Bun.randomUUIDv7(): string
```

```typescript
Bun.randomUUIDv7()  // '0192e4a2-7b3c-7def-8a12-3456789abcde'
```

Prefer v7 over v4 for database primary keys (monotonically increasing, better index performance).

## Bun.stringWidth()

Calculate the display width of a string in terminal columns. Handles CJK double-width characters, emoji, ANSI escapes, etc.

```typescript
Bun.stringWidth(str: string): number
Bun.stringWidth(str: string, options?: { countAnsiEscapeCodes?: boolean }): number
```

```typescript
Bun.stringWidth('hello')        // 5
Bun.stringWidth('你好')         // 4 (CJK chars are double-width)
Bun.stringWidth('🎉')           // 2 (emoji is double-width)
Bun.stringWidth('\x1b[31mred\x1b[0m')  // 3 (ANSI escapes not counted)
Bun.stringWidth('\x1b[31mred\x1b[0m', { countAnsiEscapeCodes: true })  // 11
```

## Bun.peek()

Synchronously read a promise's value if already resolved, without awaiting.

```typescript
Bun.peek(promise: Promise<T>): T | Promise<T>
Bun.peek.status(promise: Promise<T>): 'fulfilled' | 'rejected' | 'pending'
```

```typescript
const p = Promise.resolve(42)
Bun.peek(p)           // 42 (synchronous!)

const pending = new Promise(() => {})
Bun.peek(pending)     // Returns the promise itself (still pending)

Bun.peek.status(p)        // 'fulfilled'
Bun.peek.status(pending)  // 'pending'
```

## Bun.color()

Parse and convert CSS colors between formats.

```typescript
Bun.color(input: string, outputFormat: 'css' | 'ansi' | 'ansi-16' | 'ansi-256' | 'ansi-16m' | 'number' | 'rgb' | 'rgba' | '{rgba}' | '[rgba]' | 'hex' | 'HEX'): string | number | [number, number, number, number] | null
```

```typescript
Bun.color('red', 'css')           // 'rgb(255, 0, 0)'
Bun.color('#ff0000', 'number')    // 16711680 (0xFF0000)
Bun.color('#ff0000', 'ansi')      // ANSI escape code
Bun.color('hsl(0, 100%, 50%)', 'number')  // 0xff0000
Bun.color('rgb(255,0,0)', 'hex')  // '#ff0000'
Bun.color('hsl(0, 100%, 50%)', '[rgba]')  // [255, 0, 0, 255]
Bun.color('invalid', 'css')       // null
```

## Bun.semver

Built-in semver operations -- replaces the `semver` npm package.

```typescript
// Check if a version satisfies a range
Bun.semver.satisfies('1.2.3', '^1.0.0')     // true
Bun.semver.satisfies('2.0.0', '>=1.0 <2.0') // false
Bun.semver.satisfies('1.0.0-beta', '*')      // false (pre-release excluded by default)

// Sort versions (returns -1, 0, or 1)
Bun.semver.order('1.0.0', '2.0.0')          // -1 (a < b)
Bun.semver.order('2.0.0', '1.0.0')          // 1  (a > b)
Bun.semver.order('1.0.0', '1.0.0')          // 0  (equal)

// Sort an array of versions
const versions = ['3.0.0', '1.2.0', '2.1.0']
versions.sort(Bun.semver.order)              // ['1.2.0', '2.1.0', '3.0.0']
```

## Explicit Resource Management (using / await using)

Bun natively supports the TC39 `using` and `await using` declarations (v1.3.12+; emitted without transpilation when targeting Bun as of v1.3.14). A value with `Symbol.dispose` or `Symbol.asyncDispose` is released automatically at scope exit.

```typescript
{
  using job = Bun.cron('0 * * * *', hourly)   // job.stop() runs at scope exit
}

{
  await using view = new Bun.WebView()         // view.close() runs at scope exit
  await view.navigate('https://bun.sh')
}
```

`Bun.cron()` jobs and `Bun.WebView` are common examples of disposable Bun resources.

## Bun.ModuleGraph (v1.4.3+, experimental)

Runs many instances of one app in a single process -- per-tenant module state without a Worker
per tenant. Each graph evaluates the modules it imports afresh (top-level state, its own
`require.cache` and `import.meta`) while sharing parsed code and bytecode with the host and
other graphs; ES modules share JIT code too.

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

> **Reference**: `node_modules/bun-types/docs/runtime/module-graph.mdx`

## Bun.wrapAnsi() / Bun.sliceAnsi() (v1.3+)

ANSI-aware string manipulation for terminal output.

```typescript
const coloredText = "\x1b[31mHello, World!\x1b[0m"

// Wrap text with ANSI codes to a column width
Bun.wrapAnsi(coloredText, 80)          // 33-88x faster than wrap-ansi npm

// Slice a string while preserving ANSI escape codes
Bun.sliceAnsi(coloredText, 0, 5)       // Grapheme/ANSI-aware slicing
```

## Bun.env

Typed environment variable access (alias for `process.env`).

```typescript
Bun.env.NODE_ENV       // string | undefined
Bun.env.DATABASE_URL   // string | undefined
Bun.env.PORT           // string | undefined

// Set
Bun.env.MY_VAR = 'value'

// Delete
delete Bun.env.MY_VAR
```

## Bun.argv

Command-line arguments.

```typescript
Bun.argv: string[]   // same as process.argv
// [0] = path to bun executable
// [1] = path to script
// [2+] = user arguments
```

```typescript
// script.ts called as: bun script.ts --flag value
Bun.argv[0]  // '/usr/local/bin/bun'
Bun.argv[1]  // '/path/to/script.ts'
Bun.argv[2]  // '--flag'
Bun.argv[3]  // 'value'
```

## Bun.main

The absolute path to the entry point script.

```typescript
Bun.main: string  // '/path/to/entry.ts'
```

Useful for determining if a file is the entry point:
```typescript
if (import.meta.path === Bun.main) {
  // This file is the entry point
  main()
}
```

## import.meta Properties

```typescript
import.meta.dir       // Directory of current file (no trailing slash)
import.meta.file      // Filename (basename) of current file
import.meta.path      // Full absolute path of current file
import.meta.dirname   // Same as import.meta.dir (Node.js compat)
import.meta.filename  // Same as import.meta.path (Node.js compat)
import.meta.url       // file:// URL of current file
import.meta.main      // boolean: true if this is the entry point
import.meta.resolve(specifier)  // Resolve module specifier to URL string
```
