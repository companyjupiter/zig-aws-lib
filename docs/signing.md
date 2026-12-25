# Request signing

English · [한국어](signing.ko.md)

You can use the signing code without `aws.Client`, for example with an existing HTTP client.

## SigV4

| Function | Use it when |
| --- | --- |
| `aws.sigv4.authorization` | You want headers and credentials validated before signing. The best default |
| `aws.sigv4.signPrepared` | Your transport has already validated and normalized the request |

For `signPrepared`, supply the method, the encoded path and query, headers sorted by lowercase name, any session token header, the date and the service. It trims surrounding spaces from header values.

To sign without allocating, call `credentialScope`, `stringToSign`, `deriveSigningKey`, `signWithKey` and `authorizationHeader` in that order with your own buffers. A buffer that is too small returns `error.NoSpaceLeft`. Wipe the derived key after use.

The implementation is checked against [the AWS signing example](https://docs.aws.amazon.com/AmazonS3/latest/developerguide/sigv4-query-string-auth.html). Source: [src/core/sigv4.zig](../src/core/sigv4.zig)

## IAM database tokens

`aws.iam` creates 15-minute login tokens for RDS and ElastiCache in a buffer you provide. Use `rds` for RDS, `elastiCache` for replication groups and `elastiCacheServerless` with the cache name for serverless caches.

Source: [src/services/iam/root.zig](../src/services/iam/root.zig)

## Copying only the signing code

If you do not want the whole package, copy `src/core/sigv4.zig` and `src/core/credentials.zig`, plus `src/services/iam/root.zig` for IAM tokens. Take all files from the same commit, keep their relative paths and include the [LICENSE](../LICENSE).
