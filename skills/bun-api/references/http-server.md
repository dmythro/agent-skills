# HTTP Server Reference

> Full API: `node_modules/bun-types/docs/runtime/http/server.mdx`, `runtime/http/routing.mdx`,
> `runtime/http/tls.mdx`, `runtime/http/error-handling.mdx`. WebSockets: `websockets.md`.

## Development or Production Mode

**`Bun.serve()` runs in production mode unless the process runs under `--hot` or `--watch`
(v1.5+).** 1.4 used development mode unless `NODE_ENV=production`.

| | Production (default) | Development (`bun --hot server.ts`) |
|---|---|---|
| Uncaught handler error, no `error()` | `500` `Something went wrong!` | Error page with the stack |
| HTML imports | Minified, no source maps, no hot reload | Unminified, source maps, hot reload |
| `server.development` | `false` | `true` |

- `NODE_ENV=development` does not turn development mode on; `NODE_ENV=production` still turns
  it off, even under `--hot`. Keep `NODE_ENV=production` in deploys: it selects the `.env` files.
- The `development` option still overrides both. A `"dev": "bun server.ts"` script needs
  `bun --hot server.ts` for the 1.4 behavior.
- **`development: false` no longer implies `reusePort`** (v1.5+): several processes sharing a
  port need `reusePort: true`, or the second gets `EADDRINUSE`.
- `server.reload()` cannot switch modes. In pages served by HTML imports,
  `process.env.NODE_ENV` is the server's mode (release notes).

## Routes

`routes` is the primary routing API -- params, per-method dispatch, zero-allocation static
responses. `fetch` handles what no route matches.

```typescript
const server = Bun.serve({
  port: 3000,                                       // default: $PORT, else 3000
  routes: {
    '/health': new Response('OK'),                  // static: built once, zero allocation
    '/favicon.ico': Bun.file('./favicon.ico'),
    '/users/:id': req => Response.json({ id: req.params.id }),   // BunRequest: params, cookies
    '/api/posts': {
      GET: () => Response.json(listPosts()),        // also answers HEAD when no HEAD key is set
      POST: async req => Response.json(await req.json(), { status: 201 }),
    },
    '/static/*': { dir: './public' },
    '/api/*': Response.json({ error: 'not found' }, { status: 404 }),
  },
  async fetch(req) {
    return new Response('Not Found', { status: 404 })
  },
  error(error) {
    return new Response(`Internal Error: ${error.message}`, { status: 500 })
  },
})
console.log(`Listening on ${server.url}`)
```

- **Precedence**: exact (`/users/all`) > parameter (`/users/:id`) > wildcard (`/users/*`) >
  catch-all (`/*`). A `'/*'` route catches every unmatched path, so `fetch` never runs beside
  one -- use one or the other as the fallback.
- Parameters are typed from the literal and percent-decoded. A `:` inside a segment is literal
  (v1.5+): in `/files:batchGet/:id` the only parameter is `id`; 1.4 parsed `:batchGet` too.
- Unknown methods get `501` (v1.5+; 1.4 closed the connection). A body over
  `maxRequestBodySize` gets `413` and aborts `req.signal` (release notes).

### Directory Routes

`{ dir }` replaces `express.static`, `serve-static`, and `sirv`. Files stream with `sendfile`,
with `Content-Type`, `Last-Modified`, a weak `ETag`, `304`, `206`, and `If-Range` handled. A
directory without a trailing slash gets `301`; with one, `index.html`. Missing files: `404`.
**Dotfiles are served** (`/static/.env` returns the file), unlike `express.static`: keep secrets
out of `dir`.

- Paths are percent-decoded once; non-canonical paths (`.`, `..`, empty segments, `%2F`) get
  `404`. Linux opens with `openat2(RESOLVE_IN_ROOT)`, so symlinks cannot escape; macOS and
  FreeBSD refuse more symlinks in 1.5 -- use relative ones (release notes).
- `statCache: false` drops the per-path `Last-Modified` cache (~20 KB per route).
- Routing is case-sensitive but macOS and Windows filesystems are not: keep access-controlled
  content outside `dir` instead of gating it with an overlapping route.

## Server Object

`server.url`, `.port`, `.hostname`, `.development`, `.pendingRequests`, `.pendingWebSockets`;
`server.reload({ fetch, routes })` swaps handlers without a restart; `server.requestIP(req)`
gives `{ address, family, port }`; `server.timeout(req, seconds)` sets one request's idle
timeout.

- **`await server.stop()`** stops listening, closes idle connections, and waits for in-flight
  requests -- HTTP/3 and cleartext HTTP/2 included (v1.5+). `server.stop(true)` closes every
  connection without waiting.
- **`idleTimeout`** (seconds, default 10, max 255, `0` disables) also covers the wait for the
  first request and never fires early: the default closes an idle connection after 10-14 s
  (1.4: 8-12 s) (release notes).

## File Responses

