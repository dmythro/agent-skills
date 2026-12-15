# WebSockets

> Full API: `node_modules/bun-types/docs/runtime/http/websockets.mdx`. The server side runs on
> `Bun.serve` (`http-server.md`); behavior that changed in 1.4 through 1.4.4 is collected in
> `migration-1.4.md` and the per-release files beside it.

## Server: Upgrade and Handlers

```typescript
const ORIGINS = new Set(['https://app.example.com'])

const server = Bun.serve({
  fetch(req) {
    const url = new URL(req.url)

    if (url.pathname === '/ws') {
      if (!ORIGINS.has(req.headers.get('origin') ?? '')) return new Response('Forbidden', { status: 403 })
      const upgraded = server.upgrade(req, {
        data: { userId: url.searchParams.get('id') },
      })
      if (upgraded) return undefined  // Bun handles the response
      return new Response('Upgrade failed', { status: 400 })
    }

    return new Response('Hello')
  },

  websocket: {
    data: {} as { userId: string | null },  // types ws.data
    open(ws) {
      ws.binaryType = 'uint8array'  // 'nodebuffer' (default) | 'arraybuffer' | 'uint8array' | 'blob' (v1.4.1+)
      console.log('Connected:', ws.data.userId)
      ws.subscribe('chat')          // Join a pub/sub topic
    },

    message(ws, message) {
      // Every subscriber but `ws` (unless `publishToSelf: true`); `server.publish()` reaches all
      ws.publish('chat', `${ws.data.userId}: ${message}`)
    },

    close(ws, code, reason) {
      ws.unsubscribe('chat')
    },

    drain(ws) {
      // Called when backpressure is relieved
    },

    error(error, ws) {
      // A handler above threw; `ws` is that socket (v1.4.4+; 1.4.3 passed only the error)
      ws.close(1011)
    },
    // ping(ws, data) {}, pong(ws, data) {} -- every handler is optional, `message` included

    // Options
    maxPayloadLength: 16 * 1024 * 1024,  // 16 MB (default)
    idleTimeout: 120,                     // seconds (default: 120); 0 = never (fixed in 1.4.4)
    backpressureLimit: 1024 * 1024,       // 1 MB
    perMessageDeflate: true,              // Compression
  },
})
```

**Check `Origin` before every `server.upgrade()`.** The same-origin policy does not apply to
WebSocket handshakes, so without the check a page on another site can open a socket that carries
your user's cookies (cross-site WebSocket hijacking).

### Pausing a Fast Client (v1.4.4+)

```typescript
import { createWriteStream } from 'node:fs'

const sink = createWriteStream('./uploads.log')   // write() returns false when its buffer is full

Bun.serve({
  fetch(req, server) {
    if (!ORIGINS.has(req.headers.get('origin') ?? '')) return new Response('Forbidden', { status: 403 })
    if (server.upgrade(req)) return
    return new Response('Upgrade required', { status: 426 })
  },
  websocket: {
    message(ws, message) {
      if (!sink.write(message)) {
        ws.pause()                          // stop reading: the client sees TCP backpressure
        sink.once('drain', () => ws.resume())
      }
    },
  },
})
```

`ws.isPaused` reports the state, and the idle timeout is suspended while paused. Messages already
read from the socket are still delivered.

### Close Codes (Changed in 1.4.4)

| Event | 1.4.4 | 1.4.3 |
|---|---|---|
| Client `WebSocket#close()` without a code | `1005` on both ends, the server's `close(ws, code)` handler included | `1000` |
| Server `ws.close()` without a code | `1000` on both ends (unchanged) | `1000` |
| `server.stop(true)` | `1001 Server closed` | `1006 Connection ended` |
| Protocol error, invalid UTF-8, message over `maxPayloadLength` | Close frame with `1002` / `1007` / `1009` and a reason | `1006` (release notes) |

### Compression

`perMessageDeflate: true` negotiates compression, but `ws.send()` and `ws.publish()` compress
only when you pass `true` as the last argument, while `server.publish()` compresses unless you
pass `false` -- short messages grow when compressed. An object configures each direction:

```typescript
perMessageDeflate: { compress: '16KB', decompress: 'shared' }
```

`"shared"` / `true` uses one compressor for all sockets; `"3KB"` to `"256KB"` (and `"dedicated"`,
the same as `"256KB"`) keep a per-socket compressor of that size. As of v1.4.4 those sizes are
honored -- 1.4.3 treated them all as `"3KB"` -- so per-connection memory grows (`"dedicated"`:
149 KB to 282 KB), and `{ compress: false }` really stops compressing (release notes).

### ServerWebSocket Methods

```typescript
interface ServerWebSocket<T> {
  data: T                               // Custom data from upgrade
  readyState: number                    // 0=CONNECTING, 1=OPEN, 2=CLOSING, 3=CLOSED
  remoteAddress: string

  send(data: string | BufferSource | Blob, compress?: boolean): number   // bytes, 0 dropped, -1 backpressure
  close(code?: number, reason?: string): void
  terminate(): void                     // Close without the closing handshake

  // Pub/Sub
  subscribe(topic: string): boolean     // false on a closed socket
  unsubscribe(topic: string): boolean
  publish(topic: string, data: string | BufferSource | Blob, compress?: boolean): number
  isSubscribed(topic: string): boolean

  // Backpressure
  cork(callback: () => void): void      // Batch multiple sends
  pause(): void                         // Stop reading from the client (v1.4.4+)
  resume(): void                        // Read again (v1.4.4+)
  readonly isPaused: boolean            // v1.4.4+
}
```

