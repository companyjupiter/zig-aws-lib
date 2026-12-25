# Benchmarks

English · [한국어](benchmarks.ko.md)

A baseline for comparing later versions of the library. It measures the client's own cost against a local server. It does not show how fast AWS answers, and it does not include TLS.

## What is measured

| Scenario | Request |
| --- | --- |
| `http_get_1k` | The 1 KiB download with `std.http.Client` alone, without this library. A reference for the other rows |
| `s3_get_1k`, `s3_get_1m` | `getObject` with a 1 KiB or 1 MiB object |
| `s3_put_1m` | `putBytes` with 1 MiB, including its SHA-256 |
| `sqs_send` | `sendMessage` with a 256-byte body |
| `sqs_receive_10` | `receiveMessage` with ten 256-byte messages |
| `dynamodb_get`, `dynamodb_put` | A typed item of about 1 KiB with nine attributes |

- The [server](../tests/benchmark/server.zig) runs on the same machine and gives fixed answers. It is not the AWS Emulator.
- Before timing, every request body and every answer is compared with the expected content. During timing, lengths and counts are checked, and a retry or a rejected request stops the run.
- Each case starts a new process, sends 480 warm-up requests and then 4,800 timed requests, or 48 and 480 for 1 MiB. Connections are reused.
- There are five rounds, and each round visits every case. The tables show the median of the rounds.
- Tasks run in parallel through `client.share()`. Each one resets its arena after every request.

## Results

macOS 26.7.3, Apple M5 Pro with 15 logical CPUs, 48 GiB of memory, Zig 0.17.1, library commit `6f19bc19`. The [raw results](../tests/benchmark/results/2026-12-25-darwin-arm64.json) hold every round.

### Speed

Requests per second with the lowest and highest round in parentheses, and latency in microseconds.

| Scenario | Tasks | ReleaseFast req/s | p50 | p95 | ReleaseSmall req/s | p50 | p95 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `http_get_1k` | 1 | 21,972 (21,868–22,157) | 44 | 51 | 21,627 (21,465–21,678) | 45 | 51 |
| `http_get_1k` | 4 | 47,493 (46,575–47,661) | 84 | 91 | 47,215 (46,815–47,311) | 84 | 92 |
| `http_get_1k` | 16 | 48,599 (46,826–48,744) | 326 | 346 | 48,506 (48,463–48,597) | 327 | 347 |
| `s3_get_1k` | 1 | 15,175 (14,861–15,248) | 64 | 73 | 13,642 (13,533–13,761) | 72 | 81 |
| `s3_get_1k` | 4 | 36,474 (35,632–37,114) | 106 | 145 | 35,069 (34,323–35,647) | 110 | 149 |
| `s3_get_1k` | 16 | 10,876 (9,896–11,316) | 1,267 | 3,228 | 10,292 (9,327–10,783) | 1,318 | 3,444 |
| `s3_get_1m` | 1 | 1,635 (1,597–1,654) | 599 | 683 | 998 (939–1,053) | 988 | 1,082 |
| `s3_get_1m` | 4 | 1,782 (1,773–1,796) | 2,234 | 2,420 | 2,355 (2,190–2,373) | 1,664 | 1,933 |
| `s3_get_1m` | 16 | 1,693 (1,689–1,710) | 9,401 | 9,683 | 2,036 (2,031–2,059) | 7,666 | 8,564 |
| `s3_put_1m` | 1 | 818 (812–819) | 1,229 | 1,256 | 580 (575–596) | 1,922 | 2,189 |
| `s3_put_1m` | 4 | 1,624 (1,574–1,659) | 2,513 | 2,795 | 1,615 (1,529–1,776) | 2,533 | 2,892 |
| `s3_put_1m` | 16 | 1,741 (1,715–1,749) | 9,137 | 9,525 | 1,763 (1,746–1,783) | 9,065 | 9,536 |
| `sqs_send` | 1 | 10,395 (10,188–10,404) | 94 | 106 | 9,674 (9,599–9,789) | 101 | 114 |
| `sqs_send` | 4 | 24,849 (24,680–24,988) | 157 | 196 | 24,463 (24,423–24,555) | 159 | 200 |
| `sqs_send` | 16 | 25,859 (12,266–26,000) | 612 | 680 | 26,085 (25,997–26,178) | 608 | 658 |
| `sqs_receive_10` | 1 | 9,944 (9,926–9,997) | 98 | 109 | 8,704 (8,629–8,798) | 114 | 124 |
| `sqs_receive_10` | 4 | 24,616 (24,595–24,761) | 158 | 200 | 23,796 (23,533–23,925) | 164 | 205 |
| `sqs_receive_10` | 16 | 25,791 (25,419–26,023) | 612 | 671 | 25,908 (25,604–25,944) | 613 | 653 |
| `dynamodb_get` | 1 | 10,181 (10,129–10,224) | 97 | 106 | 9,569 (9,498–9,603) | 103 | 114 |
| `dynamodb_get` | 4 | 24,807 (24,731–24,876) | 157 | 196 | 24,329 (24,271–24,729) | 160 | 202 |
| `dynamodb_get` | 16 | 25,895 (16,171–25,981) | 612 | 670 | 25,990 (25,900–26,157) | 610 | 657 |
| `dynamodb_put` | 1 | 10,289 (10,247–10,322) | 96 | 105 | 9,690 (9,653–9,728) | 101 | 113 |
| `dynamodb_put` | 4 | 24,854 (24,795–24,956) | 157 | 195 | 24,533 (24,357–24,546) | 159 | 201 |
| `dynamodb_put` | 16 | 25,965 (17,059–26,012) | 610 | 666 | 26,034 (22,326–26,175) | 610 | 656 |

