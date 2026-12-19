# Cron and Secrets

> Full API: `node_modules/bun-types/docs/runtime/cron.mdx` (DST, per-platform registration,
> log locations), `runtime/secrets.mdx`.

## Bun.cron

Five fields (`minute hour day month weekday`), no seconds; `MON-FRI`, `JAN`, and `@daily` /
`@hourly` work. When both day-of-month and day-of-week are set, either matching fires (POSIX).
The `cron` export from `bun` is `Bun.cron`.

| | In-process `cron(schedule, handler)` | OS-level `cron(path, schedule, title)` |
|---|---|---|
| Survives exit / reboot | No | Yes |
| State between runs | Shared | None: a fresh process each time |
| Requires | Nothing | crontab / launchd / Task Scheduler |
| Returns | `CronJob` (sync) | `Promise<void>` |

**Schedules read the process's local time zone.** Pass `{ tz: 'UTC' }` (or any IANA zone) as the
last argument of an in-process job or `cron.parse()` for a fixed zone; the OS-level form takes no
`tz` -- code written for Bun 1.3 assumed UTC.

### In-Process

```typescript
import { cron } from 'bun'

const job = cron('0 9 * * 1-5', async () => { await sendDailyReport() }, { tz: 'UTC' })
job.stop(); job.unref(); job.ref()       // ref() is the default: the job keeps the process alive
{ using daily = cron('0 0 * * *', rotateLogs) }   // stopped at scope exit
```

Runs never overlap: the next fire time is computed after the handler's promise settles. A throw
reaches `process.on('uncaughtException')`, a rejection `'unhandledRejection'`; with a listener
the job keeps running. `bun --hot` stops and re-registers jobs on reload; fake timers drive them.

### OS-Level Jobs

Registers a crontab / launchd / Task Scheduler entry that runs a script exporting
`scheduled()`, as Cloudflare Workers Cron Triggers do. The entry outlives the process and the
session: register one only when the user asks for it, and give them the title that removes it.

```typescript
await Bun.cron('./worker.ts', '30 2 * * MON', 'weekly-report')   // path or file: URL
await Bun.cron.remove('weekly-report')                            // by TITLE, not a job handle

// worker.ts
export default {
  async scheduled(controller: Bun.CronController) {
    controller.cron            // '30 2 * * 1'
    controller.scheduledTime   // epoch ms
  },
}
```

Re-registering a title replaces the job; removing a missing one resolves. On macOS, 1.5 writes
job logs under `$(getconf DARWIN_USER_TEMP_DIR)`: re-register jobs created by 1.4 to move their
logs (release notes).

### Parsing

```typescript
cron.parse('0 9 * * 1-5')                          // Date of the next match, or null
cron.parse('0 9 * * *', Date.now(), { tz: 'America/New_York' })   // from a Date or epoch ms
cron.parse('0 0 30 2 *')                           // null: never matches
```

## Bun.secrets (experimental)

Credentials in the OS store -- Keychain, libsecret, Windows Credential Manager -- instead of a
dotfile. For local developer tools, not production secrets. Async, on the thread pool.

```typescript
import { secrets } from 'bun'

await secrets.set({ service: 'my-cli', name: 'github-token', value: token })
const stored = await secrets.get({ service: 'my-cli', name: 'github-token' })  // string | null
await secrets.delete({ service: 'my-cli', name: 'github-token' })              // boolean
await secrets.set({ service: 'my-app', name: 'refresh-token', value: t, persist: 'local' })
```

- Use the options object: the types declare no positional `get('service', 'name')`.
- On Windows a credential roams with the user profile (`persist: 'enterprise'`, the default);
  `persist: 'local'` keeps a device-bound secret, such as a rotating refresh token, on this
  machine. Other platforms ignore it, but any value besides `'local'` / `'enterprise'` throws
  `ERR_INVALID_ARG_VALUE`. Each `set()` replaces the whole entry.
