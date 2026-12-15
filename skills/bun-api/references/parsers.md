# Parsers

**JSONC, JSON5, JSONL, XML, TOML, YAML and Markdown are built in** -- named imports from `"bun"`
or properties of `Bun`. No parser package needed.

> Full API: `node_modules/bun-types/docs/runtime/json5.mdx`, `runtime/jsonl.mdx`,
> `runtime/xml.mdx`, `runtime/toml.mdx`, `runtime/yaml.mdx`, `runtime/markdown.mdx`,
> `runtime/file-types.mdx`.

## JSONC

Parse JSON with comments and trailing commas. Available as a named import from `"bun"`.

```typescript
import { JSONC } from "bun"

// Parse JSONC string
const config = JSONC.parse(`{
  // Database settings
  "host": "localhost",
  "port": 5432,  // default Postgres port
}`)
// { host: "localhost", port: 5432 }
```

Bun automatically uses the JSONC loader for `tsconfig.json`, `jsconfig.json`, `package.json`, and `bun.lock` files. You can also import `.jsonc` files directly:

```typescript
import config from "./config.jsonc"
```

## JSON5 (v1.3+)

Parse JSON5 format (superset of JSON with comments, trailing commas, unquoted keys, etc.) -- replaces the `json5` npm package. Available as a named import from `"bun"`.

```typescript
import { JSON5 } from "bun"

const config = JSON5.parse(`{
  // Comments allowed
  unquoted: 'keys work',
  trailing: 'commas',
}`)
```

## JSONL (v1.3+)

Parse and produce JSON Lines (newline-delimited JSON) format. Available as a named import from `"bun"`.

```typescript
import { JSONL } from "bun"

// Parse JSONL string
const records = JSONL.parse('{"a":1}\n{"a":2}\n{"a":3}')
// [{ a: 1 }, { a: 2 }, { a: 3 }]

// Streams: parse what has arrived so far
JSONL.parseChunk(partial)   // { values, read, done, error }
```

**Avoid 1.4.3 for streaming JSONL.** In 1.4.3 only, `JSONL.parseChunk()` could report a `read`
offset before a value it had already returned, and `parse()` / `parseChunk()` could return a value
twice, when blank lines preceded it and a stray `,`, `]`, or `}` followed -- a reader that resumes
from `read` re-emits records. Fixed in 1.4.4 (release notes).

## Bun.XML (v1.4+)

SIMD XML parser and serializer -- replaces `fast-xml-parser` and `xml2js`. `.xml` files can be
imported directly in both the runtime and the bundler.

```typescript
import { XML } from "bun"

// Compact shape (default): @attr / #text convention
XML.parse('<order id="A1"><item>Tea</item><item>Mug</item><paid/></order>')
// { order: { "@id": "A1", item: ["Tea", "Mug"], paid: "" } }

// Document tree -- preserves order, comments, processing instructions
XML.parse("<p>Hi <b>you</b></p>", { compact: false })
// { name: "p", attributes: {}, children: ["Hi ", { name: "b", ... }] }

XML.stringify({ order: { "@id": "A1", item: "Tea" } })
XML.parse(await Bun.file("feed.xml").bytes())   // bytes honor BOM / encoding declaration
```

Every value is a **string** -- nothing is coerced to number, boolean, or `null`:
`XML.parse("<n>5</n>")` gives `{ n: "5" }` (verified on 1.4.5). In the compact shape a repeated
child name becomes an array and a single one does not, so read defensively:

```typescript
const entries = [feed.entry ?? []].flat()      // an array either way
for (const e of entries) {
  const title = typeof e.title === "string" ? e.title : (e.title?.["#text"] ?? "")
}
```

`parse()` throws `SyntaxError` on malformed input (no lenient mode) and `RangeError` on
pathological nesting.

**Changed in 1.4:** importing a `.xml` file now returns the parsed document. Before, it
returned the file's path. Pass `--loader .xml:file` to get the path back.

> **Reference**: `node_modules/bun-types/docs/runtime/xml.mdx`

## TOML

Rewritten for TOML v1.1.0 conformance in v1.4, which also added `stringify()`.

```typescript
import { TOML } from "bun"

const cfg = TOML.parse('name = "app"')
TOML.stringify({ name: "app" })
```

## YAML

**`Bun.YAML` follows YAML 1.2 (Changed in 1.4)**: `yes`/`no`/`on`/`off`/`y`/`Y` parse as strings,
not booleans. An `on:` key in a GitHub Actions workflow is the string `"on"`. `YAML.parse()` throws
`SyntaxError` on a NUL byte -- pad buffers with newlines instead of zeros.

## markdown

Built-in CommonMark-compliant Markdown parser with GFM -- replaces `marked`, `markdown-it`, or `remark`. `markdown` is a namespace (`markdown.html`, `markdown.ansi`, `markdown.render`, `markdown.react`), available as `Bun.markdown` or a named import from `"bun"`.

```typescript
import { markdown } from "bun"

// Render to HTML
const html = markdown.html("# Hello\n\nThis is **bold** text.")
// '<h1>Hello</h1>\n<p>This is <strong>bold</strong> text.</p>\n'

// Render to ANSI-colored terminal output (v1.3.12+)
process.stdout.write(markdown.ansi("# Hello\n\n**bold** and *italic*\n"))

markdown.react(readme)      // React elements (v1.3.12+)
markdown.render(src, { heading: (c, { level }) => `<h${level}>${c}</h${level}>` })   // custom renderers
```

### markdown.ansi() Options (v1.3.12+)

```typescript
markdown.ansi("# Hi", { colors: false })                       // plain text, no ANSI
markdown.ansi("[docs](https://bun.sh)", { hyperlinks: true })  // OSC 8 terminal links
markdown.ansi(longText, { columns: 60 })                       // wrap to width
markdown.ansi("![alt](./logo.png)", { kittyGraphics: true })   // inline images (kitty)
```

| Option | Description |
|---|---|
| `colors` | Emit ANSI color codes (default: true) |
| `hyperlinks` | Emit OSC 8 terminal hyperlinks |
| `columns` | Wrap output to a column width |
| `kittyGraphics` | Render images inline via the kitty graphics protocol |

## TOML and JSONC: Stricter in 1.4

- **`Bun.TOML.parse()` and `bunfig.toml` throw `SyntaxError`** on unquoted string values,
  missing newlines between pairs, and integers past `Number.MAX_SAFE_INTEGER`. An unquoted
  `bunfig.toml` value now fails at startup -- quote it.
- **`Bun.JSONC.parse()` throws `SyntaxError`** on invalid input and on `""` (returned `{}` before).
