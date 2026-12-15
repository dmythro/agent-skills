---
name: bun-api
description: >-
  Bun runtime APIs for TypeScript code: Bun.serve and WebSockets, fetch with
  proxies and FetchSession, Bun.file/write, Glob, the Bun.$ shell, spawn,
  SQL (Bun.sql, bun:sqlite), S3, Redis, archives and compression, images, a
  headless browser, cron, secrets, parsers and hashing. Use when writing or
  reviewing code that runs on Bun -- scripts, servers, data access, file
  processing -- in a project with bun.lock or bunfig.toml. Not for bun CLI
  commands (bun-cli), non-Bun runtimes or ORM tooling
---

# Bun Runtime API

**Which Bun runtime API to reach for instead of a Node.js built-in or an npm package, and the rules that keep Bun code correct across releases.** This file holds the rules and the API map; the References table names the file with the signatures, options and version notes for each topic, and the Bun doc page beside it. Bun runs TypeScript natively -- `bun file.ts`, no `tsc`, `ts-node` or build step -- and running never type checks: that is `bun check` (v1.4.3+, `bun-cli` skill).

**Verified against Bun v1.4.5** (2026-11-19). Features are tagged with the version that
introduced them (`v1.4+`, `v1.4.1+`, `v1.4.2+`, `v1.4.3+`, `v1.4.4+`, `v1.4.5+`). Where a
release changed existing behavior, both behaviors are stated so this skill stays correct on
older projects -- check `bun --version` before relying on a version-tagged item.

## Version Guide: What Each 1.4.x Release Changes

| Release | Adds | Changes under existing code | Upgrade to it when |
|---|---|---|---|
| **1.4.0** (2026-08-20) | `Bun.XML`, `TOML.stringify()`, `Bun.secrets`, `spawn({ cgroup })`, `{ dir }` routes, `textStream()`, `fetch({ compress })`, ML-DSA / ML-KEM, native web streams with backpressure | `Bun.cron` reads local time, duplicate headers join with `", "`, `Temporal` is on, Node 26 target (`NODE_MODULE_VERSION` 147), `rejectUnauthorized: true` for `Bun.connect` / `Bun.listen`, MySQL dates decode as UTC, `fetch` network errors are `TypeError` | You want the 1.4 APIs -- audit cron schedules, self-signed dev servers, and MySQL date offsets first |
| **1.4.1** (2026-09-04) | `Bun.serve({ http2 })`, streaming `Bun.write(path, response)`, client `WebSocket#pause()`, `crypto.argon2Sync()`, Unix-socket keep-alive | `fetch()` verifies TLS against the URL host, not a `Host` header; `localhost` resolves without the system resolver | Never as a target: `AsyncLocalStorage` values leak and a worker's `'online'` fires after its first message -- use 1.4.2 or later |
| **1.4.2** (2026-09-05) | Nothing (bugfix release) | `.json()` rejects with the `JSON.parse` message; CMYK / YCCK JPEGs decode | You are on 1.4.1 |
| **1.4.3** (2026-10-10) | `Bun.FetchSession`, `Bun.ModuleGraph`, `CompressionStream` levels, `If-Range`, `fetch({ proxy: false })` | A per-request `checkServerIdentity` costs a connection per request, an unawaited rejected `fetch()` exits 1, `ALL_PROXY` and wider `NO_PROXY` syntax apply, the code-generation flag is enforced, `sql.begin()` rejects rolled-back transactions | You need per-client TLS or proxy settings, or hit 1.4.1-era bugs (`promisify(setTimeout)`, keep-alive `ECONNRESET`s) |
| **1.4.4** (2026-10-22) | `bun:sqlite` functions and update hooks, `SQL.camel` transforms, `sql.json()`, working `query.cancel()`, PostgreSQL `COPY` streams, server `ws.pause()`, `error(error, ws)`, extglob in `Bun.Glob`, `createWebSocketStream()` | WebSocket close codes (`1005`, `1006`, `1001`) and `ws` events, glob meaning of `*(...)` / `{1..3}`, mTLS needs `requestCert`, multi-statement SQLite errors throw, `Bun.hash()` without data throws | You use `bun:sqlite`, `Bun.SQL`, `ws`, or WebSocket servers -- and leave 1.4.3 if you stream JSONL |
| **1.4.5** (2026-11-19) | Nothing (security release: lsquic, c-ares, SQLite 3.54.1, llhttp, BoringSSL) | A custom TLS root must permit the chain (`INVALID_PURPOSE`, `PATH_LENGTH_EXCEEDED`), an expired leaf of an unknown issuer reports `CERT_HAS_EXPIRED`, SQLite refuses `ALTER TABLE` on `rowid` / `oid` / `_rowid_` columns (Linux, Windows) | Always: it fixes HTTP/3, TLS, DNS, and Zstandard vulnerabilities, and RSA signatures over SHA-3 -- test private-CA connections first |

