# Cron and Secrets

## Bun.cron

Cron scheduler and expression parser. The named `cron` import is the same value as `Bun.cron`.
Schedules use 5 fields (`minute hour day month weekday`) -- seconds are not supported. Named
months/weekdays (`MON-FRI`, `JAN`) and nicknames (`@daily`, `@hourly`) work.

`Bun.cron` has two distinct scheduling forms plus a parser. Pick by whether the job must
survive process exit:

| | In-process `cron(schedule, handler)` | OS-level `cron(path, schedule, title)` |
|---|---|---|
| Survives exit/reboot | No | Yes |
| Shared state between runs | Yes | No -- fresh process each time |
| Requires | Nothing | crontab / launchd / Task Scheduler |
| Returns | `CronJob` (sync) | `Promise<void>` |

### In-Process Scheduling (v1.3.12+)

```typescript
import { cron } from "bun"

// Run a callback on a schedule (in-process -- no external cron daemon)
const job = cron("0 9 * * 1-5", async () => {
  await sendDailyReport()          // weekdays at 09:00 LOCAL time (see below)
})

job.cron          // "0 9 * * 1-5"
job.stop()        // stop the job
job.unref()       // don't keep the process alive
job.ref()         // keep the process alive (default)

// Auto-stop at scope exit with explicit resource management
{
  using daily = cron("0 0 * * *", rotateLogs)
}  // job disposed here
```

Runs never overlap: Bun computes the next fire time only after the handler (and any promise
it returns) settles, so a handler that overruns its interval delays the next fire rather than
stacking. A synchronous `throw` surfaces as `process.on("uncaughtException")`; a rejected
promise as `process.on("unhandledRejection")`. With a listener installed the job keeps
running. Under `bun --hot`, jobs are stopped before the module graph re-evaluates and
re-registered from source, so edits do not leak timers. `jest.useFakeTimers()` drives them.

### OS-Level Jobs (v1.3.11+)

Registers a real crontab/launchd/Task Scheduler entry that runs a script on a schedule. The
script exports a `scheduled()` handler, matching Cloudflare Workers Cron Triggers.

```typescript
await Bun.cron("./worker.ts", "30 2 * * MON", "weekly-report")
await Bun.cron.remove("weekly-report")     // takes the TITLE string, not a job handle

// worker.ts
export default {
  async scheduled(controller: Bun.CronController) {
    controller.cron           // "30 2 * * 1"
    controller.scheduledTime  // epoch ms at invocation
    await doWork()
  },
}
```

Re-registering the same `title` replaces the existing job in place. Removing a job that does
not exist resolves without error.

### Parsing

```typescript
cron.parse("0 9 * * 1-5")                        // -> Date (next match) | null
cron.parse("0 * * * *", cursor)                  // search from a Date | epoch ms
cron.parse("0 9 * * *", Date.now(), { tz: "UTC" })
cron.parse("0 0 30 2 *")                         // null -- no match within 8 years
```

`parse()` returns a **`Date`**, not a string. It returns `null` when the expression can never
match (February 30th, for example).

### Time Zone -- Changed in 1.4

**On v1.4+**, `cron.parse()` and the in-process `cron(schedule, handler)` read schedules in
the process's **local** time zone, matching the OS-level form. **On v1.3.x they used UTC.**
Both accept `{ tz }` as a final argument:

```typescript
cron("0 9 * * *", handler, { tz: "UTC" })              // pre-1.4 behavior on 1.4+
cron.parse("0 9 * * *", Date.now(), { tz: "America/New_York" })
```

Code written against 1.3 that assumed UTC will fire at a different wall-clock time after
upgrading unless `{ tz: "UTC" }` is added.

When both day-of-month and day-of-week are set (neither is `*`), the expression matches when
**either** is true, per POSIX cron.

> **Reference**: `node_modules/bun-types/docs/runtime/cron.mdx` -- DST handling, per-platform
> registration details, and log locations.

## Bun.secrets (v1.4+)

Store credentials in the OS credential manager instead of a plaintext dotfile: Keychain on
macOS, libsecret on Linux, Credential Manager on Windows. Experimental -- the API may change.

```typescript
import { secrets } from "bun"

await secrets.set({ service: "my-cli", name: "github-token", value: token })
const stored = await secrets.get({ service: "my-cli", name: "github-token" })  // string | null
const removed = await secrets.delete({ service: "my-cli", name: "github-token" })  // boolean
```

Use the options-object form. Bun's prose docs also show a positional
`secrets.get("service", "name")`, but the 1.4.0 type definitions declare only
`get(options)`, so the positional call fails typecheck.

All operations are async and run on Bun's threadpool. Intended for local development tools,
not production deployment secrets.

On Windows a credential roams with a roaming user profile by default (`CRED_PERSIST_ENTERPRISE`).
For a secret that belongs to one device, such as a refresh token that rotates on use, pass
`persist: "local"` (v1.4.3+). macOS and Linux ignore it, but any value other than `"local"` or
`"enterprise"` throws `ERR_INVALID_ARG_VALUE` on every platform. Each `set()` replaces the whole
entry, so the latest call's `persist` applies.

```typescript
await secrets.set({ service: "my-app", name: "refresh-token", value: token, persist: "local" })
```

> **Reference**: `node_modules/bun-types/docs/runtime/secrets.mdx`

