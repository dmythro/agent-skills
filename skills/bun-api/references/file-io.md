# File I/O Reference

> Full API: `node_modules/bun-types/docs/runtime/file-io.mdx`, `runtime/streams.mdx`,
> `runtime/binary-data.mdx`, `runtime/glob.mdx`, plus task pages under `docs/guides/read-file/`,
> `guides/write-file/`, and `guides/streams/`.

## Bun.file()

A lazy `Blob` for a path, `URL`, or fd: no I/O until a read.

```typescript
const file = Bun.file('config.json')          // or Bun.file(fd)
if (await file.exists()) {
  const config = await file.json()            // also text(), bytes(), arrayBuffer(), stream(), blob()
}
file.size; file.lastModified; file.name
file.type                                     // from the extension: 'application/json;charset=utf-8'; unknown: 'application/octet-stream'
```

A file that cannot be opened rejects the read with its errno code (`ENOENT`, `EACCES`); a
`stream()` that cannot open rejects too (v1.5+; 1.4 threw synchronously).

## Bun.write()

```typescript
Bun.write(
  destination: string | URL | BunFile | S3File | number,     // path, file, S3 object, or fd
  input: string | Blob | BunFile | ArrayBufferLike | TypedArray | BlobPart[]
       | Archive | Response | Request | ReadableStream,
  options?: { createPath?: boolean; mode?: number },          // createPath defaults to true
): Promise<number>                                            // bytes written
```

```typescript
await Bun.write('out.json', JSON.stringify(data, null, 2))
await Bun.write('copy.bin', Bun.file('orig.bin'))             // copy_file_range / sendfile
await Bun.write('image.png', await fetch(url))                // streams to disk, no buffering
await Bun.write(Bun.stdout, 'to stdout\n')                    // or the fd: Bun.write(1, ...)
```

- A `Response`, `Request`, or `ReadableStream` streams to the file; `fetch()` and S3 reads pause
  the socket at 256 KiB unread, so backpressure reaches the network.
- **`Bun.write(fd, '')` does not truncate** (v1.5+; 1.4 did): use `fs.ftruncateSync(fd)`.
  `Bun.write(path, '')` still empties the file.
- Parent directories are created unless `createPath: false`.

## FileSink (Incremental Writer)

```typescript
const writer = Bun.file('large.log').writer({ highWaterMark: 1024 * 1024 })
writer.write('line 1\n')        // number | Promise<number>
await writer.flush()            // number | Promise<number>: await before relying on the bytes
await writer.end()              // flush and close
```

`ref()` / `unref()` decide whether an open sink keeps the process alive. `Bun.stdout.writer()`
gives a sink for repeated stdout writes.

## Stdin

```typescript
const input = await Bun.stdin.text()                     // or .json(), .bytes()
for await (const chunk of Bun.stdin.stream()) {}        // Uint8Array chunks
for await (const line of console) {}                     // line by line
```

## Streams

`await new Response(stream).text()` (or `.json()`, `.bytes()`) collects a `ReadableStream`;
`Bun.write(path, stream)` writes one to disk.

## Bun.Glob

```typescript
const glob = new Bun.Glob('**/*.{ts,tsx}')    // create once, reuse
glob.match('src/index.ts')                     // true
for await (const path of glob.scan('./src')) {}     // relative paths
const all = [...glob.scanSync({ cwd: './src', absolute: true, dot: true, followSymlinks: true, onlyFiles: true })]
```

| Pattern | Matches |
|---|---|
| `*`, `**` | Any characters except `/`; any including `/` |
| `?`, `[abc]`, `[!abc]` / `[^abc]` | One character; class; negated class |
| `{a,b}` | Alternation, nested to any depth; `**` inside works |
| `{1..3}`, `{01..10}`, `{a..e}`, `{1..9..2}` | A number or letter in the range, with optional step |
| `?(a\|b)`, `*(a\|b)`, `+(a\|b)`, `@(a\|b)` | Zero or one, zero or more, one or more, exactly one |
| `!(a\|b)` | Anything in the segment except the patterns |

```typescript
new Bun.Glob('**/!(*.test).ts').match('src/cart.test.ts')   // false; src/cart.ts -> true
new Bun.Glob('v{01..10}.ts').match('v5.ts')                  // false: zero-padded range
new Bun.Glob('*[(]1).txt').match('copy(1).txt')              // true
```

**`*(1)`, `!(x)`, and `{1..3}` are patterns, not text:** `*(1).txt` means "zero or more `1`,
then `.txt`" and no longer matches `copy(1).txt`. Escape a literal parenthesis as `[(]`.
Parentheses without a prefix stay literal (`app/(marketing)/**`). The same syntax applies to
`--filter` and to `workspaces`, `files`, and `sideEffects` in `package.json`
(`"workspaces": ["packages/!(internal)"]`); Bun Shell keeps quoted text and `${}` literal.

## File Watching

```typescript
import { watch } from 'node:fs'
const watcher = watch('./src', { recursive: true }, (event, filename) => {})   // 'change' | 'rename'
watcher.close()
```

Native watchers (FSEvents, inotify, Windows): one save can report two or three events, as in
Node. Recursive Linux watches see files created after the watch starts.

## Node.js fs Notes

- Remove a tree with `fs.rm(path, { recursive: true, force: true })`. Bun 1.5 still accepts
  `fs.rmdir(path, { recursive: true })`, but Node 26 throws `ERR_INVALID_ARG_VALUE` for it.
- An exception thrown in a `node:fs` callback reaches `process.on('uncaughtException')`.
- Temporary file: ``join(tmpdir(), `app-${Bun.randomUUIDv7()}`)`` from `node:os` /
  `node:path`; Bun has no temp-file API.
