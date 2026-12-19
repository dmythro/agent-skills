# Test API Reference

> Writing tests: imports, hooks, matchers, mocks, fake timers. Running them (flags, DOM,
> parallelism, coverage, `[test]` config): `testing.md`. Concepts:
> `node_modules/bun-types/docs/test/` (`writing-tests.mdx`, `mocks.mdx`, `lifecycle.mdx`).

## Imports

`"bun:test"`, `"vitest"` (v1.5+) and `"@jest/globals"` are built-in modules: nothing to
install. Each behaves like the runner it is named after where they differ. On 1.4.x, `"vitest"`
was an alias of `bun:test`.

| | `bun:test` | `vitest` (v1.5+) |
|---|---|---|
| Test callback's first parameter | `done` callback | test context (`ctx.expect`, `ctx.skip`, `ctx.signal`, `ctx.task.name`); the test ends when the function returns -- return a promise for late work |
| Mocks before each test | kept | cleared |
| Function returned from `beforeEach` / `beforeAll` | ignored | runs as teardown -- `beforeEach(() => fn.mockClear())` returns the mock and calls it: use a block body |
| `afterEach` / `afterAll` order | as written | reversed; hook timeout 10 s |
| `test.each` titles | Jest format | Vitest format (changes snapshot keys and `-t` filters) |
| `vi.useFakeTimers()` | -- | also fakes `setImmediate` |
| `jest` global | yes | no: Testing Library's `waitFor` does not advance fake timers -- pass `shouldAdvanceTime: true` |

Types: uninstall `vitest`, then `"types": ["bun-types/vitest"]`, or `bun-types/vitest-globals`
for `vitest/globals`. Not supported: browser mode, `bench`, in-source tests, Chai chains
(`expect(x).to.equal(y)`), `vitest/config`, `vitest/node`, `provide` / `inject`.

## Defining Tests

```typescript
import { describe, test, expect, beforeAll, afterAll, beforeEach, afterEach } from 'bun:test'

describe('group', () => {
  beforeEach(() => { /* per test */ })
  test('sync', () => { expect(1 + 1).toBe(2) })
  test('async', async () => { expect(await load()).toBeDefined() })
  test('slow', () => {}, { timeout: 30_000 })
  test('flaky', async () => { await ping() }, { retry: 3 })   // re-run on failure
  test('stress', () => {}, { repeats: 20 })                   // 21 runs; any failure fails
})

test.skip('skipped', () => {})
test.only('only this runs', () => {})
test.todo('later')
test.if(process.platform === 'darwin')('mac only', () => {})
test.skipIf(!!process.env.CI)('local only', () => {})
test.each([[1, 2, 3], [2, 3, 5]])('add(%i, %i) = %i', (a, b, sum) => { expect(a + b).toBe(sum) })
test.failing('known bug', () => { expect(bug()).toBe(1) })   // passes when the test body throws
```

Hooks take a timeout (number or `{ timeout }`) as their second argument. `onTestFinished(fn)`
inside a test runs after its `afterEach` hooks, pass or fail, last registered first; not in
concurrent tests (use `test.serial`). Vitest fixtures work too: `test.extend`, `test.for`,
`aroundEach` / `aroundAll` (v1.5+).

## Async Assertions Need `await` (v1.5+)

`.resolves`, `.rejects`, and `toThrow()` on an async function return a promise. Without
`await`, the next line runs before the promise settles. 1.4.x blocked until it settled, so
unawaited assertions passed there.

```typescript
await expect(save(user)).resolves.toBe(true)
await expect(fetchUser(-1)).rejects.toThrow('not found')
await expect(async () => { await boom() }).toThrow('x')
expect(isSaved(user)).toBe(true)   // runs after save settled
```

## Matchers

```typescript
expect(x).toBe(y)                  // Object.is: NaN is NaN, 0 is not -0
expect(x).toEqual(y)               // deep; two different functions or mocks are never equal (v1.5+)
expect(x).toStrictEqual(y)         // deep + types, undefined properties, sparseness
expect(arr).toContain(item)        // ===, so [NaN] does not contain NaN; [-0] contains 0
expect(arr).toContainEqual(item)   // deep
expect(obj).toMatchObject(subset)
expect(obj).toHaveProperty('a.b', value)
expect(n).toBeCloseTo(y, digits)   // Infinity and -Infinity are not close (v1.5+)
expect(fn).toHaveBeenCalledExactlyOnceWith(a, b)
expect(a).toHaveBeenCalledBefore(b)
expect(p).toHaveResolved()         // also toHaveResolvedWith, toHaveResolvedTimes
expect(v).toMatchSnapshot()        // .snap files in Jest/Vitest format
expect(v).toMatchInlineSnapshot()
await expect(html).toMatchFileSnapshot('./out.html')
expect.soft(x).toBe(1)             // record the failure, keep running the test
await expect.poll(() => job.status).toBe('done')
await vi.waitFor(() => expect(spy).toHaveBeenCalled())
// Also: expect.addEqualityTesters(testers), expect.addSnapshotSerializer(serializer)
// Asymmetric: expect.anything(), expect.any(Ctor), expect.stringContaining(s),
// expect.stringMatching(re) -- a string argument is a RegExp source (v1.5+), so "a.c" matches "abc"
```

