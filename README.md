# zig-aws-lib

English · [한국어](README.ko.md)

An AWS client built with the Zig 0.17.1 standard library. The package is called `zig_aws_lib` and exports the `aws` module. No AWS CLI or third-party packages are required.

[Application APIs and error recovery](example/APPS.md)

Run `zig build resilience` at the repository root for [local fault injection](tests/integration/resilience.py). Check three attempts on 503 reads, recovery after 429, one delete attempt, cyclic S3 tokens and allocation cleanup across 32 SQS polls. The test client sets a one-second attempt limit.

Configure `client.retry_policy` with `max_attempts`, `base_delay_ms`, `max_delay_ms` and `max_elapsed_ms` to bound retries and jittered exponential delays. Unsafe operations remain single-attempt. Optional `now_ms`, `sleep_ms`, `random` callbacks and `context` allow deterministic tests; keep the context alive while the client uses it. See `zig build example-client-retry-policy`. The resilience fixture uses local HTTP fault injection, distinct from the official AWS Emulator service tests.

`max_elapsed_ms` limits when another retry can start; it does not limit an in-flight request. Set `client.timeout_policy.attempt_ms` for each attempt and `total_ms` for the whole request including backoff and credential lookup. Null preserves the existing attempt defaults (30 seconds, or 130 for S3 and Bedrock) and leaves the total unlimited. An attempt limit returns `error.AwsTimeout`; the total limit returns `error.AwsDeadlineExceeded`; caller cancellation propagates as `error.Canceled`. The serial client may be reused after the canceled request has finished. The [example](example/client/timeouts.zig) configures both limits; `zig build timeouts` exercises local delays, interrupted reads, cancellation, and reuse without an AWS account. Official AWS Emulator validation remains separate under `zig build services`.

`Bucket.getObjectToWriter` streams an S3 response to a caller-owned `std.Io.Writer`, flushing but not closing it; supply a byte limit and keep the writer alive until the request returns. Raw `Client.request` offers `response_writer`, `response_limit` and `error_limit`; the default success and error limits are each 8 MiB. Buffered responses remain available. An oversized response returns `error.StreamTooLong`, an incomplete fixed-length response returns `error.UnexpectedEndOfStream`, and a writer failure propagates. Once output begins the request will not be replayed, so callers must discard partial output on failure. See [the example](example/s3/get_object_to_writer.zig) and run `zig build streaming` for local HTTP boundary and mutation checks.

`Bucket.downloadVerifiedFile` streams into a temporary file in the destination directory and atomically links it only after checking SHA-256 and syncing the file. It never replaces an existing destination. Temporary-file removal is best effort if the filesystem refuses deletion. By default it requires S3's full-object SHA-256 response checksum; set `expected_sha256` to a trusted full-object digest when that header is unavailable. Composite checksums are not treated as full-object checksums. `max_bytes` bounds the download; directory, destination, and key remain borrowed for the call. See the [standalone example](example/s3/download_file.zig) and the [S3 GetObject checksum documentation](https://docs.aws.amazon.com/AmazonS3/latest/API/API_GetObject.html). `zig build download` tests local HTTP failures, cancellation, cleanup and POSIX file-size-limit errors; official AWS Emulator checks run separately in `zig build services`.

`aws.typed.Request(op)`, `Response(op)` and `call` select request and response types at compile time for DynamoDB item CRUD and SQS send, receive and delete. DynamoDB `AttributeValue` uses tagged wire values: numbers remain strings and binary values are base64 strings. Request maps and slices are borrowed; decoded responses belong to the supplied allocator. Existing low-level `dynamodb` and `sqs` calls remain available. The [DynamoDB](example/typed/dynamodb.zig) and [SQS](example/typed/sqs.zig) examples show both typed operations; `zig build typed-api` verifies JSON fields, compile-time mistakes and an action mutation with local HTTP, separately from official AWS Emulator checks.

`aws.dynamodb.mapper.marshal` and `unmarshal` convert Zig structs and typed DynamoDB attribute maps. Byte slices map to UTF-8 strings; wrap binary bytes in `mapper.Binary` and exact decimal strings in `mapper.Number`. Integers, finite floats, booleans, enums, optional values, nested structs, lists and fixed arrays are supported. Nesting is limited to 32 levels; pointers other than ordinary slices and sentinel-terminated slices are unsupported. Values must satisfy DynamoDB's 38-digit precision and numeric range; integer decoding additionally requires a base-10 integer representation and checks the target type's range. Missing required fields and unknown attributes fail; `.ignore_unknown_fields = true` allows unknown attributes, and missing optional or defaulted fields use their defaults. Use an arena allocator and keep it alive for the returned maps or structs; it owns all copied and decoded data, including on allocation failure. [The offline example](example/dynamodb/map_struct.zig) shows a round trip; `zig build services` also verifies a typed round trip against AWS Emulator.

