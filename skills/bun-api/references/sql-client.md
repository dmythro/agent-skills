# SQL Client Reference (Bun.sql)

Built-in SQL client for PostgreSQL, MySQL, and SQLite. Zero dependencies, tagged template literals, automatic prepared statements, connection pooling.

> Full API: `node_modules/bun-types/docs/runtime/sql.mdx`.

Upgrade checklists per release: Databases in `migration-1.4.md` and `migration-1.4.4.md`, Bun.SQL
in `migration-1.4.3.md`, the 1.4.1 fixes in `migration-1.4.1-1.4.2.md`. PostgreSQL and MySQL
behaviour from 1.4.3 and 1.4.4 -- `COPY`, server-side cancel, array binding, `channelBinding`, and
the rest -- comes from Bun's release notes and the shipped `sql.mdx`, not from a check against a
server: 1.4.4's `Bun.SQL` was checked on the SQLite adapter only.

## Prerequisites

A project can use `Bun.sql()` when it has a database connection URL:
- `DATABASE_URL` environment variable (in `.env`, `.env.local`, or shell)
- Direct URL string passed to `new SQL()`
- Explicit connection options object

## Importing

```typescript
import { sql, SQL } from "bun"
```

- `sql` -- default instance, auto-connects using `DATABASE_URL` from environment
- `SQL` -- constructor for explicit connection configuration

## Auto-Detection

The adapter is detected from the connection URL:

| URL pattern | Adapter |
|---|---|
| `postgres://`, `postgresql://` | PostgreSQL |
| `mysql://`, `mysql2://` | MySQL |
| `mariadb://` | MariaDB (the MySQL driver; reads `MARIADB_*` variables where MySQL reads `MYSQL_*`) |
| `sqlite://`, `sqlite:`, `file://`, `file:`, `:memory:` | SQLite |
| Anything else, `localhost:5432/mydb` included | PostgreSQL (default) |

The `filename` option selects SQLite on its own as of v1.4.4. For the other settings, an option
wins over the URL you pass, which wins over a URL from the environment (`DATABASE_URL`), which wins
over per-field variables (`PGHOST`, `MYSQL_USER`); `PGDATABASE` / `MYSQL_DATABASE` /
`MARIADB_DATABASE` are the exception and beat the URL's database. An options object without a
`url` changes single fields of the environment URL -- `new SQL({ hostname: "replica.internal" })`
keeps `DATABASE_URL`'s user, password, and `sslmode`.

Also read: `PGPASSWORD`, `MYSQL_PASSWORD`, `MARIADB_PASSWORD`; `PGSSLMODE` (TLS, below);
`PGUSERNAME`, `PGAPPNAME`, `PGOPTIONS`, `PGCONNECT_TIMEOUT` (v1.4.4+, release notes). `PASSWORD`
is no longer read (v1.4.4) -- use one of those, the URL, or the `password` option.

## Basic Queries

```typescript
// Uses DATABASE_URL from environment
const users = await sql`SELECT * FROM users WHERE active = ${true} LIMIT ${10}`

// Result is an array of objects
for (const user of users) {
  console.log(user.name, user.email)
}
```

Parameters are automatically escaped -- **never use string interpolation** for values.

## Explicit Connection

```typescript
const pg = new SQL("postgres://user:pass@localhost:5432/mydb")
const mysql = new SQL("mysql://user:pass@localhost:3306/mydb")
const sqlite = new SQL("sqlite://myapp.db")

const db = new SQL({
  url: "postgres://user:pass@localhost:5432/mydb",
  max: 20,
  idleTimeout: 30,
  maxLifetime: 0,
  connectionTimeout: 30,
  tls: true,
})
```

## Connection Options

```typescript
interface SQLOptions {
  url?: string              // Connection URL
  hostname?: string         // Database host
  port?: number             // Database port
  database?: string         // Database name
  username?: string         // Username
  password?: string | (() => string)  // Password or resolver function
  max?: number              // Max connections in pool (default: varies)
  idleTimeout?: number      // Close idle connections after N seconds
  maxLifetime?: number      // Connection lifetime in seconds (0 = forever)
  connectionTimeout?: number // Seconds; bounds the whole handshake, not each packet (v1.4+)
  tls?: boolean | TLSOptions // Enable TLS or detailed TLS config
  prepare?: boolean         // Named prepared statements (default: true)
  onconnect?: (client: any) => void
  onclose?: (client: any) => void
  adapter?: "postgres" | "mysql" | "mariadb" | "sqlite"
  filename?: string         // SQLite file; selects SQLite without `adapter` (v1.4.4+)
  transform?: Transform | NameTransform  // SQL.camel / SQL.pascal / SQL.kebab, or { column, undefined } (v1.4.4+)
  channelBinding?: "disable" | "prefer" | "require"   // PostgreSQL SCRAM-SHA-256-PLUS (v1.4.4+, release notes)
  foundRows?: boolean       // MySQL: affectedRows counts matched rows, like mysql2 (v1.4.4+)
}
```

