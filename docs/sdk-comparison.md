# SDK comparison

English · [한국어](sdk-comparison.ko.md)

This library next to the AWS SDK for Go v2 and the AWS SDK for Java 2.x, with the same requests against the same local server. It measures the cost of each client, not the speed of AWS, and it does not include TLS. The scenarios are those of the [benchmarks](benchmarks.md).

- **Zig starts fastest, uses the least memory and has the smallest deployment.**
- After a long warm-up, Java handles SQS and DynamoDB requests fastest.
- Zig is fastest at 1 MiB uploads with 4 or 16 tasks, and slowest at small S3 downloads with 16 tasks.

## Setup

| | Version | HTTP client |
| --- | --- | --- |
| Zig | Zig 0.17.1, ReleaseFast, library commit `53753269` | `std.http.Client` |
| Go | Go 1.26.5, SDK v1.51.2 (`s3` v1.119.3, `sqs` v1.55.3, `dynamodb` v1.76.3) | The SDK's default |
| Java | Temurin 25.0.5.1, SDK 2.61.7, default JVM options | Apache 5, the SDK's default for synchronous clients |

- macOS 26.7.3, Apple M5 Pro with 15 logical CPUs, 48 GiB of memory. The [raw results](../tests/benchmark/results/2026-12-25-darwin-arm64-sdks.json) hold every run.
- All clients use one shared client, up to three attempts and the same payloads. No request was retried. Before timing, every client's request bodies and answers are checked.
- The extra checksums of the Go and Java SDKs are turned off, and so are chunked uploads and `Expect: 100-continue` in Java. Every client then hashes an upload once, with SHA-256. With their default settings, these SDKs do more work per upload.
- The Go and Java clients are in [tests/benchmark/compare](../tests/benchmark/compare), with pinned versions. The library does not depend on them.

## Cold start

A new process that creates a client, sends one request and exits. Medians of 20 runs, after one start that is not counted.

| Scenario | Total ms, Zig | Total ms, Go | Total ms, Java | First request ms, Zig | First request ms, Go | First request ms, Java | Memory MiB, Zig | Memory MiB, Go | Memory MiB, Java |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `s3_get_1k` | 4.6 | 8.1 | 269.0 | 1.0 | 0.8 | 57.5 | 2.5 | 13.3 | 133.7 |
| `dynamodb_get` | 4.8 | 8.1 | 264.3 | 1.1 | 0.9 | 63.4 | 2.6 | 13.0 | 130.9 |

Java runs without a class data archive of the application or ahead-of-time compilation, which can shorten its start. Those were not measured.

## Steady state

Each case starts a new process, sends 48,000 warm-up requests and then 4,800 timed requests, or 4,800 and 480 for 1 MiB. Java needs that many before its speed settles. The numbers are medians of three rounds. Latency is p50 / p95 in microseconds.

