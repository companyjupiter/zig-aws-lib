# Credentials

English · [한국어](credentials.ko.md)

The library never looks for credentials on its own. You choose the source, and a request without credentials fails with `error.MissingCredentials` before any network access.

| Source | Use |
| --- | --- |
| [Environment variables](#environment-variables) | `aws.Client.initFromEnv` |
| [Shared profile with static keys](#shared-profiles) | `aws.SharedProfile` |
| [IAM role or web identity](#iam-roles) | `aws.RoleProvider` |
| [ECS and EKS containers](#containers) | `aws.ContainerProvider` |
| [EC2 instance role](#ec2-instances) | `aws.ImdsProvider` |
| [IAM Identity Center (SSO)](#iam-identity-center) | `aws.SsoProvider` |

You can also set `client.credentials` directly, or attach your own `aws.Provider` as `client.provider`. Explicit credentials take precedence over a provider.

## Environment variables

```zig
var client = try aws.Client.initFromEnv(init);
defer client.deinit();
```

| Variable | |
| --- | --- |
| `AWS_REGION` | Falls back to `AWS_DEFAULT_REGION`. `error.MissingRegion` if neither is set |
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` | Required. `error.MissingCredentials` if either is missing |
| `AWS_SESSION_TOKEN` | Required for temporary credentials |
| `AWS_ENDPOINT_URL`, `AWS_ENDPOINT_URL_<SERVICE>` | Optional. Send requests to a [custom endpoint](client.md#custom-endpoints) |

The client borrows these values until `deinit`, so leave the environment unchanged. This initializer does not read profiles or refresh credentials.

## Combining sources

`Client.initConfigured` checks explicit credentials, then the environment you pass, then a chain of providers in order:

```zig
var client = try aws.Client.initConfigured(gpa, io, .{
    .env = init.environ_map,
    .chain = &chain,
});
defer client.deinit();
```

Only `error.MissingCredentials` moves on to the next source. Any other failure is returned, and an incomplete key pair is rejected before a request is sent. Keep all inputs alive until `deinit` and use a separate chain for each client. A client and its [shares](client.md#parallel-requests) use the same one.

Try it: `zig build example-credentials-provider`

## Caching

Providers that call AWS should be wrapped in `aws.CredentialCache`, which refreshes credentials 60 seconds before they expire. This client uses an SSO login:

```zig
var source = aws.SsoProvider.init(gpa, .{ .env = init.environ_map });
defer source.deinit();
var cache = aws.CredentialCache{ .io = io, .allocator = gpa, .source = source.provider() };
defer cache.deinit();
var binding = aws.CredentialCache.Binding{ .cache = &cache };
defer binding.deinit();
var chain = aws.CredentialChain{ .providers = &.{binding.provider()} };

var client = try aws.Client.initConfigured(gpa, io, .{ .region = "us-east-1", .chain = &chain });
defer client.deinit();
```

One cache can serve several clients if its allocator is thread-safe. Give each client its own `Binding`, which its shares also use, and release clients and bindings before the cache. A failed refresh returns an error instead of stale keys.

Try it: `zig build example-credentials-cache`

## Shared profiles

`aws.SharedProfile.load` reads static keys from the AWS config and credentials files:

```zig
var profile = try aws.SharedProfile.load(gpa, io, .{ .env = init.environ_map });
defer profile.deinit();
var client = try aws.Client.initConfigured(gpa, io, profile.config());
defer client.deinit();
```

- `AWS_PROFILE` selects the profile. The default is `default`.
- File locations come from explicit paths, then `AWS_CONFIG_FILE` and `AWS_SHARED_CREDENTIALS_FILE`, then `~/.aws`. Each file must be under 1 MiB.
- The region comes from an explicit value, then `AWS_REGION`, then `AWS_DEFAULT_REGION`, then the file.
- A key pair in the credentials file takes precedence over the config file.
- Profiles that use a role, SSO or an external credential process are rejected. Use the providers below for roles and SSO.

Try it: `zig build example-credentials-shared-profile`

### Endpoints in the config file

A client that uses `profile.config()` also follows the profile's `endpoint_url`, which sends requests to a [custom endpoint](client.md#custom-endpoints). A `services` section sets it for single services. Here S3 goes to MinIO and everything else to LocalStack:

```ini
[profile local]
region = us-east-1
endpoint_url = http://localhost:4566
services = local-services

[services local-services]
s3 =
  endpoint_url = http://localhost:9000
```

- A service's endpoint comes before the one for the whole profile. The variables `AWS_ENDPOINT_URL_<SERVICE>` and `AWS_ENDPOINT_URL` come before both.
- Service names are the lowercase form of those in the variables, such as `secrets_manager`.
- `ignore_configured_endpoint_urls = true` in the profile turns off the endpoints in the file and in the environment, unless `AWS_IGNORE_CONFIGURED_ENDPOINT_URLS` is set.
- If the `services` section is missing, `load` returns `error.InvalidProfile`.
- Only the config file is read for endpoints, not the credentials file. Clients that get their keys another way, such as from `initFromEnv`, a role or SSO, do not read endpoints from it.

## IAM roles

`aws.RoleProvider` assumes a role through a separate STS client for your region. It supports:

- `AWS_ROLE_ARN` with `AWS_WEB_IDENTITY_TOKEN_FILE`
- a config profile with `role_arn` and either `source_profile` or `web_identity_token_file`

Token files are read again on each refresh. Wrap the provider in a `CredentialCache`.

To try it with your own role, generate an app and set `AWS_REGION` and either `AWS_PROFILE` or the web identity variables. With `--live` it calls STS and prints only the account ID.

```sh
python3 example/new_app.py credentials/role ../role-demo
cd ../role-demo
zig build run
```

## Containers

`aws.ContainerProvider.init(gpa, env)` supports ECS relative paths and EKS Pod Identity full URIs.

- Only HTTP on `169.254.170.2`, `169.254.170.23` and `[fd00:ec2::23]` is allowed, without redirects.
- Requests time out after 2 seconds and responses are limited to 64 KiB.
- Token files, up to 16 KiB, are read again on each refresh.

Try it: `zig build example-credentials-container`

## EC2 instances

`aws.ImdsProvider.init(gpa, env)` uses IMDSv2 only. Each request has a 2 second limit, and a 401 response is retried once with a new token. Set `AWS_EC2_METADATA_DISABLED=true` to turn it off.

Try it: `zig build example-credentials-imds`

## IAM Identity Center

`aws.SsoProvider.init(gpa, .{ .env = env })` uses `AWS_PROFILE` and the login cache written by `aws sso login`.

- Named sessions are refreshed in memory. The cache file is never modified.
- `error.SsoLoginRequired`, or an expired legacy login, means you need to log in again with the AWS CLI.
- `error.SsoRefreshFailed` can be retried later.

Try it: `zig build example-credentials-sso`

## Provider lifetimes

Keep the environment map and the provider alive while a client uses them. Keys returned by the container, EC2 and SSO providers are valid only until the next refresh or `deinit`. `CredentialCache` handles this for you.