Client.initConfigured(gpa, io, .{ .env = init.environ_map, .chain = &chain }) checks explicit credentials first, then the supplied environment, then an ordered aws.CredentialChain. Only MissingCredentials permits fallback. Partial keys fail before a request. Keep inputs alive and use one chain per serial client. Run zig build example-credentials-provider with dummy keys.

Load static profiles with aws.SharedProfile.load.
Share CredentialCache with a thread-safe allocator and one Binding per serial client. Keep the source alive and release clients and bindings before the cache. Resolve refreshes within 60 seconds of expiry by default. Failed refreshes propagate instead of serving stale keys. The example uses a local clock and dummy credentials. `zig build example-credentials-cache`

Use RoleProvider.init with a dedicated regional STS client and an environment map. Supports AWS_ROLE_ARN with AWS_WEB_IDENTITY_TOKEN_FILE, or config role_arn with source_profile or web_identity_token_file. Tokens reload on resolution. Keep the source alive and wrap it in CredentialCache for reuse. This example runs offline. `zig build example-credentials-role`

ContainerProvider.init(gpa, env) accepts ECS relative paths or EKS full URIs over HTTP on 169.254.170.2, 169.254.170.23 and [fd00:ec2::23]. Token files (16 KiB) reload on refresh. No redirects, 2 s HTTP deadline, 64 KiB response. Keep env alive and use keys before refresh or deinit. Offline demo. `zig build example-credentials-container`

Opt in to EC2 with ImdsProvider.init(gpa, env). IMDSv2 only, 2 s per request, one retry on 401. Keep env alive and consume keys before refresh or deinit. The demo sets AWS_EC2_METADATA_DISABLED=true. `zig build example-credentials-imds`

SsoProvider.init(gpa, .{ .env = env }) reads AWS_PROFILE and the CLI login cache. Named sessions refresh in memory only. Legacy cache expiry or SsoLoginRequired needs a new CLI login. Retry SsoRefreshFailed later. Keep env alive, use keys before refresh or deinit. Offline demo. `zig build example-credentials-sso`

## Pin and verify a build

Use Zig 0.17.1 and review [compatibility and changes](CHANGELOG.md). Run this at the Git checkout root. It packages the HEAD commit, excludes uncommitted edits and verifies hash rejection and a clean consumer build over localhost. It does not publish anything.

```sh
zig build release-check
```

Keep the archive under zig-out/COMMIT/ and its printed package hash. In your consumer, replace COMMIT with the full commit ID and commit both URL and hash in build.zig.zon. Repository access is required. For a local file install, repeat zig fetch with the same file on each new machine.

```sh
zig fetch --save=zig_aws_lib "git+https://github.com/companyjupiter/zig-aws-lib.git#COMMIT"
```

## Use the library in your app

The [SQS CLI](example/application/src/main.zig) reads the region and credentials from the environment and resolves a queue name to its URL and visibility timeout. Generate a separate project from any file in the [service index](example/README.md).

```sh
python3 example/new_app.py dynamodb/get_item ../lookup
cd ../lookup
zig build run
```

The default run prints usage. Read the [configuration and safety notes](example/README.md) before making requests.

## Make a first request from environment settings

Generated apps and the [SQS CLI](example/application/src/main.zig) share this initializer. The following program makes a live AWS STS request and prints the account ID.

```zig
const std = @import("std");
const aws = @import("aws");

pub fn main(init: std.process.Init) !void {
    var client = try aws.Client.initFromEnv(init);
    defer client.deinit();
    const identity = try aws.sts.getCallerIdentity(&client, init.arena.allocator());
    std.debug.print("Account {s}\n", .{identity.account});
}
```

AWS_REGION takes precedence over AWS_DEFAULT_REGION. Missing both returns MissingRegion. Set AWS_ACCESS_KEY_ID and AWS_SECRET_ACCESS_KEY to avoid MissingCredentials. Include AWS_SESSION_TOKEN for temporary credentials. The client borrows these environment entries until deinit. Keep them unchanged. This initializer does not load profiles or refresh credentials.

## Run an example