`send()` and `publish()` return the bytes sent, `0` when the message was dropped (closed socket,
or more than `backpressureLimit` already buffered -- and for an empty payload), or `-1` under
backpressure, after which `drain` runs once the buffer empties. A Close frame and messages that
`send()` already accepted are no longer dropped by `ws.close()` over the backpressure limit,
`terminate()`, or `server.stop(true)` (v1.4.4, release notes).

## Client: WebSocket

The standard `WebSocket` global is built in (no `ws` package needed).

```typescript
const ws = new WebSocket('wss://example.com/socket')
ws.addEventListener('open', () => ws.send('hi'))
ws.addEventListener('message', (e) => console.log(e.data))
ws.addEventListener('close', () => {})
```

### Close Codes and Failures (Changed in 1.4.4)

The client follows browsers and Node, which changes what `close` and `error` report:

| Situation | 1.4.4 | 1.4.3 |
|---|---|---|
| `ws.close()` without a code | Empty Close frame; both ends report `1005` | `1000` |
| When `close` fires | After the server's Close frame (one more round trip -- a script ending in `ws.close()` takes that long to exit), or `1006` if none arrives in 30 s (`BUN_CONFIG_WS_CLOSE_TIMEOUT`) | Right after `close()`, `wasClean: true` regardless |
| Connection fails (refused, DNS, TLS, bad handshake) | `error` with `event.error.code` (`ECONNREFUSED`, `ENOTFOUND`, `DEPTH_ZERO_SELF_SIGNED_CERT`, `ERR_TLS_CERT_ALTNAME_INVALID`) and the text in `event.message`, then `close` with `1006`, `reason: ""`, `wasClean: false` | `error` without `.error.code`, `close` with `1006` and the text in `reason`; other failures closed with `1002`-`1015` and an English reason |
| TCP connection lost after `open` | Only `close`, with `1006` | -- |

```typescript
const ws = new WebSocket('ws://localhost:1')
ws.onerror = (event: any) => console.error(event.error?.code, event.message)  // ECONNREFUSED ...
ws.onclose = (event) => console.log(event.code, event.wasClean)               // 1006 false
```

The rows about the 30 s timeout and the 1.4.3 failure codes come from the release notes; the rest
was checked on both versions. `ws.terminate()` closes immediately without the handshake.

Also as of v1.4.4 (release notes): `new WebSocket(url, { protocols: 'chat' })` works (it threw
`Value is not a sequence`), `ws://:token@host` sends the credentials, non-ASCII header values go out
as Latin-1 like `fetch`, `send()` of a `Bun.file()` or S3 file throws instead of sending an empty
frame, and a proxy's `407` is reported as such. With an `https://` proxy, `proxy.tls` configures the
proxy connection separately from the server's `tls`:

```typescript
const ws = new WebSocket('wss://example.com', {
  proxy: { url: 'https://proxy.internal:8443', tls: { ca: Bun.file('./proxy-ca.pem') } },
})
```

### The `ws` Package (Rewritten in 1.4.4)

`import { WebSocket, WebSocketServer } from "ws"` loads Bun's built-in implementation, which 1.4.4
rewrote as a port of npm `ws` 8.22.0 over the native client and server. Code written for `ws` on
Node now behaves the same, except that `generateMask` and `allowSynchronousEvents` are accepted and
ignored, and `Sender` / `Receiver` throw `Not supported yet in Bun` (1.4.5 source):

```typescript
import { WebSocket, createWebSocketStream } from 'ws'

const ws = new WebSocket('wss://example.com/logs', { handshakeTimeout: 5_000, maxPayload: 1024 * 1024 })
ws.on('error', (err) => console.error(err.code))   // an Error with .code; 1.4.3 passed an ErrorEvent
ws.on('close', (code, reason) => {})               // reason is a Buffer; 1.4.3 passed a string
createWebSocketStream(ws, { encoding: 'utf8' }).pipe(process.stdout)   // threw "Not supported yet in Bun"
```

- **An `'error'` event without a listener is an uncaught exception** and ends the process, as on
  Node -- 1.4.3 swallowed it. Add an `'error'` listener to every client and server socket.
- `send()` while `CONNECTING` throws `WebSocket is not open: readyState 0 (CONNECTING)`.
- Server sockets have `pause()`, `resume()`, and `isPaused`, and are `instanceof WebSocket`.
- Release notes: `agent`, `createConnection`, and `lookup` are respected (SOCKS proxy agents work);
  `handshakeTimeout`, `followRedirects`, `origin`, `auth`, `autoPong`, and similar options take
  effect instead of being ignored; `maxPayload` is enforced, defaulting to 100 MiB (was 16 MiB);
  `WebSocketServer({ perMessageDeflate })` negotiates compression and accepts any `Duplex`
  (`http2.createSecureServer({ allowHTTP1: true })`, socket.io sticky sessions); and `ws` servers
  no longer inherit `Bun.serve`'s 120 s idle timeout, automatic pings, or 16 MiB backpressure limit.

### Over a Unix Socket (v1.3.13+)

`ws+unix://` and `wss+unix://` connect the WebSocket client over a Unix domain socket. The socket path and the request path are separated by `:`.

```typescript
const ws = new WebSocket('ws+unix:///tmp/app.sock:/realtime')
```

`perMessageDeflate: false` now correctly omits the compression extension header in the upgrade request (v1.3.14+).

### Pausing Reads (v1.4.1+)

`pause()` stops further reads from the underlying TCP socket: frames already decoded still
deliver their `message` events, nothing new is read, and the peer sees TCP backpressure.
`resume()` continues. Both return `true` on success. This is a Bun extension with no browser
equivalent.

```typescript
ws.pause()             // true; ws.isPaused === true
ws.resume()            // true
ws.bufferedAmount      // bytes still queued to send
```
