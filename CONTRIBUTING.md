# Contributing

English · [한국어](CONTRIBUTING.ko.md)

Thank you for helping. For anything larger than a small fix, open an issue first so the approach can be discussed, and reference it in your commits.

## Setup

You need Zig 0.17.1. The full test suite also needs Python 3.9 or later. The emulator suites need Docker and AWS CLI v2.

```sh
git clone https://github.com/companyjupiter/zig-aws-lib.git
cd zig-aws-lib
zig build unit
```

## Source layout

| Path | Contents |
| --- | --- |
| [src/root.zig](src/root.zig) | Public entry point |
| [src/core](src/core) | Client, credentials and signing |
| [src/protocol](src/protocol) | JSON, Query and XML encoding |
| [src/services](src/services) | One directory per service. Each `root.zig` is that service's public API |
| [example](example) | One file per operation |
| [tests](tests) | Integration and mutation suites |

[operations.zig](src/core/operations.zig) maps each operation to its signing name, protocol and endpoint. To add one:

1. Append its ID to `Operation` and register it once under its service. Missing and duplicate entries fail to compile.
2. The default is a POST sent once. Set `method` for another HTTP method, and `action` if the AWS name differs from the ID.
3. Set `retry` only for calls that are safe to repeat.
4. Add the public function to the service's `root.zig`.
5. Add an example, and register it in the [catalog](example/catalog.zig) and [build.zig](build.zig).

## Tests

Run `zig build test` before opening a pull request. It covers the unit, example, package and mutation checks. While working, run the suite closest to your change:

| Command | What it checks |
| --- | --- |
| `zig build unit` | Unit tests |
| `zig build examples` | Every example, offline |
| `zig build integration` | Installation from an archive, and request bodies, targets and signing scopes against a local server |
| `zig build mutation` | That each unit test catches a deliberate bug |
| `zig build resilience` | Retries, dropped connections and memory cleanup |
| `zig build timeouts` | Deadlines, cancellation and client reuse |
| `zig build concurrency` | Parallel requests, the request limit, connection reuse and key refresh. Set `CONCURRENCY_TSAN=1` to use the thread sanitizer |
| `zig build eventstream` | Bedrock event streams: delivery, in-stream errors, cut-off streams, limits, cancellation and memory use |
| `zig build streaming` | Response streaming, byte ranges and size limits |
| `zig build download` | Verified downloads and cleanup |
| `zig build multipart` | Multipart uploads, parallel parts, retries, cleanup and memory use |
| `zig build ranges` | Parallel range downloads, replaced objects, retries, cleanup and memory use |
| `zig build waiters` | Waiting for tables and instances: states, time limits and cancellation |
| `zig build typed-api` | Typed requests and tables, their compile errors, and that typed calls send the same requests as the service modules |
| `zig build docs` | That every Zig block in the docs compiles, matches in both languages, and that the list of untyped calls is complete. Also links, the version in install commands and the names of errors |
| `zig build api` | That no public function, type or field was removed or changed since the last release |
| `zig build quickstart` | That the installation steps and the quick start of the README work in an empty project |
| `zig build benchmark-check` | That the [benchmark](docs/benchmarks.md) gets correct answers and that its tables match the saved results. `zig build benchmark` measures again, and [compare.py](tests/benchmark/compare.py) repeats the [SDK comparison](docs/sdk-comparison.md) |

None of these contact AWS.

### Zig code in the docs

A block without a `main` function is compiled as the body of one. It can use names such as `client`, `a` and `io` without declaring them. To allow another name, add it to `NAMES` in [docs.py](tests/integration/docs.py). The English and Korean pages must show the same code, but comments can differ.