PostgreSQL and MySQL URLs also take `?connect_timeout=`, `?idle_timeout=`, `?max_lifetime=`, and
`?max=` (v1.4.4+), and PostgreSQL URLs libpq's `host`, `port`, `user`, `password`, `dbname`,
`sslrootcert`, `sslcert`, `sslkey`, and `sslpassword` parameters, which 1.4.3 forwarded to the
server and got refused.

### TLS

| Setting | Behaviour |
|---|---|
| `PGSSLMODE` (v1.4+) | Read from the environment; a `?sslmode=` in the URL wins. `PGSSLMODE=require` against a server without TLS fails instead of connecting in plaintext |
| `sslmode=prefer` (v1.4.4+, release notes) | Falls back to plaintext against a server without TLS |
| `tls: Bun.file("ca.pem")`, or `ssl:` (v1.4.3+, release notes) | The CA to verify against with `verify-full`, same as `tls: { ca: Bun.file("ca.pem") }` -- the shorthand for an RDS or Cloud SQL bundle |
| `tls.checkServerIdentity(hostname, cert)` (release notes) | Replaces the hostname check on PostgreSQL, MySQL, and MariaDB and upgrades a lower SSL mode to `verify-full` |

```typescript
const PINNED = "AB:CD:..."   // SHA-256 fingerprint of the expected server certificate
const db = new SQL("postgres://app@db.example.com/app?connect_timeout=5", {
  channelBinding: "require",
  tls: {
    ca: Bun.file("./ca.pem"),
    checkServerIdentity: (hostname, cert) =>
      cert.fingerprint256 === PINNED ? undefined : new Error("pin mismatch"),
  },
})
```

## Column Name Transforms (v1.4.4+)

```typescript
const sql = new SQL({ transform: SQL.camel })

await sql`INSERT INTO users ${sql({ firstName: "Alice", createdAt: new Date() })}`
// INSERT INTO users ("first_name", "created_at") VALUES ($1, $2)
const [user] = await sql`SELECT first_name, created_at FROM users`
user.firstName
```

| Preset | `user_id` in code | Results only | Helpers only |
|---|---|---|---|
| `SQL.camel` | `userId` | `SQL.toCamel` | `SQL.fromCamel` |
| `SQL.pascal` | `UserId` | `SQL.toPascal` | `SQL.fromPascal` |
| `SQL.kebab` | `user-id` | `SQL.toKebab` | `SQL.fromKebab` |

- Presets work on every adapter (verified on SQLite) and match postgres.js names, but there is no
  `transform.value` / `transform.row`: keys inside `json` / `jsonb` values are not renamed.
- Custom: `transform: { column: { from: name => ..., to: name => ... } }`. `from` renames row keys
  and `result.columns` names; `to` renames `sql(object)` keys and every `sql("name")`, table
  names included. Bun calls `from` once per statement column, so it must be deterministic.
- `transform: { undefined: null }` sends `undefined` as that value, and the insert and update
  helpers then keep every column. Without it, an `undefined` value is `NULL` -- and a column that
  is `undefined` in every row is left out, so its default applies.

## Parameters by Type

| JavaScript value | PostgreSQL | MySQL / MariaDB | SQLite |
|---|---|---|---|
| `Date` | Instant for `timestamp` / `timestamptz`; ISO 8601 for `date`, `time`, `text` | `DATETIME` in UTC | Not supported -- pass `date.toISOString()` or `date.getTime()` |
| Plain object | JSON | JSON | Not supported -- pass `sql.json(value)` |
| `Array` | Array literal for built-in array types (v1.4.4+, release notes); JSON for `json` / `jsonb` | JSON | Not supported -- pass `sql.json(value)` |
| `Int32Array` | Like an `Array` of its numbers; its bytes for `bytea` | Its bytes | `BLOB` with its bytes |
| `Buffer`, `ArrayBuffer`, `DataView`, every other typed array | `bytea` -- wrap a `Float32Array`, `Float64Array`, or `BigInt64Array` in `sql.array()` for an array column | Binary | `BLOB` |
| `string` | A JSON string for `json` / `jsonb`; as is otherwise | As is | `TEXT` |
| `null`, `undefined` | `NULL` | `NULL` | `NULL` |

