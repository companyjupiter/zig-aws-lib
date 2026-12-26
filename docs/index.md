---
hide: [navigation, toc, footer]
---

<div class="hero" markdown>

# An AWS client for Zig, built on the standard library

Call more than 100 AWS services from Zig without the AWS CLI, a C SDK or any third-party package.

[Get started](#quick-start){ .md-button .md-button--primary }
[View on GitHub](https://github.com/companyjupiter/zig-aws-lib){ .md-button }

<p class="stats"><!-- stats --></p>

</div>

!!! note

    zig-aws-lib is in development (0.x), and its API can change between minor versions. It requires Zig 0.17.1.

## What it looks like

These are complete files from the [examples](https://github.com/companyjupiter/zig-aws-lib/tree/main/example). There is one for nearly every operation.

=== "S3"

    ```zig
    --8<-- "example/s3/get_object_to_writer.zig"
    ```

=== "DynamoDB"

    ```zig
    --8<-- "example/dynamodb/query.zig"
    ```

=== "SQS"

    ```zig
    --8<-- "example/sqs/send_message.zig"
    ```

=== "Bedrock"

    ```zig
    --8<-- "example/bedrock/converse.zig"
    ```

=== "Secrets Manager"

    ```zig
    --8<-- "example/secretsmanager/get_secret_value.zig"
    ```

## Quick start

Add the package:

```sh
zig fetch --save=zig_aws_lib "git+https://github.com/companyjupiter/zig-aws-lib.git#v0.4.3"
```

Zig records the exact commit and a package hash in `build.zig.zon`, so later builds use the same code. To try unreleased changes, replace `v0.4.3` with a full commit ID. To move to a newer version, see [upgrading](upgrading.md#upgrading).

Import the module in `build.zig`:

```zig
const dep = b.dependency("zig_aws_lib", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("aws", dep.module("aws"));
```

Make a first request with credentials from the environment:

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

Set `AWS_REGION`, `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` before you run it. [Credentials](credentials.md) covers profiles, roles and SSO.

## Why zig-aws-lib

<div class="grid cards" markdown>

-   :material-memory: __You own the memory__

    Every response lives in the allocator you pass in.

    [Lifetime and memory](client.md#lifetime-and-memory)

-   :material-refresh: __Writes are sent once__

    Only operations that are safe to repeat are retried.

    [Retries](client.md#retries)

-   :material-timer-outline: __Deadlines and cancellation__

    Limit each attempt and the whole request, through `std.Io`.

    [Timeouts](client.md#timeouts)

-   :material-key-variant: __Credentials where you run__

    Environment, profiles, IAM roles, ECS, EKS, EC2 and SSO.

    [Credentials](credentials.md)

-   :material-file-check-outline: __Verified downloads__

    A file appears only after its SHA-256 matches.

    [S3](s3.md#verified-downloads)

-   :material-code-braces: __Typed requests__

    A misspelled DynamoDB or SQS field is a compile error.

    [Typed requests](client.md#typed-requests)

</div>

## Supported services

Each page lists the functions with their signatures, types and an example.

<!-- services -->

[Browse the full API](services.md){ .md-button }

## Limitations

- A client serves one region. Parallel requests need one `client.share()` per task. See [Parallel requests](client.md#parallel-requests).
- macOS and Linux are tested. On Windows, only the unit tests and offline examples run, so sending requests from there is untested.
- Only commercial AWS regions are supported.
- Services are covered per operation. Check the [service list](services.md) for the calls you need.
- Tests run against local servers and AWS Emulator, not live AWS accounts.
