# File I/O Reference

> Full API: `node_modules/bun-types/docs/runtime/file-io.mdx`,
> `runtime/streams.mdx`, `runtime/binary-data.mdx`, `runtime/glob.mdx`, plus ~40 task-shaped
> pages under `docs/guides/read-file/`, `guides/write-file/`, and `guides/streams/`.

**Changed in 1.4:** `fs.rmdir` no longer accepts `{ recursive: true }` -- it throws
`ERR_INVALID_ARG_VALUE`, matching Node. Use `fs.rm(path, { recursive: true, force: true })`.
Exceptions thrown inside `node:fs` callbacks now reach `process.on("uncaughtException")`
rather than `unhandledRejection`. Errors from async native APIs (`fs.promises`, `Bun.file()`,
S3, DNS, crypto, `fetch`) now carry async stack traces pointing at the `await` in your code.

## Bun.file()

Creates a lazy `BunFile` reference. No I/O happens until you call a read method.

```typescript
Bun.file(path: string | URL): BunFile
Bun.file(fd: number): BunFile        // From file descriptor
```

### BunFile Interface

```typescript
interface BunFile extends Blob {
  // Read methods (all async)
  text(): Promise<string>
  json(): Promise<any>
  arrayBuffer(): Promise<ArrayBuffer>
  stream(): ReadableStream<Uint8Array>
  blob(): Promise<Blob>
  bytes(): Promise<Uint8Array>

  // Metadata
  readonly size: number              // File size in bytes
  readonly type: string              // MIME type (auto-detected from extension)
  readonly name: string | undefined  // File path

  // Existence check
  exists(): Promise<boolean>

  // Writer (for incremental writes)
  writer(options?: { highWaterMark?: number }): FileSink

  // Last modified
  readonly lastModified: number      // Unix timestamp (ms)
}
```

### MIME Type Detection

Bun auto-detects MIME types from file extensions:
- `.json` → `application/json`
- `.txt` → `text/plain`
- `.html` → `text/html`
- `.css` → `text/css`
- `.js` → `text/javascript`
- `.ts` → `application/typescript`
- `.png` → `image/png`
- `.jpg`/`.jpeg` → `image/jpeg`
- `.svg` → `image/svg+xml`
- `.pdf` → `application/pdf`
- `.wasm` → `application/wasm`

## Bun.write()

Write data to a file or file descriptor. Creates parent directories if needed.

```typescript
Bun.write(
  destination: string | BunFile | S3File | number,  // Path, BunFile, S3 file, or fd
  input: string | Blob | BunFile | BlobPart[] | ArrayBufferLike | NodeJS.TypedArray
       | Archive | Response | Request | ReadableStream,
  options?: { createPath?: boolean, mode?: number }  // createPath: true by default; mode applies to path destinations
): Promise<number>  // Returns bytes written
```

**Streaming (v1.4.1+).** A `Response`, `Request`, or `ReadableStream` input is streamed to the
file; the whole body was buffered in memory before (a 128 MiB download added ~160 MB of RSS,
now ~13 MB). `fetch()` and S3 reads pause the socket at 256 KiB of unread data, so backpressure
reaches the network.

### Overload Examples

```typescript
// String to path
await Bun.write('output.txt', 'content')

// BunFile to path (efficient copy, uses sendfile/copy_file_range)
await Bun.write('copy.txt', Bun.file('original.txt'))

// ArrayBuffer/Uint8Array to path
await Bun.write('binary.dat', new Uint8Array([0x00, 0x01, 0x02]))

// Response body to path (streamed, v1.4.1+)
const response = await fetch('https://example.com/image.png')
await Bun.write('image.png', response)

// String to BunFile
await Bun.write(Bun.file('output.txt'), 'content')

// String to file descriptor
await Bun.write(1, 'to stdout')     // fd 1 = stdout
await Bun.write(2, 'to stderr')     // fd 2 = stderr

// ReadableStream to file
await Bun.write('stream-output.txt', readableStream)
```

### Common Patterns

```typescript
// JSON transform
const data = await Bun.file('input.json').json()
data.version = '2.0.0'
await Bun.write('output.json', JSON.stringify(data, null, 2))

// File generation from template
const template = await Bun.file('template.html').text()
const output = template.replace('{{title}}', 'My Page')
await Bun.write('index.html', output)

// Check if file exists before reading
const file = Bun.file('config.json')
if (await file.exists()) {
  const config = await file.json()
}
```