PostgreSQL `bytea` takes binary values only: a `number[]`, a plain object, or a `Date` throws
`TypeError` (v1.4.3+, release notes; it silently stored an empty `bytea` before).

On PostgreSQL with prepared statements, pass the object itself to a `json` / `jsonb` column, not
`JSON.stringify(object)` -- a string is stored as a JSON string. `sql.json(value)` (v1.4.4+)
stores any value as JSON on every adapter, the way to store a number, boolean, or JSON `null`
(a bare `null` is SQL `NULL`):

```typescript
await sql`INSERT INTO settings (data) VALUES (${sql.json(42)})`      // 42
await sql`INSERT INTO settings (data) VALUES (${sql.json("dark")})`  // "dark"
await sql`INSERT INTO settings (data) VALUES (${sql.json(null)})`    // JSON null
await sql`SELECT * FROM users WHERE id = ANY(${[1, 2, 3]})`          // PostgreSQL: arrays bind to array types
await sql`INSERT INTO people ${sql({ moods: sql.array(["ok", "happy"], "mood") })}`  // enum[]: name the type
```

Bun reads parameters when it sends the query, not when the template is evaluated: do not mutate a
`Buffer`, `Date`, or object you passed until the query settles.

An empty list matches nothing: `WHERE id IN ${sql([])}` becomes `IN (NULL)` on PostgreSQL and
MySQL (1.4.3: a syntax error there), and `IN ()` on SQLite -- where `NOT IN ()` matches every row.

## Values Read Back

