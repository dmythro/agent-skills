# Hashing Reference

> Full API: `node_modules/bun-types/docs/runtime/hashing.mdx`; post-quantum crypto is in
> `runtime/nodejs-compat.mdx` (`node:crypto`, `SubtleCrypto`).

## Bun.hash (Non-Cryptographic)

For hash tables, sharding, deduplication, and checksums -- never for security.

```typescript
Bun.hash(input: string | ArrayBufferView | ArrayBuffer | SharedArrayBuffer, seed?: number | bigint): bigint   // wyhash

const shard = Number(Bun.hash('user-123', 42) % 16n)          // 0..15: stay in bigint, convert at the end
const fingerprint = Bun.hash(await Bun.file('data.bin').bytes())
```

- **`Bun.hash()` returns a `bigint`.** Mixing it with a `number` throws
  `TypeError: Invalid mix of BigInt and other type`.
- **It throws `ERR_INVALID_ARG_TYPE` for no argument, `undefined`, `null`, a `Bun.file()`, or an S3
  file** -- hash the bytes, never the `BunFile`. `Bun.CryptoHasher`, `Bun.SHA256.hash()`, and
  `crypto.hash()` throw for an S3 file too.

| Algorithm (`Bun.hash.<name>(input, seed?)`) | Output | Use |
|---|---|---|
| `wyhash` (default), `rapidhash` | 64-bit `bigint` | Hash tables, dedup |
| `xxHash3`, `xxHash64` / `xxHash32` | `bigint` / `number` | Interop with xxHash |
| `crc32`, `adler32` (takes no seed) | 32-bit `number` | Checksums |
| `cityHash64` / `cityHash32` (takes no seed) | `bigint` / `number` | Hash tables, fingerprints |
| `murmur64v2` / `murmur32v2`, `murmur32v3` | `bigint` / `number` | Distributed systems |

## Bun.CryptoHasher

```typescript
new Bun.CryptoHasher('sha256').update('data').digest('hex')     // or 'base64', a Uint8Array to fill, or none for a Buffer

const hasher = new Bun.CryptoHasher('sha256')                   // streaming a large file
for await (const chunk of Bun.file('large.bin').stream()) hasher.update(chunk)
const fork = hasher.copy()                                     // clone first: digest() resets the hasher
hasher.digest('hex')
```

Algorithms: `sha1`, `sha224`, `sha256`, `sha384`, `sha512`, `sha512-224`, `sha512-256`,
`sha3-224` ... `sha3-512`, `shake128`, `shake256`, `md4`, `md5`, `ripemd160`, `blake2b256`,
`blake2b512`, `blake2s256`. `Bun.SHA256.hash(data, 'hex')` (and `Bun.MD5`, `Bun.SHA1`, ...) is
the one-shot form; `hasher.byteLength` is the digest size.

- **`update(text, 'utf-16le')` hashes UTF-16LE (v1.5+)**; 1.4 hashed it as UTF-8, so digests of
  data hashed that way change. `'utf16le'` always meant UTF-16LE. Odd-length `'hex'` input throws.
- `node:crypto` (v1.5+): `crypto.getHashes()` lists 62 names, digest names are
  case-insensitive, and `crypto.hash(alg, data, { outputEncoding, outputLength })` takes an
  options object (`outputLength` for `shake*`). RSA signatures accept SHA-3, `sha512-224`,
  `sha512-256`, and `ripemd160` digests.

## Bun.password

Self-describing password hashes (PHC for Argon2, `$2b$` for bcrypt). Replaces the `bcrypt` and
`argon2` packages.

```typescript
const hash = await Bun.password.hash(pw)                          // argon2id, memoryCost 65536 KiB, timeCost 2
await Bun.password.hash(pw, { algorithm: 'argon2id', memoryCost: 19456, timeCost: 2 })
await Bun.password.hash(pw, { algorithm: 'bcrypt', cost: 10 })    // cost 4-31
await Bun.password.verify(pw, hash)                               // detects the algorithm from the hash
// hashSync() / verifySync() block the thread
```

- **A bcrypt password over 72 bytes is pre-hashed with SHA-512**, where npm `bcrypt` truncates
  it: such hashes do not verify across the two. Porting from `bcrypt`, pass
  `{ algorithm: 'bcrypt' }` to keep the stored format.
- Argon2 `memoryCost` must be at least 8; out-of-range `cost`, `timeCost`, or `memoryCost` throw.
  `argon2i` / `argon2d` exist; use `argon2id`.
- A password that is not a string or buffer throws `ERR_INVALID_ARG_TYPE` in `hash()` and
  `verify()` (v1.5+).

### Raw Argon2 via node:crypto

For a raw Argon2 tag -- a hash another system stored as bytes, or key derivation -- use Node's
`argon2Sync()` or callback `argon2()` (thread pool; no promise form, so promisify it). Output
matches Node byte-for-byte.

```typescript
import { argon2, argon2Sync, randomBytes } from 'node:crypto'
import { promisify } from 'node:util'

const params = { message: 'password', nonce: randomBytes(16), parallelism: 1, tagLength: 32, memory: 65536, passes: 3 }
const tag = argon2Sync('argon2id', params)             // Buffer(32); store the nonce beside it
const same = await promisify(argon2)('argon2id', params)
```

## Post-Quantum (ML-DSA, ML-KEM)

ML-DSA (FIPS 204; 44/65/87) and ML-KEM (FIPS 203; 768/1024) are in Web Crypto. `node:crypto`
has ML-DSA sign/verify and ML-KEM key generation and import, but no encapsulation -- use
`crypto.subtle` for that, even with `node:crypto` keys. ML-KEM-512 and SLH-DSA are missing.

```typescript
const { publicKey, privateKey } = await crypto.subtle.generateKey('ML-KEM-768', true, ['encapsulateBits', 'decapsulateBits'])
const { sharedKey, ciphertext } = await crypto.subtle.encapsulateBits({ name: 'ML-KEM-768' }, publicKey)
const secret = await crypto.subtle.decapsulateBits({ name: 'ML-KEM-768' }, privateKey, ciphertext)

import { generateKeyPairSync, sign, verify } from 'node:crypto'
const keys = generateKeyPairSync('ml-dsa-65')
verify(undefined, data, keys.publicKey, sign(undefined, data, keys.privateKey))   // true
```

Keys import and export as `spki`, `pkcs8`, `jwk` (`kty: 'AKP'`), `raw-public`, and `raw-seed`,
and survive `structuredClone`. `node:tls` serves and verifies ML-DSA certificates (checked on
1.5.0); the private key must be seed-only PKCS#8 (`openssl genpkey -algorithm ML-DSA-65
-provparam ml-dsa.output_formats=seed-only`), or it throws `ERR_OSSL_EVP_PRIVATE_KEY_WAS_NOT_SEED`.
Web Crypto also has `SHA3-256` (and 384, 512) digests and X25519 `deriveBits`.
