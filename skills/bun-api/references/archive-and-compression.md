# Archives and Compression

> Full API: `node_modules/bun-types/docs/runtime/archive.mdx`; `CompressionStream` options are
> typed in `bun-types/globals.d.ts`.

## Bun.Archive

Tar, tar.gz, and zip (v1.5+) in memory or on disk. Replaces `tar`, `archiver`, `adm-zip`, `jszip`.

```typescript
const files = { 'hello.txt': 'Hello', 'data/x.json': JSON.stringify({ a: 1 }) }

await Bun.write('out.tar', new Bun.Archive(files))
await Bun.write('out.tar.gz', new Bun.Archive(files, { compress: 'gzip', level: 9 }))
await Bun.write('out.zip', new Bun.Archive(files, { format: 'zip' }))   // v1.5+
await Bun.Archive.write('out.zip', files)                       // a .zip path writes zip (v1.5+)
await Bun.Archive.write('out.tar.gz', files, { compress: 'gzip' }) // any other path writes tar; the extension never gzips
await Bun.Archive.write('out.jar', files, { format: 'zip' })     // an explicit format overrides the extension
```

| Option | Values |
|---|---|
| `format` (v1.5+) | `'tar'` (default), `'zip'` |
| `compress` | tar: `'gzip'` (default none); zip: `'deflate'` (default), `'store'`, `'zstd'` |
| `level` | gzip and zip `'deflate'`: 1-12, default 6; zip `'zstd'`: 1-22, default 3 |
| `password` (v1.5+) | Reading a zip only; on create it throws. Errors: `ERR_ZIP_MISSING_PASSWORD`, `ERR_ZIP_INVALID_PASSWORD` |
| `encoding` (v1.5+) | Reading a zip only: WHATWG label for non-UTF-8 entry names (`'cp437'`) |

Contents may be `string`, `Blob` (including `Bun.file()`), `ArrayBufferView`, or `ArrayBuffer`;
a key ending in `/` with contents throws (v1.5+).

**On 1.4.x, `Bun.write(path, archive)` ignores `compress`** and writes a plain tar -- write
`await archive.bytes()` there; `Archive.write('x.zip', ...)` also wrote a tar. 1.5 honors both.

### Reading Archives

An `Archive` is **not iterable** (`TypeError: {} is not iterable`): use `files()` or `extract()`.

```typescript
const archive = new Bun.Archive(Bun.file('in.zip'))            // Blob or bytes; tar, gzip, zip detected
const files = await archive.files()                             // Map<string, File>, in memory
const ts = await archive.files(['**/*.ts', '!**/*.test.ts'])
const count = await archive.extract('./out')                    // number of entries written
await archive.extract('./out', { glob: ['src/**'], mtime: false })
const secret = new Bun.Archive(Bun.file('secret.zip'), { password: 'pw' })
```

- `extract()` creates the target, keeps each entry's permissions and modification time (v1.5+;
  1.4 stamped the current time -- `{ mtime: false }` restores that), drops a leading `/`, and
  resolves `..` without climbing out (`../a` lands as `out/a`).
- Symlink entries whose target is absolute or climbs out are skipped and not counted (v1.5+).
  A symlink already in the destination that is absolute or leads outside makes `extract()`
  reject with `EXDEV`; 1.4 wrote through it. A relative symlink inside the destination is
  followed. Windows skips every symlink entry and does not check junctions or symlinks already
  in the destination: extract only into a directory you created.
- `files()` returns regular files only, keyed by the raw entry names, `/` and `..` included --
  sanitize a name before writing it yourself, and prefer `extract()` for large archives.
- `files()` and `extract()` reject a truncated or corrupted archive.

## Compression

```typescript
Bun.gzipSync(data, { level?, memLevel?, windowBits?, strategy? }): Uint8Array   // level -1-9, memLevel 1-9, strategy 0-4
Bun.gunzipSync(data): Uint8Array        // decodes every member of a concatenated gzip (v1.5+; 1.4 stopped after the first)
Bun.deflateSync(data, { level?, memLevel?, windowBits?, strategy? }): Uint8Array
Bun.inflateSync(data): Uint8Array
Bun.zstdCompressSync(data, { level? }): Uint8Array   // level 1-22, default 3
Bun.zstdDecompressSync(data, knownSize?): Uint8Array
```

`data` is a `string`, `ArrayBuffer`, or view. Out-of-range options throw: `memLevel` and
`strategy` a `RangeError` (`ERR_OUT_OF_RANGE`), a gzip `level` `Zlib error: Invalid argument`,
a zstd `level` `ERR_INVALID_ARG_TYPE`.

**1.5 compresses to different bytes** than 1.4 (new gzip, deflate, Brotli, and zstd encoders,
up to 30x faster): output decompresses the same, but hashes or snapshots of compressed bytes
change, including the `bun pm pack` shasum.

### CompressionStream Levels

`new CompressionStream(format, { level, highWaterMark })`: `highWaterMark` (Bun extension,
default 64 KiB) bounds output per step. Without `level`, each format's default applies -- for
`brotli` that is quality 11, too slow for large dynamic responses.

| Format | `level` range |
|---|---|
| `gzip`, `deflate`, `deflate-raw` | 0-9 |
| `brotli` | 0-11 |
| `zstd` | 1-22 |

```typescript
// Inside a Bun.serve handler
const body = Bun.file('big.json').stream().pipeThrough(new CompressionStream('brotli', { level: 4 }))
return new Response(body, { headers: { 'Content-Encoding': 'br' } })

new CompressionStream('gzip', { level: 10 })   // RangeError: ... between 0 and 9 for gzip
```
