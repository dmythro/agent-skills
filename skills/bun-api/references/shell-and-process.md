# Shell and Process Reference

> Full API: `node_modules/bun-types/docs/runtime/shell.mdx`, `runtime/child-process.mdx`.

## Bun.$ (Shell API)

Cross-platform shell with automatic escaping. Replaces `child_process.exec`, `execa`, `zx`,
`shelljs`.

```typescript
import { $ } from 'bun'

const out = await $`git log -1 --format=%H`.text()            // throws ShellError on non-zero exit
for await (const line of $`ls src`.lines()) {}                // AsyncIterable, not an array; a final '\n' yields a last ''
const pkg = await $`cat package.json`.json()
const r = await $`may-fail`.nothrow().quiet()                  // r.exitCode, r.stdout, r.stderr (Buffers)
await $`echo $MY_VAR`.env({ ...process.env, MY_VAR: 'hi' }).cwd('/tmp')   // no .timeout(), .stdin(), .pipe()
await $`cat < ${Bun.file('input.txt')}`                        // stdin by redirection: BunFile, Buffer, Response
await $`cat file.txt | grep pattern | sort > out.txt 2>&1`
await $`echo hello | grep hello`                               // pipe inside the template
```

`$.cwd(dir)`, `$.env(vars)`, `$.throws(false)`, and `$.quiet(true)` set defaults for later
calls. A `ShellError` carries `exitCode`, `stdout`, and `stderr`.

### Interpolation

**Values go in only through `${}`**, which escapes them: `` $`cat ${filename}` `` is one
argument whatever it contains, and an array becomes one argument per element.

- **Globs expand only when written in the template.** `*`, `**`, and braces typed into the
  template expand; the same characters arriving through `${}`, a variable, command
  substitution, or quotes are literal. `?`, `[...]`, and a leading `!` are always literal.
  A redirect target that expands to several words (`> *.txt`) fails with `ambiguous redirect`.
- Raw shell syntax: `${{ raw: '-l -a' }}` (parsed as shell -- never with untrusted input).
  There is no `$.raw()`. `$.escape(str)` returns an escaped string.
- A NUL byte in an `.env()` value or `.cwd()` path throws `ERR_INVALID_ARG_VALUE`.

### Variables and Parsing (v1.5+)

| Script | 1.5 | 1.4 |
|---|---|---|
| `A=1 cmd; echo $A` | `A` set only for `cmd`; `echo` prints nothing | `A` leaked to later commands |
| `A=5; export A` | exports `5` | exported an empty value |
| `NODE_ENV=production cmd` with `NODE_ENV` already exported | `cmd` sees `production` | the exported value won |
| `echo Don't` | throws `Unclosed single quote` | ran |

The 1.4 column is from the release notes. Use `export A=1` when later commands need the
variable. The same rules apply to
`package.json` scripts on Windows, which run through Bun Shell.

- Redirecting from a `Response` whose body was already read (`` cat < ${res} ``) throws
  `ERR_BODY_ALREADY_USED` (v1.5+; 1.4 read nothing); an unread body is read even if it has not
  arrived yet.
- Builtins (cross-platform): `cd`, `echo`, `pwd`, `which`, `rm`, `mv`, `cp`, `mkdir`, `cat`,
  `touch`, `ls`, `exit`, `true`, `false`, `yes`, `seq`, `dirname`, `basename`, `source`,
  `export`, `test` / `[`. `mv -n` never overwrites; `cp -n` exits 0 when the destination exists.

## Bun.spawn()

```typescript
const proc = Bun.spawn(['bun', 'build.ts'], {
  cwd: './app',
  env: { ...process.env, CI: '1' },
  stdin: 'pipe',              // 'inherit' | 'ignore' | Bun.file() | Blob | Response | ReadableStream | bytes | fd
  stdout: 'pipe',             // 'inherit' | 'ignore' | Bun.file() | fd
  stderr: 'inherit',
  timeout: 60_000,            // then sends killSignal (default SIGTERM); a grandchild holding stdout still blocks the read
  onExit(proc, exitCode, signalCode, error) {},
})
proc.stdin.write('input'); proc.stdin.end()
const text = await new Response(proc.stdout).text()
const code = await proc.exited                // exit code; 143 after SIGTERM
```

To stop it from elsewhere, call `proc.kill(signal?)` (default `SIGTERM`) from a timer or handler
that runs while the reads are pending -- a `kill()` after `await proc.exited` does nothing.

`proc.exitCode` / `proc.signalCode` after exit (a nameless signal is its number; `proc.killed` is
`true` after any exit, so test `signalCode !== null`); `ref()` /
`unref()` control whether the child keeps Bun alive.

- **Arguments are validated:** a NUL byte in `argv0` or `cwd` throws `ERR_INVALID_ARG_VALUE`,
  `timeout: NaN` `ERR_OUT_OF_RANGE`, `killSignal: 0` `ERR_UNKNOWN_SIGNAL`, and an already-aborted
  `signal` `AbortError` -- no process is created.

### Bun.spawnSync()

```typescript
const r = Bun.spawnSync(['git', 'status'], { cwd: '/repo' })
r.success ? r.stdout.toString() : r.stderr.toString()   // stdout / stderr are Buffers
```

`r.exitCode` is `null` when a signal ended the process (`r.signalCode` names it); `@types/bun`
1.5 types it `number | null`, so `r.exitCode > 0` no longer type checks without a null check.

### IPC

```typescript
const child = Bun.spawn(['bun', 'child.ts'], {
  ipc(message, subprocess) { console.log('from child:', message) },
  serialization: 'json',      // or 'advanced' (structured clone)
})
child.send({ type: 'start' })
// child.ts: process.on('message', m => process.send({ type: 'done' }))
```

### Linux cgroups

`Bun.spawn({ cmd, cgroup: '/sys/fs/cgroup/build-jobs' })` (a path or an open fd) places the child
in an existing cgroup **before** it starts, so `memory.max` and `pids.max` apply from its first
instruction and its forks stay inside. Bun only joins the cgroup: create, configure, and remove
it yourself. A missing directory fails the spawn; a frozen cgroup gives `EBUSY`.
`node:child_process` forwards the option; other platforms ignore it.

## Bun.Terminal (PTY)

Drives interactive programs with a real TTY on Linux, macOS, and Windows (ConPTY); replaces
`node-pty`.

```typescript
const proc = Bun.spawn(['bash'], {
  terminal: { cols: 80, rows: 24, data(term, data) { process.stdout.write(data) } },
})
proc.terminal.write('echo hi\n')     // returns the full input length; the rest is buffered
proc.terminal.resize(120, 40)
```

`new Bun.Terminal(options)` standalone has `write()`, `resize()`, `setRawMode()`, `ref()` /
`unref()`, and `close()`.

## process.execve()

`process.execve(path, argv, env)` replaces the process image in place (POSIX): same PID, and on
success nothing after it runs.