DOM nodes are compared with `isEqualNode()` and print as markup in diffs and snapshots.

## Mocks

```typescript
import { mock, spyOn, vi, jest } from 'bun:test'

const fn = mock(() => 42)              // same as jest.fn(); vi.fn() follows Vitest (below)
fn.mockReturnValue(1); fn.mockResolvedValue(1); fn.mockImplementation(() => 2)
using spy = spyOn(console, 'error')    // restored at scope exit (Symbol.dispose)
fn.mockClear()                         // history
fn.mockReset()                         // history + implementation: mock()/jest.fn() return undefined,
                                       // vi.fn() returns to its original implementation (v1.5+)
fn.mockRestore()                       // spy: original method back
jest.clearAllMocks(); jest.resetAllMocks()   // resetAll drops implementations, like Jest
mock.restore()                         // restores spies; does not remove module mocks
vi.stubEnv('API_URL', 'x'); vi.stubGlobal('fetch', fn)   // v1.5+
```

### Module Mocks

| Call | Hoisted above imports | Who sees the mock |
|---|---|---|
| top-level `vi.mock()`, `jest.mock()`, `vi.hoisted()` (v1.5+) | yes | `vi.mock`: your code only -- a package in `node_modules` importing it gets the real one, except a built-in (`node:fs`), mocked for every importer; `jest.mock`: every importer |
| `mock.module()`, `vi.doMock()`, `jest.doMock()`, calls inside a block or function | no | `mock.module`: every importer, also modules already loaded |

```typescript
import { send } from './mailer'                 // runs after the hoisted vi.mock
const sent = vi.hoisted(() => vi.fn())          // factories cannot read other top-level variables
vi.mock('./mailer', async (importOriginal) => ({
  ...(await importOriginal()),                  // keep the real exports (jest: jest.requireActual(path))
  send: sent,
}))
```

- An export the factory leaves out throws `No "x" export is defined on the mock` under
  `vi.mock` / `vi.doMock`, and is `undefined` under `jest.mock`, `jest.doMock` and `mock.module`
  -- except in a loaded module they update in place, which keeps the original (1.5.0). A factory
  may read a top-level `const` that holds a primitive literal; anything else goes through
  `vi.hoisted()`.
- `vi.mock(path)` with no factory automocks (v1.5+; threw before): `__mocks__/<file>` next to the
  module, `__mocks__/<package>` in the directory `bun test` runs from, else the real module with
  functions returning `undefined`. `{ spy: true }` keeps implementations and records calls.
- `mock.module()` always needs a factory. An async factory returns a promise: `await` it.
- Mocks end with their test file, and modules that imported them are re-evaluated for the next
  file, so one-time setup in them runs again.

## Fake Timers

```typescript
vi.useFakeTimers()                              // or jest.useFakeTimers(); { toFake, shouldAdvanceTime }
setTimeout(cb, 1000)
await vi.advanceTimersByTimeAsync(1000)         // runs promise callbacks between timers
vi.advanceTimersByTime(1000)                    // sync: no promise callbacks between timers (v1.5+)
vi.setSystemTime(new Date('2025-01-01T00:00:00Z'))
vi.runOnlyPendingTimers(); vi.getTimerCount(); vi.clearAllTimers()
vi.useRealTimers()
```

- `advanceTimersByTime`, `advanceTimersToNextTimer`, `runAllTimers` and `runOnlyPendingTimers`
  have `*Async` twins (v1.5+); `clearAllTimers`, `runAllTicks` and `advanceTimersToNextFrame` do
  not. `requestAnimationFrame` is faked too.
- `advanceTimersByTime(0)` does not move the clock; a second `useFakeTimers()` drops pending
  timers; `runAllTimers()` throws after 100,000 timers under `jest` (10,000 under `vi`) when a
  `setInterval` keeps adding them.
- Fake timers do not affect `node:timers` or a timer function saved before `useFakeTimers()`.
