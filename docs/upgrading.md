# Install and upgrade

English · [한국어](upgrading.ko.md)

How to add zig-aws-lib to a project, move to a newer version and go back. For what changed in each version, see the [changelog](../CHANGELOG.md).

## Installing

You need Zig 0.17.1. Run this in the folder that has your `build.zig.zon`, or run `zig init` first to create one:

```sh
zig fetch --save=zig_aws_lib "git+https://github.com/companyjupiter/zig-aws-lib.git#v0.4.3"
```

Zig records the exact commit and a package hash in `build.zig.zon`. Commit that file, and every build uses the same code. To try unreleased changes, replace `v0.4.3` with a full commit ID. Do not use a branch name, because its content changes.

Then import the module in `build.zig`:

```zig
const dep = b.dependency("zig_aws_lib", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("aws", dep.module("aws"));
```

The [quick start](../README.md#quick-start) has a first program.

## Upgrading

1. Read the section below for each version between yours and the new one.
2. Run the `zig fetch` command above with the new tag. It replaces the old entry.
3. Build and run your tests. A function that was removed or changed is a compile error, but only if your code calls it.

To go back, run `zig fetch` with the previous tag, or restore `build.zig.zon` from version control. Published tags are never moved, and Zig refuses a package whose content does not match the hash in your `build.zig.zon`.

## What can change

During 0.x, only a new minor version, such as 0.5.0, can break your code. Patch versions contain compatible fixes and additions. Before each change is merged, a test compares the public functions, types and fields with those of the last release. A change that can stop your code from compiling is either undone or explained on this page.

These changes do not count as breaking, so write code that allows them:

| Change | What to do |
| --- | --- |
| A new value in an enum or union | Add an `else` branch when you `switch` over one |
| A new field with a default value | Create structs with field names, as in `.{ .QueueUrl = url }` |
| A new error, or another error for the same failure | Handle the errors you know and pass on the others |
| New functions and modules | Nothing |

```zig
fn isRead(op: aws.typed.Operation) bool {
    return switch (op) {
        .dynamo_get, .s3_get, .s3_head, .s3_list => true,
        else => false, // Includes operations added later.
    };
}
```

Fields that the client manages itself, such as `Client.owner` and `Client.in_flight`, can change in any version.

## 0.4.4

Not released yet. From 0.4.3. Nothing in your code needs to change.

- Clients that use `aws.SharedProfile` now follow `endpoint_url` in the config file, and the endpoint variables such as `AWS_ENDPOINT_URL`. If either is set where your app runs, for example for the AWS CLI, requests go there. Set `AWS_IGNORE_CONFIGURED_ENDPOINT_URLS=true` to keep sending them to AWS.
- `profile.config()` now sets `.env`. If your code replaces that field, the endpoints in the config file no longer apply.

## 0.4.3

From 0.4.2. Most code needs no change.

- `initFromEnv`, and `initConfigured` with an environment, now also follow variables for one service, such as `AWS_ENDPOINT_URL_S3`. `AWS_IGNORE_CONFIGURED_ENDPOINT_URLS=true` turns them off too.
- `client.endpoint` now holds only an endpoint that your code sets, so it is null when the address comes from the environment. If you set it to null to go back to AWS, set `client.endpoint_env` to null as well.

## 0.4.2

From 0.4.1. Nothing in your code needs to change.

- `initFromEnv`, and `initConfigured` with an environment, now follow `AWS_ENDPOINT_URL`. If that variable is set where your app runs, for example for the AWS CLI, requests go there. Set `AWS_IGNORE_CONFIGURED_ENDPOINT_URLS=true` to keep sending them to AWS.

## 0.4.1

From 0.4.0. Nothing in your code needs to change.

## 0.4.0

From 0.3.0. No function was removed or renamed, and the examples of 0.3.0 build without changes.

- `aws.typed.Operation` has new values. A `switch` over it needs an `else` branch or the new cases.
- A request that fails on a connection the server has already closed can return a different error, such as `error.HttpConnectionClosing` instead of `error.WriteFailed`. It is retried as before. If you compare error names, treat all [connection errors](memory-and-errors.md#connection-and-time-limits) alike.

These additions can replace code of your own:

| Instead of | You can use |
| --- | --- |
| A loop that calls `describeTable` or `describeInstances` until a state is reached | [`aws.dynamodb.waitForTable`, `aws.ec2.waitForInstances` or `aws.wait.until`](client.md#waiting-for-a-state) |
| Building DynamoDB keys, conditions and update expressions for one struct | [`aws.dynamodb.TypedTable`](client.md#typed-dynamodb-tables) |

## 0.3.0

The first release. If you pinned an earlier commit, move to a release tag. The older ways to do the following still work:

| Older | Preferred |
| --- | --- |
| `client.last_error`, which replaces codes it does not know | [`client.last_aws_error`](client.md#errors), which keeps the code AWS sent |
| `aws.Client.init` followed by setting `client.credentials` | `aws.Client.initFromEnv`, or `aws.Client.initConfigured` for [several sources](credentials.md#combining-sources) |
| Passing page tokens yourself | [`aws.Pages`](client.md#pagination) and the `…Pages` functions |
