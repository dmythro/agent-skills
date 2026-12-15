# Test API Reference

> Writing tests: `bun:test` functions, hooks, matchers, mocks, and fake timers. Running them
> (flags, filters, parallelism, coverage): `testing.md`. Concepts:
> `node_modules/bun-types/docs/test/` (`writing-tests.mdx`, `mocks.mdx`, `lifecycle.mdx`).
> 1.4 changes: `migration-1.4.md`.

## Test API

### Defining Tests

```typescript
import { describe, test, it, expect, beforeAll, afterAll, beforeEach, afterEach } from 'bun:test'

// Basic test
test('description', () => {
  expect(1 + 1).toBe(2)
})

// Alias
it('also works', () => {
  expect(true).toBeTruthy()
})

// Grouped tests
describe('group', () => {
  test('nested', () => {})
})

// Async test
test('async', async () => {
  const result = await fetchData()
  expect(result).toBeDefined()
})

// Timeout per test
test('slow test', () => {}, { timeout: 30000 })

// Skip/only/todo
test.skip('skipped', () => {})
test.only('only this runs', () => {})
test.todo('not implemented yet')

// Conditional
test.if(process.platform === 'darwin')('mac only', () => {})
test.skipIf(process.env.CI)('skip in CI', () => {})

// Parameterized
test.each([
  [1, 2, 3],
  [2, 3, 5],
])('add(%i, %i) = %i', (a, b, expected) => {
  expect(a + b).toBe(expected)
})
```

### Lifecycle Hooks

```typescript
beforeAll(() => {
  // Runs once before all tests in this describe block
})

afterAll(() => {
  // Runs once after all tests
})

beforeEach(() => {
  // Runs before each test
})

afterEach(() => {
  // Runs after each test
})
```

All hooks support async functions. `beforeAll`/`afterAll` run once per describe block.

### Matchers (expect)

```typescript
// Equality
expect(x).toBe(y)                    // Object.is: NaN is NaN, 0 is not -0
expect(x).toEqual(y)                 // Deep equality
expect(x).toStrictEqual(y)           // Deep + type equality

// Truthiness
expect(x).toBeTruthy()
expect(x).toBeFalsy()
expect(x).toBeNull()
expect(x).toBeUndefined()
expect(x).toBeDefined()
expect(x).toBeNaN()

// Numbers
expect(x).toBeGreaterThan(y)
expect(x).toBeGreaterThanOrEqual(y)
expect(x).toBeLessThan(y)
expect(x).toBeLessThanOrEqual(y)
expect(x).toBeCloseTo(y, numDigits)

// Strings
expect(str).toMatch(/regex/)
expect(str).toMatch('substring')
expect(str).toContain('substring')
expect(str).toStartWith('prefix')
expect(str).toEndWith('suffix')
expect(str).toHaveLength(n)

// Arrays/Iterables
expect(arr).toContain(item)
expect(arr).toContainEqual(item)     // Deep equality
expect(arr).toHaveLength(n)
expect(arr).toInclude(item)
expect(arr).toIncludeAllMembers([a, b])
expect(arr).toSatisfy(fn)

// Objects
expect(obj).toHaveProperty('key')
expect(obj).toHaveProperty('key', value)
expect(obj).toMatchObject(subset)

// Exceptions
expect(() => fn()).toThrow()
expect(() => fn()).toThrow('message')
expect(() => fn()).toThrow(/regex/)
expect(() => fn()).toThrow(ErrorType)
expect(asyncFn()).rejects.toThrow()

// Snapshots
expect(value).toMatchSnapshot()
expect(value).toMatchInlineSnapshot(`expected`)

// Negation
expect(x).not.toBe(y)

// Asymmetric matchers
expect.anything()
expect.any(Constructor)
expect.stringContaining(str)
expect.stringMatching(regex)
expect.arrayContaining(arr)
expect.objectContaining(obj)
```

### Retries and Repeats (v1.3.3+)

```typescript
test('flaky network call', async () => {
  await fetch('https://example.com/health')
}, { retry: 5 })

test('stress', () => {
  if (Math.random() < 0.1) throw new Error('uh oh')
}, { repeats: 20 })
```

`{ retry: n }` re-runs a failing test up to `n` times. `{ repeats: n }` runs it `n` **more**
times after the initial run -- `repeats: 20` is 21 executions -- and fails if any run fails.
`bun test --retry <N>` sets a suite-wide default.

Lifecycle hooks (`beforeAll`, `beforeEach`, `afterAll`, `afterEach`) accept a numeric timeout
or `{ timeout }` as their second argument (v1.3.2+) instead of throwing.

## Mocking

