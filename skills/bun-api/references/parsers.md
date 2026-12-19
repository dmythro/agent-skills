# Parsers

**JSONC, JSON5, JSONL, XML, TOML, YAML, and Markdown are built in** -- named imports from
`'bun'` or properties of `Bun`. No parser package needed.

> Full API: `node_modules/bun-types/docs/runtime/json5.mdx`, `runtime/jsonl.mdx`,
> `runtime/xml.mdx`, `runtime/toml.mdx`, `runtime/yaml.mdx`, `runtime/markdown.mdx`,
> `runtime/file-types.mdx`.

## Imports

`import config from './config.jsonc'` (also `.json5`, `.toml`, `.yaml`, `.xml`) returns the
parsed value, and a `.md` import the rendered HTML string. `tsconfig.json`, `jsconfig.json`,
`package.json`, and `bun.lock` use the JSONC loader. A `.xml` import is the parsed document --
`--loader .xml:file` gives the path instead.

## JSON Variants

```typescript
import { JSONC, JSON5, JSONL } from 'bun'

JSONC.parse('{ "port": 5432, // comment\n }')       // comments and trailing commas; replaces jsonc-parser
JSON5.parse("{ unquoted: 'keys', hex: 0xFF, }")     // replaces json5
JSONL.parse('{"a":1}\n{"a":2}')                     // [{ a: 1 }, { a: 2 }]
JSONL.parseChunk(partial)                           // { values, read, done, error }: resume from `read`
```

`JSONC.parse()` throws `SyntaxError` on invalid input and on `''`. `JSON5.parse()` reads hex
numbers past 64 bits (v1.5+).

## Bun.XML

SIMD parser and serializer; replaces `fast-xml-parser` and `xml2js`.

```typescript
import { XML } from 'bun'

XML.parse('<order id="A1"><item>Tea</item><item>Mug</item><paid/></order>')
// { order: { '@id': 'A1', item: ['Tea', 'Mug'], paid: '' } }
XML.parse('<p>Hi <b>you</b></p>', { compact: false })   // document tree: order, comments, PIs kept
XML.parse(await Bun.file('feed.xml').bytes())          // bytes honor the BOM / encoding declaration
XML.stringify({ order: { '@id': 'A1', item: ['Tea', 'Mug'] } }, null, 2)
```

- **Every value is a string**: `XML.parse('<n>5</n>')` is `{ n: '5' }`; nothing becomes a number,
  boolean, or `null`.
- **A repeated child becomes an array, a single one does not** -- normalize:
  `const entries = [feed.entry ?? []].flat()`. Text beside attributes is under `'#text'`.
- `parse()` throws `SyntaxError` on malformed input (no lenient mode) and `RangeError` on
  pathological nesting. `stringify()` throws when `space` is a string that is not XML whitespace
  (v1.5+).

## TOML

```typescript
import { TOML } from 'bun'
TOML.parse('name = "app"'); TOML.stringify({ name: 'app' })
```

TOML 1.1, strict: `SyntaxError` on unquoted string values, a missing newline between pairs, or
an integer past `Number.MAX_SAFE_INTEGER`. `bunfig.toml` is parsed the same way, so an unquoted
value fails at startup.

## YAML

`Bun.YAML.parse()` / `.stringify()` follow **YAML 1.2**: `yes` / `no` / `on` / `off` / `y` are
strings, not booleans -- a GitHub Actions `on:` key is the string `'on'`. A NUL byte throws
`SyntaxError`: pad buffers with newlines. `stringify(v, null, 2)` leaves no trailing spaces and
keeps `[]` / `{}` on one line.

## Markdown

CommonMark with GFM; replaces `marked`, `markdown-it`, `remark`.

```typescript
import { markdown } from 'bun'

markdown.html('# Hello\n\n**bold**')       // '<h1>Hello</h1>\n<p><strong>bold</strong></p>\n'
markdown.ansi(text, { colors: true, hyperlinks: true, columns: 80, kittyGraphics: false })   // terminal output
markdown.react(readme)                     // React elements
markdown.render(src, { heading: (children, { level }) => `<h${level}>${children}</h${level}>` })   // custom renderers
```

`ansi()` options: `colors` (default `true`), `hyperlinks` (OSC 8 links), `columns` (wrap width),
`kittyGraphics` (inline images).
