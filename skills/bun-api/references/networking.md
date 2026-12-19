# Networking (TCP / UDP / fetch)

Low-level sockets and `fetch()` transport. HTTP server: `http-server.md`; WebSocket client and
the `ws` package: `websockets.md`.

> Full API: `node_modules/bun-types/docs/runtime/networking/{fetch,tcp,udp,dns}.mdx`.

## TCP Sockets

```typescript
const server = Bun.listen({
  hostname: '127.0.0.1',
  port: 8080,                  // or unix: '/tmp/app.sock'
  socket: {
    open(socket) { socket.write('welcome\n') },
    data(socket, data) { /* Buffer */ },
    drain(socket) {},          // backpressure relieved
    close(socket) {},
    error(socket, err) {},
  },
})
server.stop()

const client = await Bun.connect({
  hostname: 'db.internal',
  port: 8080,
  tls: { ca: await Bun.file('ca.pem').text() },   // tls: {} uses TLS with the default roots
  socket: { open(socket) { socket.write('ping') }, data(socket, data) {} },
})
```

- **TLS verifies by default** (`rejectUnauthorized: true`) for `Bun.connect({ tls })`,
  `socket.upgradeTLS()`, and `Bun.listen({ requestCert: true })`. A self-signed server without
  `ca` does not throw: the `handshake` handler runs with `socket.authorized === false`, writes
  return `-1`, and the socket closes without data. Pass `ca`, or `rejectUnauthorized: false`.
- `tls: {}` connects with TLS (v1.5+); omit `tls` for plain TCP.
- Connect errors carry the real code, such as `ENETUNREACH` (v1.5+; 1.4 reported
  `ECONNREFUSED` for most failures) -- check retry logic that matched on `ECONNREFUSED`. A
  failed listen has a negative `errno`, as in Node (v1.5+, release notes).
- Closing a Unix-socket server removes the `.sock` file; binding a path in use throws
  `EADDRINUSE`. On Linux, `Bun.serve()` uses `TCP_DEFER_ACCEPT` automatically.

## UDP Sockets

```typescript
const sock = await Bun.udpSocket({
  socket: {
    data(socket, buf, port, addr, flags) { /* flags.truncated: datagram was cut */ },
    error(socket, err) { /* ICMP errors such as port unreachable */ },
  },
})
sock.send('hello', 41234, '127.0.0.1')
sock.close()
```

## Connection Attempts (Happy Eyeballs, v1.5+)

`fetch()`, `WebSocket`, `Bun.connect()`, the database clients, and `bun install` try a host's
addresses 250 ms apart -- or at once when an attempt fails -- and remember the one that worked.
1.4 opened up to four connections at once. `BUN_CONFIG_CONNECT_ATTEMPT_DELAY_MS=0` restores the
1.4 behavior (release notes).

## Certificate Roots

- **`tls: { ca: [] }` trusts no certificate (v1.5+)**, as in Node; omit `ca` for the default
  roots. 1.4 treated `[]` as unset. `bun install` is unaffected.
- `tls.setDefaultCACertificates(certs)` from `node:tls` sets the roots for `fetch()`,
  `WebSocket`, `Bun.connect()`, and `Bun.SQL` too (v1.5+; 1.4: `node:tls` only).
- `--use-system-ca` adds the OS trust store; `tls.getCACertificates('system')` reads it.
  `--use-openssl-ca` drops the bundled roots (v1.5+; 1.4 ignored the flag).
- **Custom roots are checked like any CA:** a `ca` or `NODE_EXTRA_CA_CERTS` root that signs an
  intermediate despite `pathlen:0` or `CA:FALSE`, has a `clientAuth`-only extended key usage, or
  an unknown critical extension fails (`PATH_LENGTH_EXCEEDED`, `INVALID_PURPOSE`,
  `UNHANDLED_CRITICAL_EXTENSION`); reissue it with `basicConstraints=critical,CA:TRUE`. A
  self-signed leaf pinned as `ca` works with no extended key usage or with `serverAuth`.