## FileSink (Incremental Writer)

For writing large files incrementally without holding everything in memory.

```typescript
const file = Bun.file('large-output.txt')
const writer = file.writer({ highWaterMark: 1024 * 1024 }) // 1MB buffer

writer.write('line 1\n')
writer.write('line 2\n')
writer.write(new Uint8Array([0x0a]))
writer.flush()               // Force flush buffer to disk
writer.end()                 // Flush and close
```

### FileSink Interface

```typescript
interface FileSink {
  write(data: string | Uint8Array | ArrayBuffer): number  // Returns bytes written
  flush(): void              // Flush buffer to disk
  end(data?: string | Uint8Array): number  // Write final data, flush, close
  start(options?: { highWaterMark?: number }): void
  ref(): void                // Prevent process exit
  unref(): void              // Allow process exit
}
```

## Stdio

```typescript
Bun.stdin   // BunFile for standard input
Bun.stdout  // BunFile for standard output
Bun.stderr  // BunFile for standard error
```

### Reading stdin

```typescript
// Read all at once
const allInput = await Bun.stdin.text()

// Read as JSON
const data = await Bun.stdin.json()

// Read as bytes
const bytes = await Bun.stdin.bytes()

// Stream stdin
const reader = Bun.stdin.stream().getReader()
while (true) {
  const { done, value } = await reader.read()
  if (done) break
  // process value (Uint8Array)
}

// Async iteration
for await (const chunk of Bun.stdin.stream()) {
  // process chunk
}
```

### Writing to stdout/stderr

```typescript
await Bun.write(Bun.stdout, 'Hello stdout\n')
await Bun.write(Bun.stderr, 'Hello stderr\n')

// Or use the writer for multiple writes
const out = Bun.stdout.writer()
out.write('line 1\n')
out.write('line 2\n')
out.flush()
```

## Bun.Glob

Pattern matching for file paths.

```typescript
new Bun.Glob(pattern: string)
```

### Methods

```typescript
interface Glob {
  // Test if a string matches the pattern
  match(path: string): boolean

  // Async scan directory
  scan(options?: string | GlobScanOptions): AsyncIterable<string>

  // Sync scan directory
  scanSync(options?: string | GlobScanOptions): Iterable<string>
}

interface GlobScanOptions {
  cwd?: string              // Directory to scan (default: '.')
  dot?: boolean             // Include dotfiles (default: false)
  onlyFiles?: boolean       // Skip directories (default: true)
  absolute?: boolean        // Return absolute paths (default: false)
  followSymlinks?: boolean  // Follow symlinks (default: false)
}
```

### Pattern Syntax

| Pattern | Matches |
|---|---|
| `*` | Any characters except `/` |
| `**` | Any characters including `/` (recursive) |
| `?` | Single character except `/` |
| `[abc]` | Character class |
| `[!abc]` or `[^abc]` | Negated character class |
| `{a,b,c}` | Alternation; nests to any depth as of v1.4.4 (10 levels and 10 groups before) |
| `{1..3}`, `{01..10}`, `{a..e}`, `{1..9..2}` | A number or letter in the range; the third value is the step (v1.4.4+) |
| `?(a\|b)`, `*(a\|b)`, `+(a\|b)` | Zero or one, zero or more, one or more of the patterns (v1.4.4+) |
| `@(a\|b)` | Exactly one of the patterns (v1.4.4+) |
| `!(a\|b)` | Anything in a path segment except the patterns (v1.4.4+) |

```typescript
new Bun.Glob('**/!(*.test).ts').match('src/cart.test.ts')   // false; src/cart.ts -> true
new Bun.Glob('src/@(app|lib)/**/*.ts').match('src/app/a.ts') // true
new Bun.Glob('v{01..10}.ts').match('v05.ts')                 // true; 'v5.ts' -> false
new Bun.Glob('*[(]1).txt').match('copy(1).txt')              // true: a literal "(" -- see below
```