With repository read access, clone the project and pick a command from the [example index](example/README.md).

```sh
git clone https://github.com/companyjupiter/zig-aws-lib.git
cd zig-aws-lib
zig build example-s3-put-object
zig build example-dynamodb-get-item
zig build examples  # all examples
```

Service examples stop at the credential check. Signing examples use dummy credentials locally. After cloning, the examples need no network access or AWS account. Run the full suite from the repository root.

```sh
zig build test
```

## Add the library to a project

From the project root, install a local archive with the following command.

```sh
zig fetch --save=zig_aws_lib /path/to/zig-aws-lib-0.3.0-dev.tar.gz
```

The archive contains build.zig and build.zig.zon at the package root. If you unpack it, use an empty directory. For a local checkout named zig-aws-lib next to your project, use this dependency in build.zig.zon.

```zig
.dependencies = .{
    .zig_aws_lib = .{ .path = "../zig-aws-lib" },
},
```

Connect the module in your build.zig.

```zig
const dep = b.dependency("zig_aws_lib", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("aws", dep.module("aws"));
```

Then import it in your source.

```zig
const aws = @import("aws");
```

## Upload text to S3

Pass a configured client and an arena allocator. This function writes to S3 and refuses to overwrite an existing key. Use the bucket's region.

```zig
const std = @import("std");
const aws = @import("aws");

pub fn uploadHello(client: *aws.Client, a: std.mem.Allocator, name: []const u8) !void {
    const bucket = try aws.s3.Bucket.init(client, a, name);
    try bucket.putBytes(a, "hello.txt", "Hello, Zig!", .{ .once = true });
}
```

`putBytes` takes a string or binary slice (`[]const u8`) and computes SHA-256. Keep the bytes unchanged until the call returns. Both upload methods support `.encryption` and `.mtime` and allow overwrites by default.

## Process SQS messages

Use a queue in the same region as your configured client. This code receives live messages and deletes each one only after your application’s `processJob` succeeds. An empty poll returns an empty slice.

```zig
const url = try aws.sqs.getQueueUrl(&client, a, "jobs");
const messages = try aws.sqs.receiveMessage(&client, a, .{
    .QueueUrl = url,
    .WaitTimeSeconds = 10,
    .MaxNumberOfMessages = 5,
});
for (messages) |message| {
    try processJob(message.Body);
    try aws.sqs.deleteMessage(&client, a, url, message.ReceiptHandle);
}
```

For FIFO sends, supply `MessageGroupId` and, when needed, `MessageDeduplicationId`. Use the latest `ReceiptHandle` with `changeMessageVisibility` for longer jobs. Send, receive, delete and visibility changes are never replayed automatically. Run `zig build example-sqs-receive-message` for an offline example.

## Source layout

[src/root.zig](src/root.zig) exports the public API. [Core](src/core) contains the client, credentials and signing. [Protocol](src/protocol) handles JSON, Query and XML. Each [service](src/services) exposes its API through root.zig.

[Operation definitions](src/core/operations.zig) group the signing name, protocol and endpoint by service. Append a new ID to `Operation` and bind it once in the appropriate service. The compiler rejects missing and duplicate bindings. The default request is a single POST. Override `method` for other verbs, `action` for a different AWS operation name and `retry` only for a replay-safe read.

## Supported operations

