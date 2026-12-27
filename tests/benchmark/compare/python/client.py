"""Runs one scenario with the AWS SDK for Python (boto3), like ../../client.zig.

client.py MODE SCENARIO PORT CONCURRENCY WARMUP REQUESTS
"""
from concurrent.futures import ThreadPoolExecutor
import json
import os
import sys
import time

# Settings of the user must not change what is measured.
os.environ.update(AWS_CONFIG_FILE=os.devnull, AWS_SHARED_CREDENTIALS_FILE=os.devnull)
os.environ.pop("AWS_PROFILE", None)

import boto3
from botocore.config import Config
from botocore.handlers import add_expect_header

QUEUE = "https://sqs.us-east-1.amazonaws.com/123456789012/benchmark"


def pattern(n):
    return bytes(ord("a") + i % 26 for i in range(n))


def expect(right):
    if not right:
        raise ValueError("wrong answer")


def phase(send, concurrency, requests, times=None):
    """Split the requests between threads and return the time until all are done."""
    if concurrency < 1 or requests % concurrency:
        raise ValueError("invalid arguments")
    each = requests // concurrency
    clock = time.perf_counter_ns

    def work(task):
        for i in range(each):
            begin = clock()
            send()
            if times is not None:
                times[task * each + i] = clock() - begin

    with ThreadPoolExecutor(concurrency) as pool:
        started = clock()
        for task in [pool.submit(work, task) for task in range(concurrency)]:
            task.result()
        return clock() - started


def scenario(name, port, concurrency, verify):
    """Lengths and counts are always checked, contents only with verify."""
    def client(service):
        return boto3.client(
            service, region_name="us-east-1", endpoint_url=f"http://127.0.0.1:{port}",
            aws_access_key_id="BENCHMARK", aws_secret_access_key="not-a-secret",
            config=Config(
                retries={"total_max_attempts": 3, "mode": "standard"},
                # The default of 10 would close connections with 16 threads.
                max_pool_connections=concurrency,
                s3={"addressing_style": "path"},
                # Every client then hashes an upload once, with SHA-256, to sign it.
                request_checksum_calculation="when_required", response_checksum_validation="when_required"))

    if name == "s3_put_1m":
        s3, large = client("s3"), pattern(1 << 20)
        # No other client waits for "100 Continue" before an upload.
        s3.meta.events.unregister("before-call.s3", add_expect_header)
        return lambda: s3.put_object(Bucket="benchmark", Key="upload", Body=large)
    if name in ("s3_get_1k", "s3_get_1m"):
        s3 = client("s3")
        key, length = ("small", 1024) if name == "s3_get_1k" else ("large", 1 << 20)
        content = pattern(length) if verify else None

        def get():
            body = s3.get_object(Bucket="benchmark", Key=key)["Body"].read()
            expect(len(body) == length and (not verify or body == content))
        return get
    if name in ("sqs_send", "sqs_receive_10"):
        sqs, message = client("sqs"), pattern(256).decode()
        if name == "sqs_send":
            return lambda: expect(sqs.send_message(QueueUrl=QUEUE, MessageBody=message)["MessageId"] == "m-0")

        def receive():
            messages = sqs.receive_message(QueueUrl=QUEUE, MaxNumberOfMessages=10)["Messages"]
            expect(len(messages) == 10 and (not verify or all(m["Body"] == message for m in messages)))
        return receive
    if name in ("dynamodb_get", "dynamodb_put"):
        dynamodb, key = client("dynamodb"), {"pk": {"S": "user-42"}}
        item = key | {f"field{i}": {"S": pattern(100).decode()} for i in range(8)}
        if name == "dynamodb_put":
            return lambda: dynamodb.put_item(TableName="Benchmark", Item=item)

        def get_item():
            got = dynamodb.get_item(TableName="Benchmark", Key=key)["Item"]
            expect(len(got) == len(item) and (not verify or got == item))
        return get_item
    raise ValueError("unknown scenario")


def main():
    mode, name, port, *numbers = sys.argv[1:]
    concurrency, warmup, requests = map(int, numbers)
    send = scenario(name, port, concurrency, mode == "check")
    phase(send, concurrency, warmup)
    times = [0] * requests
    elapsed = phase(send, concurrency, requests, times)
    times.sort()

    def rank(percent):
        return times[(requests * percent + 99) // 100 - 1]
    print(json.dumps({"elapsed_ns": elapsed, "p50_ns": rank(50), "p95_ns": rank(95), "max_ns": times[-1]}))


if __name__ == "__main__":
    main()
