# SQLite and Data Reference

> Full API: `node_modules/bun-types/docs/runtime/sqlite.mdx`.

## bun:sqlite

Built-in SQLite, faster than `better-sqlite3`, with its function signatures. Linux and Windows
bundle SQLite 3.54.1; macOS loads the system SQLite (3.54.0 on macOS 27) unless
`Database.setCustomSQLite(path)` runs before the first `new Database()`.

```typescript
import { Database } from 'bun:sqlite'

const db = new Database('app.sqlite', { strict: true })   // or ':memory:', '' (temporary file)
db.exec('PRAGMA journal_mode = WAL')
db.run(`
  CREATE TABLE IF NOT EXISTS users (id INTEGER PRIMARY KEY, name TEXT NOT NULL, email TEXT UNIQUE);
  CREATE INDEX IF NOT EXISTS idx_users_email ON users(email);
`)                                                         // run() / exec() take several statements
const byEmail = db.query('SELECT * FROM users WHERE email = $email')   // cached; prepare() is uncached
byEmail.get({ email: 'a@example.com' })                    // first row or null
```

| Option | Effect |
|---|---|
| `readonly`, `readwrite`, `create` | Open mode; `create: false` throws for a missing file; `{ readonly: true, create: true }` throws `TypeError` |
| `strict` | A missing parameter throws instead of binding `NULL` |
| `safeIntegers` | `INTEGER` columns as `bigint` |

- **`run('a; b; c')` throws at the first failing statement** and skips the rest. `prepare()` /
  `query()` compile only the first statement of a string.
- Named parameters (`$name`, `:name`, `@name`) bind with or without the prefix in the key; with
  both keys present, the prefixed one wins (the bare one under `strict: true`).
- Binding a lone `Date`, `Map`, or `Promise` throws `TypeError`.
- SQLite 3.54 refuses `ALTER TABLE` add, rename, or drop of a column named `rowid`, `oid`, or
  `_rowid_` on a rowid table (`cannot add rowid alias`); `CREATE TABLE` with one, and
  `WITHOUT ROWID` tables, still work.
- `db.close()` finalizes `query()` statements; `close(true)` (and `using db = ...`) finalizes
  every statement and throws if SQLite cannot close. A finalized statement throws when used.

### Statements

| Method / property | Returns |
|---|---|
| `get(...params)` | First row or `null` (stops after it) |
| `all(...params)` | All rows |
| `values(...params)` | Rows as arrays |
| `iterate(...params)` | One row at a time; `break` closes the cursor |
| `run(...params)` | `{ lastInsertRowid, changes }` -- `changes` counts the statement's own rows, not triggers, cascades, or FTS5 shadow tables |
| `safeIntegers(on)` | Per-statement `bigint` switch |
| `columnNames`, `paramsCount`, `reader`, `readonly` | Metadata; `reader`: returns rows |

Params: positional (`?`, `$1`) as arguments or one array; named as one object.

### Transactions

```typescript
const insert = db.prepare('INSERT INTO users (name, email) VALUES ($name, $email)')
const insertMany = db.transaction((users: { name: string; email: string }[]) => {
  for (const u of users) insert.run(u)
  return users.length
})

const users = await (await fetch(url)).json()   // await first...
insertMany(users)                                // ...then run the synchronous transaction
insertMany.immediate(users)                      // also .deferred(), .exclusive(); nesting uses savepoints
```

**Keep the transaction function synchronous.** It commits when the function returns, and an
`async` function returns at its first `await`: work after it runs outside the transaction and
an error there rolls nothing back. A throw, or an already-rejected returned promise, rolls back.

### User-Defined Functions

```typescript
db.function('add2', (a, b) => a + b)                 // arity = fn.length
db.query('SELECT add2(12, 4) AS sum').get()           // { sum: 16 }
db.function('count_args', { varargs: true }, (...args) => args.length)
db.aggregate('add_all', {
  start: 0,                                           // or () => [] for a fresh object per group
  step: (total, value) => total + value,
  // result: acc => ..., inverse: (acc, value) => ... (makes it a window function)
})
```

| Option | Effect |
|---|---|
| `varargs` | Any number of arguments |
| `deterministic` | Allowed in indexes and generated columns |
| `directOnly` | Only your SQL may call it, not views or triggers -- use for side effects on untrusted files |
| `safeIntegers` | `INTEGER` arguments as `bigint` |

- Same name and arity replaces the earlier function, built-ins included.
- A throw ends the query and is rethrown by its `get()` / `all()` / `run()`. Returning an object
  or a promise throws; `undefined` is `NULL`.
- **No queries inside a function or hook**: the same `Database` throws
  `This database connection is busy executing a query`.

### Update Hooks

```typescript
db.onInsert = (db, tableName, rowid, schemaName) => {
  queueMicrotask(() => { /* the statement has ended: read the row here */ })
}
db.onUpdate = (db, tableName, rowid) => {}
db.onDelete = null                                    // remove
```

`sqlite3_update_hook` rules: it runs during the statement, before commit (a rolled-back change
was still reported); a throw becomes an uncaught exception and the statement continues; and
`WITHOUT ROWID` tables, rows `INSERT OR REPLACE` removes, other connections' writes, and an
unconditional `DELETE` on a trigger-less table are not reported. `rowid` is a `bigint` under
`safeIntegers`.

### Types

| SQLite | JavaScript |
|---|---|
| `INTEGER` | `number` (`bigint` with `safeIntegers`); a safe-integer `number` binds as `INTEGER`, any other as `REAL` |
| `REAL` / `TEXT` / `BLOB` / `NULL` | `number` / `string` / `Uint8Array` / `null` |

`db.serialize()` returns the database as bytes; `Database.deserialize(bytes)` opens them.

## bun:jsc Serialization

```typescript
import { serialize, deserialize } from 'bun:jsc'
const bytes = serialize(value)        // structured clone as bytes
const copy = deserialize(bytes)
```

Keeps what JSON loses: `Date`, `RegExp`, `Map`, `Set`, typed arrays, `ArrayBuffer`, `Error`,
`Blob`, `File`, `undefined`, and circular references. For caches on disk and IPC.
