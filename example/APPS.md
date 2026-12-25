# Three CLI applications

[한국어](APPS.ko.md) · [Configuration](README.md)

From the checkout, generate independent projects with Zig 0.17.1 available.

```sh
python3 example/new_app.py s3/file_roundtrip ../files
python3 example/new_app.py sqs/worker ../worker
python3 example/new_app.py dynamodb/crud ../items
for app in files worker items; do (cd ../"$app" && zig build run); done
```

These commands only print usage. The commands below make live requests and can incur charges or delete data. Use disposable resources and review src/operation.zig first.

**Ownership.** Client.initFromEnv(init) borrows environment strings. Use a client for one request at a time, or give each concurrent task its own client.share(), and defer client.deinit(). Strings, JSON and slices returned by service calls borrow the supplied arena. Copy retained values before resetting it. On error.Aws inspect client.last_error before another call. Never log secrets or message bodies.

## [S3](s3/file_roundtrip.zig)

Run `zig build run -- --live BUCKET INPUT OUTPUT` from files. Use an unversioned bucket and files under 8 MiB.

| Function | Inputs and result | Recovery |
|---|---|---|
| Bucket.init | Client, allocator and regional bucket name → bucket borrowing client | Check name and region on InvalidBucket |
| putBytes | Key, bytes and once=true → void | PreconditionFailed means the key exists. Leave it intact |
| getVerifiedObject | Key and expected bytes → matching downloaded bytes | ObjectMismatch discards output. Recheck the source and key |
| deleteObject | Temporary key → void | If cleanup fails, inspect the printed key and ownership before deleting it |

PathAlreadyExists preserves the destination. Choose a new path. A timeout after upload can leave a temporary object.

## [SQS](sqs/worker.zig)

Run `zig build run -- --live jobs 10` from worker. Use a test queue with a ping message.

| Function | Inputs and result | Recovery |
|---|---|---|
| getQueueUrl | Queue name → URL | Check account, region and name on QueueDoesNotExist |
| processOne | Freeing allocator, single-message Receive and handler → empty, processed or retry | Handler failure leaves the message for redelivery. Delete errors propagate |
| handle | Poll arena and Message → void on success | Replace the ping handler with idempotent work. Copy retained fields before returning |

Each poll frees its arena. Set visibility longer than processing and configure a dead-letter queue. After a timeout check the durable job record before applying side effects again.

## [DynamoDB](dynamodb/crud.zig)

Run `zig build run -- --live Example demo-42` from items. Use a table with only a string partition key pk.

| Function | Inputs and result | Recovery |
|---|---|---|
| putItem | Table, item and absence condition → Write | The app maps a failed condition to KeyAlreadyExists. Choose another key |
| getItem | Table, key and ConsistentRead → optional Item in Get | Re-read after an ambiguous write before retrying |
| stringAttribute | Item and name → borrowed string or null | ExpectedStringAttribute means the stored type differs |
| updateItem | Key, owner and stage predicate, new stage → Write with ALL_NEW attributes | On ConditionalCheckFailedException re-read and reconcile |
| deleteItem | Key, owner and final stage condition → Write | Never drop the condition to force cleanup |

**Retry policy.** GetObject, GetQueueUrl and GetItem allow three total attempts for HTTP 429, 5xx, ThrottlingException, lost connections and AwsTimeout. Writes and deletes are sent once. Avoid blindly repeating them. See [retries](../docs/client.md#retries). If an update timed out, read demoOwner and demoStage consistently. Only continue cleanup for the same owner and completed stage.