| Scenario | Tasks | Zig req/s | Go req/s | Java req/s | Zig latency | Go latency | Java latency |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `s3_get_1k` | 1 | 14,559 | 11,164 | 14,080 | 67 / 77 | 86 / 99 | 69 / 81 |
| `s3_get_1k` | 4 | 35,863 | 29,527 | 34,932 | 107 / 149 | 114 / 275 | 108 / 150 |
| `s3_get_1k` | 16 | 12,089 | 24,159 | 37,016 | 1,111 / 3,020 | 616 / 1,269 | 426 / 491 |
| `s3_get_1m` | 1 | 1,583 | 1,762 | 1,629 | 614 / 715 | 541 / 631 | 603 / 649 |
| `s3_get_1m` | 4 | 1,809 | 2,015 | 2,101 | 2,182 / 2,408 | 1,980 / 2,390 | 1,891 / 2,184 |
| `s3_get_1m` | 16 | 1,677 | 1,947 | 2,094 | 9,527 / 9,782 | 7,956 / 8,710 | 7,601 / 8,292 |
| `s3_put_1m` | 1 | 511 | 425 | 358 | 1,943 / 2,110 | 2,672 / 2,941 | 2,665 / 3,598 |
| `s3_put_1m` | 4 | 1,588 | 963 | 631 | 2,564 / 2,825 | 4,213 / 4,485 | 6,323 / 6,646 |
| `s3_put_1m` | 16 | 1,718 | 1,015 | 686 | 9,288 / 9,714 | 15,673 / 16,306 | 23,435 / 24,534 |
| `sqs_send` | 1 | 9,954 | 11,246 | 15,090 | 98 / 112 | 86 / 99 | 65 / 76 |
| `sqs_send` | 4 | 24,906 | 25,759 | 33,053 | 157 / 193 | 140 / 263 | 118 / 153 |
| `sqs_send` | 16 | 25,336 | 21,107 | 37,491 | 622 / 702 | 686 / 1,406 | 419 / 479 |
| `sqs_receive_10` | 1 | 9,593 | 10,191 | 13,600 | 103 / 114 | 96 / 106 | 72 / 81 |
| `sqs_receive_10` | 4 | 24,432 | 21,733 | 32,076 | 159 / 202 | 153 / 346 | 120 / 159 |
| `sqs_receive_10` | 16 | 23,651 | 19,116 | 38,814 | 674 / 751 | 731 / 1,628 | 402 / 460 |
| `dynamodb_get` | 1 | 10,081 | 11,272 | 14,820 | 98 / 108 | 87 / 96 | 66 / 76 |
| `dynamodb_get` | 4 | 24,495 | 24,274 | 31,573 | 159 / 201 | 145 / 284 | 123 / 157 |
| `dynamodb_get` | 16 | 24,533 | 20,467 | 37,564 | 643 / 711 | 725 / 1,414 | 425 / 475 |
| `dynamodb_put` | 1 | 9,440 | 10,581 | 14,156 | 102 / 118 | 90 / 109 | 68 / 87 |
| `dynamodb_put` | 4 | 24,651 | 23,952 | 32,797 | 158 / 199 | 151 / 282 | 118 / 157 |
| `dynamodb_put` | 16 | 24,058 | 20,661 | 36,412 | 668 / 718 | 714 / 1,407 | 431 / 483 |

In most rows the rounds differ by less than 10%. `s3_put_1m` with one task varies the most, by 29% to 75%, so its order is not certain. Do not read anything into small differences.

## Memory

Peak resident memory of the whole process in MiB, in the steady-state runs. Java sizes its heap from the memory of the machine, and a lower limit such as `-Xmx` would reduce it. That was not measured.

| Scenario | Zig, 1 task | Go, 1 task | Java, 1 task | Zig, 16 tasks | Go, 16 tasks | Java, 16 tasks |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `s3_get_1k` | 2.8 | 21.1 | 742.7 | 15.6 | 26.3 | 685.8 |
| `s3_get_1m` | 6.0 | 21.8 | 861.8 | 42.1 | 43.3 | 1,221.3 |
| `s3_put_1m` | 3.7 | 20.7 | 669.6 | 8.5 | 24.1 | 651.1 |
| `sqs_send` | 2.8 | 20.7 | 724.1 | 9.1 | 25.4 | 865.8 |
| `sqs_receive_10` | 2.8 | 21.0 | 662.3 | 17.0 | 25.8 | 849.2 |
| `dynamodb_get` | 2.8 | 21.0 | 652.2 | 13.8 | 26.0 | 664.0 |
| `dynamodb_put` | 2.8 | 21.1 | 664.6 | 10.0 | 26.4 | 685.4 |

## Deployment size

Megabytes of the benchmark client with S3, SQS and DynamoDB. The Zig and Go programs are stripped and need no runtime. The Java runtime is a reduced one made with `jlink`.

| Zig | Go | Java, JAR files | Java, JAR files and runtime |
| ---: | ---: | ---: | ---: |
| 1.1 | 9.2 | 15.6 | 75.7 |

## Why Zig is not always fastest

Two things in this library cost more than the rest of its work together:

- It sends the headers and the body of a request in two writes. Java sends them in one.
- It starts a timer for every attempt and cancels it when the answer arrives. With many tasks this can take most of the CPU time.

In a test build without either, `dynamodb_get` rose from about 9,800 to 19,000 requests per second with one task, and from about 25,000 to 45,000 with 16. The released library does not have these changes.

## Run it again

Put Go 1.26.5, a Java 25.0.5.1 JDK and Maven 3.10.3 on your `PATH`, then run:

```bash
python3 tests/benchmark/compare.py zig
```

It takes about 14 minutes and downloads the two SDKs. CI does not run it. It only checks that these tables match the saved results.

Not measured: live AWS, TLS, Linux, asynchronous clients, and allocations in Go and Java.