**Changed in 1.4 -- `resetAllMocks()` drops implementations.** `jest.resetAllMocks()` and
`vi.resetAllMocks()` now reset each mock's implementation as well as its call history, matching
Jest. After a reset, `jest.fn(() => 42)` returns `undefined`, and a `spyOn()` spy returns
`undefined` until `mockRestore()`. On 1.3.x they behaved like `clearAllMocks()`.

```typescript
afterEach(() => {
  jest.clearAllMocks()    // history only -- what the 1.3 resetAllMocks() did
})
```

**Changed in 1.4 -- `toContain()` uses `===`**, not `Object.is`, matching Jest. So
`expect([-0]).toContain(0)` passes and `expect([NaN]).toContain(NaN)` fails. `toBe()` still uses
`Object.is`, and `toContainEqual()` still uses deep equality. For NaN membership:

```typescript
expect([...values].some(Number.isNaN)).toBe(true)
```

`spyOn()` and `mock()` implement `Symbol.dispose` (v1.3.9+), so `using spy = spyOn(obj, 'm')`
restores the original at scope exit -- no `mockRestore()` or `afterEach` needed. The `vi`
global is defined without importing (v1.3.1+).

```typescript
import { mock, spyOn, jest } from 'bun:test'
import { foo } from './module'   // imported before mocking -- the async-factory case below

// Mock function
const fn = mock(() => 42)
fn()
expect(fn).toHaveBeenCalled()
expect(fn).toHaveBeenCalledOnce()     // typed in bun-types as of v1.4.4; worked at runtime before
expect(fn).toHaveBeenCalledTimes(1)
expect(fn).toHaveBeenCalledWith(/* args */)
expect(fn).toHaveReturnedWith(42)

// Spy on existing method
const spy = spyOn(object, 'method')
spy.mockReturnValue(42)
spy.mockResolvedValue(42)
spy.mockImplementation(() => 42)

// Module mocking
mock.module('module-name', () => ({
  default: 42,
  namedExport: 'mocked',
}))

// Async factory for ./module, already imported above: returns a promise that resolves once
// `foo` is replaced (v1.4.3+; it spun at 100% CPU before). await it in a test or hook.
await mock.module('./module', async () => ({ foo: (await import('./fixture.json')).default.foo }))

// Timer mocking (jest-compatible API)
jest.useFakeTimers()
jest.advanceTimersByTime(1000)
jest.runAllTimers()
jest.useRealTimers()

// Reset
mock.restore()        // Restore all mocks
fn.mockClear()        // Clear call history
fn.mockReset()        // Clear history + implementation
fn.mockRestore()      // Restore original
```

## Fake Timers (vi API)

Bun also supports a Vitest-compatible `vi` API for fake timers, offering finer control over time-dependent code.

```typescript
import { vi, test, expect } from 'bun:test'

test('fake timers with vi API', () => {
  vi.useFakeTimers()

  let called = false
  setTimeout(() => { called = true }, 1000)

  // Advance time
  vi.advanceTimersByTime(1000)
  expect(called).toBe(true)

  vi.useRealTimers()
})

test('set system time', () => {
  vi.useFakeTimers()

  // Set a specific date/time
  vi.setSystemTime(new Date('2025-01-01T00:00:00Z'))
  expect(new Date().toISOString()).toBe('2025-01-01T00:00:00.000Z')

  vi.useRealTimers()
})
```

### vi Fake Timer Methods

| Method | Description |
|---|---|
| `vi.useFakeTimers()` | Replace global timers with fakes |
| `vi.useRealTimers()` | Restore original timers |
| `vi.advanceTimersByTime(ms)` | Advance all timers by ms |
| `vi.runAllTimers()` | Run all pending timers |
| `vi.runOnlyPendingTimers()` | Run only currently pending timers |
| `vi.setSystemTime(date)` | Set fake system time |
| `vi.getTimerCount()` | Number of pending timers |
| `vi.clearAllTimers()` | Clear all pending timers |

Both `jest.*` and `vi.*` timer APIs are available. Use whichever matches your project's conventions.

## onTestFinished Hook

Run cleanup code after each individual test completes, regardless of pass/fail. Useful for teardown that depends on per-test setup done inside the test body.

```typescript
import { test, onTestFinished } from 'bun:test'

test('cleanup after test', () => {
  const resource = acquireResource()

  // Runs after this test completes (after all afterEach hooks)
  onTestFinished(() => {
    resource.release()
  })
})
```

`onTestFinished` is scoped to the test it's called in. Multiple callbacks can be registered and they run in reverse order (LIFO). Not supported in concurrent tests -- use `test.serial` instead.

