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

macOS 26.7.3, Apple M5 Pro with 15 logical CPUs, 48 GiB of memory, Zig 0.17.1, library commit `8ad6ca22`. The [raw results](../tests/benchmark/results/2026-12-25-darwin-arm64-8ad6ca22.json) hold every round.

### Speed

Requests per second with the lowest and highest round in parentheses, and latency in microseconds.

| Scenario | Tasks | ReleaseFast req/s | p50 | p95 | ReleaseSmall req/s | p50 | p95 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `http_get_1k` | 1 | 21,995 (21,928–22,124) | 44 | 51 | 21,503 (21,264–21,604) | 45 | 52 |
| `http_get_1k` | 4 | 47,378 (45,080–47,782) | 84 | 90 | 47,118 (46,936–47,423) | 84 | 92 |
| `http_get_1k` | 16 | 48,414 (46,617–48,522) | 328 | 346 | 48,483 (47,508–48,707) | 327 | 346 |
| `s3_get_1k` | 1 | 17,033 (16,457–17,212) | 58 | 64 | 15,656 (14,777–16,119) | 63 | 70 |
| `s3_get_1k` | 4 | 44,504 (44,367–44,887) | 88 | 101 | 43,656 (42,904–44,456) | 89 | 106 |
| `s3_get_1k` | 16 | 46,005 (45,763–46,538) | 343 | 376 | 45,954 (45,399–45,983) | 344 | 378 |
| `s3_get_1m` | 1 | 1,659 (1,516–1,697) | 589 | 676 | 999 (902–1,023) | 998 | 1,109 |
| `s3_get_1m` | 4 | 1,816 (1,774–1,852) | 2,197 | 2,394 | 2,414 (2,369–2,464) | 1,629 | 1,816 |
| `s3_get_1m` | 16 | 1,705 (1,689–1,707) | 9,384 | 9,680 | 2,013 (1,989–2,044) | 7,727 | 8,654 |
| `s3_put_1m` | 1 | 851 (833–853) | 1,175 | 1,213 | 607 (591–763) | 1,846 | 1,986 |
| `s3_put_1m` | 4 | 1,664 (1,509–1,785) | 2,444 | 2,694 | 1,648 (1,509–1,842) | 2,475 | 2,745 |
| `s3_put_1m` | 16 | 1,774 (1,743–1,788) | 9,001 | 9,459 | 1,775 (1,772–1,812) | 8,998 | 9,382 |
| `sqs_send` | 1 | 16,556 (15,709–16,965) | 58 | 66 | 15,433 (14,819–15,631) | 64 | 71 |
| `sqs_send` | 4 | 44,729 (43,794–44,902) | 88 | 101 | 43,589 (43,449–43,938) | 89 | 108 |
| `sqs_send` | 16 | 46,321 (45,972–46,520) | 343 | 366 | 45,853 (45,164–46,196) | 344 | 376 |
| `sqs_receive_10` | 1 | 15,458 (15,101–15,602) | 65 | 70 | 13,969 (13,526–13,993) | 72 | 78 |
| `sqs_receive_10` | 4 | 43,897 (43,557–44,618) | 89 | 106 | 42,226 (41,941–42,710) | 93 | 110 |
| `sqs_receive_10` | 16 | 46,019 (45,597–46,119) | 343 | 378 | 44,853 (44,366–45,713) | 350 | 384 |
| `dynamodb_get` | 1 | 16,500 (16,332–17,054) | 60 | 66 | 14,828 (14,443–14,953) | 67 | 73 |
| `dynamodb_get` | 4 | 44,344 (44,133–45,026) | 88 | 104 | 43,609 (43,337–43,680) | 90 | 106 |
| `dynamodb_get` | 16 | 46,002 (45,861–46,355) | 343 | 377 | 45,675 (45,524–45,921) | 345 | 384 |
| `dynamodb_put` | 1 | 16,808 (16,623–16,905) | 58 | 65 | 15,306 (14,911–15,400) | 65 | 71 |
| `dynamodb_put` | 4 | 44,737 (42,671–44,772) | 87 | 101 | 43,319 (42,154–43,394) | 90 | 111 |
| `dynamodb_put` | 16 | 46,103 (43,501–46,555) | 343 | 377 | 45,960 (44,912–46,181) | 344 | 374 |

### Memory

Peak resident memory of the whole process in MiB, and what one request allocates with one task in ReleaseFast. The allocated size counts every byte requested, including buffers that are replaced while they grow, so it is higher than the memory in use.

| Scenario | 1 task, Fast | 1 task, Small | 4 tasks, Fast | 4 tasks, Small | 16 tasks, Fast | 16 tasks, Small | Allocations | Allocated KiB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `http_get_1k` | 2.3 | 2.3 | 3.0 | 3.0 | 3.8 | 3.7 | 2 | 9.6 |
| `s3_get_1k` | 2.7 | 2.5 | 5.3 | 5.3 | 7.4 | 7.2 | 11 | 8.1 |
| `s3_get_1m` | 5.9 | 5.7 | 17.2 | 15.9 | 30.2 | 32.3 | 15 | 5,861.5 |
| `s3_put_1m` | 3.6 | 3.4 | 5.0 | 4.6 | 6.7 | 6.5 | 10 | 2.9 |
| `sqs_send` | 2.7 | 2.5 | 4.4 | 4.0 | 6.1 | 5.9 | 10 | 3.9 |
| `sqs_receive_10` | 2.7 | 2.5 | 6.5 | 6.3 | 7.4 | 8.2 | 12 | 18.2 |
| `dynamodb_get` | 2.7 | 2.5 | 5.3 | 5.2 | 7.0 | 6.8 | 14 | 10.0 |
| `dynamodb_put` | 2.7 | 2.5 | 4.9 | 4.3 | 6.5 | 6.3 | 10 | 4.5 |

### Binary size

Bytes of the stripped benchmark client, built for the real HTTPS endpoints.

| ReleaseFast | ReleaseSmall |
| ---: | ---: |
| 1,094,056 | 719,960 |

## Reading the numbers

- **Small requests with 4 or more tasks are close to the reference.** They reach 90% or more of `http_get_1k`, so the server and local networking set most of the limit. Use the rows with one task to compare versions.
- **They were slower before.** The [first baseline](../tests/benchmark/results/2026-12-25-darwin-arm64.json), from commit `6f19bc19`, sent a request with a body in two writes, and it started and canceled a timer for every attempt. `dynamodb_get` then reached 10,181 requests per second with one task and 25,895 with 16, and `s3_get_1k` reached 10,876 with 16.
- 1 MiB downloads gain little from more tasks. The [other SDKs](sdk-comparison.md) show the same.
- A second full run of the first baseline gave medians within 7% for throughput, 9% for latency and 10% for memory. Treat smaller differences as noise.
- Not measured: live AWS, TLS and Linux. For cold starts and other SDKs, see the [SDK comparison](sdk-comparison.md).

## Run it again

```bash
zig build benchmark
```

It takes about two minutes, needs Python 3 and prints the rows of the tables. The raw results go to `tests/benchmark/results`, in a file named after the date, system and commit. Close other programs first, and compare only results from the same machine.

`zig build benchmark-check` checks the answers without measuring, and that these tables match the saved results. CI runs it as part of `integration`.