| Column or value | Comes back as |
|---|---|
| MySQL / MariaDB `DATETIME`, `TIMESTAMP` | Decoded as UTC, so a written `Date` round-trips (v1.4+; shifted by the host's UTC offset before) |
| MariaDB 10.5+ `JSON`, `JSON_OBJECT()`, `JSON_EXTRACT()` | Parsed objects -- no `JSON.parse()` (v1.4+; JSON text before) |
| PostgreSQL `timestamp` through `.simple()` | Decoded as UTC (v1.4+) |
| PostgreSQL `infinity` / `-infinity` date or timestamp | The numbers `Infinity` / `-Infinity`, not a `Date` -- check before calling `Date` methods (v1.4+) |
| PostgreSQL array types, `uuid[]`, `int4range[]`, `tsvector[]` included | Arrays (35 more types in v1.4.4, release notes; `"{...}"` strings before) |
| PostgreSQL: a JS integer from 2^51 to 2^53 - 1 | Sent as `int8`; comes back as a string (v1.4.4+, release notes) |
| PostgreSQL `numeric(p, s)` zero | `"0.0000"`, not `"0"`, through prepared statements (v1.4.3+, release notes) |

A value the client cannot decode (a multidimensional array, MariaDB `JSON` that `JSON.parse`
refuses) rejects only its query (v1.4.3+, release notes). A write with `RETURNING` may already be
stored when its decode fails -- do not retry it blindly; cast the column to `text` or use `.raw()`.

## Insert, Update, Delete

### Insert with Object Helper

```typescript
const user = { name: "Alice", email: "alice@example.com" }

// Expands to: INSERT INTO users (name, email) VALUES ('Alice', 'alice@example.com')
const [newUser] = await sql`INSERT INTO users ${sql(user)} RETURNING *`

// Select specific columns from object
await sql`INSERT INTO users ${sql(user, "name", "email")}`
```

### Bulk Insert

```typescript
const users = [
  { name: "Alice", email: "alice@example.com" },
  { name: "Bob", email: "bob@example.com" },
]
await sql`INSERT INTO users ${sql(users)}`
```

### Update with Object Helper

```typescript
const updates = { name: "Alice Smith", email: "alice.smith@example.com" }

// Update all fields from object
await sql`UPDATE users SET ${sql(updates)} WHERE id = ${userId}`

// Update specific columns only
await sql`UPDATE users SET ${sql(updates, "name", "email")} WHERE id = ${userId}`
```

### Delete

```typescript
await sql`DELETE FROM users WHERE id = ${userId}`
```

## Transactions

```typescript
await sql.begin(async (tx) => {
  const [user] = await tx`
    INSERT INTO users (name, email) VALUES (${"Alice"}, ${"alice@example.com"})
    RETURNING *
  `
  await tx`
    INSERT INTO audit_log (action, user_id) VALUES ('created', ${user.id})
  `
})
// Commits on success, rolls back on error
```

- **On PostgreSQL, catching a failed query in the callback does not save the transaction**:
  `sql.begin()` still rejects with `ERR_POSTGRES_COMMIT_ROLLED_BACK`, and nothing is committed
  (v1.4.3+, release notes). Let errors propagate, or run the step that may fail in a caught
  `tx.savepoint()` (below).
- On SQLite a second `sql.begin()` waits its turn instead of failing with `cannot start a
  transaction within a transaction`, and a failed `COMMIT` no longer leaves the transaction open
  (v1.4.4+, release notes).

### Savepoints

```typescript
await sql.begin(async (tx) => {
  await tx`INSERT INTO users (name) VALUES (${"Alice"})`
  try {
    await tx.savepoint(async (sp) => {
      await sp`UPDATE users SET status = 'active'`
      if (someCondition) throw new Error("Rollback to savepoint")
    })
  } catch {}  // only the savepoint rolled back; uncaught, the rejection rolls back everything
  await tx`INSERT INTO audit_log (action) VALUES ('user_created')`
})
```

## Connection Pool

Connections are created lazily and reused automatically. As of v1.4.4 (release notes):
`sql.begin()` and `sql.reserve()` waiters are served in FIFO order, sockets use 60 s TCP keepalive,
`idleTimeout` / `maxLifetime` let a busy, reserved, or in-transaction connection finish first, and
under `bun --hot` a `new SQL()` with the same settings reuses the previous module's connections,
keeping session state (`SET`, temp tables) and running `onconnect` again.

```typescript
const db = new SQL("postgres://...")  // No connections created yet

await db`SELECT 1`  // First connection created
await db`SELECT 2`  // Connection reused

// Concurrent queries use multiple connections
await Promise.all([
  db`INSERT INTO users ${sql({ name: "Alice" })}`,
  db`UPDATE users SET name = ${"Bob"} WHERE id = ${1}`,
])
```

### Reserve Exclusive Connection

```typescript
const reserved = await sql.reserve()
try {
  await reserved`INSERT INTO users (name) VALUES (${"Alice"})`
  await reserved`SELECT * FROM users`
} finally {
  reserved.release()
}

// Or with Symbol.dispose
{
  using reserved = await sql.reserve()
  await reserved`SELECT 1`
} // Automatically released
```

### Close Pool

```typescript
await sql.close()                   // Wait for queries to finish, then close
await sql.close({ timeout: 5 })    // Wait 5 seconds max
await sql.close({ timeout: 0 })    // Close immediately
```

## MySQL-Specific

```typescript
const mysql = new SQL("mysql://user:pass@localhost:3306/mydb")

// Same tagged template interface
const users = await mysql`SELECT * FROM users WHERE active = ${true}`

// MySQL connection formats
new SQL("mysql://user:pass@localhost:3306/database")
new SQL("mysql2://user:pass@localhost:3306/database")  // mysql2 compat
new SQL("mysql://user:pass@localhost/db?ssl=true")
new SQL("mysql://user:pass@/db?socket=/var/run/mysqld/mysqld.sock")
```

MySQL support includes prepared statements, binary protocol, multiple result sets, caching_sha2_password auth, SSL/TLS, and query pipelining.

## Prepared Statements

By default, queries are automatically prepared and cached for performance. Disable with `prepare: false` if needed (PGBouncer in transaction mode, dynamic SQL).

```typescript
const db = new SQL({
  url: "postgres://...",
  prepare: false,  // Use unnamed prepared statements
})
```

For PgBouncer transaction pooling, construct with `new Bun.SQL({ prepare: false })` -- since
v1.3.11 Bun sends each such query's Parse+Bind+Execute as one atomic batch, so PgBouncer can
no longer split it across connections and return the wrong result.

## Result Metadata (v1.4.4+)

The array a query resolves to carries `count`, `command`, `lastInsertRowid`, and `affectedRows`
(enumerable) plus `columns` and `statement` (not enumerable; `JSON.stringify` sees only rows).

| Property | PostgreSQL | MySQL / MariaDB | SQLite |
|---|---|---|---|
| `count` | Rows returned, or written when none are returned | same | same |
| `affectedRows` | Rows written; `0` for reads | same | same (was `null` on PostgreSQL and SQLite before 1.4.4) |
| `lastInsertRowid` | `null` -- use `RETURNING` | First `AUTO_INCREMENT` value | `rowid` of the last insert |
| `command` | Command tag (`"INSERT"`) | `null` | First keyword |
| `columns` | `{ name, type: <OID>, table, number }[]` | `{ name, type, table, length, flags }[]` | `null` |
| `statement` | `{ string, types, columns }` | `{ string, types, columns }` | `null` |

`columns[i].type` tells apart columns that decode to the same JavaScript value, such as `jsonb`
(OID 3802) and `text[]` (1009). `columns` lists duplicate names a row object cannot hold, and is
`[]` for a statement that returns no rows. Treat `statement` as read-only: runs of one prepared
statement share it.

## Cancelling Queries (v1.4.4+)

A query starts on `.then()` / `.catch()` / `.finally()` / `.execute()` -- `await` calls `.then()`
-- and one that is never awaited or executed never runs. `query.active` is `true` while a
connection runs it; `query.cancelled` is `true` after `cancel()`.

```typescript
const query = sql`SELECT pg_sleep(30)`.execute()
setTimeout(() => query.cancel(), 100)
await query   // rejects: canceling statement due to user request
```

| The query | PostgreSQL | MySQL / MariaDB | SQLite |
|---|---|---|---|
| Not sent yet | Never runs; `ERR_POSTGRES_QUERY_CANCELLED` | Never runs; `ERR_MYSQL_QUERY_CANCELLED` | Never runs; `ERR_SQLITE_QUERY_CANCELLED` |
| Running on the server | Bun opens a second connection to cancel it; rejects with the server's error (`errno` `"57014"`) | Runs to the end and settles with its result | Runs inside the call that starts it; cannot be cancelled |

The PostgreSQL and MySQL columns are release notes, not checked against a server. An
`ERR_POSTGRES_QUERY_CANCELLED` without a `hint` never reached the server and is safe to retry.
`cancel()` existed on 1.4.3 but did nothing; a query cancelled before it was sent never settled.

A query started with `.execute()` and never awaited loses some failures silently -- add a
`.catch()` to fire-and-forget queries:

```typescript
sql`UPDATE stats SET hits = hits + 1`.catch(err => console.error(err))
```

## COPY Streams (PostgreSQL, v1.4.4+)

`query.writable()` feeds `COPY ... FROM STDIN` and `query.readable()` reads `COPY ... TO STDOUT`,
both as web streams with backpressure, carrying raw bytes in the statement's format (`text`,
`csv`, or `binary`). Memory stays flat whatever the table size (release notes: 1,000 MiB at
255 MiB/s with a 59 MiB peak RSS). This section is release notes, not checked against a server.

