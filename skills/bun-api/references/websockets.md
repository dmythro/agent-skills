# WebSockets

> Full API: `node_modules/bun-types/docs/runtime/http/websockets.mdx`. The server runs on
> `Bun.serve` (`http-server.md`) over HTTP/1.1 only: an HTTP/2 or `http1: false` server cannot
> upgrade.

## Server: Upgrade and Handlers

```typescript
const ORIGINS = new Set(['https://app.example.com'])

const server = Bun.serve({
  fetch(req) {
    const url = new URL(req.url)
    if (url.pathname === '/ws') {
      if (!ORIGINS.has(req.headers.get('origin') ?? '')) return new Response('Forbidden', { status: 403 })
      if (server.upgrade(req, { data: { userId: url.searchParams.get('id') } })) return undefined
      return new Response('Upgrade failed', { status: 400 })
    }
    return new Response('Hello')
  },

  websocket: {
    data: {} as { userId: string | null },   // types ws.data
    open(ws) {
      ws.binaryType = 'uint8array'           // 'nodebuffer' (default) | 'arraybuffer' | 'uint8array' | 'blob'
      ws.subscribe('chat')
    },
    message(ws, message) {
      ws.publish('chat', `${ws.data.userId}: ${message}`)   // every subscriber but ws, unless publishToSelf: true
    },
    close(ws, code, reason) {},
    drain(ws) {},                            // backpressure relieved
    error(error, ws) { ws.close(1011) },     // a handler above threw synchronously; an async handler's
                                             // rejection never reaches it: try/catch inside async handlers
    // ping(ws, data), pong(ws, data): every handler is optional

    maxPayloadLength: 16 * 1024 * 1024,      // default 16 MB
    idleTimeout: 120,                        // seconds, default 120, 0 = never
    backpressureLimit: 1024 * 1024,
    perMessageDeflate: true,
  },
})
```

**Check `Origin` before every `server.upgrade()`.** The same-origin policy does not cover
WebSocket handshakes: without the check, a page on another site opens a socket that carries your
user's cookies (cross-site WebSocket hijacking). `server.upgrade()` returns `false` unless the
request has `Upgrade: websocket` and a valid `Sec-WebSocket-Key`.

### Server Socket Methods

| Method | Returns / effect |
|---|---|
| `send(data, compress?)`, `publish(topic, data, compress?)` | Bytes sent; `0` dropped (closed socket, over `backpressureLimit`) -- but also `0` for an empty payload, which is sent, and a `publish()` that reached no subscriber; `-1` backpressure, then `drain` |
| `close(code?, reason?)` | Closing handshake; without a code, `1000` on both ends |
| `terminate()` | Close at once, with no Close frame: both ends see `1006` |
| `subscribe(t)` / `unsubscribe(t)` / `isSubscribed(t)` | `subscribe` is `false` on a closed socket |
| `cork(fn)` | Batch several sends into one write |
| `pause()` / `resume()` / `isPaused` | Stop reading from a fast client: it sees TCP backpressure; the idle timeout is suspended; messages already read still arrive |
| `readyState`, `remoteAddress`, `data` | 0-3, peer address, upgrade data |

`server.publish()` reaches every subscriber. `close()` over the backpressure limit sends every
message `send()` accepted, then the Close frame. `terminate()` and `server.stop(true)` deliver a
message `send()` returned a byte count for, but cut off one still queued (`-1`); the peer then
sees `1006`, not `stop(true)`'s `1001`.

```typescript
message(ws, message) {
  if (!sink.write(message)) {               // a node:fs WriteStream whose buffer is full
    ws.pause()
    sink.once('drain', () => ws.resume())
  }
},
```

### Close Codes

