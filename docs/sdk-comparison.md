# SDK comparison

English · [한국어](sdk-comparison.ko.md)

This library next to the AWS SDKs for Python (boto3), Go v2 and Java 2.x, with the same requests against the same local server. It measures the cost of each client, not the speed of AWS. The scenarios are those of the [benchmarks](benchmarks.md). [Python](#python) comes first and was measured on another computer than [Go and Java](#go-and-java-setup), so each has its own tables, on macOS and with plain HTTP. [Linux and TLS](#linux-and-tls) cover Zig and Go only.

- **Zig starts fastest, uses the least memory and has the smallest deployment.**
- Zig handles 11 to 30 times as many small requests as boto3 for Python.
- Zig also handles more small S3, SQS and DynamoDB requests than Go and Java, even after a long warm-up of both.
- Zig is faster than all three at 1 MiB uploads. At 1 MiB downloads it is faster than boto3, but Go is fastest with one task and Java with 4 or 16.
- On Linux, Zig handles 1.7 to 3.6 times as many small requests as Go with `GOGC=400`, with and without TLS. Go with that setting is faster at 1 MiB uploads over TLS.

## Python

Zig next to the AWS SDK for Python (boto3), with the same kind of server and requests as for the other SDKs. This ran on another computer, so compare its rows with each other and not with those for Go and Java.

- Zig handles 11 to 30 times as many small requests, and 1.6 to 4.2 times as many at 1 MiB.
- A new process with boto3 takes about 370 ms for one request. Most of that is spent loading Python and boto3, not on the request.
- More threads hardly help boto3, because Python runs the code of one thread at a time. Several processes can use more processors, but were not measured.

Setup: macOS 26.5.2, Apple M4 Pro with 12 logical CPUs, 48 GiB of memory, Zig 0.17.1 ReleaseFast with library commit `10ef79f4`, Python 3.15.3 and boto3 1.45.8. The [raw results](../tests/benchmark/results/2026-12-27-darwin-arm64-10ef79f4-python.json) hold every run. boto3 shares one client between threads, with a connection for each. As with the other SDKs, its extra checksums and `Expect: 100-continue` are turned off.

### Cold start with Python

Medians of 20 runs.

| Scenario | Total ms, Zig | Total ms, Python | First request ms, Zig | First request ms, Python | Memory MiB, Zig | Memory MiB, Python |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `s3_get_1k` | 5.2 | 378.0 | 1.3 | 6.5 | 2.5 | 71.6 |
| `dynamodb_get` | 5.6 | 369.8 | 1.6 | 6.4 | 2.5 | 64.9 |

### Steady state with Python

Each case sends 480 warm-up requests and then 4,800 timed requests, or 48 and 480 for 1 MiB. The numbers are medians of three rounds. Latency is p50 / p95 in microseconds.

| Scenario | Tasks | Zig req/s | Python req/s | Zig latency | Python latency |
| --- | ---: | ---: | ---: | ---: | ---: |
| `s3_get_1k` | 1 | 31,378 | 2,576 | 28 / 56 | 365 / 527 |
| `s3_get_1k` | 4 | 74,958 | 3,050 | 52 / 71 | 1,222 / 2,290 |
| `s3_get_1k` | 16 | 94,568 | 3,239 | 152 / 236 | 4,393 / 9,760 |
| `s3_get_1m` | 1 | 3,989 | 2,405 | 239 / 308 | 398 / 446 |
| `s3_get_1m` | 4 | 9,522 | 2,840 | 364 / 597 | 1,358 / 1,920 |
| `s3_get_1m` | 16 | 10,299 | 2,866 | 1,195 / 2,756 | 5,045 / 8,922 |
| `s3_put_1m` | 1 | 1,950 | 1,197 | 512 / 539 | 825 / 854 |
| `s3_put_1m` | 4 | 3,858 | 2,014 | 1,062 / 1,142 | 1,945 / 2,550 |
| `s3_put_1m` | 16 | 8,574 | 2,051 | 1,438 / 3,194 | 7,497 / 10,660 |
| `sqs_send` | 1 | 33,728 | 3,083 | 29 / 34 | 321 / 376 |
| `sqs_send` | 4 | 74,050 | 3,326 | 53 / 73 | 1,146 / 1,913 |
| `sqs_send` | 16 | 95,820 | 3,435 | 151 / 233 | 4,263 / 8,357 |
| `sqs_receive_10` | 1 | 31,702 | 2,854 | 31 / 36 | 347 / 367 |
| `sqs_receive_10` | 4 | 71,459 | 3,292 | 55 / 73 | 1,171 / 1,996 |
| `sqs_receive_10` | 16 | 93,868 | 3,202 | 153 / 237 | 4,589 / 9,088 |
| `dynamodb_get` | 1 | 34,206 | 2,919 | 29 / 33 | 337 / 370 |
| `dynamodb_get` | 4 | 74,074 | 3,244 | 53 / 71 | 1,171 / 2,018 |
| `dynamodb_get` | 16 | 92,849 | 3,160 | 155 / 239 | 4,658 / 9,138 |
| `dynamodb_put` | 1 | 34,362 | 2,843 | 28 / 34 | 340 / 421 |
| `dynamodb_put` | 4 | 72,488 | 3,131 | 54 / 74 | 1,217 / 2,104 |
| `dynamodb_put` | 16 | 94,544 | 3,150 | 154 / 236 | 4,719 / 9,139 |

In the middle case the rounds differ by 6% for Zig and 10% for Python, and by up to 53% in the worst one. Other programs were running on the computer. Three earlier runs were discarded because their rounds differed by more than 12% in the middle case.

### Memory with Python

Peak resident memory in MiB, in the steady-state runs.

| Scenario | Zig, 1 task | Python, 1 task | Zig, 16 tasks | Python, 16 tasks |
| --- | ---: | ---: | ---: | ---: |
| `s3_get_1k` | 2.6 | 73.2 | 8.5 | 74.0 |
| `s3_get_1m` | 5.8 | 72.2 | 49.5 | 89.0 |
| `s3_put_1m` | 3.6 | 72.3 | 6.8 | 73.9 |
| `sqs_send` | 2.6 | 63.5 | 7.5 | 65.0 |
| `sqs_receive_10` | 2.7 | 64.1 | 9.6 | 65.3 |
| `dynamodb_get` | 2.7 | 66.6 | 8.2 | 66.8 |
| `dynamodb_put` | 2.7 | 65.1 | 7.0 | 66.4 |

### Deployment size with Python

Megabytes. The Python packages do not include Python itself.

| Zig | Python packages |
| ---: | ---: |
| 1.1 | 25.2 |

## Go and Java setup

| | Version | HTTP client |
| --- | --- | --- |
| Zig | Zig 0.17.1, ReleaseFast, library commit `8ad6ca22` | `std.http.Client` |
| Go | Go 1.26.5, SDK v1.51.2 (`s3` v1.119.3, `sqs` v1.55.3, `dynamodb` v1.76.3) | The SDK's default |
| Java | Temurin 25.0.5.1, SDK 2.61.7, default JVM options | Apache 5, the SDK's default for synchronous clients |

- macOS 26.7.3, Apple M5 Pro with 15 logical CPUs, 48 GiB of memory. The [raw results](../tests/benchmark/results/2026-12-25-darwin-arm64-8ad6ca22-sdks.json) hold every run.
- All clients use one shared client, up to three attempts and the same payloads. No request was retried. Before timing, every client's request bodies and answers are checked.
- The extra checksums of the Go and Java SDKs are turned off, and so are chunked uploads and `Expect: 100-continue` in Java. Every client then hashes an upload once, with SHA-256. With their default settings, these SDKs do more work per upload.
- The Python, Go and Java clients are in [tests/benchmark/compare](../tests/benchmark/compare), with pinned versions. The library does not depend on them.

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

## Linux and TLS

Zig and Go on Linux for arm64, set up as in the [benchmarks](benchmarks.md#linux-and-tls), with library commit `13e8398b` and medians of five rounds. The [raw results](../tests/benchmark/results/2026-12-26-linux-arm64-13e8398b-tls.json) hold every run. Java was not measured here.

Go collects garbage often when a program keeps little memory, as this one does. `GOGC=400` makes it collect less often and use more memory. Processor time is that of the client, in microseconds for each request.

### HTTP

| Scenario | Tasks | Zig req/s | Go req/s | Go req/s, `GOGC=400` | Zig processor time | Go processor time | Go processor time, `GOGC=400` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `s3_get_1k` | 1 | 56,378 | 13,002 | 23,126 | 11 | 52 | 38 |
| `s3_get_1k` | 16 | 152,153 | 8,272 | 41,840 | 23 | 127 | 69 |
| `s3_get_1m` | 1 | 4,054 | 561 | 2,373 | 209 | 825 | 322 |
| `s3_get_1m` | 16 | 4,101 | 899 | 6,441 | 512 | 746 | 344 |
| `s3_put_1m` | 1 | 2,346 | 1,694 | 1,894 | 370 | 524 | 485 |
| `s3_put_1m` | 16 | 10,533 | 4,768 | 10,862 | 415 | 648 | 578 |
| `sqs_send` | 1 | 52,814 | 15,188 | 28,683 | 12 | 42 | 29 |
| `sqs_send` | 16 | 144,437 | 8,794 | 54,180 | 23 | 104 | 54 |
| `sqs_receive_10` | 1 | 43,959 | 11,959 | 22,757 | 15 | 55 | 39 |
| `sqs_receive_10` | 16 | 116,018 | 8,735 | 46,620 | 28 | 126 | 68 |
| `dynamodb_get` | 1 | 53,509 | 13,971 | 28,236 | 12 | 46 | 30 |
| `dynamodb_get` | 16 | 137,427 | 8,958 | 54,547 | 24 | 111 | 56 |
| `dynamodb_put` | 1 | 54,004 | 14,275 | 28,735 | 12 | 44 | 29 |
| `dynamodb_put` | 16 | 141,702 | 9,220 | 56,566 | 24 | 109 | 54 |

### HTTPS

The requests go through a proxy that adds TLS 1.3, so compare these rows with each other and not with those for HTTP.

| Scenario | Tasks | Zig req/s | Go req/s | Go req/s, `GOGC=400` | Zig processor time | Go processor time | Go processor time, `GOGC=400` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `s3_get_1k` | 1 | 21,124 | 7,298 | 10,391 | 15 | 71 | 54 |
| `s3_get_1k` | 16 | 75,901 | 7,818 | 30,610 | 38 | 145 | 78 |
| `s3_get_1m` | 1 | 1,104 | 419 | 1,172 | 608 | 1,183 | 575 |
| `s3_get_1m` | 16 | 4,565 | 1,027 | 4,607 | 877 | 925 | 587 |
| `s3_put_1m` | 1 | 778 | 1,318 | 1,378 | 847 | 410 | 355 |
| `s3_put_1m` | 16 | 4,814 | 4,553 | 7,183 | 1,065 | 568 | 488 |
| `sqs_send` | 1 | 21,075 | 8,188 | 11,537 | 15 | 59 | 43 |
| `sqs_send` | 16 | 75,761 | 9,690 | 31,315 | 37 | 127 | 73 |
| `sqs_receive_10` | 1 | 18,391 | 7,193 | 10,297 | 20 | 74 | 54 |
| `sqs_receive_10` | 16 | 69,640 | 8,413 | 28,724 | 45 | 138 | 82 |
| `dynamodb_get` | 1 | 20,117 | 7,967 | 11,303 | 17 | 63 | 46 |
| `dynamodb_get` | 16 | 73,623 | 9,041 | 30,804 | 40 | 131 | 74 |
| `dynamodb_put` | 1 | 19,185 | 7,931 | 11,085 | 17 | 63 | 45 |
| `dynamodb_put` | 16 | 73,700 | 9,264 | 33,366 | 38 | 133 | 68 |

### First request

Milliseconds for the first `dynamodb_get` of a new process. Medians of 20 runs.

|  | Zig | Go |
| --- | ---: | ---: |
| HTTP | 0.3 | 0.2 |
| HTTPS | 2.1 | 5.7 |

## Reading the numbers

- With 4 or 16 tasks, Zig's small requests come close to the limit of the server and local networking, about 48,000 per second in the [benchmarks](benchmarks.md) on the computer used for Go and Java. The one used for Python reached more. The real distance to the other clients can be larger than these rows show.
- **On Linux, compare Zig with the `GOGC=400` columns.** With its default setting, Go spends much of its time collecting garbage in a program this small, and 16 tasks are often slower than one. A larger program can behave differently.
- Over TLS, 1 MiB costs Zig more processor time than Go with `GOGC=400`: more than twice as much for uploads. Go with that setting is also faster at 1 MiB downloads without TLS and with 16 tasks.
- Zig allocates about 5.7 MiB for a 1 MiB download, because its buffer grows while it reads. How much time this takes was not measured.
- An [earlier run](../tests/benchmark/results/2026-12-25-darwin-arm64-sdks.json) used library commit `53753269`, before two costs of every request were removed. Java was then faster than Zig at SQS and DynamoDB requests, and Zig was slowest at small S3 downloads with 16 tasks.

## Run it again

Put Go 1.26.5, a Java 25.0.5.1 JDK and Maven 3.10.3 on your `PATH`, then run:

```bash
python3 tests/benchmark/compare.py zig
```

It takes about 14 minutes and downloads the two SDKs. CI does not run it. It only checks that these tables match the saved results.

To repeat the Python run, use Python 3.15.3. It takes three to five minutes and downloads boto3:

```bash
python3 tests/benchmark/compare.py zig --python
```

The [benchmarks](benchmarks.md#run-it-again) show how to repeat the Linux and TLS run.

Not measured: live AWS, TLS on macOS, Java and Python on Linux, asynchronous clients, and allocations in the other SDKs.