**Default to the newest patch.** Each patch fixes regressions from the ones before it (listed per
release in the migration references), so pinning an older "known good" 1.4.x keeps known bugs.
Before moving a codebase up, read the "Changes under existing code" column for every release in
between: those are the edits an upgrade can force.

## When to Use

- Scripts: generating files, parsing data, running migrations, file pipelines, shell automation
- HTTP and WebSocket servers, `fetch()` clients, raw sockets
- Databases: `bun:sqlite` for embedded or in-memory data; `Bun.sql` when the project has `DATABASE_URL` (PostgreSQL, MySQL, SQLite)
- S3 storage when the project has `AWS_ACCESS_KEY_ID` or S3-compatible credentials (`Bun.s3`); Redis / Valkey caching and pub/sub when it has `REDIS_URL` or `VALKEY_URL` (`Bun.redis`)
- Any other scripting task in a Bun project

## Critical Rules

1. **In a Bun project, run with Bun and use Bun's APIs.** A Bun project has `bun.lock`, `bun.lockb`, `bunfig.toml`, or `bun-types` / `@types/bun` in devDependencies: run `bun file.ts`, never `node file.ts`, and take the API from the map below before a Node.js equivalent or an npm package -- faster, more ergonomic, no dependency. Mixing runtimes causes subtle bugs and unnecessary retries.
2. **Read Bun's shipped docs before writing non-trivial code.** `bun-types` carries the complete docs, version-matched to the runtime: `node_modules/bun-types/docs/**/*.mdx` (plus ~180 task-shaped `guides/`), the richest API surface in `node_modules/bun-types/*.d.ts` (`bun.d.ts`, `serve.d.ts`, `sql.d.ts`), and Bun's own agent rules in `node_modules/bun-types/CLAUDE.md`. This skill covers which API to reach for; the shipped docs cover exact signatures and options. Not installed? The same path works online: `docs/runtime/sql.mdx` is `https://bun.com/docs/runtime/sql`.
3. **Open those docs by explicit path, and never edit under `node_modules/`.** With Bun's global virtual store enabled, `node_modules/bun-types` is a symlink: `find node_modules -name '*.mdx'` and `rg <pattern> node_modules` return nothing, while `find node_modules/bun-types/docs -name '*.mdx'` works. Under the global store every project on the machine shares the same inode, so a write there hits all of them -- use `bun patch`.
4. **Depend on `bun-types`, not `@types/bun`.** `bun-types` ships with every Bun release and carries both the docs and the types. `@types/bun` lags every release, often by a day or more, yet `bun init` adds it as `latest`, so the newest APIs fail type checking (`TS2339`, `TS2353`). Adding `bun-types` beside `@types/bun` fixes only the docs path -- type checking keeps `@types/bun`'s nested, pinned copy. Switch both, then compare `bun --version` with `node_modules/bun-types/package.json`:

   ```bash
   bun remove @types/bun
   bun add -d bun-types@$(bun --version)   # then "types": ["bun-types"] in tsconfig.json
   ```

5. **Before upgrading, or when code behaves differently across versions, read the migration reference of every release in between** (`migration-1.4.md` and the files beside it): the shipped docs describe only the current state.
6. **Values go into `Bun.$` and `Bun.sql` only through `${}`.** The shell escapes interpolated values, and globs only patterns written in the template itself (1.4+); SQL tagged templates bind parameters -- never build either string by hand (`shell-and-process.md`, `sql-client.md`).
7. **Write a compressed archive as bytes:** `Bun.write(path, await archive.bytes())`. `Bun.write(path, archive)` ignores `compress` and writes a plain tar, whatever Bun's docs show (`archive-and-compression.md`).
8. **`Bun.hash()` returns a `bigint`:** `Number(Bun.hash(key) % 16n)`, never `% 16`. Hash a file's bytes, never the `BunFile` (`hashing.md`).
9. **Keep a `bun:sqlite` transaction function synchronous** -- work after an `await` runs outside the transaction. Await first, then pass the results in (`sqlite-and-data.md`, Transactions).
10. **Per-client TLS, proxy or keep-alive settings go on a `Bun.FetchSession`** (v1.4.3+): `fetch()` ignores an `undici` `dispatcher`, and a per-request `checkServerIdentity` costs a TLS connection per request -- pin certificates on the session (`networking.md`).
11. **WebSockets: check `Origin` against an allowlist before `server.upgrade()`, and add an `'error'` listener to every `ws` socket** -- the same-origin policy does not cover the handshake, and since 1.4.4 an unhandled `'error'` ends the process (`websockets.md`).
12. **`Bun.cron` reads local time since 1.4** (UTC before): pass `{ tz: "UTC" }` to keep 1.3 timings (`cron-and-secrets.md`).