### Memory

Peak resident memory of the whole process in MiB, and what one request allocates with one task in ReleaseFast. The allocated size counts every byte requested, including buffers that are replaced while they grow, so it is higher than the memory in use.

| Scenario | 1 task, Fast | 1 task, Small | 4 tasks, Fast | 4 tasks, Small | 16 tasks, Fast | 16 tasks, Small | Allocations | Allocated KiB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `http_get_1k` | 2.3 | 2.2 | 3.0 | 3.0 | 3.8 | 3.8 | 2 | 9.6 |
| `s3_get_1k` | 2.8 | 2.6 | 6.3 | 6.2 | 9.3 | 9.2 | 11 | 8.1 |
| `s3_get_1m` | 5.9 | 5.8 | 17.4 | 15.6 | 32.8 | 32.1 | 15 | 5,862.0 |
| `s3_put_1m` | 3.7 | 3.5 | 5.0 | 4.7 | 8.3 | 7.7 | 10 | 2.9 |
| `sqs_send` | 2.8 | 2.5 | 4.4 | 4.3 | 8.1 | 7.3 | 10 | 3.9 |
| `sqs_receive_10` | 2.8 | 2.6 | 6.6 | 6.4 | 10.5 | 9.6 | 12 | 18.2 |
| `dynamodb_get` | 2.8 | 2.6 | 5.9 | 5.5 | 9.5 | 8.7 | 14 | 10.0 |
| `dynamodb_put` | 2.9 | 2.7 | 4.9 | 4.5 | 8.4 | 7.8 | 10 | 4.5 |

### Binary size

Bytes of the stripped benchmark client, built for the real HTTPS endpoints.

| ReleaseFast | ReleaseSmall |
| ---: | ---: |
| 1,110,472 | 720,328 |

## Reading the numbers

- **Small S3 downloads slow down with 16 tasks.** Each attempt starts a timer for its time limit and cancels it when the answer arrives. With many tasks, canceling uses most of the CPU time. In a test build without the timer, `s3_get_1k` came close to `http_get_1k`.
- **SQS and DynamoDB requests stop at about 26,000 per second.** The library sends the headers and the body in two writes. In a test build that used one write and no timer, `dynamodb_get` reached about 45,000 with 16 tasks and 19,000 with one.
- 1 MiB downloads gain little from more tasks. The [other SDKs](sdk-comparison.md) show the same.
- A second full run on the same machine gave medians within 7% for throughput, 9% for latency and 10% for memory. Treat smaller differences as noise.
- Not measured: live AWS, TLS and Linux. For cold starts and other SDKs, see the [SDK comparison](sdk-comparison.md).

## Run it again

```bash
zig build benchmark
```

It takes about two minutes, needs Python 3 and prints the rows of the tables. The raw results go to `tests/benchmark/results`, in a file named after the date, system and commit. Close other programs first, and compare only results from the same machine.

`zig build benchmark-check` checks the answers without measuring, and that these tables match the saved results. CI runs it as part of `integration`.