```typescript
// Load a CSV file into a table
await Bun.file("users.csv").stream().pipeTo(sql`COPY users (id, name) FROM STDIN (FORMAT csv)`.writable())

// Stream a table as an HTTP response
Bun.serve({
  routes: {
    "/users.csv": () => new Response(sql`COPY users TO STDOUT (FORMAT csv, HEADER)`.readable()),
  },
})
```

`COPY` as a plain query, without a stream, rejects with `ERR_POSTGRES_COPY_NOT_SUPPORTED`.

## Several Statements in One String

`sql.unsafe()` and `sql.file()` send their text as written, with the database's own placeholders:
`$1` on PostgreSQL, `?` on MySQL, and `?`, `?1`, `$1`, `:name`, `$name`, `@name` on SQLite, where
an object of named parameters binds with or without the prefix (v1.4.4+).

| Adapter | Result | Atomic? |
|---|---|---|
| PostgreSQL | An array with one result per statement | Yes -- one implicit transaction |
| MySQL | An array with one result per statement | No -- statements before a failure stay applied |
| SQLite | One result: the first statement's rows, or the total `count` written | No -- wrap in `sql.begin()` |

On SQLite only the first statement may have parameters; a later one with a placeholder fails when
Bun reaches it. Before 1.4.4, SQLite stopped after a first statement it treated as returning rows,
which included `PRAGMA` setters.