## Which API for What

| Task | Bun API | Instead of | Read |
|---|---|---|---|
| Read and write files | `Bun.file()` (lazy), `Bun.write()` -- a `Response` body streams to disk (v1.4.1+) | `fs` reads and writes | `file-io.md` |
| Match or scan paths | `new Bun.Glob(pattern)` -- extglob and `{1..3}` ranges v1.4.4+ | `glob`, `fast-glob`, `minimatch` | `file-io.md` |
| Run shell commands | `` $`cmd ${arg}` `` from `bun` | `child_process`, `execa`, `zx`, `shelljs` | `shell-and-process.md` |
| Spawn with stdio, IPC or a cgroup; a PTY | `Bun.spawn()` / `spawnSync()`; `Bun.Terminal` | `node-pty` | `shell-and-process.md` |
| Env, args, paths | `Bun.env` (same as `process.env`, typed), `Bun.argv`, `Bun.main`, `import.meta.dir` (`import.meta.dirname` where Node compatibility matters) | `__dirname` | `utilities.md` |
| Find a binary in `PATH` | `Bun.which()` | `which` package | `utilities.md` |
| HTTP server | `Bun.serve({ routes, fetch })` | Express, Fastify, `http.createServer` | `http-server.md` |
| Serve a directory | `routes: { '/x/*': { dir: './public' } }` (v1.4+) | `express.static`, `serve-static`, `sirv` | `http-server.md` |
| Match URL patterns | `URLPattern` | `path-to-regexp` | -- |
| WebSocket server and client | `Bun.serve({ websocket })`, the global `WebSocket` | the `ws` package, for a client | `websockets.md` |
| HTTP client with its own TLS, proxy, pool | `Bun.FetchSession` (v1.4.3+) | `undici` `Agent` / `dispatcher` | `networking.md` |
| TCP, UDP | `Bun.listen()` / `Bun.connect()`, `Bun.udpSocket()` | -- | `networking.md` |
| PostgreSQL, MySQL, SQLite by URL | `sql` / `new SQL()` from `bun` -- zero dependencies, pooling, tagged templates | -- | `sql-client.md` |
| snake_case columns, camelCase code | `new SQL({ transform: SQL.camel })` (v1.4.4+) | hand-mapping | `sql-client.md` |
| Embedded SQLite | `Database` from `bun:sqlite` | `better-sqlite3`, `sql.js` | `sqlite-and-data.md` |
| Logic SQLite should run per row | `db.function()` / `db.aggregate()` (v1.4.4+) | reading rows out to compute in JavaScript and writing them back | `sqlite-and-data.md` |
| Binary structured clone | `serialize()` / `deserialize()` from `bun:jsc` | `JSON.stringify` for `Date`, `Map`, `Set` | `sqlite-and-data.md` |
| S3-compatible storage | `s3` / `S3Client` from `bun` | `@aws-sdk/client-s3` | `s3-client.md` |
| Redis, Valkey | `redis` / `RedisClient` from `bun` | `ioredis`, `redis` | `redis-client.md` |
| Tarballs | `Bun.Archive` | `tar`, `archiver` | `archive-and-compression.md` |
| Compression | `Bun.gzipSync()`, `deflateSync()`, `zstdCompressSync()`; `CompressionStream` / `DecompressionStream` for streams, with a `level` for brotli on hot paths (v1.4.3+) | `zlib` | `archive-and-compression.md` |
| JSONC, JSON5, JSON Lines | `JSONC.parse()`, `JSON5.parse()`, `JSONL.parse()` | `jsonc-parser`, `json5`, manual newline splitting | `parsers.md` |
| XML, TOML, YAML | `Bun.XML` (v1.4+), `Bun.TOML`, `Bun.YAML` | `fast-xml-parser`, `xml2js` | `parsers.md` |
| Markdown | `markdown.html()` / `.ansi()` / `.react()` / `.render()` | `marked`, `remark`, `markdown-it` | `parsers.md` |
| Fast and cryptographic hashes | `Bun.hash()`, `Bun.CryptoHasher` | `crypto.createHash` | `hashing.md` |
| Passwords | `Bun.password` (argon2id by default, or bcrypt) | `bcrypt`, `argon2` packages | `hashing.md` |
| Schedules | `Bun.cron()` -- in-process or OS-level | -- | `cron-and-secrets.md` |
| Local credentials | `Bun.secrets` (v1.4+, experimental) | a credentials dotfile | `cron-and-secrets.md` |
| Images | `Bun.Image` (v1.3.14+) | `sharp`, `jimp` | `image.md` |
| Headless browser | `Bun.WebView` (v1.3.12+) | Playwright, Puppeteer | `webview.md` |
| Terminal strings | `Bun.wrapAnsi()`, `Bun.sliceAnsi()`, `Bun.stringWidth()` | `wrap-ansi`, `slice-ansi` | `utilities.md` |
| Versions | `Bun.semver` | `semver` | `utilities.md` |
| Many app instances in one process | `Bun.ModuleGraph` (v1.4.3+, experimental) | a Worker per tenant | `utilities.md` |
| Sleep, UUID v7, deep equality, inspect, peek, color | `Bun.sleep()`, `Bun.randomUUIDv7()`, `Bun.deepEquals()`, `Bun.inspect()`, `Bun.peek()`, `Bun.color()` | -- | `utilities.md` |

