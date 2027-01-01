# Client

English · [한국어](client.ko.md)

`aws.Client` signs and sends requests for one region. The snippets on this page assume a `client` and an arena allocator `a`.

- [Lifetime and memory](#lifetime-and-memory)
- [Custom endpoints](#custom-endpoints)
- [Parallel requests](#parallel-requests)
- [Retries](#retries)
- [Timeouts](#timeouts)
- [Errors](#errors)
- [Pagination](#pagination)
- [Waiting for a state](#waiting-for-a-state)
- [Bedrock streams](#bedrock-streams)
- [Typed requests](#typed-requests)
- [Low-level requests](#low-level-requests)
- [Service notes](#service-notes)

## Lifetime and memory

- Call `defer client.deinit()` after initialization.
- Use a client value for one request at a time. For more, see [Parallel requests](#parallel-requests). It can be reused after a canceled request has finished.
- The client borrows its region, credentials and provider. Keep them alive and unchanged until `deinit`.
- Responses are allocated with the allocator you pass to each call. An arena per request or per page is the simplest choice. Copy anything you want to keep before resetting it.
- Each request runs in its own task, so that it can be stopped at its time limit. The `std.Io` you pass must support concurrency. In a `-fsingle-threaded` build requests fail with `error.ConcurrencyUnavailable`.

[Memory and errors](memory-and-errors.md#memory) lists the owner of every kind of value.

Keep secrets and response bodies in short-lived memory, and keep plaintext and presigned URLs out of logs.

## Custom endpoints

Set `client.endpoint` to send requests somewhere other than AWS, such as LocalStack, AWS Emulator or a VPC endpoint:

```zig
client.endpoint = "http://localhost:4566";
```

A client from `initFromEnv`, or from `initConfigured` with an environment, also follows these settings. The first one that is set applies:

1. `client.endpoint`, or the `.endpoint` option of `initConfigured`, for all services
2. `AWS_ENDPOINT_URL_<SERVICE>`, for one service
3. `AWS_ENDPOINT_URL`, for all other services
4. `endpoint_url` in the AWS config file, only for a client that uses a [shared profile](credentials.md#endpoints-in-the-config-file)

This keeps S3 local and sends everything else to AWS:

```sh
export AWS_ENDPOINT_URL_S3=http://localhost:4566
```

AWS lists the [name of each service](https://docs.aws.amazon.com/sdkref/latest/guide/ss-endpoints-table.html), such as `DYNAMODB`, `SECRETS_MANAGER`, `CLOUDWATCH_LOGS` or `BEDROCK_RUNTIME`. Load balancers use `ELASTIC_LOAD_BALANCING_V2`. To ignore the variables, set `AWS_IGNORE_CONFIGURED_ENDPOINT_URLS=true` or `client.endpoint_env = null`.

- The value is `http://` or `https://`, a host name or IPv4 address, and an optional port. Anything else, including a path, returns `error.InvalidEndpoint`.
- A VPC endpoint serves a single service. Set the variable for that service, or give it its own client with `client.endpoint`.
- S3 bucket names move from the host to the path, also in presigned URLs. Set the endpoint before you create an `aws.s3.Bucket` or a share.
- Requests are still signed for the client's region. The signature does not hide the content, so use `http://` only on your own computer or a network you trust.
- `https://` needs a certificate that the system trusts. For a private one, add it with `client.http.ca_bundle.addCertsFromFilePath` and set `client.http.now` to the current time.
- Roles are requested from the endpoint of the client you pass to `aws.RoleProvider`. SSO, container and EC2 credentials keep their own addresses.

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

**Limit.** At most 32 attempts run at once across a client and its shares. Others wait, including the request that aborts a failed `uploadFile`. An open [Bedrock stream](#bedrock-streams) holds its slot until it ends. Waiting counts toward `total_ms` but not `attempt_ms`, and a request waiting to retry does not hold a slot. Change the limit before the first request, to at least 1:

```zig
client.request_slots = .{ .permits = 64 };
client.http.connection_pool.free_size = 64; // Idle connections to keep. The default is 32.
```

**Lifetime**

- Configure the client before sharing it. A share copies the region, credentials, provider, retry and timeout settings, and later changes to one do not affect the other. A share can therefore have its own time limits.
- Do not move or copy the first client once it has been shared.
- Await or cancel every request and `deinit` every share before you `deinit` the first client. In Debug and ReleaseSafe builds, `deinit` panics if a request is still running.
- The client's allocator, the allocator passed to each call and any retry callbacks must be safe to use from several tasks. `std.heap.ArenaAllocator` is, if the allocator behind it is.

**Credentials.** A client and its shares call the provider one at a time and copy the keys for each request. When AWS rejects expired keys for several requests at once, only the first rejection clears the provider. If you call the provider yourself, use `client.resolveOwned` instead of `client.resolve` while shares are running.

**Cancellation in Debug builds.** The Zig 0.17.1 standard library can panic if a request is canceled while its connection is opening. It can also lose a cancellation while a debug allocator records a stack trace, and the request then runs until it finishes or reaches its limit.

Example: [client/parallel.zig](../example/client/parallel.zig)

## Retries

Only operations that are safe to repeat, such as reads, are retried. Writes, deletes, `ReceiveMessage`, `AssumeRole`, Bedrock inference, Lambda `invoke` and Cost Explorer queries are always sent once, because a lost response does not mean the request failed.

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
| `attempt_ms` | 30 seconds, or 130 for S3 and Bedrock. 10 minutes to complete a multipart upload, 30 seconds to abort one | `error.AwsTimeout`, retried when the operation allows it |
| `total_ms` | Unlimited | `error.AwsDeadlineExceeded`, never retried |

The total covers credential lookup, every attempt and the backoff between them. For a Bedrock stream, `attempt_ms` limits the wait for each event. See [Bedrock streams](#bedrock-streams). Canceling the calling task returns `error.Canceled`.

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

[Memory and errors](memory-and-errors.md#errors) lists the other errors and how to recover from them.

Example: [sts/error_details.zig](../example/sts/error_details.zig)

## Pagination

List operations return one page. An iterator requests the following pages and passes the token for you:

```zig
var arena = std.heap.ArenaAllocator.init(gpa);
defer arena.deinit();
var pages = aws.dynamodb.queryPages(&client, gpa, .{
    .TableName = "Example",
    .KeyConditionExpression = "pk = :id",
    .ExpressionAttributeValues = .{ .@":id" = .{ .S = "user-42" } },
});
defer pages.deinit();
while (try pages.next(arena.allocator())) |page| {
    std.debug.print("{d} items\n", .{page.Items.len});
    _ = arena.reset(.retain_capacity);
}
```

These functions return an iterator:

| Function | Continues with |
| --- | --- |
| `dynamodb.queryPages`, `dynamodb.scanPages` | `LastEvaluatedKey`, sent as `ExclusiveStartKey` |
| `kms.listKeysPages` | `NextMarker`, sent as `Marker` |
| `sns.listTopicsPages` | `next_token`, a separate argument |
| `sqs.listQueuesPages` | `NextToken`, a field of the options |
| `ssm.describeParametersPages` | `NextToken`, a field of the options |

For any other list function, name its token fields with `aws.Pages`. The first name is the field in the last argument, or `null` when that argument is the token itself. The second is the field in the result. `init` takes the arguments that follow the allocator:

```zig
const InstancePages = aws.Pages(aws.rds.describeDBInstances, "marker", "marker");
var instances = InstancePages.init(&client, gpa, .{.{ .max_records = 20 }});
defer instances.deinit();

const NodegroupPages = aws.Pages(aws.eks.listNodegroups, null, "nextToken");
var nodegroups = NodegroupPages.init(&client, gpa, .{ "my-cluster", null });
defer nodegroups.deinit();
```

### Page ownership

| Memory | Owner | Valid until |
| --- | --- | --- |
| A page | The allocator passed to `next` | You free it. This can be before the next call |
| The token | The iterator, using the allocator passed at creation | The next page arrives, or `deinit` |
| The client and the request's slices | You | The last call to `next` |

Each call to `next` sends one request, and nothing is fetched ahead. You can leave the loop at any point and call `deinit`. Use an iterator from one task at a time.

### Empty pages and errors

- A page can be empty and still have more after it, for example when a DynamoDB filter removes every item. Only `null` means the end.
- If `next` fails, the iterator stays where it was. Call `next` again to request the same page, or stop. No page is skipped.
- Reset the arena after an error too, because a failed call can leave partial data in it.

### Repeated tokens

If a page returns a token that was already used, the iterator still returns that page. Every later call returns `error.InvalidNextToken` without sending a request. This also covers longer cycles such as A-B-A.

The iterator keeps 128-bit SHA-256 prefixes in about 2 KiB, however many pages it reads:

- The last 128 tokens are compared directly, so a cycle of up to 128 pages is found at its first repeat.
- For longer cycles, one saved token is replaced after 1, 2, 4, 8 and so on pages (Brent's algorithm). The cycle is still found, but some pages are returned again first, up to about three times the number of distinct pages.

Some limits apply:

- Tokens are compared, not contents. A service that keeps sending new tokens never ends the loop, so set your own page limit if you need one.
- A DynamoDB key is compared as JSON text. An `ExclusiveStartKey` in your own request is not compared.
- Some list functions reject an immediate repeat themselves and return no page. KMS uses `error.InvalidMarker` for this.
- Do not use `aws.Pages` where a repeated token is normal, such as `nextForwardToken` in CloudWatch Logs `GetLogEvents`, or where the result has no token, such as Kinesis `listStreams`.

### Passing tokens yourself

The list functions work as before. Pass the token from one page to the next request, and keep it alive if you release the page's arena.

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

Examples: [client/pages.zig](../example/client/pages.zig), [dynamodb/query_pages.zig](../example/dynamodb/query_pages.zig), [dynamodb/scan_pages.zig](../example/dynamodb/scan_pages.zig)

## Waiting for a state

Some calls return before AWS has finished, such as creating a table. These functions repeat a read until the state is reached:

```zig
try aws.dynamodb.waitForTable(&client, "Orders", .active, .{});
try aws.ec2.waitForInstances(&client, &.{"i-0123456789abcdef0"}, .running, .{ .max_wait_ms = 120_000 });
```

`waitForTable` waits for `.active` or `.deleted`, and `waitForInstances` for `.running`, `.stopped` or `.terminated` in every instance.

| Option | Default | Meaning |
| --- | --- | --- |
| `min_delay_ms` | 2 seconds | The first delay, and the shortest one |
| `max_delay_ms` | 30 seconds | The longest delay. Delays are random, and their upper bound doubles after each check |
| `max_wait_ms` | 5 minutes | The whole wait, including a request in progress. A check of your own should send one request, because each request may take all the time that is left |

| Error | Cause |
| --- | --- |
| `error.WaitTimeout` | The limit was reached. This can come up to `min_delay_ms` early, when no further check fits |
| `error.WaitFailed` | The resource moved to a state that does not lead to the target, such as `terminated` while waiting for `.running` |
| `error.Canceled` | The task was canceled. No further request is sent |
| `error.Aws` and others | A check failed after its usual [retries](#retries) |

For anything else, write a check and pass it to `aws.wait.until`. It returns `!aws.wait.Status`, which is `.waiting`, `.ready` or `.failed`:

```zig
fn backupStatus(arn: []const u8, c: *aws.Client, arena: std.mem.Allocator) !aws.wait.Status {
    const backup = try aws.dynamodb.describeBackup(c, arena, arn);
    return if (std.mem.eql(u8, backup.BackupStatus, "AVAILABLE")) .ready else .waiting;
}
```

```zig
try aws.wait.until(&client, .{}, backup_arn, backupStatus);
```

The arena is freed after every check, so a wait keeps no memory from earlier ones. A wait uses its client until it returns. Use a `client.share()` for other requests in the meantime.

Examples: [client/wait.zig](../example/client/wait.zig), [dynamodb/wait_for_table.zig](../example/dynamodb/wait_for_table.zig), [ec2/wait_for_instances.zig](../example/ec2/wait_for_instances.zig)

## Bedrock streams

`bedrock.converseStream` and `bedrock.invokeModelWithResponseStream` return the answer while the model is still writing it. `next` waits for one event:

```zig
var stream = try aws.bedrock.converseStream(&client, a, "amazon.nova-lite-v1:0", .{
    .messages = .{.{ .role = "user", .content = .{.{ .text = "Hello" }} }},
});
defer stream.deinit();
var arena = std.heap.ArenaAllocator.init(gpa);
defer arena.deinit();
while (try stream.next(arena.allocator())) |event| {
    std.debug.print("{s}: {f}\n", .{ event.type, std.json.fmt(event.data, .{}) });
    _ = arena.reset(.retain_capacity);
}
```

`event.type` is the name AWS gives the event, such as `contentBlockDelta` or `messageStop`, and `event.data` is its JSON. Ignore names you do not know, because AWS can add some. `invokeModelWithResponseStream` returns `chunk` events, whose JSON has the model's own format.

An event belongs to the allocator passed to `next`. With an arena reset per event, memory use depends on the largest event and not on the length of the answer.

**End and errors.** `null` means that the whole answer arrived. Everything else is an error, and later calls repeat it:

| Error | Cause |
| --- | --- |
| `error.Aws` | AWS rejected the request, or reported a failure inside the stream. See `client.last_aws_error`. For a failure inside the stream, `status` is the one AWS documents for that exception, or 500 |
| `error.UnexpectedEndOfStream` | The stream was cut off, or ended without its last event |
| `error.EventChecksumMismatch`, `error.InvalidEventStream` | The data was damaged |
| `error.AwsTimeout`, `error.AwsDeadlineExceeded` | See the limits below |

Events you already received stay valid. A stream is never sent again, not even after a failure, because AWS bills each inference.

**Limits.** `attempt_ms` limits each wait: for the answer to start, and then for each event. A long answer can therefore take longer than `attempt_ms`. Time you spend between two calls to `next` does not count. `total_ms` limits the whole stream from the call that opens it, including your own work between events. Both are read when the stream opens.

**Client use.** An open stream holds a connection and one of the client's [request slots](#parallel-requests) until it ends or fails, or until `deinit`. Do not move the client or use it for another request before `deinit`. Use a `client.share()` for requests in the meantime. `deinit` can be called at any time. It closes the connection of an unfinished stream, without waiting for the rest.

Examples: [bedrock/converse_stream.zig](../example/bedrock/converse_stream.zig), [bedrock/invoke_model_with_response_stream.zig](../example/bedrock/invoke_model_with_response_stream.zig)

## Typed requests

`aws.typed.call` takes an operation, which selects the request and response types at compile time. A misspelled, missing or badly typed field is a compile error.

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

| Service | Operations |
| --- | --- |
| DynamoDB | `.dynamo_get`, `.dynamo_put`, `.dynamo_update`, `.dynamo_delete` |
| SQS | `.sqs_send`, `.sqs_receive`, `.sqs_delete` |
| S3 | `.s3_get`, `.s3_put`, `.s3_head`, `.s3_delete`, `.s3_list` |
| STS | `.sts_get_caller_identity`, `.sts_assume_role` |
| Lambda | `.lambda_invoke`, `.lambda_get_configuration`, `.lambda_list` |

Name the types with `aws.typed.Request` and `aws.typed.Response`, for example to build a request in one place and send it in another:

```zig
const request: aws.typed.Request(.lambda_invoke) = .{
    .FunctionName = "resize-image",
    .Payload = "{\"key\":\"photo.jpg\"}",
    .options = .{ .Qualifier = "live" },
};
const reply: aws.typed.Response(.lambda_invoke) = try aws.typed.call(&client, a, .lambda_invoke, request);
if (reply.FunctionError) |kind| std.debug.print("{s}: {s}\n", .{ kind, reply.Payload });
```

The request borrows its maps and slices, and the response belongs to the allocator you pass. DynamoDB numbers stay strings and binary values stay base64 strings, as they are on the wire.

Each operation sends the same request as the function in its service module, such as `aws.lambda.invoke`, with the same checks and [retries](#retries). Both ways remain available. For operations that are not in the table, call the service module.

Examples: [typed/dynamodb.zig](../example/typed/dynamodb.zig), [typed/sqs.zig](../example/typed/sqs.zig), [typed/s3.zig](../example/typed/s3.zig), [typed/sts.zig](../example/typed/sts.zig), [typed/lambda.zig](../example/typed/lambda.zig)

### Calls without fixed types

Most functions have fixed parameter types, so the compiler checks their arguments. These take `anytype`:

| Functions | What you pass | What is checked |
| --- | --- | --- |
| `dynamodb.getItem`, `dynamodb.putItem`, `dynamodb.updateItem`, `dynamodb.deleteItem` | A struct with AWS field names, or a `std.json.Value` | Nothing. Use `aws.typed` or a [typed table](#typed-dynamodb-tables) instead for compile-time checks |
| `dynamodb.query`, `dynamodb.scan`, `dynamodb.queryPages`, `dynamodb.scanPages`, `dynamodb.batchGetItem` | The same | Nothing. There is no typed version yet |
| `bedrock.converse`, `bedrock.invokeModel`, `bedrock.converseStream`, `bedrock.invokeModelWithResponseStream` | The request that your model expects | Nothing. There is no typed version yet |
| `Client.json`, `Client.jsonAt` | Your own request type | Nothing |
| `kms.encrypt`, `kms.decrypt` | The encryption context as a struct of strings, or `null` | Nothing |
| `dynamodb.mapper.marshal` | Your own struct | Field types and values, when it runs |
| `TypedTable.update`, `TypedTable.delete` | Fields of your item | Names and types, at compile time |
| `aws.Pages`, `aws.wait.until` | A function | Its signature, at compile time |
| `sigv4.canonicalHeaders`, `sigv4.authorization` | Header names and values | Header names and values, when it runs |

With an unchecked call, AWS rejects a misspelled required field, but it can ignore an optional one.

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

### Typed DynamoDB tables

`aws.dynamodb.TypedTable` reads and writes the items of one table as a struct. Name the fields that form its key:

```zig
const Order = struct {
    customer: []const u8,
    number: u32,
    stage: enum { new, paid } = .new,
    note: ?[]const u8 = null,
};
const Orders = aws.dynamodb.TypedTable(Order, .{ .partition_key = "customer", .sort_key = "number" });

const orders: Orders = .{ .client = &client, .name = "Orders" };
const key: Orders.Key = .{ .customer = "c-1", .number = 7 };

try orders.create(a, .{ .customer = "c-1", .number = 7 });
try orders.update(a, key, .{ .stage = .paid }, .{ .stage = .new });
if (try orders.get(a, key, .{ .consistent = true })) |order| std.debug.print("{t}\n", .{order.stage});
try orders.delete(a, key, .{});
```

| Call | Effect | `error.ConditionFailed` |
| --- | --- | --- |
| `get` | Returns the item, or `null` | Never |
| `create` | Adds a new item | The key is taken |
| `update` | Sets the given fields and keeps the others | The item is missing, or an expected value differs |
| `delete` | Removes the item | The item is missing, or an expected value differs |

The last argument of `update` and `delete` lists the values you expect the item to have. Pass `.{}` to require only that the item exists. A missing attribute counts as the value that `get` gives it, which is the default of its field or `null`.

- A wrong field name or type, a missing key field and a change to a key field are compile errors. Keys can be strings, integers, enums, `mapper.Number` or `mapper.Binary`.
- Values are converted [as described above](#mapping-structs-to-dynamodb-items), but `get` ignores attributes that the struct does not have.
- A nested struct or list is written and compared as a whole. If the stored one has attributes that your struct lacks, changing it removes them, and expecting it returns `error.ConditionFailed`.
- In `update` and `delete`, name the type of a struct value, such as `mapper.Number{ .text = "1.5" }`.
- Every write is sent once. If its response is lost, read the item before you try again.
- The arena passed to each call owns the request and the result. The client and the table name are borrowed.

For queries, scans and other expressions, use `aws.dynamodb.query`, `scan` and `updateItem`.

Example: [dynamodb/crud.zig](../example/dynamodb/crud.zig)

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
- **Bedrock** takes an unescaped model ID and a request struct, and returns `std.json.Value`. To read the answer as it is generated, see [Bedrock streams](#bedrock-streams). Inference is billed.
- **Lambda** `invoke` returns normally even when the function fails, so check `FunctionError` before using `Payload`. A synchronous call can run for up to 30 minutes, but an attempt stops after 30 seconds by default, and the function can keep running after `error.AwsTimeout`. Call it through a [share](#parallel-requests) whose `timeout_policy.attempt_ms` is above the function's timeout, so the client's other calls keep their limits. For long jobs, prefer `.InvocationType = .Event`, which returns once the event is queued.
- **KMS** `encrypt` accepts 1 to 4096 bytes and returns raw ciphertext. `decrypt` takes that ciphertext, the original encryption context or `null`, and the key ARN you trust. The context is not secret, so keep sensitive values out of it. Wipe plaintext with `std.crypto.secureZero` after use.
- **SQS** FIFO queues need a `MessageGroupId`, and a `MessageDeduplicationId` unless the queue uses content-based deduplication. If processing takes longer than the visibility timeout, extend it with `changeMessageVisibility` and the latest receipt handle.
- **BCM Data Exports** always uses the global endpoint in `us-east-1`.