| Module | Operations |
| --- | --- |
| [s3](src/services/s3/root.zig) | Try the [file round trip](example/s3/file_roundtrip.zig) with a separate output path. Inspect bucket and object tags. List buckets and inspect location and versioning. List, read, inspect checksums, upload bytes or files, delete and presign downloads or uploads for general-purpose buckets. Supports SSE-S3 and SSE-KMS. |
| [lambda](src/services/lambda/root.zig) | Inspect event source mappings and batch settings. Manage function tags and report team ownership. List versions and aliases and inspect the primary version of an alias. List functions using NextMarker and read configuration metadata by name or ARN. |
| [cloudwatch](src/services/cloudwatch/root.zig) | Enable and disable alarm actions. Manage dashboards and report widget counts. Create, update, inspect and delete fixed-threshold metric alarms. Publish scalar custom metrics and list metrics using NextToken. |
| [eventbridge](src/services/eventbridge/root.zig) | Find rules by target across event buses. Manage rules and inspect target metadata. Create, describe and delete custom buses, publish events and inspect individual failures |
| [cloudwatchlogs](src/services/cloudwatchlogs/root.zig) | Search events across log streams. Inspect log filters and test sample messages. Set or remove retention policies. List groups and streams with pagination and delete streams. Create and delete groups, create streams, write and read log events |
| [kinesis](src/services/kinesis/root.zig) | Manage enhanced fan-out consumers. Write raw records in batches. Add, list and remove stream tags. List streams and shards and inspect retention. Create, describe and delete streams, write records and read from shard iterators. Pass the last shard ID to `describeStreamPage` as `ExclusiveStartShardId` while `HasMoreShards` is true. Set `Limit` to 1–10,000 or omit it. |
| [stepfunctions](src/services/stepfunctions/root.zig) | Read paginated execution history without payloads. List state machines and Standard workflow executions. Create, describe and delete state machines, start and inspect executions |
| [ecr](src/services/ecr/root.zig) | Manage resource tags. Report image tags and registry scanning rules. Create, describe and delete empty repositories, list image IDs |
| [codebuild](src/services/codebuild/root.zig) | Summarize regional build history. Start builds and report build statuses and missing IDs. Create, list, batch read and delete build projects |
| [cognito](src/services/cognito/root.zig) | Inspect app client settings without printing secrets. Create, list, describe and delete Cognito user pools |
| [ecs](src/services/ecs/root.zig) | Manage resource tags. Inspect service capacity and task counts. Create, list, describe and delete ECS clusters |
| [glue](src/services/glue/root.zig) | Inspect table version history. Inspect table schemas and count partitions. Create, get, list and delete Glue Data Catalog databases |
| [athena](src/services/athena/root.zig) | Save, update and delete named queries. Inspect saved queries by workgroup. Create, get, list and delete Athena workgroups |
| [acm](src/services/acm/root.zig) | Inspect and manage certificate tags. Request, describe, list and delete ACM certificates |
| [rekognition](src/services/rekognition/root.zig) | Create, describe, list and delete Rekognition collections |
| [transcribe](src/services/transcribe/root.zig) | Create, get, list and delete custom vocabularies |
| [translate](src/services/translate/root.zig) | Translate text and list supported languages and custom terminologies |
| [comprehend](src/services/comprehend/root.zig) | Detect dominant languages, sentiment, key phrases and entities in text |
| [cloudtrail](src/services/cloudtrail/root.zig) | Inspect trail logging and event selectors. List and describe trails and look up events with filters and pagination |
| [tagging](src/services/tagging/root.zig) | Find resources by tag and list tag keys and values |
| [config](src/services/config/root.zig) | Inspect recorder status and S3 delivery channels. Put, describe and delete AWS Config managed rules |
| [sagemaker](src/services/sagemaker/root.zig) | Create, describe, list and delete SageMaker models |
| [firehose](src/services/firehose/root.zig) | Submit batches and inspect per-record results. Manage delivery stream tags. Manage S3 delivery streams and send binary records |
| [cloudmap](src/services/cloudmap/root.zig) | Count registered instances by service and namespace. Manage HTTP namespaces and inspect asynchronous Cloud Map operations |
| [codecommit](src/services/codecommit/root.zig) | Batch repository metadata lookups. Inspect branches and their latest commits. Create, inspect, list and delete CodeCommit repositories |
| [codedeploy](src/services/codedeploy/root.zig) | Create, get, list and delete CodeDeploy applications |
| [codepipeline](src/services/codepipeline/root.zig) | List pipelines and manage custom action types |
| [servicecatalog](src/services/servicecatalog/root.zig) | Create, describe, list and delete Service Catalog portfolios |
| [personalize](src/services/personalize/root.zig) | Create, describe, list and delete Personalize dataset groups |
| [appstream](src/services/appstream/root.zig) | Create, describe, update and delete AppStream stacks |
| [route53resolver](src/services/route53resolver/root.zig) | Create SYSTEM rules and get, list and delete Route 53 Resolver rules |
| [dax](src/services/dax/root.zig) | Manage DAX parameter groups and read or change cache settings |
| [workspaces](src/services/workspaces/root.zig) | Create, inspect and delete WorkSpaces IP access control groups and replace rules |
| [redshiftserverless](src/services/redshiftserverless/root.zig) | Create, get, list and delete Redshift Serverless namespaces and workgroups |
| [redshiftdata](src/services/redshiftdata/root.zig) | Run SQL, inspect and list statements and page through Redshift Data API results |
| [applicationautoscaling](src/services/applicationautoscaling/root.zig) | Register, describe and deregister Application Auto Scaling targets |
| [cognitoidentity](src/services/cognitoidentity/root.zig) | Create, describe, list and delete Cognito identity pools with guest access disabled by default |
| [emr](src/services/emr/root.zig) | Create, describe, list and delete EMR security configurations |
| [ssoadmin](src/services/ssoadmin/root.zig) | List IAM Identity Center instances and manage permission sets |
| [identitystore](src/services/identitystore/root.zig) | Create, describe, list and delete IAM Identity Store groups |
| [transfer](src/services/transfer/root.zig) | Create SFTP servers and describe, list and delete Transfer Family servers |
| [dms](src/services/dms/root.zig) | Create S3 target endpoints, list and delete endpoints and inspect replication instances and tasks |
| [servicequotas](src/services/servicequotas/root.zig) | List services and inspect applied and default service quotas |
| [bcmdataexports](src/services/bcmdataexports/root.zig) | List Data Exports tables and inspect column schemas and table properties. Requests use the AWS global endpoint in us-east-1. |
| [pricing](src/services/pricing/root.zig) | Query services, attribute values and filtered price list JSON using a Pricing region such as us-east-1 |
| [textract](src/services/textract/root.zig) | Create, get, list, update and delete Textract query adapters |
| [wafv2](src/services/wafv2/root.zig) | Manage WAF v2 IP sets with optimistic locking |
| [networkfirewall](src/services/networkfirewall/root.zig) | Create, describe, list and delete Network Firewall policies |
| [datasync](src/services/datasync/root.zig) | Create, describe, list and delete DataSync S3 locations |
| [fsx](src/services/fsx/root.zig) | Create FSx for Lustre SCRATCH_2 file systems, describe and delete file systems. Supply the same ClientRequestToken when retrying a create or delete call, otherwise each call generates a fresh token. |
| [directconnect](src/services/directconnect/root.zig) | Manage Direct Connect gateways and inspect locations, connections and virtual interfaces |
| [globalaccelerator](src/services/globalaccelerator/root.zig) | Create, describe, list and delete standard accelerators |
| [budgets](src/services/budgets/root.zig) | Create monthly cost budgets, inspect limits and actual spend, list and delete budgets |
| [codeconnections](src/services/codeconnections/root.zig) | Create, inspect, filter and delete connections to source providers |
| [directoryservice](src/services/directoryservice/root.zig) | Inspect directory inventory, account limits and log subscriptions |
| [autoscalingplans](src/services/autoscalingplans/root.zig) | Create target tracking plans using predefined metrics, list plans and resources, and delete a plan version |
| [ecrpublic](src/services/ecrpublic/root.zig) | Create and inspect public repositories, describe images and delete empty repositories |
| [rds](src/services/rds/root.zig) | Compare versions with parameter group families. Check DB subnet group membership. Inspect DB parameter groups and user overrides. Paginate DB instances, clusters and instance snapshots |
| [elasticache](src/services/elasticache/root.zig) | Inspect parameter groups and common settings. List cache clusters, replication groups and subnet groups by page |
| [cloudformation](src/services/cloudformation/root.zig) | Inspect individual stack resources and status reasons. Inspect stacks, resources and deployment events with pagination |
| [elasticbeanstalk](src/services/elasticbeanstalk/root.zig) | Match environments with available solution stacks. Inspect applications, versions and deployment environments |
| [ses](src/services/ses/root.zig) | Check sender verification without sending email. Create, inspect, list and remove templates and read regional sending quotas |
| [route53](src/services/route53/root.zig) | Read hosted zone and health check tags. Read hosted zones, record sets and alias targets using compound cursors |
| [cloudfront](src/services/cloudfront/root.zig) | Inspect invalidation history and paths. Inspect distributions, default cache behaviors and cache policies |
| [apigatewayv2](src/services/apigatewayv2/root.zig) | Inspect integration settings by route. Inspect HTTP and WebSocket APIs, routes and stages |
| [opensearch](src/services/opensearch/root.zig) | Inspect OpenSearch domains, data nodes and engine versions |
| [kinesisvideo](src/services/kinesisvideo/root.zig) | Manage video stream tags. Inspect video stream retention and discover media endpoints |
| [backup](src/services/backup/root.zig) | Inspect AWS Backup vaults, locks and recovery points |
| [efs](src/services/efs/root.zig) | Inspect EFS storage usage, mount targets and access points |
| [scheduler](src/services/scheduler/root.zig) | Read schedule timing and target metadata. Inspect EventBridge Scheduler groups and schedules |
| [schemas](src/services/schemas/root.zig) | Inspect version history and definitions. Inspect EventBridge schema registries and schema version counts |
| [iot](src/services/iot/root.zig) | Inspect IoT Core things and count attached principals |
| [xray](src/services/xray/root.zig) | Review X-Ray groups, insight notifications and sampling rules |
| [resourcegroups](src/services/resourcegroups/root.zig) | Count resources by group and resource type |
| [eks](src/services/eks/root.zig) | Report EKS versions, status and managed node groups |
| [batch](src/services/batch/root.zig) | Review AWS Batch queues, compute environments and job definitions |
| [appconfig](src/services/appconfig/root.zig) | Inspect AppConfig environments and configuration profiles |
| [autoscaling](src/services/autoscaling/root.zig) | Inspect scheduled capacity changes. Inspect EC2 Auto Scaling capacity, policies and activities |
| [elbv2](src/services/elbv2/root.zig) | Check target health and failure reasons. Inspect load balancers, listeners and target groups |
| [redshift](src/services/redshift/root.zig) | Inspect provisioned clusters, parameter families and subnet groups. |
| [apigateway](src/services/apigateway/root.zig) | Inspect API Gateway REST APIs and resource paths. |
| [codeartifact](src/services/codeartifact/root.zig) | Inspect package domains, repositories and upstreams. |
| [dynamodbstreams](src/services/dynamodbstreams/root.zig) | Read shard events from a checkpoint. List table change streams and inspect shard metadata. |
| [kafka](src/services/kafka/root.zig) | Read broker configuration revisions. Inspect Amazon MSK Kafka versions and broker configurations. |
| [organizations](src/services/organizations/root.zig) | Check organization membership and management account identity. |
| [account](src/services/account/root.zig) | Review account state and region opt-in status. |
| [polly](src/services/polly/root.zig) | Match Polly voices and pronunciation lexicons by language. |
| [guardduty](src/services/guardduty/root.zig) | Review detector status and finding publication frequency. |
| [macie2](src/services/macie2/root.zig) | Check Macie session and automated discovery status. |
| [securityhub](src/services/securityhub/root.zig) | Inspect Security Hub CSPM settings and standard subscriptions. |
| [accessanalyzer](src/services/accessanalyzer/root.zig) | Check regional IAM Access Analyzer status. |
| [resourceexplorer2](src/services/resourceexplorer2/root.zig) | Inspect regional index state and views. |
| [computeoptimizer](src/services/computeoptimizer/root.zig) | Review Compute Optimizer enrollment and recommendations. |
| [savingsplans](src/services/savingsplans/root.zig) | List Savings Plans and match active plans to offerings. |
| [sns](src/services/sns/root.zig) | Review subscription confirmation and raw delivery settings. Subscribe endpoints, list topic subscriptions and unsubscribe. Create, list and delete standard topics. Publish text without automatic retries. |
| [sqs](src/services/sqs/root.zig) | Run the [bounded message worker](example/sqs/worker.zig). Discover dead-letter queue sources. Delete processed messages in batches. Send batches with per-entry failures. Manage queue tags and report team ownership. Create and delete standard queues and FIFO queues ending in .fifo. Look up queue URLs, read attributes and paginate queues. Send and receive messages. Receive does not retry automatically. Change visibility or delete with the latest receipt handle. |
| [ssm](src/services/ssm/root.zig) | Audit parameter versions. Read up to ten named parameters per request. Audit parameter metadata and tags without reading values. Create, update and delete String, StringList and SecureString parameters. Read one parameter or recursively fetch a path, with optional decryption. |
| [secretsmanager](src/services/secretsmanager/root.zig) | Audit and manage secret ownership tags. Audit rotation and version stages without reading values. Read the current secret as text or binary. |
| [kms](src/services/kms/root.zig) | Inspect and manage key tags. Inspect automatic key rotation. Inspect key states, usage and aliases. Encrypt and decrypt with a symmetric key and verify the returned key against a trusted ARN. |
| [iam](src/services/iam/root.zig) | Generate 15-minute RDS and ElastiCache tokens in caller-owned buffers for provisioned or serverless caches. |
| [dynamodb](src/services/dynamodb/root.zig) | Try [conditional CRUD](example/dynamodb/crud.zig) by key. Batch reads with per-table retry keys. Create and inspect on-demand backups. Manage TTL and inspect backup and recovery status. Create, describe and delete on-demand tables. Get, put, update and delete items, list tables, query and scan. |
| [sts](src/services/sts/root.zig) | Call GetCallerIdentity or AssumeRole in the client region. The caller decides when to use the returned credentials. |
| [ec2](src/services/ec2/root.zig) | Inspect default routes and internet gateways. Inspect regions and zone availability. List security groups by VPC. Inspect VPCs and available subnet IPv4 addresses. Read one page of instance IDs, states, types, owners, names and IP addresses. |
| [bedrock](src/services/bedrock/root.zig) | Send non-streaming JSON requests with [Converse](https://docs.aws.amazon.com/bedrock/latest/APIReference/API_runtime_Converse.html) and InvokeModel. |
| [costexplorer](src/services/costexplorer/root.zig) | Use [GetCostAndUsage](https://docs.aws.amazon.com/aws-cost-management/latest/APIReference/API_GetCostAndUsage.html) with filters, groups and pagination. Values retain their original precision and units. |
| [sigv4](src/core/sigv4.zig) | Sign headers, encode URIs and derive signing keys. Checked against an [AWS example](https://docs.aws.amazon.com/AmazonS3/latest/developerguide/sigv4-query-string-auth.html). |

## Pagination

Keep the next token alive when releasing the page arena.

```zig
const tables = try aws.dynamodb.listTables(&client, a, .{ .Limit = 10 });
if (tables.LastEvaluatedTableName) |name| {
    const next = try aws.dynamodb.listTables(&client, a, .{
        .Limit = 10, .ExclusiveStartTableName = name,
    });
    for (next.TableNames) |table| std.debug.print("{s}\n", .{table});
}
```

- DynamoDB accepts Zig structs with AWS field names or `std.json.Value`. Encode numbers as `.{ .N = "42" }`. For Query and Scan, pass LastEvaluatedKey as ExclusiveStartKey.
- Pass EC2's next_token or Cost Explorer's NextPageToken to the same operation. Cost Explorer signs in us-east-1 and excludes the end date. Look up a metric with `result.Total.map.get("UnblendedCost")`.
- Bedrock accepts an unescaped model ID and a request struct. It returns `std.json.Value`. Inference and cost queries may incur charges. The client does not retry these calls, DynamoDB writes or AssumeRole.

## Runtime behavior

- Use a client sequentially in one commercial AWS region over HTTPS. Register `defer client.deinit()` after initialization.
- Set `client.credentials` or attach a refreshable [provider](src/core/credentials.zig). Explicit credentials take precedence. Missing credentials return MissingCredentials before network access. Keep credentials, provider and region alive. The library never looks up environment variables, profiles or instance metadata automatically.
- Use caller-owned arenas for requests and responses. Keep the bucket arena alive for the bucket's lifetime. Limit the lifetime of secrets and response bodies. Keep plaintext and presigned URLs out of logs.
- STS and EC2 parse XML without DTDs. Limits are depth 48 from root depth zero, 200,000 elements per document and 64 attributes plus namespace declarations per element. Reduce max_results for oversized EC2 responses.
- Since 0.2.0-dev the low-level Client.request body field is `.body`, previously `.json`. Service helpers serialize inputs.
- Responses including getObject are limited to 8 MiB. Use presigned URLs for large downloads. Uploads use a single PUT. For putObject pass an open file and its lowercase hex SHA-256 digest. PUT and DELETE are never replayed automatically.
- Presigned URLs last 1–604800 seconds within the credential lifetime. Send all returned upload headers unchanged. The signature binds length, content type, checksum, overwrite protection and encryption options.
- `kms.encrypt` accepts 1–4096 bytes and returns raw ciphertext. Keep secrets out of the encryption context.
- kms.decrypt takes raw ciphertext and the original encryption context or null. Supply a trusted symmetric key ARN in a commercial region. Wipe plaintext with std.crypto.secureZero after use.

## Use an existing transport

Keep src/core/sigv4.zig and src/core/credentials.zig together for offline signing. Add src/services/iam/root.zig for IAM tokens. Preserve the paths and LICENSE from the same commit.

- Use sigv4.authorization to validate headers and credentials before signing.
- With sigv4.signPrepared, supply the method, encoded path and query, sorted lowercase headers, session headers, date and service. It trims surrounding spaces and returns OutOfMemory on allocation failure.
- For fixed buffers use credentialScope, stringToSign, deriveSigningKey, signWithKey and authorizationHeader in order. Handle NoSpaceLeft and wipe the derived key.
- Use iam.elastiCache for replication groups and iam.elastiCacheServerless with the cache name for serverless caches.

## Test SQS with AWS Emulator

`zig build emulator` runs [AWS Emulator](https://github.com/aws/aws-emulator) with a local Docker engine, AWS CLI v2 and Python 3.9 or later. Build the image once from the repository root using the [AWS Docker instructions](https://docs.aws.amazon.com/emulator/latest/userguide/getting-started-docker.html).

```sh
docker build --build-arg RPM_ARCH="$(docker version --format '{{.Server.Arch}}' | sed 's/arm64/aarch64/;s/amd64/x86_64/')" -t aws-emulator -f tests/integration/aws-emulator.Dockerfile tests/integration
zig build emulator
```

To reuse a local image, run `AWS_EMULATOR_IMAGE=my-image:tag zig build emulator`. Verified with AWS Emulator 1.0.385 and 1.0.1295. The [runner](tests/integration/emulator.py) publishes a random loopback port and disables telemetry. HTTPS and SigV4 use the temporary CA and keys generated by the container. The AWS CLI creates queues and Zig exercises all seven operations. No AWS account is required.

The [scenario](tests/integration/emulator.zig) checks queue discovery, Unicode delivery, visibility, redelivery, deletion and FIFO deduplication. It detects incorrect visibility and a missing TLS stream flush. The latter waits for a 30-second timeout. The runner removes the container and temporary credentials on exit.

Use `zig build localstack` for the existing LocalStack 3 checks. Both commands are separate from `zig build test`. Neither validates live AWS IAM permissions.

### Check all APIs

After building the image, run `zig build services`. It runs the SQS scenario and [remaining examples](tests/integration/services.zig) in separate temporary containers. The AWS CLI creates fixtures and Zig calls the APIs. Checks include transferring data through presigned S3 URLs and comparing decrypted KMS plaintext. IAM token generation, the credential provider and SigV4 run locally.

AWS Emulator 1.0.1295 returns NotImplemented for Cost Explorer GetCostAndUsage and Translate ListLanguages. The emulator also provides an account instance of IAM Identity Center. Permission sets require an organization instance, so the suite checks instance discovery and reports a skip for permission sets when the emulator explicitly rejects them. Local HTTP tests exercise all four permission set operations. The local HTTP tests check the Translate signing scope, display language and pagination token. A [loopback HTTP check](tests/integration/loopback.py) verifies the request format, decimal precision and unit against fixed data. Bedrock responses are simulated.

## Tests and contributions

Using the library requires Zig alone. Running the full suite also requires Python 3.9 or later.

- `zig build test` runs the unit, example, package installation and mutation checks.
- `zig build unit` runs just the unit tests.
- `zig build integration` installs an archive in a clean project and checks request bodies, targets and signing scopes against a local HTTP server. All five Step Functions operations use AWS JSON 1.0. It checks mutations in credential handling and the delete request field.
- `zig build mutation` runs a host debug baseline and applies one targeted production mutation per test in temporary copies with up to three concurrent processes.

Open a GitHub issue for each task before implementation and reference it in the commit. Update README.md and README.ko.md with every implementation change. For new public APIs, add an [example](example/), register it in the [catalog](example/catalog.zig) and [build steps](build.zig), and update both example guides.

For each new test add its unique name prefix, source module, original code and replacement to CASES in the [mutation runner](tests/mutation/run.py). The baseline must pass and the assigned test must detect the mutation. Missing entries, ambiguous replacements, build errors and crashes fail the check. The detection ratio counts the explicitly selected mutations.

BCM Data Exports uses the global `us-east-1` endpoint. The [ListTables](https://docs.aws.amazon.com/aws-cost-management/latest/APIReference/API_DataExports_ListTables.html) and [GetTable](https://docs.aws.amazon.com/aws-cost-management/latest/APIReference/API_DataExports_GetTable.html) examples return data owned by the caller's allocator. AWS Emulator verifies the service, and a local HTTP fixture checks request shape and detects an incorrect action.

A failed AWS request returns `error.Aws` and exposes `client.last_aws_error`,
including HTTP status, normalized error code, request IDs, attempt count, and
whether the response is retryable. These details are owned by the client and
remain valid until its next request or `deinit`. `last_error` remains available
for existing callers, including its status-based fallback for unknown codes;
`last_aws_error.code` preserves the normalized code received from AWS.

Example: [structured AWS errors](example/sts/error_details.zig), `zig build example-sts-error-details`. The resilience fixture uses local HTTP; it is not the official AWS Emulator.