- An expired leaf from an unknown issuer reports `CERT_HAS_EXPIRED`.
- Bundled roots follow NSS: Entrust Root Certification Authority, ePKI, Atos TrustedRoot 2011,
  SecureSign Root CA12, and three emSign roots are gone, and emSign Root CA - G1 certificates
  issued after 2026-11-16 or expiring after 2027-06-04 are refused (v1.5+, release notes). A
  server chaining only to one of them needs `ca` or `--use-system-ca`.

## fetch()

The standard global, plus transport controls. The method is sent as written: `'LIST'` goes out
as `LIST`, and standard names in any case are uppercased (v1.5+; 1.4 sent unrecognized methods
as `GET`).

### Responses

- **Compressed bodies decode while read** (v1.5+): a damaged body errors only when read, and a
  body cut short but correctly framed resolves with what decoded (1.4 rejected). For strict
  checking pass `decompress: false` and pipe through `DecompressionStream` (release notes).
- `text()` and `json()` drop a leading BOM; `response.type` is `'basic'` and `response.url`
  has no `#fragment` (v1.5+; 1.4: `'default'`, fragment kept).
- `formData()` takes a file part's type from its `Content-Type` (v1.5+, release notes).
- `fetch('file:///missing')` rejects with `ENOENT` (v1.5+; 1.4 resolved `200` and failed on
  read). A `file://host/path` URL with a host other than `localhost` rejects.