**Changed in 1.4.4 -- extglob and ranges.** Bun 1.4.3 matched these characters literally. Patterns
that relied on that change meaning: `*(1).txt` matched `copy(1).txt` and now means "zero or more
`1`, then `.txt`"; `!(g)/a.ts` negated the literal `(g)/a.ts` (everything else matched) and now
means `a.ts` in any folder but `g`; `{1..3}` was the text `1..3`. Escape a literal parenthesis as
`[(]`. Parentheses without a
prefix stay literal (`app/(marketing)/**`), file names containing these characters still match
ordinary patterns, and the same syntax applies wherever Bun takes a glob: `--filter`, and
`workspaces`, `files`, and `sideEffects` in `package.json` (`"workspaces": ["packages/!(internal)"]`
works). Bun Shell still treats quoted text and `${}` values literally.

Also fixed in 1.4.4: `**` inside braces (`{src/**,lib/**}`) matched like `*`; and `scan()` /
`scanSync()` treated a truthy non-`true` option (`{ dot: 1 }`) as `false` (release notes for the
last). `match()` is 1.6x to 5x faster; create the `Glob` once and reuse it.

### Examples

```typescript
const glob = new Bun.Glob('**/*.{ts,tsx}')

// Check match
glob.match('src/index.ts')      // true
glob.match('README.md')         // false

// Scan files
for await (const path of glob.scan('./src')) {
  console.log(path)             // Relative paths
}

// Scan with options
const paths = []
for await (const path of glob.scan({
  cwd: './src',
  absolute: true,
  dot: true,
  followSymlinks: true,
})) {
  paths.push(path)
}

// Collect all matches into array
const allFiles = Array.from(glob.scanSync('./src'))
```

## File Watching

```typescript
import { watch } from 'fs'

// Watch a file
const watcher = watch('file.txt', (event, filename) => {
  console.log(event, filename)   // 'change' or 'rename'
})

// Watch a directory
const watcher = watch('./src', { recursive: true }, (event, filename) => {
  console.log(event, filename)
})

// Stop watching
watcher.close()
```

Note: Bun uses native OS file watching (FSEvents on macOS, inotify on Linux). As of v1.3.14, recursive directory watching on Linux detects files created after the watch starts and re-emits events when a watched file is deleted and recreated.

## ReadableStream Utilities

```typescript
// Convert ReadableStream to string
const text = await new Response(stream).text()

// Convert ReadableStream to JSON
const json = await new Response(stream).json()

// Convert ReadableStream to ArrayBuffer
const buf = await new Response(stream).arrayBuffer()

// Pipe ReadableStream to file
await Bun.write('output.txt', stream)
```

## Temporary Files

Bun doesn't have a built-in temp file API, but you can use:

```typescript
import { tmpdir } from 'os'
import { join } from 'path'

const tmpPath = join(tmpdir(), `bun-${Bun.randomUUIDv7()}`)
await Bun.write(tmpPath, 'temp content')

// Clean up
const { unlinkSync } = require('fs')
unlinkSync(tmpPath)
```

## Script Patterns

### CLI Script Template

```typescript
#!/usr/bin/env bun

const args = Bun.argv.slice(2)
const command = args[0]

switch (command) {
  case 'generate':
    await generate(args.slice(1))
    break
  case 'process':
    await processFiles(args.slice(1))
    break
  default:
    console.log('Usage: script <generate|process> [args]')
    process.exit(1)
}
```

### File Generator

```typescript
const glob = new Bun.Glob('**/*.schema.json')

for await (const path of glob.scan('./schemas')) {
  const schema = await Bun.file(`./schemas/${path}`).json()
  const code = generateTypeScript(schema)
  const outPath = path.replace(/\.schema\.json$/, '.ts')
  await Bun.write(`./generated/${outPath}`, code)
}
```

### Data Pipeline

```typescript
import { $ } from 'bun'
import { Database } from 'bun:sqlite'

// Fetch data
const data = await $`curl -s https://api.example.com/data`.json()

// Process and store
const db = new Database('output.sqlite')
db.exec('CREATE TABLE IF NOT EXISTS items (id TEXT PRIMARY KEY, value TEXT)')

const insert = db.prepare('INSERT OR REPLACE INTO items (id, value) VALUES (?, ?)')
const batch = db.transaction((items) => {
  for (const item of items) {
    insert.run(item.id, JSON.stringify(item))
  }
})

batch(data.items)
db.close()
```
