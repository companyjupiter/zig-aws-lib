# Client

English · [한국어](client.ko.md)

`aws.Client` signs and sends requests for one region. The snippets on this page assume a `client` and an arena allocator `a`.

- [Lifetime and memory](#lifetime-and-memory)
- [Parallel requests](#parallel-requests)
- [Retries](#retries)
- [Timeouts](#timeouts)
- [Errors](#errors)
- [Pagination](#pagination)
- [Typed requests](#typed-requests)
- [Low-level requests](#low-level-requests)
- [Service notes](#service-notes)

## Lifetime and memory

- Call `defer client.deinit()` after initialization.
- Use a client value for one request at a time. For more, see [Parallel requests](#parallel-requests). It can be reused after a canceled request has finished.
- The client borrows its region, credentials and provider. Keep them alive and unchanged until `deinit`.
- Responses are allocated with the allocator you pass to each call. An arena per request or per page is the simplest choice. Copy anything you want to keep before resetting it.
- Requests race against a timer, so the `std.Io` you pass must support concurrency. In a `-fsingle-threaded` build requests fail with `error.ConcurrencyUnavailable`.

Keep secrets and response bodies in short-lived memory, and keep plaintext and presigned URLs out of logs.

## Parallel requests

Give each concurrent task its own `client.share()`. A share is an `aws.Client` that works with every service function. It uses the first client's connections and credential provider, and keeps its own error details.

```zig
fn queueUrl(client: *aws.Client, a: std.mem.Allocator, name: []const u8) ![]const u8 {
    var shared = client.share();
    defer shared.deinit();
    return aws.sqs.getQueueUrl(&shared, a, name);
}

var orders = try io.concurrent(queueUrl, .{ &client, a, "orders" });
defer _ = orders.cancel(io) catch {};
var emails = try io.concurrent(queueUrl, .{ &client, a, "emails" });
defer _ = emails.cancel(io) catch {};
std.debug.print("{s}\n{s}\n", .{ try orders.await(io), try emails.await(io) });
```

Read `last_aws_error` from the share that made the request, before its `deinit`.

**Limit.** At most 32 attempts run at once across a client and its shares. Others wait. Waiting counts toward `total_ms` but not `attempt_ms`, and a request waiting to retry does not hold a slot. Change the limit before the first request, to at least 1:

```zig
client.request_slots = .{ .permits = 64 };
client.http.connection_pool.free_size = 64; // Idle connections to keep. The default is 32.
```

**Lifetime**

- Configure the client before sharing it. A share copies the region, credentials, provider, retry and timeout settings, and later changes to one do not affect the other.
- Do not move or copy the first client once it has been shared.
- Await or cancel every request and `deinit` every share before you `deinit` the first client. In Debug and ReleaseSafe builds, `deinit` panics if a request is still running.
- The client's allocator, the allocator passed to each call and any retry callbacks must be safe to use from several tasks. `std.heap.ArenaAllocator` is, if the allocator behind it is.

**Credentials.** A client and its shares call the provider one at a time and copy the keys for each request. When AWS rejects expired keys for several requests at once, only the first rejection clears the provider. If you call the provider yourself, use `client.resolveOwned` instead of `client.resolve` while shares are running.

**Cancellation in Debug builds.** The Zig 0.17.1 standard library can panic if a request is canceled while its connection is opening. It can also lose a cancellation while a debug allocator records a stack trace, and the request then runs until it finishes or reaches its limit.

Example: [client/parallel.zig](../example/client/parallel.zig)

## Retries

Only operations that are safe to repeat, such as reads, are retried. Writes, deletes, `ReceiveMessage`, `AssumeRole`, Bedrock inference and Cost Explorer queries are always sent once, because a lost response does not mean the request failed.

A retryable operation makes up to three attempts by default. It is repeated after:

- HTTP 429 or 5xx, or a `ThrottlingException`
- a connection that is refused, reset, closed or times out
- an attempt that exceeds its limit (`error.AwsTimeout`)

A streamed download is not repeated once any output has been written.

`client.retry_policy` controls the number of attempts and the randomized exponential backoff:

```zig
client.retry_policy = .{
    .max_attempts = 5,
    .base_delay_ms = 100,
    .max_delay_ms = 1_000,
    .max_elapsed_ms = 10_000,
};
```

| Field | Default | Meaning |
| --- | --- | --- |
| `max_attempts` | 3 | Total attempts, including the first |
| `base_delay_ms` | 200 | Upper bound of the first delay, doubled after each attempt |
| `max_delay_ms` | 20,000 | Upper bound of any delay |
| `max_elapsed_ms` | 60,000 | No retry starts after this. It does not interrupt a running attempt |

For deterministic tests, set the `now_ms`, `sleep_ms` and `random` callbacks and their shared `context`. The context must outlive the client.

Example: [client/retry_policy.zig](../example/client/retry_policy.zig)

## Timeouts

```zig
client.timeout_policy = .{ .attempt_ms = 2_000, .total_ms = 5_000 };
```

| Field | Default | When exceeded |
| --- | --- | --- |
| `attempt_ms` | 30 seconds, or 130 for S3 and Bedrock | `error.AwsTimeout`, retried when the operation allows it |
| `total_ms` | Unlimited | `error.AwsDeadlineExceeded`, never retried |

The total covers credential lookup, every attempt and the backoff between them. Canceling the calling task returns `error.Canceled`.

Example: [client/timeouts.zig](../example/client/timeouts.zig)

## Errors

When AWS rejects a request, the call returns `error.Aws` and `client.last_aws_error` holds the details:

```zig
_ = aws.sts.getCallerIdentity(&client, a) catch |err| {
    if (client.last_aws_error) |detail| {
        std.log.err("HTTP {d} {s} after {d} attempts", .{ detail.status, detail.code, detail.attempts });
        if (detail.request_id) |id| std.log.err("request ID {s}", .{id});
    }
    return err;
};
```

The client owns these details. They stay valid until its next request or `deinit`. `retryable` tells you whether the response was a throttling or server error.

`client.last_error` is an older string form that substitutes a generic code when AWS sends an unknown one. Prefer `last_aws_error.code`, which keeps the code AWS sent.

Example: [sts/error_details.zig](../example/sts/error_details.zig)

## Pagination

List operations return one page. Pass the token from one page to the next request, and keep it alive if you release the page's arena.

```zig
const tables = try aws.dynamodb.listTables(&client, a, .{ .Limit = 10 });
if (tables.LastEvaluatedTableName) |name| {
    const next = try aws.dynamodb.listTables(&client, a, .{
        .Limit = 10,
        .ExclusiveStartTableName = name,
    });
    for (next.TableNames) |table| std.debug.print("{s}\n", .{table});
}
```

Token names follow each service. DynamoDB Query and Scan take `LastEvaluatedKey` as `ExclusiveStartKey`, EC2 uses `next_token` and Cost Explorer uses `NextPageToken`.

## Typed requests

`aws.typed` selects request and response types at compile time for DynamoDB item operations and for SQS send, receive and delete. A misspelled field is a compile error.

```zig
var key: aws.typed.AttributeMap = .{};
try key.map.put(a, "pk", .{ .S = "user-42" });
const result = try aws.typed.call(&client, a, .dynamo_get, .{
    .TableName = "Example",
    .Key = key,
    .ConsistentRead = true,
});
std.debug.print("found: {}\n", .{result.Item != null});
```

DynamoDB numbers stay strings and binary values stay base64 strings, as they are on the wire. The request borrows its maps and slices, and the response belongs to the allocator you pass.

The `aws.dynamodb` and `aws.sqs` modules remain available. They accept any Zig struct with AWS field names, or a `std.json.Value`.

Examples: [typed/dynamodb.zig](../example/typed/dynamodb.zig), [typed/sqs.zig](../example/typed/sqs.zig)

### Mapping structs to DynamoDB items

`aws.dynamodb.mapper` converts between Zig structs and typed attribute maps:

```zig
const User = struct { pk: []const u8, visits: u32, note: ?[]const u8 = null };

const item = try aws.dynamodb.mapper.marshal(a, User{ .pk = "user-42", .visits = 7 });
_ = try aws.typed.call(&client, a, .dynamo_put, .{ .TableName = "Example", .Item = item });

const user = try aws.dynamodb.mapper.unmarshal(User, a, item, .{});
std.debug.print("{s}: {d} visits\n", .{ user.pk, user.visits });
```

| Zig type | DynamoDB type |
| --- | --- |
| `[]const u8`, enums | String (UTF-8) |
| Integers, finite floats | Number |
| `mapper.Number` | Number, kept as an exact decimal string |
| `mapper.Binary` | Binary |
| `bool` | Boolean |
| Optionals | Null, or the wrapped type |
| Structs | Map |
| Slices, fixed arrays | List |

- When decoding, a missing field uses its default, or `null` if it is optional. Any other missing field returns `error.MissingField`.
- Unknown attributes return `error.UnknownAttribute` unless you pass `.ignore_unknown_fields = true`.
- Numbers must fit DynamoDB's 38-digit precision and range, and the target type when decoding.
- Values can nest up to 32 levels. Other pointers and sentinel-terminated slices are not supported.

Use an arena and keep it alive as long as the result. It owns every copied and decoded value, including partial data after a failure.

Example: [dynamodb/map_struct.zig](../example/dynamodb/map_struct.zig)

## Low-level requests

`client.json` calls an AWS JSON operation with your own input and output types. `client.request` gives access to the raw request and response, with these limits:

| Field | Default | Meaning |
| --- | --- | --- |
| `response_limit` | 8 MiB | Largest successful body. Exceeding it returns `error.StreamTooLong` |
| `error_limit` | 8 MiB | Largest error body |
| `response_writer` | none | Streams a successful body to a `std.Io.Writer` instead of buffering it |

Examples: [client/json.zig](../example/client/json.zig), [client/request.zig](../example/client/request.zig)

## Service notes

- **EC2 and STS** responses are parsed as XML without DTDs, limited to depth 48, 200,000 elements per document and 64 attributes per element. Lower `max_results` if an EC2 response is too large.
- **Cost Explorer** signs in `us-east-1` and excludes the end date. Read a metric with `result.Total.map.get("UnblendedCost")`. Each query is billed.
- **Bedrock** takes an unescaped model ID and a request struct, and returns `std.json.Value`. Inference is billed.
- **KMS** `encrypt` accepts 1 to 4096 bytes and returns raw ciphertext. `decrypt` takes that ciphertext, the original encryption context or `null`, and the key ARN you trust. The context is not secret, so keep sensitive values out of it. Wipe plaintext with `std.crypto.secureZero` after use.
- **SQS** FIFO queues need a `MessageGroupId`, and a `MessageDeduplicationId` unless the queue uses content-based deduplication. If processing takes longer than the visibility timeout, extend it with `changeMessageVisibility` and the latest receipt handle.
- **BCM Data Exports** always uses the global endpoint in `us-east-1`.