- `new Request(request, { headers: {} })` has no headers (v1.5+; 1.4 kept the original's).
- Network errors reject with a `TypeError` whose `.code` is the errno name (`ECONNREFUSED`);
  `node-fetch` rejects with `FetchError`, as the npm package does (v1.5+).
- Duplicate response headers join with `", "`; `clone()` throws once a body is read; a
  `res.body` taken before `await res.text()` is locked; `res.body` is `null` for `204`, `205`,
  `304`, and `HEAD`; `redirect: 'error'` rejects only on 301/302/303/307/308.
- An unhandled rejected `fetch()` exits the process with code 1.
- A `Content-Length` that disagrees with a `ReadableStream` body rejects with
  `ERR_HTTP_CONTENT_LENGTH_MISMATCH` after the headers went out: a shorter body sends every chunk
  and rejects when the stream ends; a longer one stops before the chunk that overflows.

### Streaming

`fetch()` pauses the socket while a delivered chunk is unconsumed; `.text()`, `.json()`, and
`.arrayBuffer()` buffer everything. `res.textStream()` / `req.textStream()` yield decoded UTF-8
strings (split characters reassembled, BOM stripped, invalid bytes as U+FFFD).

```typescript
for await (const chunk of (await fetch(url)).textStream()) process.stdout.write(chunk)
```

### HTTP Version (experimental)

`protocol: 'http1.1' | 'h1' | 'http2' | 'h2' | 'http3' | 'h3'` pins one request's version.
`--experimental-http2-fetch` offers `h2` in ALPN for every request; `--experimental-http3-fetch`
follows `Alt-Svc: h3` to upgrade later requests to an origin. Concurrent HTTP/2 requests to
one origin share a connection.

### Request Compression

```typescript
await fetch(url, { method: 'POST', body: largeJson, compress: 'gzip' })   // or true, 'deflate', 'br', 'zstd'
await fetch(url, { method: 'POST', body, compress: { encoding: 'zstd', level: 9 } })
```

Buffered bodies only: `Content-Encoding` is set and `Content-Length` is the compressed size;
streaming bodies pass through.

### Proxies

```typescript
await fetch(url, { proxy: 'http://proxy.example.com:8080' })
await fetch(url, { proxy: { url: 'http://proxy:8080', headers: { 'Proxy-Authorization': 'Bearer t' } } })
await fetch(url, { proxy: false })                                                 // ignore the environment
await fetch(url, { proxy: { url: 'http://proxy:8080', respectNoProxy: false } })  // proxy NO_PROXY hosts too
```

Without `proxy`, every request reads `HTTP_PROXY` / `HTTPS_PROXY`, else `ALL_PROXY` (upper or
lower case; a `socks5://` `ALL_PROXY` is ignored). A request with `unix` never uses them. `NO_PROXY`
(when `no_proxy` is unset or empty; commas or whitespace) also bypasses an explicit `proxy`
unless it sets `respectNoProxy: false`:

| Entry | Matches |
|---|---|
| `*` | every host |
| `example.com`, `.example.com`, `*.example.com` | `example.com` and its subdomains |
| `127.0.0.1`, `::1`, `[::1]` | that address |
| `10.0.0.0/8`, `fd00::/8` | every address in the block |
| `example.com:8080` | that host on that port only |

A non-2xx answer to `CONNECT` rejects with `ERR_PROXY_TUNNEL`, carrying the proxy's `status`,
`statusText`, and `headers` -- catch it instead of checking `res.status === 407`.

### Fetch Sessions

`Bun.FetchSession` holds connection settings and owns a keep-alive pool; no connection is shared
with another session or with plain `fetch()`. Use it instead of an `undici` `Agent` /
`dispatcher`: Bun's `undici` exports those classes so imports work, but `fetch()` ignores
`dispatcher`.

```typescript
const PINNED = 'AB:CD:...'   // SHA-256 fingerprint of the expected leaf certificate
const pinLeafCert = (host: string, cert: { fingerprint256: string }) =>
  cert.fingerprint256 === PINNED ? undefined : new Error(`unexpected certificate for ${host}`)

using session = new Bun.FetchSession({
  tls: { ca: await Bun.file('corp-ca.pem').text(), checkServerIdentity: pinLeafCert },
  proxy: { url: 'http://proxy.internal:8080', respectNoProxy: false },
  keepAlive: { idleTimeout: 30, maxIdleSockets: 8 },
})
await session.fetch(url)                     // or fetch(url, { session })
const client = new SomeClient({ fetch: session.fetch as typeof fetch })   // it lacks preconnect
```

| Option | Meaning |
|---|---|
| `tls` | As `fetch`'s `tls`; `checkServerIdentity` runs once per connection, which is then pooled |
| `proxy` | As `fetch`'s `proxy`, `false` included; an unusable value throws `ERR_INVALID_ARG_TYPE` at construction |
| `keepAlive` | `false` closes each connection after its response. `idleTimeout` seconds (default 300, 4 s granularity); `maxIdleSockets` caps idle connections per kind (plain, TLS, Unix) |
| `unix` | A Unix socket path for every request |

A request's option overrides the session's -- a request's `tls` replaces the session's as a
whole. `session.close()` closes idle connections; in-flight requests finish and the session
stays usable. `keepalive: false` on a request closes its connection even with
`Connection: keep-alive` in forwarded headers.

### checkServerIdentity

`tls.checkServerIdentity(hostname, cert)` replaces the hostname check after the chain
verifies. Return `undefined` (or `false`) to approve; return or throw an `Error` to reject.
Any other truthy return fails -- a `Promise` gives `ERR_INVALID_RETURN_VALUE`, so an `async`
function approves nothing.

**A request with its own `checkServerIdentity` gets a dedicated TLS connection**, closed after
the response: 3 requests cost 3 handshakes. Pin certificates on a hot path through a
`Bun.FetchSession`.

### Hosts and Unix Sockets

- TLS is verified against the URL host, not a `Host` header; to verify another name, pass
  `tls: { serverName: 'internal.example' }`.
- `localhost` and `*.localhost` resolve to loopback without a resolver query, so
  `http://app.localhost:3000` works on every OS.
- Header name casing is preserved on the wire.
- `fetch(url, { unix: '/var/run/docker.sock' })` reuses its connection, honors `tls: { ca }`,
  and resolves a relative path against the current `cwd`.
