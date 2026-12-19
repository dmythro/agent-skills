---
name: bun-api
description: >-
  Bun runtime APIs: Bun.serve and WebSockets, fetch with proxies and
  FetchSession, Bun.file/write, Glob, the Bun.$ shell, spawn, SQL (Bun.sql,
  bun:sqlite), S3, Redis, tar and zip archives, compression, diffs, images,
  a headless browser, cron, secrets, parsers and hashing. Use when writing
  or reviewing code that runs on Bun -- scripts, servers, data access, file
  processing -- in a project with bun.lock or bunfig.toml. Not for bun CLI
  commands (bun-cli), non-Bun runtimes or ORM tooling
---

# Bun Runtime API

**Which Bun runtime API to use instead of a Node.js built-in or an npm package, and the rules that keep Bun code correct.** This file holds the rules and the API map; the References table names the reference and the Bun doc page for each topic. Bun runs TypeScript directly (`bun file.ts`, no build step) and never type checks while running: that is `bun --check`, which no `check` script shadows (`bun-cli` skill).

**Verified against Bun v1.5.0** (2026-12-18). This skill describes Bun 1.5; `v1.5+` marks what
1.4.x lacks. On 1.4.x, read `references/migration-1.5.md` first.

## Version Guide

| Release | Adds | Changes under existing code | Upgrade to it when |
|---|---|---|---|
| **1.5.0** (2026-12-18) | `Bun.diff`, zip in `Bun.Archive`, `Promise.allKeyed()`, `import.meta.glob()`, Redis `{ buffer: true }`, `import source` for wasm, `node:sqlite`, Happy Eyeballs connects | `Bun.serve` is production by default, an unsettled top-level await exits 13, `ca: []` trusts nothing, compressed bytes differ, Bun Shell scopes `A=1 cmd`, S3 keys keep a trailing slash, `fetch` sends methods as written, `Intl` follows CLDR 49 | Now -- after checking dev scripts (`bun --hot`), keep-alive awaits, `ca` arrays, and snapshots of compressed output. It fixes `Bun.write(path, archive)` ignoring `compress`, Redis writing to database 0 after a refused `SELECT`, and missing static files answering `500` |

The 1.4.x releases: `references/migration-1.4.md`, Version Guide.

## When to Use

- Scripts: generating files, parsing data, migrations, file pipelines, shell automation
- HTTP and WebSocket servers, `fetch()` clients, raw sockets
- Databases: `bun:sqlite` for embedded data; `Bun.sql` when the project has `DATABASE_URL` (PostgreSQL, MySQL, SQLite)
- S3 with `AWS_ACCESS_KEY_ID` or S3-compatible credentials (`Bun.s3`); Redis / Valkey with `REDIS_URL` or `VALKEY_URL` (`Bun.redis`)
- Any other scripting task in a Bun project

## Critical Rules

1. **In a Bun project, run with Bun and use Bun's APIs.** A Bun project has `bun.lock`, `bun.lockb`, `bunfig.toml`, or `bun-types` / `@types/bun` in devDependencies: run `bun file.ts`, never `node file.ts`, and take the API from the map below before a Node.js equivalent or an npm package. Mixing runtimes causes subtle bugs.
2. **Read Bun's shipped docs before writing non-trivial code.** `bun-types` carries the docs, version-matched to the runtime: `node_modules/bun-types/docs/**/*.mdx` (plus ~180 task-shaped `guides/`), the types in `node_modules/bun-types/*.d.ts` (`bun.d.ts`, `serve.d.ts`, `sql.d.ts`), and Bun's agent rules in `node_modules/bun-types/CLAUDE.md`. This skill says which API to use; those give exact signatures. Not installed? `docs/runtime/sql.mdx` is `https://bun.com/docs/runtime/sql`.
3. **Open those docs by explicit path, and never edit under `node_modules/`.** With Bun's global virtual store, `node_modules/bun-types` is a symlink: `find node_modules -name '*.mdx'` and `rg <pattern> node_modules` return nothing, while `find node_modules/bun-types/docs -name '*.mdx'` works. Every project on the machine shares those files -- use `bun patch`.
4. **Depend on `bun-types`, not `@types/bun`.** `bun-types` ships with every Bun release and carries the docs and the types. `@types/bun` lags releases, yet `bun init` adds it as `latest`, so the newest APIs fail type checking (`TS2339`, `TS2353`); adding `bun-types` beside it fixes only the docs path. Switch, then compare `bun --version` with `node_modules/bun-types/package.json`:

   ```bash
   bun remove @types/bun
   bun add -d bun-types@$(bun --version)   # then "types": ["bun-types"] in tsconfig.json
   ```

