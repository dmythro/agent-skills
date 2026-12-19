# SQL Client Reference (Bun.sql)

PostgreSQL, MySQL / MariaDB, and SQLite through one tagged-template client: zero dependencies,
automatic prepared statements, pooling. Replaces `pg`, `postgres`, `mysql2`.

> Full API: `node_modules/bun-types/docs/runtime/sql.mdx`. PostgreSQL and MySQL behavior below
> comes from Bun's docs and release notes; the SQLite adapter was run.

## Connecting

```typescript
import { sql, SQL } from 'bun'

await sql`SELECT 1`                                   // default client: DATABASE_URL
const pg = new SQL('postgres://user:pass@localhost:5432/app')
const lite = new SQL(':memory:')                      // or 'sqlite://app.db', { filename: 'app.db' }
const db = new SQL({
  url: process.env.DATABASE_URL,
  max: 20, idleTimeout: 30, maxLifetime: 0, connectionTimeout: 30,   // seconds; the timeout covers the whole handshake
  prepare: true,                                      // false: unnamed statements, for PgBouncer transaction mode
  transform: SQL.camel,
  tls: Bun.file('rds-ca.pem'),                        // CA for verify-full; or { ca, checkServerIdentity }
  // channelBinding: 'require' (SCRAM-SHA-256-PLUS), foundRows: true (MySQL), onconnect, onclose, password: () => token
})
```

| URL | Adapter |
|---|---|
| `postgres://`, `postgresql://`, anything unrecognized (`localhost:5432/db`, `app.db`) | PostgreSQL |
| `mysql://`, `mysql2://`; `mariadb://` (reads `MARIADB_*` where MySQL reads `MYSQL_*`) | MySQL / MariaDB |
| `sqlite://`, `sqlite:`, `file://`, `file:`, `:memory:`, or the `filename` option | SQLite |

- **Precedence:** option > the URL you pass > `DATABASE_URL` > per-field variables (`PGHOST`,
  `MYSQL_USER`), except `PGDATABASE` / `MYSQL_DATABASE` / `MARIADB_DATABASE`, which beat the URL's
  database. An options object without `url` overrides single fields of `DATABASE_URL`.
- Passwords: `PGPASSWORD`, `MYSQL_PASSWORD`, `MARIADB_PASSWORD` -- never `PASSWORD`. Also read:
  `PGSSLMODE`, `PGUSERNAME`, `PGAPPNAME`, `PGOPTIONS`, `PGCONNECT_TIMEOUT`.
- URLs take `?connect_timeout=`, `?idle_timeout=`, `?max_lifetime=`, `?max=`, MySQL
  `?socket=/path`, and libpq's `host`, `user`, `dbname`, `sslrootcert`, `sslcert`, `sslkey`,
  `sslpassword`.
- **TLS:** `?sslmode=` beats `PGSSLMODE`; `require` fails against a server without TLS, `prefer`
  falls back to plaintext. `tls.checkServerIdentity` replaces the hostname check and raises the
  mode to `verify-full`. `tls.setDefaultCACertificates()` from `node:tls` applies (v1.5+).
- A refused connection rejects with `ERR_POSTGRES_CONNECTION_REFUSED` `Failed to connect to
  127.0.0.1:5432`.

## Queries and Parameters

**Values go in only through `${}`**, which binds parameters -- never build SQL strings.

```typescript
const users = await sql`SELECT * FROM users WHERE active = ${true} LIMIT ${10}`
const [user] = await sql`INSERT INTO users ${sql(newUser)} RETURNING *`        // also sql(user, 'name', 'email'), sql(arrayOfRows)
await sql`UPDATE users SET ${sql(changes, 'name')} WHERE id = ${id}`
await sql`SELECT * FROM users WHERE id IN ${sql(ids)}`                         // [] matches nothing
await sql`SELECT * FROM ${sql('analytics.events')}`                            // identifier; each dotted part quoted
await sql`INSERT INTO settings (data) VALUES (${sql.json(42)})`                // JSON 42, "dark", or JSON null
await sql`SELECT * FROM users WHERE id = ANY(${[1, 2, 3]})`                    // PostgreSQL: arrays bind to array types
await sql`INSERT INTO people ${sql({ moods: sql.array(['ok'], 'mood') })}`     // name the element type
```

| JavaScript | PostgreSQL | MySQL / MariaDB | SQLite |
|---|---|---|---|
| `Date` | Instant for `timestamp(tz)`; ISO 8601 for `date`, `time`, `text` | `DATETIME` in UTC | Throws: pass `toISOString()` or `getTime()` |
| Plain object | JSON | JSON | Throws: pass `sql.json(v)` |
| `Array` | Array literal for array types; JSON for `json` / `jsonb` | JSON | Throws: pass `sql.json(v)` |
| `Int32Array` | Its numbers, like an `Array`; its bytes for `bytea` | Binary | `BLOB` |
| `Buffer`, `ArrayBuffer`, other typed arrays | `bytea` (wrap `Float32Array` etc. in `sql.array()` for array columns) | Binary | `BLOB` |
| `string` | As is; a JSON string for `json` / `jsonb` | As is | `TEXT` |
| `undefined` | `NULL`; a column `undefined` in every row of a helper is omitted, so its default applies -- `transform: { undefined: null }` keeps it | same | same |

- On PostgreSQL pass the object itself to a `json` / `jsonb` column: `JSON.stringify(o)` stores a
  JSON string. `bytea` takes binary only; a `number[]`, object, or `Date` throws.
- Parameters are read when the query is sent: do not mutate a passed `Buffer`, `Date`, or object
  until it settles.
