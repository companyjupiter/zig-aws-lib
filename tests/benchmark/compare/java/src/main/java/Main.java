import java.net.URI;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import software.amazon.awssdk.auth.credentials.AwsBasicCredentials;
import software.amazon.awssdk.auth.credentials.StaticCredentialsProvider;
import software.amazon.awssdk.awscore.client.builder.AwsClientBuilder;
import software.amazon.awssdk.core.checksums.RequestChecksumCalculation;
import software.amazon.awssdk.core.checksums.ResponseChecksumValidation;
import software.amazon.awssdk.core.sync.RequestBody;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.retries.StandardRetryStrategy;
import software.amazon.awssdk.services.dynamodb.DynamoDbClient;
import software.amazon.awssdk.services.dynamodb.model.AttributeValue;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.sqs.SqsClient;

/**
 * Runs one scenario with the AWS SDK for Java 2.x, like ../../client.zig.
 * Main MODE SCENARIO PORT CONCURRENCY WARMUP REQUESTS
 */
public final class Main {
    private static final String QUEUE = "https://sqs.us-east-1.amazonaws.com/123456789012/benchmark";
    private static final int LARGE = 1 << 20;
    private static boolean verify;

    interface Call {
        void send() throws Exception;
    }

    private static byte[] pattern(int n) {
        byte[] bytes = new byte[n];
        for (int i = 0; i < n; i++) bytes[i] = (byte) ('a' + i % 26);
        return bytes;
    }

    private static void expect(boolean right) {
        if (!right) throw new IllegalStateException("wrong answer");
    }

    public static void main(String[] args) throws Exception {
        if (args.length != 6) throw new IllegalArgumentException("invalid arguments");
        verify = args[0].equals("check");
        int concurrency = Integer.parseInt(args[3]);
        int warmup = Integer.parseInt(args[4]);
        int requests = Integer.parseInt(args[5]);
        Call call = scenario(args[1], args[2]);
        phase(call, concurrency, warmup, null);
        long[] times = new long[requests];
        long elapsed = phase(call, concurrency, requests, times);
        Arrays.sort(times);
        System.out.println("{\"elapsed_ns\":" + elapsed + ",\"p50_ns\":" + rank(times, 50) + ",\"p95_ns\":" + rank(times, 95) + ",\"max_ns\":" + times[times.length - 1] + "}");
        System.exit(0);
    }

    private static long rank(long[] sorted, int percent) {
        return sorted[(sorted.length * percent + 99) / 100 - 1];
    }

    /** Splits the requests between threads and returns the time until all are done. */
    private static long phase(Call call, int concurrency, int requests, long[] times) throws Exception {
        if (concurrency < 1 || requests % concurrency != 0) throw new IllegalArgumentException("invalid arguments");
        int each = requests / concurrency;
        try (var pool = Executors.newFixedThreadPool(concurrency)) {
            var tasks = new ArrayList<Future<?>>();
            long started = System.nanoTime();
            for (int t = 0; t < concurrency; t++) {
                int first = t * each;
                tasks.add(pool.submit(() -> {
                    for (int i = 0; i < each; i++) {
                        long begin = System.nanoTime();
                        call.send();
                        if (times != null) times[first + i] = System.nanoTime() - begin;
                    }
                    return null;
                }));
            }
            for (var task : tasks) task.get();
            return System.nanoTime() - started;
        }
    }

    private static <B extends AwsClientBuilder<B, C>, C> B configure(B builder, String port) {
        return builder.region(Region.US_EAST_1)
            .credentialsProvider(StaticCredentialsProvider.create(AwsBasicCredentials.create("BENCHMARK", "not-a-secret")))
            .endpointOverride(URI.create("http://127.0.0.1:" + port))
            .overrideConfiguration(o -> o.retryStrategy(StandardRetryStrategy.builder().maxAttempts(3).build()));
    }

    /** Lengths and counts are always checked, contents only with verify. */
    private static Call scenario(String name, String port) {
        switch (name) {
            case "s3_get_1k", "s3_get_1m", "s3_put_1m" -> {
                S3Client client = configure(S3Client.builder(), port)
                    // Every client then hashes an upload once, with SHA-256, to sign it, and sends it in one piece.
                    .requestChecksumCalculation(RequestChecksumCalculation.WHEN_REQUIRED)
                    .responseChecksumValidation(ResponseChecksumValidation.WHEN_REQUIRED)
                    .serviceConfiguration(c -> c.pathStyleAccessEnabled(true).chunkedEncodingEnabled(false).expectContinueEnabled(false))
                    .build();
                if (name.equals("s3_put_1m")) {
                    byte[] upload = pattern(LARGE);
                    return () -> client.putObject(r -> r.bucket("benchmark").key("upload"), RequestBody.fromBytes(upload));
                }
                boolean isSmall = name.equals("s3_get_1k");
                int length = isSmall ? 1024 : LARGE;
                byte[] expected = verify ? pattern(length) : null;
                return () -> {
                    byte[] body = client.getObjectAsBytes(r -> r.bucket("benchmark").key(isSmall ? "small" : "large")).asByteArrayUnsafe();
                    expect(body.length == length && (!verify || Arrays.equals(body, expected)));
                };
            }
            case "sqs_send" -> {
                SqsClient client = configure(SqsClient.builder(), port).build();
                String message = new String(pattern(256));
                return () -> expect(client.sendMessage(r -> r.queueUrl(QUEUE).messageBody(message)).messageId().equals("m-0"));
            }
            case "sqs_receive_10" -> {
                SqsClient client = configure(SqsClient.builder(), port).build();
                String message = new String(pattern(256));
                return () -> {
                    var messages = client.receiveMessage(r -> r.queueUrl(QUEUE).maxNumberOfMessages(10)).messages();
                    expect(messages.size() == 10 && (!verify || messages.stream().allMatch(m -> m.body().equals(message))));
                };
            }
            case "dynamodb_get", "dynamodb_put" -> {
                DynamoDbClient client = configure(DynamoDbClient.builder(), port).build();
                Map<String, AttributeValue> key = Map.of("pk", AttributeValue.fromS("user-42"));
                Map<String, AttributeValue> item = new HashMap<>(key);
                for (int i = 0; i < 8; i++) item.put("field" + i, AttributeValue.fromS(new String(pattern(100))));
                if (name.equals("dynamodb_put")) return () -> client.putItem(r -> r.tableName("Benchmark").item(item));
                return () -> {
                    var found = client.getItem(r -> r.tableName("Benchmark").key(key)).item();
                    expect(found.size() == item.size() && (!verify || found.equals(item)));
                };
            }
            default -> throw new IllegalArgumentException("unknown scenario");
        }
    }
}