5. **Before upgrading Bun, or when code behaves differently across versions, read the migration references** (References, last two rows): the shipped docs describe only the current release.
6. **Values go into `Bun.$` and `Bun.sql` only through `${}`.** The shell escapes interpolated values and expands globs written in the template only; SQL templates bind parameters -- never build either string by hand (`shell-and-process.md`, `sql-client.md`).
7. **`Bun.serve()` runs in production mode unless started with `bun --hot` or `--watch`** (v1.5+; 1.4: development unless `NODE_ENV=production`). An uncaught handler error answers a bare `500` with no stack: run dev servers with `bun --hot`, or pass `development: true` (`http-server.md`).
8. **Keep a process alive with a server, socket, or timer, never `await new Promise(() => {})`:** an unsettled top-level await exits with code 13 (v1.5+; 1.4 waited forever).
9. **`Bun.write(path, archive)` honors `compress` on 1.5; on 1.4.x it writes a plain tar** -- there write `await archive.bytes()` (`archive-and-compression.md`).
10. **`Bun.hash()` returns a `bigint`:** `Number(Bun.hash(key) % 16n)`, never `% 16`. Hash a file's bytes, never the `BunFile` (`hashing.md`).
11. **Keep a `bun:sqlite` transaction function synchronous** -- work after an `await` runs outside the transaction. Await first, then pass the results in (`sqlite-and-data.md`, Transactions).
12. **Per-client TLS, proxy, or keep-alive settings go on a `Bun.FetchSession`:** `fetch()` ignores an `undici` `dispatcher`, and a per-request `checkServerIdentity` costs a TLS connection per request (`networking.md`).
13. **WebSockets: check `Origin` against an allowlist before `server.upgrade()`, and add an `'error'` listener to every `ws` socket** -- the same-origin policy does not cover the handshake, and an unhandled `'error'` ends the process (`websockets.md`).

## Which API for What