- `sql.unsafe(text, params?)` and `sql.file(path)` send text as written, with native
  placeholders (`$1`; `?` on MySQL; `?`, `?1`, `$1`, `:name`, `$name`, `@name` on SQLite). With
  several statements: PostgreSQL returns one result per statement, atomically; MySQL one per
  statement, not atomic; SQLite one result (first statement's rows or the total `count`), not
  atomic, and only its first statement may have parameters.

### Values Read Back

- MySQL / MariaDB `DATETIME` / `TIMESTAMP` decode as UTC; MariaDB `JSON` comes back parsed.
- PostgreSQL `infinity` dates are the numbers `Infinity` / `-Infinity`, not `Date`s; array types
  (`uuid[]`) are arrays, except `integer[]` / `real[]`: `Int32Array` / `Float32Array` in binary
  results, plain arrays in text results (`.simple()`, `prepare: false`, a parameterless query's
  first run) or when nested or holding a `NULL` -- `Array.from()` reads both; ranges are strings;
  integers between 2^51 and 2^53 - 1 go out as `int8` and come back as strings; `numeric` keeps
  its scale (`'0.0000'`).
- A value the client cannot decode rejects only its query -- but a write with `RETURNING` may
  already be stored: do not retry blindly; cast to `text` or use `.raw()`.

### Result Metadata

The result array carries `count`, `command`, `lastInsertRowid`, `affectedRows` (enumerable) and
`columns`, `statement` (not enumerable).

| Property | PostgreSQL | MySQL / MariaDB | SQLite |
|---|---|---|---|
| `affectedRows` | Rows written; `0` for reads, `CREATE TABLE AS`, and a `SELECT` whose CTE writes | Rows written; `0` for reads and MariaDB `INSERT ... RETURNING` (rows in `count`) | Rows written; `0` for reads |
| `lastInsertRowid` | `null`: use `RETURNING` | First `AUTO_INCREMENT` value | `rowid` of the last insert |
| `command` | Tag (`'INSERT'`) | `null` | First keyword |
| `columns` | `{ name, type: <OID>, table, number }[]` | `{ name, type, table, length, flags }[]` | `null` |

`columns` lists duplicate names a row object cannot hold; treat `statement` as read-only.

## Column Name Transforms

```typescript
const sql = new SQL({ transform: SQL.camel })
await sql`INSERT INTO users ${sql({ firstName: 'Alice' })}`     // "first_name"
const [u] = await sql`SELECT first_name FROM users`              // u.firstName
```

`SQL.camel`, `SQL.pascal`, `SQL.kebab` (results only: `SQL.toCamel` ...; helpers only:
`SQL.fromCamel` ...). The client that runs the query applies its transform, whichever client
built the helper: an insert through the default `sql` sends `firstName` as is. Keys inside
`json` values are not renamed. Custom: `transform: { column: { from, to } }`, where `from` must
be deterministic.

## Transactions

```typescript
await sql.begin(async tx => {
  const [user] = await tx`INSERT INTO users ${tx({ name: 'Alice' })} RETURNING *`
  try {
    await tx.savepoint(async sp => { await sp`UPDATE accounts SET ...` })
  } catch {}                                       // only the savepoint rolls back
  await tx`INSERT INTO audit_log (user_id) VALUES (${user.id})`
})                                                 // commits, or rolls back on rejection
```

- **On PostgreSQL a caught failed query still dooms the transaction:** `sql.begin()` rejects with
  `ERR_POSTGRES_COMMIT_ROLLED_BACK`. Run a step that may fail inside a caught `tx.savepoint()`.
- A `tx` query run after the transaction ended rejects (`cannot run a query after its
  transaction or savepoint ended`).
- On SQLite a second `sql.begin()` waits its turn.

## Pool

Connections open lazily and are reused; `sql.begin()` and `sql.reserve()` waiters are served in
order; the SQLite adapter has no `reserve()` (it throws). Under `bun --hot`, a `new SQL()` with
the same settings reuses the previous module's connections (session state kept, `onconnect` run
again).

```typescript
{
  using conn = await sql.reserve()   // one connection for several queries; or conn.release() in finally
  const [{ pid }] = await conn`SELECT pg_backend_pid() AS pid`
}
await sql.begin(async tx => {       // session settings: SET LOCAL in a transaction; a bare SET
  await tx`SET LOCAL search_path TO tenant_a`   // stays on the connection the pool hands out next
})
await sql.close({ timeout: 5 })      // 0: close now; no option: wait for queries
```

## Cancelling

A query starts on `await` / `.then()` / `.execute()`; one never awaited never runs. Add a
`.catch()` to a fire-and-forget `.execute()`.

```typescript
const q = sql`SELECT pg_sleep(30)`.execute()
setTimeout(() => q.cancel(), 100)
await q   // rejects; q.cancelled === true
```

Not yet sent: never runs (`ERR_POSTGRES_QUERY_CANCELLED` / `ERR_MYSQL_QUERY_CANCELLED` /
`ERR_SQLITE_QUERY_CANCELLED`). Running: PostgreSQL cancels it over a second connection (`errno`
`'57014'`); MySQL lets it finish; SQLite cannot. An `ERR_POSTGRES_QUERY_CANCELLED` without a
`hint` never reached the server and is safe to retry.

## COPY Streams (PostgreSQL)

```typescript
await Bun.file('users.csv').stream().pipeTo(sql`COPY users (id, name) FROM STDIN (FORMAT csv)`.writable())
Bun.serve({ routes: { '/users.csv': () => new Response(sql`COPY users TO STDOUT (FORMAT csv, HEADER)`.readable()) } })
```

Web streams with backpressure, raw bytes in the statement's format; memory stays flat. `COPY`
without a stream rejects with `ERR_POSTGRES_COPY_NOT_SUPPORTED`.
