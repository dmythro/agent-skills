# S3 Client Reference

Built-in S3 client with the `Blob` API; works with AWS S3, Cloudflare R2, MinIO, DigitalOcean
Spaces, and other S3-compatible services. Replaces `@aws-sdk/client-s3`.

> Full API: `node_modules/bun-types/docs/runtime/s3.mdx`.

## Credentials

`s3` (the default client) reads `S3_ACCESS_KEY_ID` / `AWS_ACCESS_KEY_ID`,
`S3_SECRET_ACCESS_KEY` / `AWS_SECRET_ACCESS_KEY`, `S3_REGION` / `AWS_REGION`, `S3_BUCKET` /
`AWS_BUCKET`, `S3_SESSION_TOKEN` / `AWS_SESSION_TOKEN`, and `S3_ENDPOINT` / `AWS_ENDPOINT`. An
endpoint without a host (`http://`) throws `ERR_S3_INVALID_ENDPOINT` (v1.5+; 1.4 fell back to
AWS).

```typescript
import { s3, S3Client } from 'bun'

const client = new S3Client({
  accessKeyId, secretAccessKey, bucket: 'my-bucket', region: 'us-east-1',
  endpoint: 'https://<account>.r2.cloudflarestorage.com',   // optional; sessionToken, requestPayer too
})
```

## Files

```typescript
const file = s3.file('path/to/file.json')     // lazy: no request yet
await file.json()                              // text(), bytes(), arrayBuffer(), blob(), stream()
await file.exists(); await file.stat(); file.slice(0, 1024).stream()   // Range request
await file.write(JSON.stringify(data), { type: 'application/json' })
await Bun.write(s3.file('videos/a.mp4'), Bun.file('a.mp4'))   // streamed multipart upload
await file.delete()
const page = await client.list({ prefix: 'logs/', maxKeys: 100 })
```

- **Keys keep a trailing slash (v1.5+):** `dir/` and `dir` are different objects. 1.4 stored
  `dir/` as `dir` -- read such objects without the slash.
- Uploads stream: `Bun.write(s3file, Bun.file(path))` and `s3file.writer({ partSize, queueSize,
  retry })` send multipart parts without holding the payload in memory. Always call
  `writer.end()`: an abandoned writer leaves the multipart upload open.
- `write()` / `writer()` accept `type`, `contentDisposition`, `contentEncoding`, `acl`;
  `requestPayer: true` sends `x-amz-request-payer` (Requester Pays buckets).
- Requests use the proxy that `HTTP_PROXY` / `HTTPS_PROXY` / `ALL_PROXY` / `NO_PROXY` select for
  the endpoint, as `fetch()` does.

## Presigned URLs

Synchronous, no request:

```typescript
s3.presign('report.pdf', {
  expiresIn: 3600,                     // seconds, default 86400
  method: 'GET',                       // or 'PUT', ...
  type: 'application/pdf',
  acl: 'public-read',
  contentDisposition: 'attachment; filename="q3.pdf"',
})
s3.file('data.json').presign({ expiresIn: 300 })
```

**`new Response(s3file)` is a `302` redirect to a presigned URL**, not a proxy: the client
downloads from S3 directly. To stream the bytes through your server, return
`new Response(s3file.stream())`.