| Task | Bun API | Instead of | Read |
|---|---|---|---|
| Read and write files | `Bun.file()` (lazy), `Bun.write()` -- a `Response` body streams to disk | `fs` reads and writes | `file-io.md` |
| Match or scan paths | `new Bun.Glob(pattern)`, with extglob and `{1..3}` | `glob`, `fast-glob`, `minimatch` | `file-io.md` |
| Import every module matching a pattern | `import.meta.glob('./pages/*.ts')` (v1.5+) | hand-written index files | `utilities.md` |
| Run shell commands | `` $`cmd ${arg}` `` from `bun` | `child_process`, `execa`, `zx`, `shelljs` | `shell-and-process.md` |
| Spawn with stdio, IPC or a cgroup; a PTY | `Bun.spawn()` / `spawnSync()`; `Bun.Terminal` | `node-pty` | `shell-and-process.md` |
| Env, args, paths | `Bun.env` (typed `process.env`), `Bun.argv`, `Bun.main`, `import.meta.dir` (`import.meta.dirname` for Node compatibility) | `__dirname` | `utilities.md` |
| Find a binary in `PATH` | `Bun.which()` | `which` package | `utilities.md` |
| HTTP server | `Bun.serve({ routes, fetch })` | Express, Fastify, `http.createServer` | `http-server.md` |
| Serve a directory | `routes: { '/x/*': { dir: './public' } }` | `express.static`, `serve-static`, `sirv` | `http-server.md` |
| Match URL patterns | `URLPattern` | `path-to-regexp` | -- |
| WebSocket server and client | `Bun.serve({ websocket })`, the global `WebSocket` | the `ws` package, for a client | `websockets.md` |
| HTTP client with its own TLS, proxy, pool | `Bun.FetchSession` | `undici` `Agent` / `dispatcher` | `networking.md` |
| TCP, UDP | `Bun.listen()` / `Bun.connect()`, `Bun.udpSocket()` | -- | `networking.md` |
| PostgreSQL, MySQL, SQLite by URL | `sql` / `new SQL()` from `bun` -- pooling, tagged templates | `pg`, `postgres`, `mysql2` | `sql-client.md` |
| snake_case columns, camelCase code | `new SQL({ transform: SQL.camel })` | hand-mapping | `sql-client.md` |
| Embedded SQLite | `Database` from `bun:sqlite` | `better-sqlite3`, `sql.js` | `sqlite-and-data.md` |
| Logic SQLite should run per row | `db.function()` / `db.aggregate()` | reading rows out to compute and writing them back | `sqlite-and-data.md` |
| Binary structured clone | `serialize()` / `deserialize()` from `bun:jsc` | `JSON.stringify` for `Date`, `Map`, `Set` | `sqlite-and-data.md` |
| S3-compatible storage | `s3` / `S3Client` from `bun` | `@aws-sdk/client-s3` | `s3-client.md` |
| Redis, Valkey | `redis` / `RedisClient` from `bun`; `{ buffer: true }` for bytes (v1.5+) | `ioredis`, `redis` | `redis-client.md` |
| Tar and zip archives | `Bun.Archive` -- zip v1.5+ | `tar`, `archiver`, `adm-zip`, `jszip` | `archive-and-compression.md` |
| Compression | `Bun.gzipSync()`, `deflateSync()`, `zstdCompressSync()`; `CompressionStream` / `DecompressionStream` with a `level` for streams | `zlib`, `pako` | `archive-and-compression.md` |
| Diff text or arrays, make and apply patches | `Bun.diff` (v1.5+) | `diff`, `jsdiff` | `utilities.md` |
| Await an object of promises | `Promise.allKeyed()` / `allSettledKeyed()` (v1.5+) | `p-props`, `Promise.all` over `Object.entries` | `utilities.md` |
| JSONC, JSON5, JSON Lines | `JSONC.parse()`, `JSON5.parse()`, `JSONL.parse()` | `jsonc-parser`, `json5`, manual newline splitting | `parsers.md` |
| XML, TOML, YAML | `Bun.XML`, `Bun.TOML`, `Bun.YAML` | `fast-xml-parser`, `xml2js`, `js-yaml` | `parsers.md` |
| Markdown | `markdown.html()` / `.ansi()` / `.react()` / `.render()` | `marked`, `remark`, `markdown-it` | `parsers.md` |
| Fast and cryptographic hashes | `Bun.hash()`, `Bun.CryptoHasher` | `crypto.createHash` | `hashing.md` |
| Passwords | `Bun.password` (argon2id by default, or bcrypt) | `bcrypt`, `argon2` packages | `hashing.md` |
| Schedules | `Bun.cron()` -- in-process or OS-level; local time, `{ tz }` (in-process only) for a fixed zone | `node-cron` | `cron-and-secrets.md` |
| Local credentials | `Bun.secrets` (experimental) | a credentials dotfile | `cron-and-secrets.md` |
| Images | `Bun.Image` | `sharp`, `jimp` | `image.md` |
| Headless browser | `Bun.WebView` | Playwright, Puppeteer | `webview.md` |
| Terminal strings | `Bun.wrapAnsi()`, `Bun.sliceAnsi()`, `Bun.stringWidth()` | `wrap-ansi`, `slice-ansi`, `string-width` | `utilities.md` |
| Versions | `Bun.semver` | `semver` | `utilities.md` |
| Many app instances in one process | `Bun.ModuleGraph` (experimental) | a Worker per tenant | `utilities.md` |
| Sleep, UUID v7, deep equality, inspect, peek, color | `Bun.sleep()`, `Bun.randomUUIDv7()`, `Bun.deepEquals()`, `Bun.inspect()`, `Bun.peek()`, `Bun.color()` | -- | `utilities.md` |

