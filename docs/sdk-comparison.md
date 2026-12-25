# SDK comparison

English · [한국어](sdk-comparison.ko.md)

This library next to the AWS SDK for Go v2 and the AWS SDK for Java 2.x, with the same requests against the same local server. It measures the cost of each client, not the speed of AWS, and it does not include TLS. The scenarios are those of the [benchmarks](benchmarks.md).

- **Zig starts fastest, uses the least memory and has the smallest deployment.**
- Zig also handles the most small S3, SQS and DynamoDB requests, even after a long warm-up of the other two.
- Zig is fastest at 1 MiB uploads. At 1 MiB downloads, Go is fastest with one task and Java with 4 or 16.

## Setup

| | Version | HTTP client |
| --- | --- | --- |
| Zig | Zig 0.17.1, ReleaseFast, library commit `8ad6ca22` | `std.http.Client` |
| Go | Go 1.26.5, SDK v1.51.2 (`s3` v1.119.3, `sqs` v1.55.3, `dynamodb` v1.76.3) | The SDK's default |
| Java | Temurin 25.0.5.1, SDK 2.61.7, default JVM options | Apache 5, the SDK's default for synchronous clients |

- macOS 26.7.3, Apple M5 Pro with 15 logical CPUs, 48 GiB of memory. The [raw results](../tests/benchmark/results/2026-12-25-darwin-arm64-8ad6ca22-sdks.json) hold every run.
- All clients use one shared client, up to three attempts and the same payloads. No request was retried. Before timing, every client's request bodies and answers are checked.
- The extra checksums of the Go and Java SDKs are turned off, and so are chunked uploads and `Expect: 100-continue` in Java. Every client then hashes an upload once, with SHA-256. With their default settings, these SDKs do more work per upload.
- The Go and Java clients are in [tests/benchmark/compare](../tests/benchmark/compare), with pinned versions. The library does not depend on them.

## Cold start

A new process that creates a client, sends one request and exits. Medians of 20 runs, after one start that is not counted.

| Scenario | Total ms, Zig | Total ms, Go | Total ms, Java | First request ms, Zig | First request ms, Go | First request ms, Java | Memory MiB, Zig | Memory MiB, Go | Memory MiB, Java |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `s3_get_1k` | 4.6 | 7.7 | 266.7 | 0.9 | 0.8 | 56.9 | 2.5 | 13.3 | 133.6 |
| `dynamodb_get` | 4.5 | 7.6 | 260.9 | 0.9 | 0.8 | 63.0 | 2.5 | 13.0 | 130.9 |

Java runs without a class data archive of the application or ahead-of-time compilation, which can shorten its start. Those were not measured.

## Steady state

Each case starts a new process, sends 48,000 warm-up requests and then 4,800 timed requests, or 4,800 and 480 for 1 MiB. Java needs that many before its speed settles. The numbers are medians of three rounds. Latency is p50 / p95 in microseconds.

