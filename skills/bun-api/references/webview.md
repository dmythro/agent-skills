# Bun.WebView

Headless browser built into the runtime: navigate, run JavaScript, click, type, scroll, and
screenshot without Playwright or Puppeteer. Backends: the system WebKit on macOS (nothing to
install), or an installed Chrome, Chromium, or Edge on macOS, Linux, and Windows. Clicks and
scrolls are real user input, not synthetic DOM events.

> Full API -- input, console capture, CDP events, persistent storage, lifecycle:
> `node_modules/bun-types/docs/runtime/webview.mdx`. Playwright itself also runs on Bun.

```typescript
await using view = new Bun.WebView({ width: 800, height: 600 })   // disposed at scope exit; else view.close()

await view.navigate('https://bun.sh')
await view.click("a[href='/docs']")                                // or click(x, y)
await view.scrollTo('#install')
const links = await view.evaluate(`[...document.querySelectorAll('a')].map(a => a.href)`)
await Bun.write('page.jpg', await view.screenshot({ format: 'jpeg', quality: 90 }))   // a Blob
```

| Member | Use |
|---|---|
| `navigate(url)`, `reload()`, `goBack()`, `goForward()` | Navigation (there is no `back()` / `forward()`) |
| `evaluate(expr)` | Run JavaScript in the page; resolves to the result |
| `screenshot({ format, quality, encoding })` | `png` / `jpeg` / `webp` |
| `click(selector)`, `type(text)`, `press(key, { modifiers })` | Input into the focused element |
| `scroll(dx, dy)`, `scrollTo(selector)`, `resize(w, h)` | Viewport |
| `url`, `title`, `loading` | State |
| `onNavigated = url => {}`, `onNavigationFailed = err => {}` | Events (it is also an `EventTarget`) |
| `cdp(method, params?)` | Raw Chrome DevTools Protocol, `backend: 'chrome'` only, after the first `navigate()` |

```typescript
await view.cdp('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 3, mobile: true })
```