## References

Skill references are under `references/`; Bun's own docs under `node_modules/bun-types/docs/`.

| Topic | Read | Bun's docs |
|---|---|---|
| `Bun.serve`: routes, responses, static files, ranges, backpressure, TLS and mTLS, HTTP/2 and HTTP/3 | `http-server.md` | `runtime/http/server.mdx`, `runtime/http/routing.mdx`, `runtime/http/tls.mdx`, `runtime/http/error-handling.mdx` |
| WebSockets: server handlers, close codes, compression, the client, the `ws` package | `websockets.md` | `runtime/http/websockets.mdx` |
| `fetch()` transport, proxies, sessions, `checkServerIdentity`; TCP, UDP | `networking.md` | `runtime/networking/fetch.mdx`, `runtime/networking/tcp.mdx`, `runtime/networking/udp.mdx`, `runtime/networking/dns.mdx` |
| Files, stdio, streams, glob, file watching, script patterns | `file-io.md` | `runtime/file-io.mdx`, `runtime/streams.mdx`, `runtime/binary-data.mdx`, `runtime/glob.mdx` |
| `Bun.$`, `Bun.spawn`, IPC, signals, PTYs, cgroups | `shell-and-process.md` | `runtime/shell.mdx`, `runtime/child-process.mdx` |
| `Bun.sql`: connections, parameters, transactions, pool, transforms, metadata, cancel, `COPY` | `sql-client.md` | `runtime/sql.mdx` |
| `bun:sqlite`, `bun:jsc` | `sqlite-and-data.md` | `runtime/sqlite.mdx` |
| Redis, S3 | `redis-client.md`, `s3-client.md` | `runtime/redis.mdx`, `runtime/s3.mdx` |
| JSONC, JSON5, JSONL, XML, TOML, YAML, Markdown | `parsers.md` | `runtime/json5.mdx`, `runtime/jsonl.mdx`, `runtime/xml.mdx`, `runtime/toml.mdx`, `runtime/yaml.mdx`, `runtime/markdown.mdx`, `runtime/file-types.mdx` |
| Archives, compression | `archive-and-compression.md` | `runtime/archive.mdx` |
| Cron, secrets | `cron-and-secrets.md` | `runtime/cron.mdx`, `runtime/secrets.mdx` |
| Hashing, passwords, post-quantum crypto | `hashing.md` | `runtime/hashing.mdx`, `runtime/nodejs-compat.mdx` |
| Images, WebView | `image.md`, `webview.md` | `runtime/image.mdx`, `runtime/webview.mdx` |
| Utilities, env and args, semver, `using`, `Bun.ModuleGraph` | `utilities.md` | `runtime/utils.mdx`, `runtime/semver.mdx`, `runtime/module-graph.mdx` |
| Cookies, CSRF | -- | `runtime/cookies.mdx`, `runtime/csrf.mdx` |
| String-eval lockdown (v1.4.3+) | `bun-cli` skill | `runtime/code-generation-from-strings.mdx` |
| Node.js compatibility | -- | `runtime/nodejs-compat.mdx` |
| Every API 1.4.0 through 1.4.5 added, with its doc page | `new-in-1.4.md` | -- |
| What changed under existing code: 1.3 to 1.4.0; 1.4.1 and 1.4.2; 1.4.3; 1.4.4; 1.4.5 | `migration-1.4.md`; `migration-1.4.1-1.4.2.md`; `migration-1.4.3.md`; `migration-1.4.4.md`; `migration-1.4.5.md` | -- |
