# New in Bun 1.4.x

**A compact index of the APIs each 1.4.x release added** -- reach for these when the task fits,
then read the linked doc before writing code. Untagged rows landed in 1.4.0; 1.4.2 and 1.4.5
added none. What each release changed under existing code is in `migration-1.4.md` (1.4.0) and
the per-release files beside it.

| API | Use it for | Doc (`node_modules/bun-types/docs/`) |
|---|---|---|
| `Bun.XML.parse()` / `.stringify()` | XML without `fast-xml-parser`/`xml2js`; `.xml` imports return the parsed doc | `runtime/xml.mdx` |
| `Bun.TOML.stringify()` | Writing TOML (parser now TOML v1.1.0 conformant) | `runtime/toml.mdx` |
| `Bun.secrets` | Storing credentials in the OS keychain instead of a dotfile (experimental) | `runtime/secrets.mdx` |
| `Bun.spawn({ cgroup })` | Capping a child's memory/PIDs on Linux before it starts | `runtime/child-process.mdx` |
| `Bun.Image.fromClipboard()` | Reading an image off the system pasteboard (macOS/Windows) | `runtime/image.mdx` |
| `res.textStream()` / `req.textStream()` | Iterating a body as decoded UTF-8 strings, not bytes | no docs page -- see `bun-types/fetch.d.ts` |
| `fetch(url, { compress: 'gzip' })` | Compressing a request body and setting `Content-Encoding` | `runtime/networking/fetch.mdx` |
| `routes: { '/x/*': { dir: './public' } }` | Serving a directory; replaces `express.static`/`sirv` | `runtime/http/routing.mdx` |
| `process.on('memoryPressure', fn)` | Dropping caches when the OS reports low memory; the listener receives `'warning'` or `'critical'` | no docs page -- see `bun-types/overrides.d.ts` |
| `Bun.isStandaloneExecutable` | Branching inside a `--compile` binary, allocation-free | `bundler/executables.mdx` |
| ML-DSA / ML-KEM | Post-quantum signatures and key encapsulation | `runtime/nodejs-compat.mdx` |
| `Bun.serve({ http2: true })` (v1.4.1+) | HTTP/2 and HTTP/1.1 on one port; `http1: false` for HTTP/2-only | `runtime/http/server.mdx` |
| `Bun.write(path, response)` streams (v1.4.1+) | Downloading to disk without buffering the body | `runtime/file-io.mdx` |
| `WebSocket#pause()` / `resume()` / `isPaused` (v1.4.1+) | Client-side backpressure toward the peer (Bun extension) | no docs page -- see `bun-types/bun.d.ts` |
| `crypto.argon2Sync()` / callback `argon2()` (v1.4.1+) | Raw Argon2 tags matching Node byte-for-byte; `Bun.password` for PHC strings | `runtime/nodejs-compat.mdx` |
| `fetch(url, { unix })` keep-alive (v1.4.1+) | Reused Unix-socket connections; `tls: { ca }` honored | `runtime/networking/fetch.mdx` |
| `binaryType: "blob"` on `ServerWebSocket` (v1.4.1+) | Receiving binary frames as `Blob`, as the client does | `runtime/http/websockets.mdx` |
| `import x from "./f" with { type: "text" }` typed (v1.4.1+) | Loader-typed imports on TypeScript 7.1+ (`text`, `file`, `md`, `markdown`, `toml`, `yaml`, `jsonc`, `json5`, `xml`, `sqlite`, `html`) | `bun-types/ts7.1/import-attributes.d.ts` |
| `Bun.FetchSession` (v1.4.3+) | Per-client TLS, proxy, and keep-alive settings with a private pool; replaces `undici` `Agent` / `dispatcher` | `runtime/networking/fetch.mdx` |
| `fetch(url, { proxy: false })`, `respectNoProxy` (v1.4.3+) | Skipping the proxy environment for one request, or ignoring `NO_PROXY` for an explicit proxy | `runtime/networking/fetch.mdx` |
| `Bun.ModuleGraph` (v1.4.3+, experimental) | Many instances of one app in one process, each with fresh module state and its own timers and I/O; not a sandbox | `runtime/module-graph.mdx` |
| `--disallow-code-generation-from-strings[=strict]` (v1.4.3+) | Making `eval()` / `new Function()` -- and with `=strict`, `node:vm` and imports of code from `data:` / `blob:` URLs (data such as JSON still loads) -- throw `EvalError` | `runtime/code-generation-from-strings.mdx` |
| `new CompressionStream(format, { level })` (v1.4.3+) | Trading ratio for speed on streamed bodies | no docs page -- see `bun-types/globals.d.ts` |
| `If-Range` in `Bun.serve` (v1.4.3+) | Resumable downloads that restart in full when the file changed | `runtime/http/routing.mdx` |
| `Bun.secrets.set({ persist: "local" })` (v1.4.3+) | Keeping a Windows credential on this machine instead of roaming with the account | `runtime/secrets.mdx` |
| `Bun.unsafe.setJITPolicy()` (v1.4.3+) | Restoring the normal JIT once a `--compile-jit-policy` executable is interactive | `bundler/executables.mdx` |
| `db.function()` / `db.aggregate()` (v1.4.4+) | SQL functions, aggregates, and window functions written in JavaScript in `bun:sqlite` | `runtime/sqlite.mdx` |
| `db.onInsert` / `onUpdate` / `onDelete` (v1.4.4+) | Reacting to each row this `Database` writes (no queries inside the hook) | `runtime/sqlite.mdx` |
| `new SQL({ transform: SQL.camel })` (v1.4.4+) | `first_name` columns as `firstName` both ways, any adapter; also `SQL.pascal`, `SQL.kebab` | `runtime/sql.mdx` |
| `sql.json(value)` (v1.4.4+) | Storing a number, string, boolean, or JSON `null` as JSON | `runtime/sql.mdx` |
| `query.cancel()` (v1.4.4+, working) | Stopping a running PostgreSQL query; the method existed but did nothing | `runtime/sql.mdx` |
| `query.writable()` / `query.readable()` (v1.4.4+) | PostgreSQL `COPY ... FROM STDIN` / `TO STDOUT` as web streams | `runtime/sql.mdx` |
| `result.columns` / `result.statement` (v1.4.4+) | Column types and the statement text on PostgreSQL and MySQL | `runtime/sql.mdx` |
| `ServerWebSocket#pause()` / `resume()` / `isPaused` (v1.4.4+) | Server-side backpressure against a client that sends too fast | `runtime/http/websockets.mdx` |
| `websocket.error(error, ws)` (v1.4.4+) | Closing the socket whose handler threw | `runtime/http/websockets.mdx` |
| `new WebSocket(url, { proxy: { url, tls } })` (v1.4.4+) | Separate TLS options for an HTTPS proxy and the server | no docs page -- see `bun-types/bun.d.ts` |
| `createWebSocketStream()` from `ws` (v1.4.4+) | A Node `Duplex` over a `ws` socket; threw "Not supported yet in Bun" | npm `ws` docs |
| `Bun.Glob` extglob and `{1..3}` (v1.4.4+) | `!(*.test).ts`, `@(app\|lib)`, numbered shards -- also in `workspaces` and `--filter` | `runtime/glob.mdx` |
