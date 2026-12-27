# zig-aws-lib

English · [한국어](README.ko.md)

[![CI](https://github.com/companyjupiter/zig-aws-lib/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/companyjupiter/zig-aws-lib/actions/workflows/ci.yml)

An AWS client library written in Zig, using only the standard library.

- **100+ service modules**, including S3, DynamoDB, SQS, Lambda, EC2, KMS and Bedrock. See [supported services](docs/services.md).
- **No dependencies.** No AWS CLI, no C SDK, no third-party packages.
- **Caller-owned memory.** Every response lives in the allocator you pass in.
- **Careful retries.** Only operations marked safe to repeat are retried. Writes are sent once.
- **Deadlines and cancellation** per attempt and per request, built on `std.Io`.
- **Credential providers** for environment variables, shared profiles, IAM roles, ECS, EKS, EC2 and IAM Identity Center.

> [!NOTE]
> This project is in development (0.x) and its API can change between minor versions. It is not affiliated with or endorsed by Amazon Web Services.

## Requirements

Zig 0.17.1. Other compiler versions are not verified.

## Installation

Add the package:

```sh
zig fetch --save=zig_aws_lib "git+https://github.com/companyjupiter/zig-aws-lib.git#v0.4.3"
```

Zig records the exact commit and a package hash in `build.zig.zon`, so later builds use the same code. To try unreleased changes, replace `v0.4.3` with a full commit ID. To move to a newer version, see [upgrading](docs/upgrading.md#upgrading).

Then import the `aws` module in your `build.zig`:

```zig
const dep = b.dependency("zig_aws_lib", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("aws", dep.module("aws"));
```

## Quick start

This program prints the account ID of the current credentials:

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

```sh
export AWS_REGION=us-east-1
export AWS_ACCESS_KEY_ID=...
export AWS_SECRET_ACCESS_KEY=...
zig build run
```

Set `AWS_SESSION_TOKEN` too when you use temporary credentials. For profiles, roles and SSO, see [credentials](docs/credentials.md).

## Usage

The snippets below assume a `client` and an arena allocator `a`.

Upload to S3 without overwriting an existing object:

```zig
const bucket = try aws.s3.Bucket.init(&client, a, "my-bucket");
try bucket.putBytes(a, "hello.txt", "Hello, Zig!", .{ .once = true });
```

Receive SQS messages, deleting each one after it is processed:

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

Inspect a failed request:

```zig
const identity = aws.sts.getCallerIdentity(&client, a) catch |err| {
    if (client.last_aws_error) |detail|
        std.log.err("HTTP {d} {s}", .{ detail.status, detail.code });
    return err;
};
```

The repository has more than 500 runnable examples, organized by operation. They work offline, without an AWS account:

```sh
git clone https://github.com/companyjupiter/zig-aws-lib.git
cd zig-aws-lib
zig build example-s3-put-object
```

## Documentation

Read it as a website at [companyjupiter.github.io/zig-aws-lib](https://companyjupiter.github.io/zig-aws-lib/), or browse the pages here:

| Page | Contents |
| --- | --- |
| [Install and upgrade](docs/upgrading.md) | Pinning a version, upgrading, going back, and what changed for your code in each version |
| [Client](docs/client.md) | Memory ownership, custom endpoints, parallel requests, retries, timeouts, errors, pagination, waiting, typed requests and tables |
| [Credentials](docs/credentials.md) | Environment, profiles, roles, containers, EC2, SSO, caching |
| [Memory and errors](docs/memory-and-errors.md) | Who owns each value and when to free it, and how to recover from each error |
| [S3](docs/s3.md) | Uploads, multipart uploads, streaming, verified and parallel downloads, byte ranges, presigned URLs |
| [Supported services](docs/services.md) | Every module and what it covers |
| [Request signing](docs/signing.md) | Using SigV4 and IAM tokens with your own HTTP client |
| [Benchmarks](docs/benchmarks.md) | Throughput, latency, memory and binary size against a local server |
| [SDK comparison](docs/sdk-comparison.md) | Cold start, speed, memory and size next to the Python, Go and Java SDKs |
| [Examples](example/README.md) | Example index and app generator |
| [Changelog](CHANGELOG.md) | Changes and compatibility policy |

## Limitations

- A client serves one region. Parallel requests need one `client.share()` per task. See [Parallel requests](docs/client.md#parallel-requests).
- macOS and Linux are tested. On Windows, only the unit tests and offline examples run, so sending requests from there is untested.
- Only commercial AWS regions are supported.
- Services are covered per operation. Check the [service list](docs/services.md) for the calls you need.
- Tests run against local HTTP servers and AWS Emulator, not live AWS accounts.

## Contributing

Bug reports and pull requests are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) explains the source layout, the test suites and how to add an operation.

## License

[Apache License 2.0](LICENSE)