| Scenario | Tasks | Zig req/s | Go req/s | Java req/s | Zig latency | Go latency | Java latency |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `s3_get_1k` | 1 | 16,933 | 11,401 | 14,655 | 58 / 67 | 86 / 96 | 66 / 76 |
| `s3_get_1k` | 4 | 43,951 | 32,142 | 35,507 | 88 / 107 | 106 / 248 | 108 / 149 |
| `s3_get_1k` | 16 | 44,025 | 24,716 | 38,153 | 350 / 415 | 584 / 1,273 | 412 / 476 |
| `s3_get_1m` | 1 | 1,672 | 1,788 | 1,639 | 590 / 664 | 556 / 598 | 601 / 651 |
| `s3_get_1m` | 4 | 1,854 | 2,074 | 2,125 | 2,150 / 2,316 | 1,942 / 2,292 | 1,860 / 2,115 |
| `s3_get_1m` | 16 | 1,687 | 1,948 | 2,178 | 9,494 / 9,765 | 7,986 / 8,953 | 7,265 / 7,683 |
| `s3_put_1m` | 1 | 543 | 354 | 269 | 1,843 / 1,966 | 2,826 / 2,934 | 3,686 / 3,982 |
| `s3_put_1m` | 4 | 1,680 | 987 | 629 | 2,404 / 2,655 | 4,119 / 4,504 | 6,343 / 6,617 |
| `s3_put_1m` | 16 | 1,768 | 1,009 | 690 | 8,996 / 9,415 | 15,723 / 16,303 | 23,220 / 24,302 |
| `sqs_send` | 1 | 16,964 | 11,489 | 14,862 | 58 / 65 | 85 / 94 | 65 / 79 |
| `sqs_send` | 4 | 44,567 | 26,064 | 32,463 | 87 / 102 | 139 / 261 | 121 / 155 |
| `sqs_send` | 16 | 44,983 | 21,240 | 38,456 | 346 / 413 | 683 / 1,361 | 403 / 469 |
| `sqs_receive_10` | 1 | 15,721 | 10,519 | 13,835 | 63 / 70 | 93 / 102 | 71 / 81 |
| `sqs_receive_10` | 4 | 43,304 | 23,596 | 35,434 | 89 / 116 | 144 / 302 | 105 / 150 |
| `sqs_receive_10` | 16 | 44,905 | 18,551 | 38,651 | 351 / 410 | 763 / 1,628 | 403 / 471 |
| `dynamodb_get` | 1 | 16,328 | 11,310 | 14,840 | 60 / 68 | 87 / 96 | 66 / 76 |
| `dynamodb_get` | 4 | 43,857 | 25,179 | 33,153 | 89 / 108 | 141 / 273 | 116 / 152 |
| `dynamodb_get` | 16 | 44,376 | 21,037 | 38,639 | 350 / 402 | 701 / 1,371 | 403 / 446 |
| `dynamodb_put` | 1 | 16,834 | 11,401 | 14,759 | 58 / 65 | 85 / 95 | 66 / 76 |
| `dynamodb_put` | 4 | 43,872 | 25,585 | 34,790 | 88 / 109 | 141 / 264 | 110 / 150 |
| `dynamodb_put` | 16 | 43,944 | 20,599 | 38,455 | 359 / 402 | 721 / 1,409 | 405 / 464 |

In most rows the rounds differ by less than 10%. `s3_put_1m` with one task varies the most, by 10% to 44%, so its order is less certain. Do not read anything into small differences.

## Memory

Peak resident memory of the whole process in MiB, in the steady-state runs. Java sizes its heap from the memory of the machine, and a lower limit such as `-Xmx` would reduce it. That was not measured.

| Scenario | Zig, 1 task | Go, 1 task | Java, 1 task | Zig, 16 tasks | Go, 16 tasks | Java, 16 tasks |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `s3_get_1k` | 2.7 | 21.0 | 751.4 | 11.2 | 26.3 | 751.3 |
| `s3_get_1m` | 5.9 | 21.7 | 868.7 | 31.5 | 40.6 | 1,223.4 |
| `s3_put_1m` | 3.6 | 20.8 | 674.9 | 6.9 | 24.3 | 637.8 |
| `sqs_send` | 2.7 | 20.6 | 731.0 | 6.8 | 25.1 | 839.5 |
| `sqs_receive_10` | 2.7 | 21.0 | 655.0 | 12.3 | 26.2 | 839.0 |
| `dynamodb_get` | 2.7 | 20.7 | 624.4 | 11.5 | 25.6 | 690.3 |
| `dynamodb_put` | 2.7 | 20.8 | 655.8 | 7.3 | 25.5 | 682.2 |

## Deployment size

Megabytes of the benchmark client with S3, SQS and DynamoDB. The Zig and Go programs are stripped and need no runtime. The Java runtime is a reduced one made with `jlink`.

| Zig | Go | Java, JAR files | Java, JAR files and runtime |
| ---: | ---: | ---: | ---: |
| 1.1 | 9.2 | 15.6 | 75.7 |

## Reading the numbers

- With 4 or 16 tasks, Zig's small requests come close to the limit of the server and local networking, about 48,000 per second in the [benchmarks](benchmarks.md). The real distance to the other clients can be larger than these rows show.
- Zig allocates about 5.7 MiB for a 1 MiB download, because its buffer grows while it reads. How much time this takes was not measured.
- An [earlier run](../tests/benchmark/results/2026-12-25-darwin-arm64-sdks.json) used library commit `53753269`, before two costs of every request were removed. Java was then faster than Zig at SQS and DynamoDB requests, and Zig was slowest at small S3 downloads with 16 tasks.

## Run it again

Put Go 1.26.5, a Java 25.0.5.1 JDK and Maven 3.10.3 on your `PATH`, then run:

```bash
python3 tests/benchmark/compare.py zig
```

It takes about 14 minutes and downloads the two SDKs. CI does not run it. It only checks that these tables match the saved results.

Not measured: live AWS, TLS, Linux, asynchronous clients, and allocations in Go and Java.
