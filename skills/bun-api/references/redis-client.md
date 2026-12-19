# Redis Client Reference

Built-in Redis / Valkey client, zero dependencies. Replaces `ioredis` and `redis`.

> Full API: `node_modules/bun-types/docs/runtime/redis.mdx`.

## Connection

```typescript
import { redis, RedisClient } from 'bun'

await redis.set('key', 'value')   // default client: REDIS_URL, then VALKEY_URL, then redis://localhost:6379

const client = new RedisClient('rediss://user:pass@cache.example.com:6380/2', {
  maxRetries: 3,                  // lower it to fail fast (see Reconnects)
  connectionTimeout: 2_000,
  tls: { checkServerIdentity },   // v1.5+
})
await client.connect()            // optional: commands connect on first use
client.close()
```

- **`rediss://` verifies the certificate against the URL host.** A mismatch rejects the first
  command with `ERR_TLS_CERT_ALTNAME_INVALID`, so reaching Redis by IP or through a port-forward
  to `localhost` fails: connect by the certificate's name, or pass the name it carries as
  `tls: { serverName: 'redis.internal' }`. Never `rejectUnauthorized: false`: anyone could then
  impersonate the server and receive its credentials.
- An invalid database in the URL (`redis://host/notadb`) throws; a database the server refuses
  makes `connect()` reject (v1.5+; 1.4 wrote to database `0`). An empty `REDIS_URL` counts as
  unset (v1.5+).
- Errors: authentication, timeout, and TLS failures have their own codes (v1.5+; 1.4 reported
  all as `ERR_REDIS_CONNECTION_CLOSED`). Once retries run out the error is
  `ERR_REDIS_CONNECTION_CLOSED` `Max reconnection attempts reached`; the cause (`connect
  ECONNREFUSED 127.0.0.1:6379`, `WRONGPASS`) is on `error.cause`.

## Commands

Every Redis command is a method (`get`, `set`, `del`, `exists`, `incr`, `incrby`, `increx`
(v1.5+), `mget`, `mset`, `hset`, `hget`, `hgetall`, `hincrby`, `lpush`, `rpop`, `lrange`,
`sadd`, `smembers`, `zadd`, `zrange`, `zscore`, `expire`, `ttl`, `persist`, ...);
`client.send(command, args)` sends anything else.

```typescript
await redis.set('session:1', JSON.stringify(data), 'EX', 3600)   // options as trailing arguments
await redis.hset('user:1', 'name', 'Alice', 'email', 'a@example.com')
const [, a] = await Promise.all([redis.set('a', '1'), redis.get('a')])   // no pipeline(): concurrent commands are pipelined

const png = await redis.hget('images', 'logo', { buffer: true })   // Buffer, not string (v1.5+)
```

- **`{ buffer: true }` (v1.5+)** returns stored bytes as a `Buffer`, on `send()` and the 78
  commands that return stored values. `getBuffer()` is deprecated, and `dump()` returns a
  `Buffer`. Buffers written to hashes are stored as bytes (1.4 stored text such as `"255,216"`).
- **Arguments are validated (v1.5+).** `set(key, value, undefined, 'NX')` throws
  `set() cannot send NX after a null or undefined argument` -- 1.4 silently dropped `NX`; the
  same holds for `mget`, `hmget`, `zmscore`, `hset`, `hincrby`. A `Bun.file()` argument throws
  (1.4 sent an empty string). `expire()` throws on `NaN` or `undefined` seconds.
- `WITHSCORES` replies with `REV` or `LIMIT` are typed as pairs (v1.5+), not `string[]`.

## Pub/Sub

Subscribe on a dedicated client: once subscribed, a client can only call the subscription
methods, `pubsub()`, and `ping()`.

```typescript
const sub = await redis.duplicate()
await sub.subscribe('events', (message, channel) => console.log(channel, message))

await redis.publish('events', 'hello')   // publish from another client
```

- **After a reconnect the client resubscribes its channels (v1.5+).** Remove any
  `subscribe()` call from `onconnect`, or it subscribes twice. `psubscribe()` patterns are not
  restored -- resubscribe those yourself.
- Subscribing over a RESP2 connection rejects (v1.5+); 1.4 succeeded and never delivered.

## Reconnects

The client retries while the server is down, silent, busy, or at `maxclients`, and reselects
the database after reconnecting (v1.5+). Queued commands can wait almost 4 minutes before
rejecting: set `maxRetries` (and `connectionTimeout`) low where a request must fail fast.
`--redis-preconnect` connects to `REDIS_URL` at startup.
