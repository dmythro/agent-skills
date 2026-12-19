# Bun.Image

Decode, transform, and re-encode images with no native dependency. Replaces `sharp` and `jimp`.

> Full API and the authoritative format matrix: `node_modules/bun-types/docs/runtime/image.mdx`.

## Pipeline

```typescript
const thumb = await Bun.file('upload.jpg').image()      // or new Bun.Image(bytes | path), blob.image()
  .resize(400, 400, { fit: 'inside', withoutEnlargement: true })   // fit: 'fill' | 'inside' only
  .webp({ quality: 82 })
  .bytes()
await Bun.write('thumb.webp', thumb)

const blur = await Bun.file('hero.jpg').image().placeholder()   // thumbhash data URL, a few hundred bytes
const { width, height, format } = await new Bun.Image(bytes).metadata()
```

| Step | Methods |
|---|---|
| Transform (chainable, lazy) | `resize(w, h?, { fit, filter, withoutEnlargement })`, `rotate(90 \| 180 \| 270)`, `flip()` (vertical), `flop()` (horizontal), `modulate({ brightness, saturation })` |
| Encoder (chainable) | `jpeg({ quality, maxBytes })`, `png()`, `webp({ quality })`, `avif({ quality })`, `heic()` |
| Output (async, runs the pipeline) | `bytes()` (Uint8Array), `buffer()` (Buffer), `blob()`, `toBase64()`, `dataurl()`, `write(path)` |

- `img.width` / `img.height` are `-1` until something decodes the header -- read them after
  `await img.metadata()`. `metadata()` reads only the header, so it can resolve for a file whose
  output call later rejects.
- **`jpeg({ maxBytes })` (v1.5+)** lowers quality to fit the size, best effort: when even the
  lowest quality is larger it returns that output without an error, so check `bytes.length`.
- 1.5 can encode the same input to different PNG and WebP bytes than 1.4 (Rust codecs, 2-7x
  faster): update byte snapshots. Output is deterministic within one version and identical
  across platforms for JPEG, PNG, and WebP.

## Formats

An unsupported format rejects with `ERR_IMAGE_FORMAT_UNSUPPORTED`.

| | Linux | macOS | Windows |
|---|---|---|---|
| JPEG, PNG, WebP | built-in | built-in | built-in |
| GIF, BMP (decode only) | built-in | ImageIO | WIC |
| HEIC / AVIF | not supported | ImageIO | WIC + Store codec |
| TIFF (decode only) | not supported | ImageIO | WIC |
| Clipboard | `null` | NSPasteboard | Win32 |

- Windows needs **HEIF Image Extensions** (HEIC) or **AV1 Video Extension** (AVIF) from the
  Microsoft Store. macOS decodes AVIF on macOS 13+, but AVIF **encode** needs an Apple Silicon
  M3 or later.
- GIF, BMP, and TIFF have no encoder: re-encode as JPEG, PNG, or WebP.
- CMYK and YCCK JPEGs (print exports) decode to RGB on every platform. A damaged JPEG that the
  decoder can finish with a warning (stray bytes, no end marker, truncated scan) decodes:
  missing blocks come out grey, and a progressive file cut after its first scan gives the whole
  picture at lower detail.

## Clipboard

```typescript
const img = Bun.Image.fromClipboard()     // null without an image; always null on Linux
Bun.Image.hasClipboardImage()
Bun.Image.clipboardChangeCount()          // poll it; call hasClipboardImage() when it changes
```

macOS has no clipboard-change notification, so polling the count is the pattern. On Linux, read
the bytes with `wl-paste` / `xclip` and pass them to the constructor.
