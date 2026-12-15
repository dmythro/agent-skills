# Bun 1.4.1 and 1.4.2: Runtime Behavior Changes

**What changed under existing code in the first two patch releases.** 1.3 to 1.4.0 is in
`migration-1.4.md`; the APIs each release adds are indexed in `new-in-1.4.md`.

## 1.4.1

Behavior changes on top of 1.4.0. A 1.4.0 project sees these on `bun upgrade`.

- **`fetch()` verifies TLS against the URL hostname**, not a custom `Host` header, matching
  Node's fetch and curl. A request that used `headers: { Host }` to pick the certificate name
  now fails verification -- pass `tls: { serverName: "internal.example" }` instead (the typed
  key; lowercase `servername` is accepted too). The `Host` header is still sent.
- **`localhost` and `*.localhost` resolve to `::1` / `127.0.0.1` without the system resolver**
  in `fetch()`, `WebSocket`, `Bun.connect()`, and `bun install`. An `/etc/hosts` entry pointing
  `localhost` elsewhere no longer applies; `http://app.localhost:3000` works on every OS and
  inside Docker.
- **`fetch(url, { unix })` reuses connections.** Sequential requests share one socket where each
  opened its own before. A relative `unix` path resolves against the current `cwd` at call
  time, not the startup directory.
- **`ws` servers in `binaryType: "arraybuffer"` mode emit `ArrayBuffer`**, not `Uint8Array`,
  matching npm `ws`. `ServerWebSocket` and `ws` also accept `binaryType: "blob"`.
- **`AsyncLocalStorage.enterWith()` inside a timer or I/O callback** no longer leaks the store
  into unrelated callbacks, matching Node. Code that read context through that leak loses it.
- **A failed `import()` is retried** on the next call instead of rejecting with the cached
  error. `Promise.try` follows the updated spec. `WebAssembly.Module.imports()` / `exports()`
  descriptors drop the non-standard `type` field.
- **`util.inspect()` stops at `maxArrayLength`** instead of visiting every element.
- **`process.exit()` skips N-API addon finalizers and cleanup hooks**, as Node does.
- **Out-of-memory in `Blob.text()`, `Response.text()`, `TextDecoder.decode()`,
  `buffer.toString()`, and `StringDecoder`** throws `ERR_MEMORY_ALLOCATION_FAILED`; it was
  `ERR_STRING_TOO_LONG` or a crash.
- **`--no-ffi-cc`** makes `cc()` from `bun:ffi` throw `ERR_FFI_CC_DISABLED`, and `--no-addons`
  now disables `cc()` too. Workers inherit both flags.

### 1.4.0 regressions fixed in 1.4.1

Upgrade instead of working around these on a 1.4.0 runtime:

- `fetch()` with a `timeout` of 4 seconds or less aborted early with `TimeoutError`.
- `tls.checkServerIdentity` opened a new TLS connection per request.
- A streamed response lost the end of its body with `ECONNRESET` when the server closed
  during a client upload.
- `dns.lookup()` on macOS failed for VPN / split-DNS hostnames.
- `new Worker()` threw `port.on is not a function` when a library replaced
  `globalThis.MessagePort`.
- `assert.deepStrictEqual()` threw for objects with different prototypes.
- `ws` `handleUpgrade()` threw after an `await`.
- On Windows, `child_process`, `Bun.spawn`, and `Bun.which` could not find `.com` executables.
- `Bun.sql`: float8 / float4 read as text (`.simple()`, `sql.unsafe()`) decoded `'Infinity'` /
  `'-Infinity'` to `NaN` (oven-sh/bun#39777).

### Other 1.4.1 fixes

- `Bun.sql`: `timestamptz` with a seconds-level offset returned `Invalid Date` in text queries and
  arrays; a `Date` written to a MySQL `TIMESTAMP` column landed at the wrong instant under a non-UTC
  session time zone; `close()` / `ref()` / `unref()` crashed after the server dropped the
  connection; and `sql.close()` fired `onclose` for pool connections that never connected.

## 1.4.2

A bugfix release on top of 1.4.1; nothing new to opt into. What changes under existing code:

- **`.json()` rejects with the `JSON.parse` message.** `Response`, `Request`, `Blob`, `Bun.file()`,
  and `proc.stdout` `.json()` reject invalid JSON with a `SyntaxError` whose message is what
  `JSON.parse` gives (`JSON Parse error: Expected '}'`, `JSON Parse error: Unexpected EOF`)
  instead of the generic `Failed to parse JSON`. Code that matched on the old message must
  update; matching on `error instanceof SyntaxError` is unchanged.
- **`Bun.Image` decodes CMYK and YCCK JPEGs**, converting them to RGB. They rejected with
  `Image: decode failed` before, so a fallback path that caught that error for print-oriented
  JPEGs is no longer reached.
- **JavaScriptCore upgrade** (about 350 upstream commits): `Intl.PluralRules#select()` accepts a
  `BigInt` (was `TypeError`); `Intl.DurationFormat` with `style: "digital"` no longer prints a
  stray `:` when minutes is 0 and hidden; TypedArray constructors read the right element when a
  `valueOf` mutates the source array mid-conversion, and `TypedArray.prototype.slice` into an
  overlapping `Symbol.species` view copies in spec order; `Object.setPrototypeOf(handler, null)`
  on a `Proxy` handler that had already served a trap no longer crashes; `Date` objects are
  cheaper to allocate.

### 1.4.1 regressions fixed in 1.4.2

Upgrade instead of working around these on a 1.4.1 runtime:

- **`AsyncLocalStorage` memory leak.** A timer, immediate, or pending promise created inside
  `store.exit()` or a nested `store.run()` kept the outer store value alive for as long as it
  existed. `getStore()` returned the right value throughout, so it showed up as RSS growth on
  servers that stash per-request context in the store, not as wrong reads. Verified on 1.4.2:
  the outer value is collectable once the callback returns.
- **`worker_threads` `'online'` fired after the first `'message'`.** A `Worker` that posts on
  startup lost that message when the parent attached its listener after `await once(worker,
  "online")`; `@discordjs/ws` hung on it. The order now matches Node.

### Other 1.4.2 fixes

- A rare crash in long-running processes after a prototype that JIT-optimized code had cached
  property lookups through was garbage-collected.
- On musl (Alpine images), `Array.prototype.splice`, `shift`, or shrinking `array.length` on an
  array of objects could crash on a GC thread or hang while the GC was marking.
- On Linux, when registering a `Bun.file().writer()` `FileSink` with epoll failed (for example
  with `fs.epoll.max_user_watches` exhausted), its file descriptor was closed twice, which could
  close an unrelated descriptor that had reused the number.
