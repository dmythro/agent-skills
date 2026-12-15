# Archives and Compression

> Full API: `node_modules/bun-types/docs/runtime/archive.mdx`; `CompressionStream` options are
> typed in `bun-types/globals.d.ts`.

## Bun.Archive

Create and extract tarballs with optional gzip compression.

```typescript
// Create an archive from an object mapping filenames to content
const archive = new Bun.Archive({
  "hello.txt": "Hello, World!",
  "data.json": JSON.stringify({ key: "value" }),
})

// Write uncompressed tar
await Bun.write("archive.tar", archive)

// Create with gzip compression -- write the bytes, not the Archive (see below)
const compressed = new Bun.Archive(
  { "hello.txt": "Hello, World!" },
  { compress: "gzip" }
)
await Bun.write("archive.tar.gz", await compressed.bytes())

// Gzip with custom compression level (1-12, default 6)
const maxCompressed = new Bun.Archive(
  { "hello.txt": "Hello, World!" },
  { compress: "gzip", level: 12 }
)
```

File contents may be `string`, `Blob` (including `Bun.file()`), `ArrayBufferView`, or `ArrayBuffer`.

### Compression Gotcha

**`Bun.write(path, archive)` ignores the constructor's `compress` option** and writes a plain
tar, even when the filename ends in `.tar.gz`. Verified on v1.4.0 through v1.4.4: the output carries a POSIX
tar header, not the gzip magic bytes. Bun's own docs show this form as compressing -- it does
not (tracked upstream: oven-sh/bun#30234). `.bytes()` and `.blob()` do honor `compress`:

```typescript
await Bun.write("out.tar.gz", compressed)                 // WRONG -- uncompressed tar despite compress: "gzip"
await Bun.write("out.tar.gz", await compressed.bytes())   // correct -- real gzip
```

### Reading Archives

An `Archive` is **not iterable** -- `for (const [name, content] of archive)` throws
`TypeError: {} is not iterable`. Use `files()` or `extract()`.

```typescript
// Read from file (auto-detects gzip)
const tarball = await Bun.file("archive.tar.gz").bytes()
const archive = new Bun.Archive(tarball)

// Read contents into memory -- Map<string, File>
const files = await archive.files()
for (const [path, file] of files) {
  console.log(path, file.size, await file.text())
}

// Filter with globs (negative patterns supported)
const tsFiles = await archive.files(["**/*.ts", "!**/*.test.ts"])

// Extract straight to disk -- returns the number of entries
const count = await archive.extract("./output")
await archive.extract("./output", { glob: ["src/**", "!node_modules/**"] })
```

`extract()` creates the target directory, drops a leading `/` and resolves `..` without climbing
out (`/a` and `../a` land as `output/a`), and skips a symlink entry whose target is absolute or
climbs out -- still counted, unless a `glob` was passed. It is no containment boundary: it writes
through a symlink already in the destination, so extract an untrusted archive into a fresh
directory (verified on 1.4.5). Windows always skips symlinks. `files()` loads contents into memory, returns regular files only, and keys them by the
raw entry names, `/` and `..` included -- sanitize a name before writing it to disk yourself, and
prefer `extract()` for large archives. As of v1.4.4, `extract(dir, { glob })` and `files()`
reject a truncated or corrupted archive, like `extract(dir)`; 1.4.3 resolved with the entries
read so far (release notes).

## Compression

### Gzip

```typescript
Bun.gzipSync(data: Uint8Array | string | ArrayBuffer, options?: { level?: number; memLevel?: number; windowBits?: number; strategy?: number }): Uint8Array
Bun.gunzipSync(data: Uint8Array | ArrayBuffer): Uint8Array
```

```typescript
const compressed = Bun.gzipSync('hello world')
const original = Bun.gunzipSync(compressed)
new TextDecoder().decode(original)  // 'hello world'

// Max compression
Bun.gzipSync(data, { level: 9, memLevel: 9 })
```

`memLevel` (1-9) and `strategy` (0-4) take effect for `gzipSync()` and `deflateSync()` as of
v1.4.4, and a value out of range throws `RangeError` (`ERR_OUT_OF_RANGE`); 1.4.3 ignored both
options and compressed with the defaults.

### Deflate

```typescript
Bun.deflateSync(data: Uint8Array | string | ArrayBuffer, options?: { level?: number; memLevel?: number; windowBits?: number; strategy?: number }): Uint8Array
Bun.inflateSync(data: Uint8Array | ArrayBuffer): Uint8Array
```

### Zstandard (zstd)

```typescript
Bun.zstdCompressSync(data: Uint8Array | string | ArrayBuffer, options?: { level?: number }): Uint8Array
Bun.zstdDecompressSync(data: Uint8Array | ArrayBuffer, knownSize?: number): Uint8Array
```

```typescript
// Fast compression (level 1)
Bun.zstdCompressSync(data, { level: 1 })

// Better compression (level 19)
Bun.zstdCompressSync(data, { level: 19 })

// Default level: 3
Bun.zstdCompressSync(data)
```

### CompressionStream Levels (v1.4.3+)

`CompressionStream` takes a second options argument: `level` picks the compression level and
`highWaterMark` (Bun extension, default 64 KiB) bounds output per step. Omitting `level` keeps
each format's default -- zlib's default, brotli quality 11 (very slow for large dynamic
responses), zstd 3.

| Format | `level` range |
|---|---|
| `gzip`, `deflate`, `deflate-raw` | 0-9 |
| `brotli` | 0-11 |
| `zstd` | 1-22 |

```typescript
// Inside a Bun.serve handler
const body = Bun.file('big.json').stream().pipeThrough(new CompressionStream('brotli', { level: 4 }))
return new Response(body, { headers: { 'Content-Encoding': 'br' } })

new CompressionStream('gzip', { level: 10 })   // RangeError: The compression level must be an integer between 0 and 9 for gzip
```

Bun 1.4.2 accepts `level` and silently ignores it: output size is identical at every level.