A new public function that takes `anytype` also needs a row under [Calls without fixed types](docs/client.md#calls-without-fixed-types) in both languages.

### Compatibility

`zig build api` compares the public API with the list of the last release in [tests/api](tests/api). Additions are fine: new functions, enum values, and fields with a default value. If a change has to break code, it needs a new minor version, because the check refuses it in a patch. Name each function, type or field that the check reports, in backticks, under that version in [docs/upgrading.md](docs/upgrading.md) in both languages, and say what to do.

### Mutation entries

Every unit test needs an entry in `CASES` in the [mutation runner](tests/mutation/run.py): a unique test name prefix, the source module, the original code and a broken replacement. The runner applies each change to a temporary copy and expects that test to fail. A missing entry or an ambiguous replacement fails the suite.

### AWS Emulator

These suites run [AWS Emulator](https://github.com/aws/aws-emulator) in Docker, without an AWS account. Build the image once from the repository root, following [the AWS instructions](https://docs.aws.amazon.com/emulator/latest/userguide/getting-started-docker.html):

```sh
docker build --build-arg RPM_ARCH="$(docker version --format '{{.Server.Arch}}' | sed 's/arm64/aarch64/;s/amd64/x86_64/')" -t aws-emulator -f tests/integration/aws-emulator.Dockerfile tests/integration
```

| Command | What it checks |
| --- | --- |
| `zig build emulator` | [SQS](tests/integration/emulator.zig) over HTTPS with SigV4, including redelivery and FIFO deduplication |
| `zig build services` | SQS and [the remaining services](tests/integration/services.zig) |
| `zig build localstack` | SQS on LocalStack 3 |

Set `AWS_EMULATOR_IMAGE=my-image:tag` to use another image. The Dockerfile pins the version that the tests pass with. To try a newer one, add `--build-arg EMULATOR_VERSION=VERSION`. The runner uses a random loopback port, disables telemetry, and removes the container and its temporary credentials on exit.

The emulator does not cover everything:

- Cost Explorer `GetCostAndUsage` and Translate `ListLanguages` return NotImplemented in 1.0.1295. Local HTTP tests check them instead.
- IAM Identity Center permission sets need an organization instance, so they are skipped there and checked over local HTTP.
- Bedrock responses are simulated.
- IAM permissions on live AWS are not validated.

### Continuous integration

[CI](.github/workflows/ci.yml) runs on every pull request and on pushes to `main`. It uses no secrets and no AWS account.

| Job | What it runs |
| --- | --- |
| Test | Formatting, `unit`, `examples` and `integration` on Linux and macOS |
| Mutation | `mutation` on Linux |
| Windows | `unit` and `examples` on Windows. The local HTTP tests do not run there |
| Release check | `release-check` on Linux |
| AWS Emulator | `services` on Linux, with an image built during the run |

## Documentation

Documentation is kept in English and Korean (`*.ko.md`). Update both when behavior changes:

- [docs](docs) for how the library behaves. These pages are also published as [the documentation site](https://companyjupiter.github.io/zig-aws-lib/) when they reach `main`
- [docs/services.md](docs/services.md) and the [example index](example/README.md#index) for new operations. The site generates its API reference from `src` and `example`, so only a new service needs an entry, in `CATALOG`, and a new export of `src/core` one in `SHARED`, both in [.github/mkdocs_hook.py](.github/mkdocs_hook.py)
- [docs/memory-and-errors.md](docs/memory-and-errors.md) for a new kind of result, a new error or a new value to release
- the README only when installation, the quick start or the limitations change
- the [changelog](CHANGELOG.md) for anything users will notice

To preview the site:

```sh
python3 -m venv .venv
.venv/bin/pip install -r .github/requirements-docs.txt
.venv/bin/mkdocs serve
```

## Releases

```sh
zig build release-check
```

This packages the HEAD commit, without uncommitted edits, and takes about a minute. It needs the release tags, which `git fetch --tags` downloads. In a clean app with an empty package cache, it:

- installs the last release, upgrades to the new archive and goes back
- confirms that Zig rejects a changed archive and a changed hash
- for a version without `-dev`, confirms that the changelog, the upgrade guide and the API list include it, and that its tag does not belong to another commit

It then prints the package hash and the SHA-256 of the archive, and saves the archive and a checksum file under `zig-out/COMMIT/`. Nothing is published. CI runs it for every change.

To publish a version:

1. Set `.version` in `build.zig.zon`, update `CHANGELOG.md`, `docs/upgrading.md` and the version in the install commands. Run `python3 tests/integration/api.py zig --save` to store the public API of this version. Merge once CI passes.
2. Run `zig build release-check` on the merged commit. If the code that sends requests changed since the last release, also run `zig build benchmark` and compare it with the [published results](docs/benchmarks.md).
3. Tag that commit `vVERSION` and create a GitHub release from the tag. In the notes, give the package hash, a link to the CI run and the benchmark result, or say that no request code changed.
4. Install the tag in an empty project and compare the package hash with the one from step 2.

Never move or reuse a published tag, because users have pinned its hash. If a release is broken, mark it in the GitHub release notes and publish a new patch version. Users can go back by pinning the previous tag.

[CHANGELOG.md](CHANGELOG.md) describes the versioning policy.