`new Response(Bun.file(path))` streams with `sendfile` and answers `Range` (`206`, or `416` for
an invalid range), `If-None-Match` / `If-Modified-Since` (`304`), and `If-Match` /
`If-Unmodified-Since` (`412`).

- A missing file answers `404` (v1.5+; 1.4 answered `500`, or `200` to `HEAD`). An unreadable
  one answers `403` after `error()` runs with the `EACCES` error (v1.5+; 1.4: `500`).
- **`If-Range`**: with `Range` plus an `If-Range` validator, Bun answers `206` only if the
  validator still matches, else `200` with the whole file, so a resumed download never splices
  two versions. Matching validators: `Last-Modified`, or a strong `ETag` you set in the
  response headers; a directory route's weak `ETag` never matches.

```typescript
const rest = await fetch(url, { headers: { Range: 'bytes=1000-', 'If-Range': lastModified } })
rest.status   // 206 if unchanged, 200 with the whole file if it changed
```

## Streaming and Backpressure

`Bun.serve` pauses a streaming request or response body while the socket cannot take more,
and so do `fetch()` bodies, `TransformStream` / `CompressionStream`, `HTMLRewriter`,
`Bun.spawn`, `Bun.file().stream()`, and `Blob.stream()`. That bounds the read side only:
queues, socket buffers, and chunks your handler holds still count. Buffered consumers
(`.text()`, `.json()`, `.arrayBuffer()`) take the whole body at once.

```typescript
'/events': () => new Response(new ReadableStream({
  pull(controller) { controller.enqueue(new Uint8Array(65536)) },   // pauses when the send buffer fills
}), { headers: { 'Content-Type': 'text/event-stream' } }),
```

- A streamed response's headers go out at once (v1.5+); a body that is not ready is sent
  chunked, with no `Content-Length` (release notes).
- A `new Response(asyncIterable)` calls the iterator's `return()` when the consumer leaves
  (disconnect, failed write), so a generator's `finally` runs; one parked in an `await` stays
  there until it settles -- pass `req.signal` to what it waits on.
- A `ReadableStream` an earlier response already sent cannot back a second `Response`.
- Proxying with `new Response(upstream.body, upstream)` drops `Content-Encoding` when `fetch()`
  already decompressed the body (v1.5+; release notes).

## TLS / HTTPS

```typescript
Bun.serve({
  tls: { key: Bun.file('key.pem'), cert: Bun.file('cert.pem'), passphrase: 'pw' },
  fetch: () => new Response('Secure!'),
})

// SNI: one entry per name
Bun.serve({
  tls: [
    { serverName: 'a.example.com', key: Bun.file('a.key'), cert: Bun.file('a.cert') },
    { serverName: 'b.example.com', key: Bun.file('b.key'), cert: Bun.file('b.cert') },
  ],
  fetch: () => new Response('Hello'),
})
```

### Client Certificates (mTLS)

**`ca` alone does not ask clients for a certificate: mTLS needs `requestCert: true`.**

```typescript
Bun.serve({
  tls: {
    key: Bun.file('./key.pem'),
    cert: Bun.file('./cert.pem'),
    ca: Bun.file('./client-ca.pem'),      // CA that issues the client certificates
    requestCert: true,
    crl: Bun.file('./client-ca.crl.pem'), // optional: refuse revoked certificates
  },
  fetch: () => new Response('hi'),
})
```

With `requestCert: true`, a client without a certificate that `ca` verifies is refused unless
`rejectUnauthorized: false`; `NODE_TLS_REJECT_UNAUTHORIZED` does not affect servers. The same
holds for `Bun.listen` and `node:tls` servers. A `tls` array with an RSA and an ECDSA pair
serves each client one it supports.

### HTTP/2

```typescript
Bun.serve({
  tls: { key: Bun.file('key.pem'), cert: Bun.file('cert.pem') },
  http2: true,
  http1: false,                        // optional: refuse HTTP/1.x clients
  fetch: () => new Response('Hello over HTTP/2'),
})
```

- Same port, `routes`, and `fetch` as HTTP/1.1. With `tls`, ALPN picks per connection;
  without it, a connection opening with the HTTP/2 preface (`curl --http2-prior-knowledge`)
  gets HTTP/2 and the rest HTTP/1.1.
- `http1: false` requires `http2` or `http3`; TLS clients offering ALPN without `h2` fail the
  handshake, clients sending no ALPN and cleartext connections without the preface get `505`.
- **Not over HTTP/2: WebSockets (`server.upgrade()` is HTTP/1.1-only), server push, response
  trailers** -- so no gRPC.

### HTTP/3 (experimental)

`http3: true` with `tls` adds HTTP/3 over QUIC (UDP, same port number) beside HTTP/1.1 and
HTTP/2. Not available on Unix sockets.

## Errors

`error(error)` runs when a handler throws or rejects and returns the response; if it is
missing or throws itself, Bun answers `500` (production) or the error page (development). A
returned `Response` with a status outside 100-999 counts as a thrown error.

## Unix Socket

```typescript
Bun.serve({ unix: '/tmp/app.sock', fetch: () => new Response('Hello from socket') })
```