## References

Skill references are under `references/`; Bun's docs under `node_modules/bun-types/docs/`.

| Topic | Read | Bun's docs |
|---|---|---|
| `Bun.serve`: modes, routes, static files, ranges, backpressure, TLS and mTLS, HTTP/2 and HTTP/3 | `http-server.md` | `runtime/http/server.mdx`, `runtime/http/routing.mdx`, `runtime/http/tls.mdx`, `runtime/http/error-handling.mdx` |
| WebSockets: server handlers, close codes, compression, the client, the `ws` package | `websockets.md` | `runtime/http/websockets.mdx` |
| `fetch()` transport, proxies, sessions, certificate roots; TCP, UDP | `networking.md` | `runtime/networking/fetch.mdx`, `runtime/networking/tcp.mdx`, `runtime/networking/udp.mdx`, `runtime/networking/dns.mdx` |
| Files, stdio, streams, glob, file watching | `file-io.md` | `runtime/file-io.mdx`, `runtime/streams.mdx`, `runtime/binary-data.mdx`, `runtime/glob.mdx` |
| `Bun.$`, `Bun.spawn`, IPC, signals, PTYs, cgroups | `shell-and-process.md` | `runtime/shell.mdx`, `runtime/child-process.mdx` |
| `Bun.sql`: connections, parameters, transactions, pool, transforms, metadata, cancel, `COPY` | `sql-client.md` | `runtime/sql.mdx` |
| `bun:sqlite`, `bun:jsc` | `sqlite-and-data.md` | `runtime/sqlite.mdx` |
| Redis, S3 | `redis-client.md`, `s3-client.md` | `runtime/redis.mdx`, `runtime/s3.mdx` |
| JSONC, JSON5, JSONL, XML, TOML, YAML, Markdown | `parsers.md` | `runtime/json5.mdx`, `runtime/jsonl.mdx`, `runtime/xml.mdx`, `runtime/toml.mdx`, `runtime/yaml.mdx`, `runtime/markdown.mdx`, `runtime/file-types.mdx` |
| Tar and zip archives, compression | `archive-and-compression.md` | `runtime/archive.mdx` |
| Cron, secrets | `cron-and-secrets.md` | `runtime/cron.mdx`, `runtime/secrets.mdx` |
| Hashing, passwords, post-quantum crypto | `hashing.md` | `runtime/hashing.mdx`, `runtime/nodejs-compat.mdx` |
| Images, WebView | `image.md`, `webview.md` | `runtime/image.mdx`, `runtime/webview.mdx` |
| Utilities, `Bun.diff`, `Promise.allKeyed`, `import.meta.glob`, semver, `using`, `Bun.ModuleGraph` | `utilities.md` | `runtime/utils.mdx`, `runtime/semver.mdx`, `runtime/module-graph.mdx` |
| Cookies, CSRF | -- | `runtime/cookies.mdx`, `runtime/csrf.mdx` |
| String-eval lockdown | `bun-cli` skill | `runtime/code-generation-from-strings.mdx` |
| Node.js compatibility | -- | `runtime/nodejs-compat.mdx` |
| What 1.5.0 added and changed under 1.4 code; where it differs from its docs (Known Issues) | `migration-1.5.md` | -- |
| Project on 1.4.x or older, or upgrading from it | `migration-1.5.md`, then `migration-1.4.md` (its Version Guide lists the 1.4.x files) | -- |
