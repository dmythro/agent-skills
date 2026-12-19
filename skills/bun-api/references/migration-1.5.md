# Bun 1.4 to 1.5: Runtime Behavior Changes

**What Bun 1.5.0 (2026-12-18) changes under code written for 1.4.x.** The topic references
describe 1.5; this file gives both sides. The 1.5 side was checked on 1.5.0 unless marked
(release notes); the 1.4 side is from the release notes and this skill's 1.4.5 checks. CLI,
bundler, `bun test`, and package-manager changes: the `bun-cli` skill's
`references/migration-1.5.md`. Coming from 1.3 or an older 1.4.x, apply `migration-1.4.md` (its
Version Guide lists the per-release files) first.

## Added in 1.5

- `Bun.diff`: line, word, char, array diffs, hunks, unified patches (`utilities.md`)
- Zip in `Bun.Archive`: `format: 'zip'`, `Bun.Archive.write('x.zip')`, password-protected
  reads (`archive-and-compression.md`)
- `Promise.allKeyed()` / `Promise.allSettledKeyed()`, `import.meta.glob()` (`utilities.md`)
- Redis `{ buffer: true }` and `increx()` (`redis-client.md`)
- `Bun.Image` `jpeg({ maxBytes })` (`image.md`)
- Happy Eyeballs connects, `tls: {}` on `Bun.connect()` (`networking.md`)
- `import source mod from './x.wasm'` gives a `WebAssembly.Module`
- `util.diff()`, `node:sqlite`, and Node's experimental `node:zlib` ZIP API (`zipFiles`,
  `createZipArchive`; prints an `ExperimentalWarning` -- prefer `Bun.Archive`)
- JSC: `WebAssembly.Suspending` / `WebAssembly.promising` (JSPI),
  `WebAssembly.Memory#toResizableBuffer()` / `toFixedLengthBuffer()`

## Most Likely to Bite

1. **`Bun.serve()` runs in production mode by default.** 1.5: development mode only under
   `bun --hot` / `--watch` (and not with `NODE_ENV=production`); 1.4: development unless
   `NODE_ENV=production`. An uncaught handler error now answers `500 Something went wrong!`
   with no stack, and HTML imports are minified. Run `bun --hot server.ts` in dev, or pass
   `development: true`. `development: false` no longer implies `reusePort`
   (`http-server.md`, Development or Production Mode).
2. **An unsettled top-level await exits 13.** 1.5: when the event loop empties while a module's
   top-level `await` is pending, Bun prints `Warning: Detected unsettled top-level await` and
   exits `13`, as Node does; 1.4 exited `0` (release notes). A `process.on('SIGINT')` listener
   does not keep the process alive; a server, socket, or timer does. Replace a keep-alive
   `await new Promise(() => {})` with `setInterval(() => {}, 60_000)`.
3. **`tls: { ca: [] }` trusts nothing.** 1.5: every certificate fails; 1.4 treated `[]` as unset
   and used the default roots. Build `ca` conditionally, never as a possibly empty array.
4. **Compressed bytes differ.** New gzip, deflate, Brotli, and zstd encoders: output
   decompresses the same, but checksums, `ETag`s, and snapshots of compressed data change, and
   so does the `bun pm pack` shasum. `Bun.Image` PNG and WebP output changes too.
5. **Bun Shell scopes `A=1 cmd` to `cmd`** and throws `Unclosed single quote` on `echo Don't`
   (`shell-and-process.md`, Variables and Parsing). Package scripts on Windows run through
   Bun Shell, so this applies to them.
6. **S3 keys keep a trailing slash.** 1.5: `dir/` and `dir` are different objects; 1.4 stored
   `dir/` as `dir` (release notes) -- objects written that way are read without the slash.
7. **`fetch()` sends the method as written.** 1.5: `method: 'LIST'` sends `LIST`, and standard
   methods in any case are uppercased; 1.4 sent unrecognized methods as `GET` (release notes).
8. **`Intl` output follows CLDR 49** (ICU 78): some locale date, number, and list formats
   change, e.g. `toLocaleDateString('ko')` -- update string snapshots (release notes).
9. **`BUN_JSC_useSharedArrayBuffer` is renamed `BUN_JSC_alwaysUseSharedArrayBuffer`.** The old
   name makes Bun exit `1` with `invalid JSC environment variable`.

## Bun.serve

| | 1.5 | 1.4 |
|---|---|---|
| `new Response(Bun.file(missing))` | `404` (`HEAD` too) | `500`; `200` to `HEAD` |
| Unreadable file | `403` after `error()` runs with `EACCES` | `500` |
| Unknown method (`LIST`) | `501` | connection closed |
| `:` inside a route segment (`/files:batchGet/:id`) | literal; only `:id` is a parameter | parsed `:batchGet` too |
| `await server.stop()` | waits for HTTP/3 and cleartext HTTP/2 requests too | did not |
| `idleTimeout` (default 10) | also covers the wait for the first request; closes after 10-14 s | 8-12 s (release notes) |

Release notes: a body over `maxRequestBodySize` gets `413` and aborts `req.signal`; a streamed
response's headers go out at once; proxying `new Response(upstream.body, upstream)` drops a
`Content-Encoding` that `fetch()` already decoded; macOS and FreeBSD `{ dir }` routes refuse more
symlinks.

