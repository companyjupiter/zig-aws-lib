# Memory and errors

English · [한국어](memory-and-errors.ko.md)

Two references: who owns each piece of memory and when to free it, and what each error means and how to recover. The [client guide](client.md) explains the background.

## Memory

A response is made of several allocations, and there is no function that frees one. Pass an arena for each request or page, copy what you want to keep, and reset or free the arena. Do this after an error too, because a failed call can leave partial data in it.

### What you get back

| Value | Owner | Valid until |
| --- | --- | --- |
| The result of a service function, `client.json`, `client.request` or `aws.typed.call` | The allocator you passed to the call | You free or reset it |
| `client.last_aws_error` and its strings | The client | Its next request, or `deinit`. Each `client.share()` has its own |
| A page from `aws.Pages` or a `…Pages` function | The allocator you passed to `next` | You free or reset it, even before the next page |
| A Bedrock event from `next` | The allocator you passed to `next` | You free or reset it |
| An event from the lower-level `Client.stream` | The stream | The following `next`, or `deinit` |
| Keys from `client.resolve` | The provider, or you if you set `client.credentials` | The next request or `resolve` of the client or its shares, or the provider's `deinit` |
| Keys from `client.resolveOwned` | You | You call `release` with the same allocator |
| Output of `aws.iam` and the buffer functions of `aws.sigv4` | The buffer you passed | You reuse the buffer |
| The upload ID that a failed `uploadFile` stores in `leftover_upload_id` | The allocator you passed to `uploadFile` | You free or reset it. Keep it until you have aborted the upload |

### What you have to keep

The library stores these without copying them. Leave them unchanged for as long as the table says.

| Value | Keep it until |
| --- | --- |
| The region, keys and environment of a client, and its provider or `CredentialChain` | The client's `deinit` |
| The first client, at the same address | Every share is released |
| A client or share with an open stream, at the same address | The stream is released |
| The allocator and `std.Io` of a client | The client's `deinit` |
| The environment and options of a provider, the client of a `RoleProvider` and the list in a `CredentialChain` | The provider or chain is no longer used |
| The context of a provider or of retry callbacks | The `deinit` of the last client that uses them |
| The input of a request, including bodies and open files | The call returns |
| The arguments of `aws.Pages` | The last `next` |
| The allocator that created an `aws.s3.Bucket`, and its client | You no longer use the bucket |
| The table name of a `TypedTable`, and its client | You no longer use the table |
| The `SharedProfile` whose `config()` a client uses | The client's `deinit` |

### What to release

Release in the reverse order of creation, which `defer` does for you.

| Value | Release with | Before that |
| --- | --- | --- |
| `Client` | `deinit` | Finish or cancel its requests, and release its shares and streams |
| `client.share()` | `deinit` | Finish or cancel its request, and release its stream |
| A Bedrock stream | `deinit`, at any time | Nothing |
| A page iterator | `deinit`, at any time | Nothing. Pages you received stay valid |
| `CredentialCache.Binding` | `deinit` | Release the client that uses it |
| `CredentialCache` | `deinit` | Release its bindings |
| `RoleProvider`, `ContainerProvider`, `ImdsProvider`, `SsoProvider`, `SharedProfile` | `deinit` | Release the clients and the cache that use it |

## Errors

After an error, first ask whether AWS may have done the work anyway. That is possible after a connection error, a time limit, a cancellation, an answer that was cut off and an HTTP 5xx, because only the answer may be missing. Reads can simply be repeated. After a write, read the state first, or use a condition or a token that makes the repetition harmless.

