# Bun 1.4.5: Runtime Behavior Changes

**What changed under existing code in 1.4.5, a security release.** It adds no API: `bun-types`
1.4.5 is 1.4.4's files under a new version number. Earlier releases: `migration-1.4.md` (1.3 to
1.4.0), `migration-1.4.1-1.4.2.md`, `migration-1.4.3.md`, and `migration-1.4.4.md`. Verified on
1.4.5 (Linux and macOS) against 1.4.4 (Linux) except items marked (release notes).

**Upgrade every runtime that serves or fetches untrusted input.** The fixes cover HTTP/3,
HTTP/1.1, TLS, DNS, and Zstandard: `Bun.serve`, `fetch`, `Bun.connect`, `Bun.dns`,
`Bun.zstdDecompress`, `DecompressionStream`, and `node:tls`, `node:https`, `node:http`,
`node:quic`, `node:dns`, `node:zlib` (release notes).

## Most Likely to Bite

1. **A custom root's extensions are enforced.** A root given as `ca` to `tls.connect`,
   `fetch({ tls })`, or `Bun.connect`, through `NODE_EXTRA_CA_CERTS`, or to `bun install
   --cafile` (`bun-cli` skill) now fails verification when its extensions forbid the chain.
   1.4.4 trusted all of these:

   | The root has | 1.4.5 error code |
   |---|---|
   | `pathlen:0`, above an intermediate | `PATH_LENGTH_EXCEEDED` |
   | `extendedKeyUsage=clientAuth` | `INVALID_PURPOSE` |
   | `CA:FALSE`, yet it signed the intermediate | `INVALID_PURPOSE` |
   | An unknown critical extension | `UNSPECIFIED` (`tls.connect`), `UNHANDLED_CRITICAL_EXTENSION` (`fetch`) |

   A self-signed certificate pinned as `ca` still works with no extended key usage or with
   `serverAuth` (the `dotnet dev-certs` shape); one limited to `clientAuth` fails with
   `INVALID_PURPOSE`. Bun's bundled roots are unaffected (release notes). Reissue the private root
   with `basicConstraints=critical,CA:TRUE` and `keyUsage=critical,keyCertSign,cRLSign`, no extended key usage or
   one that includes `serverAuth`, and no unknown critical extension, rather than turning
   verification off.
2. **An expired certificate from an unknown issuer reports `CERT_HAS_EXPIRED`**, in `tls.connect`
   and `fetch`, as Node does. 1.4.4 reported `UNABLE_TO_VERIFY_LEAF_SIGNATURE` when the server
   sent the expired leaf alone; an unexpired leaf from an unknown issuer still reports that. Code
   that took that code to mean "add the CA" now sees the expiry first.
3. **SQLite 3.54.1 on Linux and Windows** (3.53.4 in 1.4.3 and 1.4.4) refuses to `ALTER TABLE`
   a rowid table's column named `rowid`, `oid`, or `_rowid_`: adding one throws `SQLITE_ERROR` `cannot add rowid
   alias: rowid`, and renaming to or from such a name or dropping it fail the same way, in
   `bun:sqlite`, `node:sqlite`, and `Bun.SQL`'s SQLite adapter. `CREATE TABLE` with such a column
   still works, and so does a `WITHOUT ROWID` table. macOS loads the system SQLite (3.54.0 on macOS 27.2, which still allows them).
   `node:sqlite`'s `setAuthorizer()` callback now also runs for functions in `DEFAULT`
   expressions (release notes).

## Smaller Changes

- `allowPartialTrustChain: true` with `crl` accepts a chain only when it ends at a self-issued
  certificate, as Node does (release notes).
- Dependencies: lsquic 4.11.2, c-ares 1.34.9, llhttp 9.4.4 (`process.versions.llhttp`), and
  BoringSSL from November 2026 (release notes for all but llhttp). Unchanged: `process.version`
  `v26.3.0`, `process.versions.modules` `147`, `process.versions.typescript` `7.0.2`.
- `@types/bun` 1.4.5 was published on 2026-11-20, a day after the release; `bun-types` the same
  day.

## Fixed in 1.4.5

Upgrade instead of working around these:

- RSA signatures in `node:crypto` over SHA-3, `sha512-224`, `sha512-256`, or `ripemd160`
  threw `ERR_OSSL_RSA_UNKNOWN_ALGORITHM_TYPE` on 1.4.4 (`hashing.md`, CryptoHasher).
- HTTP/3 (`Bun.serve({ http3 })`, `fetch({ protocol: 'http3' })`) and `node:quic` stability
  fixes (release notes).