## fetch

| | 1.5 | 1.4 |
|---|---|---|
| Damaged compressed body | errors when read; a cut-short, correctly framed body resolves with what decoded (release notes) | rejected |
| `response.type`, `response.url` | `'basic'`; no `#fragment` | `'default'`; fragment kept |
| `fetch('file:///missing')` | rejects `ENOENT` | resolved `200`, failed on read |
| `new Request(req, { headers: {} })` | no headers | kept the original's |
| `node-fetch` network error | `FetchError` | `TypeError` |

`formData()` takes a file part's type from its `Content-Type` (release notes).

## TLS and Sockets

- `tls.setDefaultCACertificates()` sets the roots for `fetch()`, `WebSocket`, `Bun.connect()`,
  and `Bun.SQL`; 1.4 applied it to `node:tls` only. `--use-openssl-ca` drops the bundled roots
  (1.4 ignored it).
- Bundled roots follow NSS: Entrust, ePKI, Atos TrustedRoot 2011, SecureSign Root CA12, and three
  emSign roots are removed (release notes; `networking.md`, Certificate Roots).
- Connections try a host's addresses 250 ms apart (Happy Eyeballs); 1.4 opened up to four at
  once. `BUN_CONFIG_CONNECT_ATTEMPT_DELAY_MS=0` restores that (release notes).
- Connect errors carry the real code (`ENETUNREACH`); 1.4 reported `ECONNREFUSED` for most --
  recheck retry logic matching it. A failed listen has a negative `errno` (release notes).

## Bun APIs

| | 1.5 | 1.4 |
|---|---|---|
| `Bun.write(path, archive)` with `compress` | compressed | plain tar |
| `Bun.Archive.write('x.zip', files)` | zip | tar |
| `archive.extract()` | keeps mode and mtime; rejects `EXDEV` on a destination symlink leading outside | current time; wrote through the symlink |
| `Bun.gunzipSync(concatenated)` | every member | first member only |
| `Bun.write(fd, '')` | leaves the file as is: use `fs.ftruncateSync(fd)` | truncated |
| `Bun.file(missing).stream()` | rejects | threw synchronously |
| `CryptoHasher#update(s, 'utf-16le')` | UTF-16LE | UTF-8: stored digests change |
| `Bun.password.hash(123)`, `verify(1, h)` | throws `ERR_INVALID_ARG_TYPE` | accepted |
| `Bun.deepEquals` of two different functions | `false` | `true` |
| `Bun.color('currentColor')`, system colors, `light-dark()` | `null` | a color |
| `XML.stringify(v, null, 'x')` | throws | used it |
| `` $`cat < ${usedResponse}` `` | `ERR_BODY_ALREADY_USED` | read nothing |
| S3 endpoint with no host (`S3_ENDPOINT=http://`) | `ERR_S3_INVALID_ENDPOINT` | fell back to AWS |

macOS `Bun.cron` job logs move under `$(getconf DARWIN_USER_TEMP_DIR)`: re-register jobs created
on 1.4 (release notes).

## Redis

- A database the server refuses rejects `connect()`; 1.4 wrote to database `0`.
- Auth, timeout, and TLS failures have their own codes; 1.4 reported `ERR_REDIS_CONNECTION_CLOSED`
  for all. After the last retry the cause is on `error.cause`.
- Arguments are validated: `set(k, v, undefined, 'NX')` throws (1.4 dropped `NX`); a
  `Bun.file()` argument throws (1.4 sent `''`); Buffers in hashes are stored as bytes (1.4 stored
  `"255,216"`).
- The client resubscribes channels after a reconnect: remove `subscribe()` from `onconnect`.
  Subscribing over RESP2 rejects (1.4 never delivered).

## Runtime

- Node target v26.12.1; `NODE_MODULE_VERSION` stays `147`, so 1.4 native addon builds load.
- `process.versions` drops `libarchive`, `libdeflate`, `lshpack`, `picohttpparser`.
- `console.log` and `Bun.inspect` skip non-enumerable properties.
- `this` at the top of an ES module is `undefined`; a file with no `import` / `export` is CommonJS,
  where it is `module.exports`.
- `import()` of a `file:` URL keeps its `?query`: each distinct query is a separate module
  instance.
- `TextDecoder#decode()` throws `ERR_STRING_TOO_LONG` past the maximum string length (release
  notes). Many error messages are reworded: match on `.code`.
- `fs.rmdir(path, { recursive: true })` still removes the tree on 1.5.0, but Node 26 throws
  `ERR_INVALID_ARG_VALUE`: use `fs.rm(path, { recursive: true })`.
- Other `node:*` changes -- `http`, `net`, `dns`, `crypto`, `perf_hooks`, `zlib`, `tty`,
  `diagnostics_channel` -- and Windows fixes: the release notes, https://bun.com/blog/bun-v1.5.

## Types

`bun-types` 1.5 fails code that type checked on 1.4: `spawnSync().exitCode` is `number | null`
(`null` after a signal), and Redis `WITHSCORES` replies with `REV` or `LIMIT` are typed as pairs.
Pin `bun-types` to the runtime (SKILL.md, rule 4).