"Retried" means that the library already repeated the request where [that is safe](client.md#retries), so you get the error after the last attempt.

### Answers from AWS

| Error | Cause | Retried | What to do |
| --- | --- | --- | --- |
| `error.Aws` | AWS rejected the request. `client.last_aws_error` has the status, code and request ID. It is `null` if AWS rejected a credential provider instead | HTTP 429, 5xx and `ThrottlingException` | Decide by `code`. If `retryable` is true, wait longer before you try again. If the details are `null`, look at the client you gave to the `RoleProvider` |
| `error.Aws` with `ExpiredToken` or `ExpiredTokenException` | The temporary keys expired | No. The provider is told to fetch new keys | Send the request again. If you set `client.credentials` yourself, set new keys first |
| `error.ConditionFailed` | A `TypedTable` write did not find the expected item | No | Read the item and decide again |
| `error.WaitFailed`, `error.WaitTimeout` | A [wait](client.md#waiting-for-a-state) ended without the state | No | Check the resource. After a timeout you can start another wait |
| `error.InvalidResponse`, `error.MissingField` and JSON errors such as `error.UnexpectedToken` | The answer did not have the expected form | No | The request usually succeeded, so check the result before you repeat a write. A credential provider can return the same errors before anything is sent. If you supplied the result type, correct it. Otherwise please report it |
| `error.StreamTooLong` | The body is larger than the limit, 8 MiB by default | No | The request itself succeeded. Ask for smaller pages, or [stream an S3 object](s3.md#streaming). `client.request` can raise the limit |

### Connection and time limits

| Error | Cause | Retried | What to do |
| --- | --- | --- | --- |
| `error.ConnectionRefused`, `error.ConnectionResetByPeer`, `error.ConnectionTimedOut`, `error.BrokenPipe`, `error.EndOfStream`, `error.HttpConnectionClosing`, `error.ReadFailed`, `error.WriteFailed` | The connection failed or was cut off | Yes | Treat them alike. Check the network, then repeat a read or check the result of a write |
| `error.UnexpectedEndOfStream` | The answer was cut off before its end | No | As above. For a download or a Bedrock stream, see [below](#downloads-streams-and-pages) |
| `error.AwsTimeout` | One attempt took longer than `attempt_ms` | Yes | As above. Raise `attempt_ms` for slow operations |
| `error.AwsDeadlineExceeded` | The whole request took longer than `total_ms` | No | As above. Raise `total_ms`, or lower the number of attempts |
| `error.Canceled` | Your code canceled the task | No | Return it. The client can be used again |
| `error.ConcurrencyUnavailable` | The `std.Io` cannot run a second task | No | Use an `std.Io` with concurrency, and do not build with `-fsingle-threaded` |

Other connection errors, such as a name that cannot be resolved or a certificate that is not trusted, come from the standard library and are not retried.

### Credentials and settings

None of these are retried, and AWS has not received the request.

| Error | Cause | What to do |
| --- | --- | --- |
| `error.MissingRegion` | No region was given | Set `AWS_REGION`, or pass a region |
| `error.MissingCredentials` | No source had keys, or the environment has only one of the two | Set both the key ID and the secret, or add a [provider](credentials.md) |
| `error.InvalidCredentials` | Keys are incomplete or malformed | Set both the key ID and the secret, without spaces or line breaks |
| `error.ExpiredCredentials` | The source returned keys that had already expired | Fetch new keys. Check the computer's clock |
| `error.ProfileNotFound`, `error.InvalidProfile`, `error.UnsupportedProfile` | The [shared profile](credentials.md#shared-profiles) is missing, wrong or of a kind that is not supported | Correct `AWS_PROFILE` or the file |
| `error.SsoLoginRequired` | The Identity Center login expired | Run `aws sso login` |
| `error.SsoRefreshFailed`, `error.MetadataTimeout` | The source of the keys did not answer in time or could not refresh them | Try again later |
| `error.MetadataUnavailable`, `error.MetadataUnauthorized` | The source of the keys refused, for example because an instance has no role | Check the role of the instance or container, or the account and role of the SSO profile |

Most errors that start with `Invalid`, such as `error.InvalidPartSize`, mean that an argument is wrong. The request was not sent. Correct the argument. The exceptions are names that end in `Response` or `Results`, and `error.InvalidList`: they mean an unexpected answer, so treat them like `error.InvalidResponse` above. After a batch write such as `kinesis.putRecords`, AWS may have stored the records.

### Downloads, streams and pages

| Error | Cause | What to do |
| --- | --- | --- |
| `error.ChecksumMismatch` | The data does not match its SHA-256 | Discard it. The destination file was not changed. Download again |
| `error.ObjectChanged` | The object was replaced during a parallel download | Start the download again |
| `error.RangeNotHonored`, `error.InvalidContentRange` | The server did not send the bytes you asked for | Discard the data |
| `error.UnexpectedEndOfStream` | A download or Bedrock answer was cut off | Discard what a download has written. Events you received stay valid. Asking Bedrock again is billed again |
| `error.EventChecksumMismatch`, `error.InvalidEventStream` | Bedrock data was damaged | As above |
| `error.InvalidNextToken` | A service repeated a page token | Stop. An iterator has already returned the page with that token. A list function that you call yourself can reject the page that repeats it |

After any other error from a page iterator, call `next` again to request the same page.