| Event | Code both ends see |
|---|---|
| Client `WebSocket#close()` without a code | `1005` (the server's `close(ws, code)` included) |
| Server `ws.close()` without a code | `1000` |
| `server.stop(true)` | `1001 Server closed` |
| Protocol error, invalid UTF-8, message over `maxPayloadLength` | Peer: `1002` / `1007` / `1009` with a reason; the server's `close(ws, code)`: `1006`, same reason |

### Compression

`perMessageDeflate: true` negotiates compression, but `ws.send()` and `ws.publish()` compress
only with `true` as the last argument, while `server.publish()` compresses unless passed
`false` -- short messages grow when compressed.

```typescript
perMessageDeflate: { compress: '16KB', decompress: 'shared' }
```

`'shared'` / `true` uses one compressor for all sockets; `'3KB'` to `'256KB'` and `'dedicated'`
(same as `'256KB'`) keep one per socket, which costs memory per connection (`'dedicated'`: about
282 KB); `{ compress: false }` stops compressing.

## Client: WebSocket

The `WebSocket` global is built in; no package needed.

```typescript
const ws = new WebSocket('wss://example.com/socket', { protocols: 'chat' })
ws.onerror = (event: any) => console.error(event.error?.code, event.message)  // ECONNREFUSED, ENOTFOUND, DEPTH_ZERO_SELF_SIGNED_CERT
ws.onclose = (event) => console.log(event.code, event.wasClean)
ws.onmessage = (event) => console.log(event.data)
```

- **A failed connection** (refused, DNS, TLS, bad handshake) fires `error` with
  `event.error.code` and the text in `event.message`, then `close` with `1006`, `reason: ''`,
  `wasClean: false`. A TCP connection lost after `open` fires only `close` with `1006`.
- **`ws.close()` waits for the server's Close frame** before `close` fires -- or reports `1006`
  after 30 s (`BUN_CONFIG_WS_CLOSE_TIMEOUT`) -- so a script ending in `ws.close()` exits one
  round trip later. `ws.terminate()` closes at once.
- `pause()` / `resume()` / `isPaused` (Bun extension) stop reading from the socket: decoded
  frames still deliver, the peer sees TCP backpressure. `bufferedAmount` is the send queue.
- `ws://:token@host` sends the credentials; header values go out as Latin-1; `send()` of a
  `Bun.file()` or S3 file throws.
- `ws+unix:///tmp/app.sock:/realtime` connects over a Unix socket (socket path, `:`, request
  path).
- With an `https://` proxy, `proxy.tls` configures the proxy connection apart from the server's
  `tls`:

```typescript
new WebSocket('wss://example.com', { proxy: { url: 'https://proxy.internal:8443', tls: { ca: Bun.file('./proxy-ca.pem') } } })
```

## The `ws` Package

`import { WebSocket, WebSocketServer } from 'ws'` loads Bun's built-in port of npm `ws` 8.22.0:
code written for `ws` on Node behaves the same, except that `generateMask` and
`allowSynchronousEvents` are ignored and `Sender` / `Receiver` throw `Not supported yet in Bun`.

```typescript
import { WebSocket, createWebSocketStream } from 'ws'

const ws = new WebSocket('wss://example.com/logs', { handshakeTimeout: 5_000, maxPayload: 1024 * 1024 })
ws.on('error', (err) => console.error(err.code))   // an Error with .code
ws.on('close', (code, reason) => {})               // reason is a Buffer
createWebSocketStream(ws, { encoding: 'utf8' }).pipe(process.stdout)
```

- **An `'error'` event without a listener is an uncaught exception** and ends the process, as
  on Node. Add an `'error'` listener to every client and server socket.
- `send()` while `CONNECTING` throws `WebSocket is not open: readyState 0 (CONNECTING)`.
- `agent`, `createConnection`, `lookup` (SOCKS agents), `followRedirects`, `origin`, `auth`, and
  `autoPong` work; `maxPayload` defaults to 100 MiB. `WebSocketServer({ perMessageDeflate })`
  negotiates compression and accepts any `Duplex` (`http2.createSecureServer({ allowHTTP1: true
  })`, socket.io sticky sessions). `ws` servers have no idle timeout, automatic pings, or
  backpressure limit. Server sockets have `pause()` / `resume()` / `isPaused`.
