// Runs one scenario with the AWS SDK for Go v2, like ../../client.zig.
// client MODE SCENARIO PORT CONCURRENCY WARMUP REQUESTS   PORT can also be a URL.
package main

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"os"
	"slices"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/credentials"
	"github.com/aws/aws-sdk-go-v2/service/dynamodb"
	"github.com/aws/aws-sdk-go-v2/service/dynamodb/types"
	"github.com/aws/aws-sdk-go-v2/service/s3"
	"github.com/aws/aws-sdk-go-v2/service/sqs"
)

const queue = "https://sqs.us-east-1.amazonaws.com/123456789012/benchmark"

var (
	small     = pattern(1024)
	message   = string(pattern(256))
	attribute = string(pattern(100))
	large     []byte
	verify    bool

	errWrong = errors.New("wrong answer")
)

func pattern(n int) []byte {
	b := make([]byte, n)
	for i := range b {
		b[i] = 'a' + byte(i%26)
	}
	return b
}

func main() {
	if err := run(os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}

func run(args []string) error {
	if len(args) != 6 {
		return errors.New("invalid arguments")
	}
	var n [3]int
	for i, text := range args[3:] {
		value, err := strconv.Atoi(text)
		if err != nil {
			return err
		}
		n[i] = value
	}
	concurrency, warmup, requests := n[0], n[1], n[2]
	verify = args[0] == "check"
	if verify || args[1] == "s3_put_1m" {
		large = pattern(1 << 20)
	}
	send, err := scenario(args[1], args[2])
	if err != nil {
		return err
	}
	if _, err := phase(send, concurrency, warmup, nil); err != nil {
		return err
	}
	times := make([]int64, requests)
	elapsed, err := phase(send, concurrency, requests, times)
	if err != nil {
		return err
	}
	slices.Sort(times)
	rank := func(percent int) int64 { return times[(len(times)*percent+99)/100-1] }
	fmt.Printf("{\"elapsed_ns\":%d,\"p50_ns\":%d,\"p95_ns\":%d,\"max_ns\":%d}\n", elapsed.Nanoseconds(), rank(50), rank(95), times[len(times)-1])
	return nil
}

// phase splits the requests between goroutines and returns the time until all are done.
func phase(send func(context.Context) error, concurrency, requests int, times []int64) (time.Duration, error) {
	if concurrency < 1 || requests%concurrency != 0 {
		return 0, errors.New("invalid arguments")
	}
	each := requests / concurrency
	failures := make([]error, concurrency)
	var group sync.WaitGroup
	started := time.Now()
	for task := range concurrency {
		group.Go(func() {
			for i := range each {
				begin := time.Now()
				if err := send(context.Background()); err != nil {
					failures[task] = err
					return
				}
				if times != nil {
					times[task*each+i] = time.Since(begin).Nanoseconds()
				}
			}
		})
	}
	group.Wait()
	return time.Since(started), errors.Join(failures...)
}

// Lengths and counts are always checked, contents only with verify.
func scenario(name, port string) (func(context.Context) error, error) {
	endpoint := port
	if !strings.Contains(port, "://") {
		endpoint = "http://127.0.0.1:" + port
	}
	config := aws.Config{
		Region:           "us-east-1",
		Credentials:      credentials.NewStaticCredentialsProvider("BENCHMARK", "not-a-secret", ""),
		BaseEndpoint:     aws.String(endpoint),
		RetryMaxAttempts: 3,
		// Every client then hashes an upload once, with SHA-256, to sign it.
		RequestChecksumCalculation: aws.RequestChecksumCalculationWhenRequired,
		ResponseChecksumValidation: aws.ResponseChecksumValidationWhenRequired,
	}
	switch name {
	case "s3_get_1k", "s3_get_1m", "s3_put_1m":
		client := s3.NewFromConfig(config, func(o *s3.Options) { o.UsePathStyle = true })
		if name == "s3_put_1m" {
			return func(ctx context.Context) error {
				_, err := client.PutObject(ctx, &s3.PutObjectInput{Bucket: aws.String("benchmark"), Key: aws.String("upload"), Body: bytes.NewReader(large)})
				return err
			}, nil
		}
		key, length, expected := "small", len(small), small
		if name == "s3_get_1m" {
			key, length, expected = "large", 1<<20, large
		}
		return func(ctx context.Context) error {
			out, err := client.GetObject(ctx, &s3.GetObjectInput{Bucket: aws.String("benchmark"), Key: aws.String(key)})
			if err != nil {
				return err
			}
			defer out.Body.Close()
			body, err := io.ReadAll(out.Body)
			if err != nil {
				return err
			}
			if len(body) != length || (verify && !bytes.Equal(body, expected)) {
				return errWrong
			}
			return nil
		}, nil
	case "sqs_send":
		client := sqs.NewFromConfig(config)
		return func(ctx context.Context) error {
			out, err := client.SendMessage(ctx, &sqs.SendMessageInput{QueueUrl: aws.String(queue), MessageBody: aws.String(message)})
			if err == nil && aws.ToString(out.MessageId) != "m-0" {
				return errWrong
			}
			return err
		}, nil
	case "sqs_receive_10":
		client := sqs.NewFromConfig(config)
		return func(ctx context.Context) error {
			out, err := client.ReceiveMessage(ctx, &sqs.ReceiveMessageInput{QueueUrl: aws.String(queue), MaxNumberOfMessages: 10})
			if err != nil {
				return err
			}
			if len(out.Messages) != 10 {
				return errWrong
			}
			if verify {
				for _, m := range out.Messages {
					if aws.ToString(m.Body) != message {
						return errWrong
					}
				}
			}
			return nil
		}, nil
	case "dynamodb_get", "dynamodb_put":
		client := dynamodb.NewFromConfig(config)
		key := map[string]types.AttributeValue{"pk": &types.AttributeValueMemberS{Value: "user-42"}}
		item := map[string]types.AttributeValue{"pk": key["pk"]}
		for i := range 8 {
			item[fmt.Sprintf("field%d", i)] = &types.AttributeValueMemberS{Value: attribute}
		}
		if name == "dynamodb_put" {
			return func(ctx context.Context) error {
				_, err := client.PutItem(ctx, &dynamodb.PutItemInput{TableName: aws.String("Benchmark"), Item: item})
				return err
			}, nil
		}
		return func(ctx context.Context) error {
			out, err := client.GetItem(ctx, &dynamodb.GetItemInput{TableName: aws.String("Benchmark"), Key: key})
			if err != nil {
				return err
			}
			if len(out.Item) != len(item) {
				return errWrong
			}
			if verify {
				for name, value := range item {
					got, ok := out.Item[name].(*types.AttributeValueMemberS)
					if !ok || got.Value != value.(*types.AttributeValueMemberS).Value {
						return errWrong
					}
				}
			}
			return nil
		}, nil
	}
	return nil, errors.New("unknown scenario")
}
