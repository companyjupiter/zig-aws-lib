# 클라이언트

[English](client.md) · 한국어

`aws.Client`는 한 리전의 요청에 서명하고 전송합니다. 이 문서의 코드는 `client`와 아레나 할당자 `a`가 있다고 가정합니다.

- [수명과 메모리](#수명과-메모리)
- [요청 주소 바꾸기](#요청-주소-바꾸기)
- [병렬 요청](#병렬-요청)
- [재시도](#재시도)
- [제한 시간](#제한-시간)
- [오류](#오류)
- [페이지 처리](#페이지-처리)
- [상태 대기](#상태-대기)
- [Bedrock 스트림](#bedrock-스트림)
- [타입 지정 요청](#타입-지정-요청)
- [저수준 요청](#저수준-요청)
- [서비스별 참고 사항](#서비스별-참고-사항)

## 수명과 메모리

- 초기화한 뒤 `defer client.deinit()`을 등록하세요.
- 클라이언트 값 하나는 한 번에 한 요청에만 사용하세요. 여러 요청을 동시에 보내려면 [병렬 요청](#병렬-요청)을 참고하세요. 취소한 요청이 끝난 뒤에는 다시 사용할 수 있습니다.
- 클라이언트는 리전, 자격 증명, 공급자를 참조만 합니다. `deinit`까지 유지하고 변경하지 마세요.
- 응답은 호출할 때 전달한 할당자에 저장됩니다. 요청이나 페이지마다 아레나를 하나씩 쓰면 간단합니다. 계속 쓸 값은 초기화하기 전에 복사하세요.
- 제한 시간에 멈출 수 있도록 요청마다 별도 작업에서 실행하므로 동시성을 지원하는 `std.Io`가 필요합니다. `-fsingle-threaded` 빌드에서는 `error.ConcurrencyUnavailable`로 실패합니다.

값의 종류별 소유자는 [메모리와 오류](memory-and-errors.ko.md#메모리)에 정리되어 있습니다.

비밀 값과 응답 본문은 수명이 짧은 메모리에 두고, 평문과 임시 URL은 로그에 남기지 마세요.

## 요청 주소 바꾸기

LocalStack, AWS Emulator, VPC 엔드포인트처럼 AWS가 아닌 주소로 요청을 보내려면 `client.endpoint`를 설정하세요.

```zig
client.endpoint = "http://localhost:4566";
```

`initFromEnv`로 만들었거나 `initConfigured`에 환경을 전달해 만든 클라이언트는 아래 설정도 따릅니다. 위에 있는 설정이 우선합니다.

1. `client.endpoint` 또는 `initConfigured`의 `.endpoint` 옵션: 모든 서비스
2. `AWS_ENDPOINT_URL_<서비스>`: 서비스 하나
3. `AWS_ENDPOINT_URL`: 나머지 모든 서비스
4. AWS config 파일의 `endpoint_url`: [공유 프로필](credentials.ko.md#config-파일로-주소-바꾸기)을 쓰는 클라이언트만

다음과 같이 설정하면 S3 요청만 로컬로 보내고 나머지는 AWS로 보냅니다.

```sh
export AWS_ENDPOINT_URL_S3=http://localhost:4566
```

`DYNAMODB`, `SECRETS_MANAGER`, `CLOUDWATCH_LOGS`, `BEDROCK_RUNTIME` 같은 [서비스 이름](https://docs.aws.amazon.com/sdkref/latest/guide/ss-endpoints-table.html)은 AWS 문서에 정리되어 있습니다. 로드 밸런서는 `ELASTIC_LOAD_BALANCING_V2`를 씁니다. 이 변수들을 무시하려면 `AWS_IGNORE_CONFIGURED_ENDPOINT_URLS=true` 또는 `client.endpoint_env = null`을 설정하세요.

- 값은 `http://` 또는 `https://`, 호스트 이름이나 IPv4 주소, 선택 사항인 포트로 이루어집니다. 경로를 포함해 다른 형식이면 `error.InvalidEndpoint`를 반환합니다.
- VPC 엔드포인트는 서비스 하나만 처리합니다. 그 서비스의 변수를 설정하거나, 클라이언트를 따로 만들어 `client.endpoint`를 설정하세요.
- S3 버킷 이름은 호스트 대신 경로에 들어가며, 임시 URL도 같습니다. `aws.s3.Bucket`이나 공유 클라이언트를 만들기 전에 주소를 설정하세요.
- 요청에는 그대로 클라이언트의 리전으로 서명합니다. 서명은 내용을 숨기지 않으므로 `http://`는 자신의 컴퓨터나 신뢰하는 네트워크에서만 쓰세요.
- `https://`에는 시스템이 신뢰하는 인증서가 필요합니다. 사설 인증서는 `client.http.ca_bundle.addCertsFromFilePath`로 추가하고 `client.http.now`를 현재 시각으로 설정하세요.
- 역할은 `aws.RoleProvider`에 전달한 클라이언트의 주소로 요청합니다. SSO, 컨테이너, EC2 자격 증명은 원래 주소를 그대로 씁니다.

## 병렬 요청

동시에 실행할 작업마다 `client.share()`를 하나씩 쓰세요. 반환값도 `aws.Client`이므로 모든 서비스 함수에 그대로 전달할 수 있습니다. 연결과 자격 증명 공급자는 첫 클라이언트의 것을 함께 쓰고, 오류 정보는 따로 보관합니다.

```zig
fn queueUrl(client: *aws.Client, a: std.mem.Allocator, name: []const u8) ![]const u8 {
    var shared = client.share();
    defer shared.deinit();
    return aws.sqs.getQueueUrl(&shared, a, name);
}

var orders = try io.concurrent(queueUrl, .{ &client, a, "orders" });
defer _ = orders.cancel(io) catch {};
var emails = try io.concurrent(queueUrl, .{ &client, a, "emails" });
defer _ = emails.cancel(io) catch {};
std.debug.print("{s}\n{s}\n", .{ try orders.await(io), try emails.await(io) });
```

`last_aws_error`는 요청을 보낸 공유 클라이언트에서 `deinit` 전에 읽으세요.

**동시 실행 제한.** 클라이언트와 공유 클라이언트를 합쳐 최대 32개의 시도를 동시에 실행하고 나머지는 기다립니다. 실패한 `uploadFile`을 중단하는 요청도 마찬가지입니다. 열려 있는 [Bedrock 스트림](#bedrock-스트림)은 끝날 때까지 자리를 차지합니다. 기다린 시간은 `total_ms`에는 포함되지만 `attempt_ms`에는 포함되지 않습니다. 재시도를 기다리는 요청은 자리를 차지하지 않습니다. 제한은 첫 요청 전에 1 이상으로 바꾸세요.

```zig
client.request_slots = .{ .permits = 64 };
client.http.connection_pool.free_size = 64; // 유지할 유휴 연결 수. 기본값은 32입니다.
```

**수명**

- 공유하기 전에 클라이언트 설정을 마치세요. 공유할 때 리전, 자격 증명, 공급자, 재시도와 제한 시간 설정을 복사하며, 이후 한쪽을 바꿔도 다른 쪽에는 반영되지 않습니다. 따라서 공유 클라이언트마다 제한 시간을 다르게 둘 수 있습니다.
- 공유한 뒤에는 첫 클라이언트를 옮기거나 복사하지 마세요.
- 첫 클라이언트를 `deinit`하기 전에 모든 요청을 기다리거나 취소하고, 공유 클라이언트를 모두 `deinit`하세요. Debug와 ReleaseSafe 빌드에서는 실행 중인 요청이 있으면 `deinit`이 패닉을 일으킵니다.
- 클라이언트의 할당자, 호출마다 전달하는 할당자, 재시도 콜백은 여러 작업에서 동시에 써도 안전해야 합니다. `std.heap.ArenaAllocator`는 내부 할당자가 안전하면 안전합니다.

**자격 증명.** 클라이언트와 공유 클라이언트는 공급자를 한 번에 하나씩 호출하고 요청마다 키를 복사합니다. 만료된 키 때문에 여러 요청이 동시에 거부되면 첫 거부만 공급자의 키를 비웁니다. 공유 클라이언트가 실행 중일 때 키를 직접 조회하려면 `client.resolve` 대신 `client.resolveOwned`를 쓰세요.

**Debug 빌드에서의 취소.** Zig 0.17.1 표준 라이브러리는 연결을 여는 중에 요청을 취소하면 패닉을 일으킬 수 있습니다. 디버그 할당자가 스택 트레이스를 기록하는 동안 취소를 놓치기도 하며, 이때 요청은 끝나거나 제한 시간에 이를 때까지 계속됩니다.

예제: [client/parallel.zig](../example/client/parallel.zig)

## 재시도

조회처럼 반복해도 안전한 작업만 재시도합니다. 쓰기, 삭제, `ReceiveMessage`, `AssumeRole`, Bedrock 추론, Lambda `invoke`, Cost Explorer 조회는 항상 한 번만 보냅니다. 응답을 받지 못했다고 해서 요청이 실패한 것은 아니기 때문입니다.

재시도할 수 있는 작업은 기본적으로 최대 3회 시도합니다. 다음 경우에 다시 보냅니다.

- HTTP 429나 5xx 또는 `ThrottlingException`을 받은 경우
- 연결이 거부되거나 끊기거나 시간 초과된 경우
- 한 번의 시도가 제한 시간을 넘긴 경우(`error.AwsTimeout`)

스트리밍 다운로드는 출력이 시작된 뒤에는 다시 보내지 않습니다.

시도 횟수와 무작위 지수 대기 시간은 `client.retry_policy`로 조정합니다.

```zig
client.retry_policy = .{
    .max_attempts = 5,
    .base_delay_ms = 100,
    .max_delay_ms = 1_000,
    .max_elapsed_ms = 10_000,
};
```

| 필드 | 기본값 | 의미 |
| --- | --- | --- |
| `max_attempts` | 3 | 첫 요청을 포함한 전체 시도 횟수 |
| `base_delay_ms` | 200 | 첫 대기 시간의 상한. 시도할 때마다 두 배로 늘어납니다 |
| `max_delay_ms` | 20,000 | 모든 대기 시간의 상한 |
| `max_elapsed_ms` | 60,000 | 이 시간이 지나면 재시도를 시작하지 않습니다. 진행 중인 시도는 중단하지 않습니다 |

결정적인 테스트가 필요하면 `now_ms`, `sleep_ms`, `random` 콜백과 공용 `context`를 지정하세요. `context`는 클라이언트보다 오래 유지해야 합니다.

예제: [client/retry_policy.zig](../example/client/retry_policy.zig)

## 제한 시간

```zig
client.timeout_policy = .{ .attempt_ms = 2_000, .total_ms = 5_000 };
```

| 필드 | 기본값 | 초과했을 때 |
| --- | --- | --- |
| `attempt_ms` | 30초, S3와 Bedrock은 130초. 멀티파트 업로드 완료는 10분, 중단은 30초 | `error.AwsTimeout`. 재시도할 수 있는 작업이면 다시 시도합니다 |
| `total_ms` | 제한 없음 | `error.AwsDeadlineExceeded`. 재시도하지 않습니다 |

전체 제한에는 자격 증명 조회, 모든 시도, 그 사이의 대기 시간이 포함됩니다. Bedrock 스트림에서는 `attempt_ms`가 이벤트를 기다리는 시간을 매번 제한합니다. [Bedrock 스트림](#bedrock-스트림)을 참고하세요. 호출한 작업을 취소하면 `error.Canceled`를 반환합니다.

예제: [client/timeouts.zig](../example/client/timeouts.zig)

## 오류

AWS가 요청을 거부하면 `error.Aws`를 반환하고 자세한 내용을 `client.last_aws_error`에 저장합니다.

```zig
_ = aws.sts.getCallerIdentity(&client, a) catch |err| {
    if (client.last_aws_error) |detail| {
        std.log.err("HTTP {d} {s} after {d} attempts", .{ detail.status, detail.code, detail.attempts });
        if (detail.request_id) |id| std.log.err("request ID {s}", .{id});
    }
    return err;
};
```

이 정보는 클라이언트가 소유하며 다음 요청이나 `deinit` 전까지 유효합니다. `retryable`은 응답이 요청 제한이나 서버 오류였는지 알려 줍니다.

`client.last_error`는 이전부터 있던 문자열 형태로, 알 수 없는 코드를 일반적인 코드로 바꿉니다. AWS가 보낸 코드를 유지하는 `last_aws_error.code`를 권장합니다.

다른 오류와 복구 방법은 [메모리와 오류](memory-and-errors.ko.md#오류)에 있습니다.

예제: [sts/error_details.zig](../example/sts/error_details.zig)

## 페이지 처리

목록 조회는 한 페이지씩 반환합니다. 반복자를 쓰면 토큰을 직접 넘기지 않고 다음 페이지를 이어서 요청할 수 있습니다.

```zig
var arena = std.heap.ArenaAllocator.init(gpa);
defer arena.deinit();
var pages = aws.dynamodb.queryPages(&client, gpa, .{
    .TableName = "Example",
    .KeyConditionExpression = "pk = :id",
    .ExpressionAttributeValues = .{ .@":id" = .{ .S = "user-42" } },
});
defer pages.deinit();
while (try pages.next(arena.allocator())) |page| {
    std.debug.print("{d} items\n", .{page.Items.len});
    _ = arena.reset(.retain_capacity);
}
```

다음 함수가 반복자를 반환합니다.

| 함수 | 이어서 요청하는 방법 |
| --- | --- |
| `dynamodb.queryPages`, `dynamodb.scanPages` | `LastEvaluatedKey`를 `ExclusiveStartKey`로 전달 |
| `kms.listKeysPages` | `NextMarker`를 `Marker`로 전달 |
| `sns.listTopicsPages` | `next_token`을 별도 인자로 전달 |
| `ssm.describeParametersPages` | `NextToken`을 옵션 필드로 전달 |

다른 목록 함수에는 `aws.Pages`로 토큰 필드 이름을 지정하세요. 첫 번째 이름은 마지막 인자에 있는 필드이며, 그 인자가 토큰 자체라면 `null`입니다. 두 번째는 결과에 있는 필드입니다. `init`에는 할당자 다음에 오는 인자를 전달합니다.

```zig
const InstancePages = aws.Pages(aws.rds.describeDBInstances, "marker", "marker");
var instances = InstancePages.init(&client, gpa, .{.{ .max_records = 20 }});
defer instances.deinit();

const NodegroupPages = aws.Pages(aws.eks.listNodegroups, null, "nextToken");
var nodegroups = NodegroupPages.init(&client, gpa, .{ "my-cluster", null });
defer nodegroups.deinit();
```

### 페이지 소유권

| 메모리 | 소유자 | 유효 기간 |
| --- | --- | --- |
| 페이지 | `next`에 전달한 할당자 | 직접 해제할 때까지. 다음 호출 전에 해제해도 됩니다 |
| 토큰 | 반복자. 생성할 때 전달한 할당자를 사용합니다 | 다음 페이지를 받거나 `deinit`을 호출할 때까지 |
| 클라이언트와 요청의 슬라이스 | 호출자 | 마지막 `next` 호출까지 유지해야 합니다 |

`next`는 호출할 때마다 요청을 한 번 보내며 미리 가져오지 않습니다. 언제든 반복을 멈추고 `deinit`을 호출할 수 있습니다. 반복자는 한 번에 한 작업에서만 사용하세요.

### 빈 페이지와 오류

- DynamoDB 필터가 모든 항목을 걸러낸 경우처럼, 페이지가 비어 있어도 뒤에 페이지가 더 있을 수 있습니다. `null`만 끝을 뜻합니다.
- `next`가 실패하면 반복자는 그 자리에 머뭅니다. `next`를 다시 호출해 같은 페이지를 요청하거나 중단하세요. 건너뛰는 페이지는 없습니다.
- 실패한 호출이 일부 데이터를 남길 수 있으므로 오류가 난 뒤에도 아레나를 초기화하세요.

### 반복되는 토큰

이미 사용한 토큰이 돌아오면 반복자는 그 페이지까지 반환합니다. 이후에는 요청을 보내지 않고 매번 `error.InvalidNextToken`을 반환합니다. A-B-A처럼 더 긴 순환도 찾습니다.

반복자는 읽은 페이지 수와 관계없이 약 2KiB에 SHA-256의 앞 128비트를 보관합니다.

- 최근 토큰 128개와 직접 비교하므로 128페이지 이하의 순환은 처음 반복될 때 찾습니다.
- 더 긴 순환은 저장한 토큰 하나를 1, 2, 4, 8페이지처럼 두 배 간격으로 바꿔 가며 찾습니다(브렌트 알고리즘). 결국 찾지만 그 전에 일부 페이지를 다시 반환하며, 최대 서로 다른 페이지 수의 약 세 배까지 읽습니다.

다음과 같은 한계가 있습니다.

- 내용이 아니라 토큰을 비교합니다. 서비스가 계속 새 토큰을 보내면 반복이 끝나지 않으므로 필요하면 페이지 수를 직접 제한하세요.
- DynamoDB 키는 JSON 텍스트로 비교합니다. 요청에 직접 넣은 `ExclusiveStartKey`는 비교하지 않습니다.
- 일부 목록 함수는 같은 토큰이 바로 반복되면 페이지를 반환하지 않고 스스로 오류를 냅니다. KMS는 이때 `error.InvalidMarker`를 사용합니다.
- CloudWatch Logs `GetLogEvents`의 `nextForwardToken`처럼 토큰 반복이 정상이거나, Kinesis `listStreams`처럼 결과에 토큰이 없는 작업에는 `aws.Pages`를 사용하지 마세요.

### 토큰을 직접 전달하기

기존 목록 함수는 그대로 사용할 수 있습니다. 응답의 토큰을 다음 요청에 전달하고, 페이지의 아레나를 해제하더라도 토큰은 유지하세요.

```zig
const tables = try aws.dynamodb.listTables(&client, a, .{ .Limit = 10 });
if (tables.LastEvaluatedTableName) |name| {
    const next = try aws.dynamodb.listTables(&client, a, .{
        .Limit = 10,
        .ExclusiveStartTableName = name,
    });
    for (next.TableNames) |table| std.debug.print("{s}\n", .{table});
}
```

토큰 이름은 서비스마다 다릅니다. DynamoDB의 Query와 Scan은 `LastEvaluatedKey`를 `ExclusiveStartKey`로 전달하고, EC2는 `next_token`, Cost Explorer는 `NextPageToken`을 사용합니다.

예제: [client/pages.zig](../example/client/pages.zig), [dynamodb/query_pages.zig](../example/dynamodb/query_pages.zig), [dynamodb/scan_pages.zig](../example/dynamodb/scan_pages.zig)

## 상태 대기

테이블 생성처럼 AWS가 작업을 끝내기 전에 응답하는 호출이 있습니다. 다음 함수는 원하는 상태가 될 때까지 조회를 반복합니다.

```zig
try aws.dynamodb.waitForTable(&client, "Orders", .active, .{});
try aws.ec2.waitForInstances(&client, &.{"i-0123456789abcdef0"}, .running, .{ .max_wait_ms = 120_000 });
```

`waitForTable`은 `.active`나 `.deleted`를 기다립니다. `waitForInstances`는 모든 인스턴스가 `.running`, `.stopped`, `.terminated` 중 지정한 상태가 될 때까지 기다립니다.

| 옵션 | 기본값 | 의미 |
| --- | --- | --- |
| `min_delay_ms` | 2초 | 첫 간격이자 가장 짧은 간격 |
| `max_delay_ms` | 30초 | 가장 긴 간격. 간격은 무작위로 정하며 상한은 조회할 때마다 두 배로 늘어납니다 |
| `max_wait_ms` | 5분 | 진행 중인 요청을 포함한 전체 대기 시간. 요청마다 남은 시간을 모두 쓸 수 있으므로 직접 만든 확인 함수는 요청을 하나만 보내세요 |

| 오류 | 원인 |
| --- | --- |
| `error.WaitTimeout` | 제한 시간이 지났습니다. 더 조회할 시간이 없으면 최대 `min_delay_ms`만큼 일찍 반환합니다 |
| `error.WaitFailed` | 목표에 도달할 수 없는 상태가 됐습니다. 예를 들어 `.running`을 기다리는 중에 `terminated`가 된 경우입니다 |
| `error.Canceled` | 작업이 취소됐습니다. 요청을 더 보내지 않습니다 |
| `error.Aws` 등 | 조회가 [재시도](#재시도) 후에도 실패했습니다 |

다른 상태를 기다리려면 확인 함수를 만들어 `aws.wait.until`에 전달하세요. 함수의 반환 타입은 `!aws.wait.Status`이며 `.waiting`, `.ready`, `.failed` 중 하나를 반환합니다.

```zig
fn backupStatus(arn: []const u8, c: *aws.Client, arena: std.mem.Allocator) !aws.wait.Status {
    const backup = try aws.dynamodb.describeBackup(c, arena, arn);
    return if (std.mem.eql(u8, backup.BackupStatus, "AVAILABLE")) .ready else .waiting;
}
```

```zig
try aws.wait.until(&client, .{}, backup_arn, backupStatus);
```

아레나는 조회할 때마다 해제하므로 이전 조회의 메모리가 남지 않습니다. 대기가 끝날 때까지 클라이언트를 계속 사용하므로 그동안 다른 요청은 `client.share()`로 보내세요.

예제: [client/wait.zig](../example/client/wait.zig), [dynamodb/wait_for_table.zig](../example/dynamodb/wait_for_table.zig), [ec2/wait_for_instances.zig](../example/ec2/wait_for_instances.zig)

## Bedrock 스트림

`bedrock.converseStream`과 `bedrock.invokeModelWithResponseStream`은 모델이 응답을 만드는 동안 받은 내용을 바로 돌려줍니다. `next`는 이벤트 하나를 기다립니다.

```zig
var stream = try aws.bedrock.converseStream(&client, a, "amazon.nova-lite-v1:0", .{
    .messages = .{.{ .role = "user", .content = .{.{ .text = "Hello" }} }},
});
defer stream.deinit();
var arena = std.heap.ArenaAllocator.init(gpa);
defer arena.deinit();
while (try stream.next(arena.allocator())) |event| {
    std.debug.print("{s}: {f}\n", .{ event.type, std.json.fmt(event.data, .{}) });
    _ = arena.reset(.retain_capacity);
}
```

`event.type`은 `contentBlockDelta`, `messageStop`처럼 AWS가 정한 이벤트 이름이고 `event.data`는 이벤트의 JSON입니다. AWS가 이벤트를 추가할 수 있으므로 모르는 이름은 무시하세요. `invokeModelWithResponseStream`은 `chunk` 이벤트를 반환하며, JSON 형식은 모델마다 다릅니다.

이벤트는 `next`에 전달한 할당자가 소유합니다. 이벤트마다 아레나를 초기화하면 메모리 사용량은 응답 길이가 아니라 가장 큰 이벤트에 따라 정해집니다.

**끝과 오류.** `null`은 응답을 끝까지 받았다는 뜻입니다. 그 밖에는 모두 오류이며, 이후 호출도 같은 오류를 반환합니다.

| 오류 | 원인 |
| --- | --- |
| `error.Aws` | AWS가 요청을 거부했거나 스트림 안에서 실패를 알렸습니다. `client.last_aws_error`를 확인하세요. 스트림 안의 실패라면 `status`는 AWS 문서에 나온 해당 예외의 상태 코드이며, 없으면 500입니다 |
| `error.UnexpectedEndOfStream` | 스트림이 중간에 끊겼거나 마지막 이벤트 없이 끝났습니다 |
| `error.EventChecksumMismatch`, `error.InvalidEventStream` | 데이터가 손상되었습니다 |
| `error.AwsTimeout`, `error.AwsDeadlineExceeded` | 아래 제한 시간을 참고하세요 |

이미 받은 이벤트는 계속 사용할 수 있습니다. AWS는 추론할 때마다 요금을 부과하므로 실패하더라도 스트림을 다시 요청하지 않습니다.

**제한 시간.** `attempt_ms`는 응답이 시작되기를 기다리는 시간과 이후 이벤트를 하나씩 기다리는 시간을 각각 제한합니다. 따라서 긴 응답은 전체 시간이 `attempt_ms`를 넘을 수 있습니다. `next` 호출 사이에 쓴 시간은 포함되지 않습니다. `total_ms`는 스트림을 여는 호출부터 전체 시간을 제한하며, 이벤트 사이에 직접 처리한 시간도 포함합니다. 두 값은 스트림을 열 때 정해집니다.

**클라이언트 사용.** 열린 스트림은 끝나거나 실패하거나 `deinit`할 때까지 연결 하나와 클라이언트의 [동시 실행 자리](#병렬-요청) 하나를 차지합니다. `deinit` 전에는 클라이언트를 옮기거나 다른 요청에 쓰지 마세요. 그동안 다른 요청은 `client.share()`로 보내세요. `deinit`은 언제든 호출할 수 있으며, 끝나지 않은 스트림이면 나머지를 기다리지 않고 연결을 닫습니다.

예제: [bedrock/converse_stream.zig](../example/bedrock/converse_stream.zig), [bedrock/invoke_model_with_response_stream.zig](../example/bedrock/invoke_model_with_response_stream.zig)

## 타입 지정 요청

`aws.typed.call`에 작업을 지정하면 요청과 응답 타입이 컴파일할 때 정해집니다. 필드 이름이나 타입이 틀리거나 필요한 필드가 빠지면 컴파일 오류가 납니다.

```zig
var key: aws.typed.AttributeMap = .{};
try key.map.put(a, "pk", .{ .S = "user-42" });
const result = try aws.typed.call(&client, a, .dynamo_get, .{
    .TableName = "Example",
    .Key = key,
    .ConsistentRead = true,
});
std.debug.print("found: {}\n", .{result.Item != null});
```

| 서비스 | 작업 |
| --- | --- |
| DynamoDB | `.dynamo_get`, `.dynamo_put`, `.dynamo_update`, `.dynamo_delete` |
| SQS | `.sqs_send`, `.sqs_receive`, `.sqs_delete` |
| S3 | `.s3_get`, `.s3_put`, `.s3_head`, `.s3_delete`, `.s3_list` |
| STS | `.sts_get_caller_identity`, `.sts_assume_role` |
| Lambda | `.lambda_invoke`, `.lambda_get_configuration`, `.lambda_list` |

타입 이름은 `aws.typed.Request`와 `aws.typed.Response`로 얻습니다. 요청을 만드는 곳과 보내는 곳이 다를 때 유용합니다.

```zig
const request: aws.typed.Request(.lambda_invoke) = .{
    .FunctionName = "resize-image",
    .Payload = "{\"key\":\"photo.jpg\"}",
    .options = .{ .Qualifier = "live" },
};
const reply: aws.typed.Response(.lambda_invoke) = try aws.typed.call(&client, a, .lambda_invoke, request);
if (reply.FunctionError) |kind| std.debug.print("{s}: {s}\n", .{ kind, reply.Payload });
```

요청은 맵과 슬라이스를 참조만 하고, 응답은 전달한 할당자가 소유합니다. DynamoDB의 숫자는 문자열로, 바이너리는 base64 문자열로 전송 형식 그대로 유지합니다.

각 작업은 `aws.lambda.invoke` 같은 서비스 모듈의 함수와 같은 요청을 보내며, 입력 검사와 [재시도](#재시도)도 같습니다. 두 방식 모두 계속 사용할 수 있습니다. 표에 없는 작업은 서비스 모듈을 호출하세요.

예제: [typed/dynamodb.zig](../example/typed/dynamodb.zig), [typed/sqs.zig](../example/typed/sqs.zig), [typed/s3.zig](../example/typed/s3.zig), [typed/sts.zig](../example/typed/sts.zig), [typed/lambda.zig](../example/typed/lambda.zig)

### 타입이 고정되지 않은 호출

대부분의 함수는 매개변수 타입이 정해져 있어 컴파일러가 인자를 검사합니다. 다음 함수는 `anytype`을 받습니다.

| 함수 | 전달하는 값 | 검사 |
| --- | --- | --- |
| `dynamodb.getItem`, `dynamodb.putItem`, `dynamodb.updateItem`, `dynamodb.deleteItem` | AWS 필드 이름을 가진 구조체나 `std.json.Value` | 없음. 컴파일할 때 검사하려면 `aws.typed`나 [타입 기반 테이블](#타입-기반-dynamodb-테이블)을 사용하세요 |
| `dynamodb.query`, `dynamodb.scan`, `dynamodb.queryPages`, `dynamodb.scanPages`, `dynamodb.batchGetItem` | 위와 같음 | 없음. 타입 지정 버전은 아직 없습니다 |
| `bedrock.converse`, `bedrock.invokeModel`, `bedrock.converseStream`, `bedrock.invokeModelWithResponseStream` | 모델이 요구하는 요청 | 없음. 타입 지정 버전은 아직 없습니다 |
| `Client.json`, `Client.jsonAt` | 직접 정의한 요청 타입 | 없음 |
| `kms.encrypt`, `kms.decrypt` | 문자열 필드로 이루어진 암호화 컨텍스트 구조체나 `null` | 없음 |
| `dynamodb.mapper.marshal` | 직접 정의한 구조체 | 실행할 때 필드 타입과 값을 검사 |
| `TypedTable.update`, `TypedTable.delete` | 항목의 필드 | 컴파일할 때 이름과 타입을 검사 |
| `aws.Pages`, `aws.wait.until` | 함수 | 컴파일할 때 함수 시그니처를 검사 |
| `sigv4.canonicalHeaders`, `sigv4.authorization` | 헤더 이름과 값 | 실행할 때 헤더 이름과 값을 검사 |

검사하지 않는 호출에서 필수 필드 이름을 틀리면 AWS가 거부하지만, 선택 필드는 무시될 수 있습니다.

### 구조체를 DynamoDB 항목으로 변환하기

`aws.dynamodb.mapper`는 Zig 구조체와 타입이 지정된 속성 맵을 서로 변환합니다.

```zig
const User = struct { pk: []const u8, visits: u32, note: ?[]const u8 = null };

const item = try aws.dynamodb.mapper.marshal(a, User{ .pk = "user-42", .visits = 7 });
_ = try aws.typed.call(&client, a, .dynamo_put, .{ .TableName = "Example", .Item = item });

const user = try aws.dynamodb.mapper.unmarshal(User, a, item, .{});
std.debug.print("{s}: {d} visits\n", .{ user.pk, user.visits });
```

| Zig 타입 | DynamoDB 타입 |
| --- | --- |
| `[]const u8`, enum | 문자열(UTF-8) |
| 정수, 유한 실수 | 숫자 |
| `mapper.Number` | 숫자. 정확한 10진 문자열로 유지합니다 |
| `mapper.Binary` | 바이너리 |
| `bool` | 불리언 |
| optional | Null 또는 감싼 타입 |
| 구조체 | 맵 |
| 슬라이스, 고정 배열 | 리스트 |

- 디코딩할 때 없는 필드는 기본값을 쓰고, 기본값이 없는 optional은 `null`이 됩니다. 그 밖의 필드가 없으면 `error.MissingField`를 반환합니다.
- 알 수 없는 속성은 `error.UnknownAttribute`를 반환합니다. `.ignore_unknown_fields = true`를 지정하면 무시합니다.
- 숫자는 DynamoDB의 38자리 정밀도와 범위를 지켜야 하고, 디코딩할 때는 대상 타입의 범위에도 맞아야 합니다.
- 최대 32단계까지 중첩할 수 있습니다. 일반 슬라이스가 아닌 포인터와 sentinel 슬라이스는 지원하지 않습니다.

아레나를 사용하고 결과를 쓰는 동안 유지하세요. 복사하거나 디코딩한 값은 물론 실패했을 때 남은 중간 데이터도 아레나가 소유합니다.

예제: [dynamodb/map_struct.zig](../example/dynamodb/map_struct.zig)

### 타입 기반 DynamoDB 테이블

`aws.dynamodb.TypedTable`은 한 테이블의 항목을 구조체로 읽고 씁니다. 키가 되는 필드의 이름을 지정하세요.

```zig
const Order = struct {
    customer: []const u8,
    number: u32,
    stage: enum { new, paid } = .new,
    note: ?[]const u8 = null,
};
const Orders = aws.dynamodb.TypedTable(Order, .{ .partition_key = "customer", .sort_key = "number" });

const orders: Orders = .{ .client = &client, .name = "Orders" };
const key: Orders.Key = .{ .customer = "c-1", .number = 7 };

try orders.create(a, .{ .customer = "c-1", .number = 7 });
try orders.update(a, key, .{ .stage = .paid }, .{ .stage = .new });
if (try orders.get(a, key, .{ .consistent = true })) |order| std.debug.print("{t}\n", .{order.stage});
try orders.delete(a, key, .{});
```

| 호출 | 동작 | `error.ConditionFailed` |
| --- | --- | --- |
| `get` | 항목이나 `null`을 반환 | 발생하지 않음 |
| `create` | 새 항목을 추가 | 같은 키가 이미 있음 |
| `update` | 지정한 필드만 바꾸고 나머지는 유지 | 항목이 없거나 예상한 값과 다름 |
| `delete` | 항목을 삭제 | 항목이 없거나 예상한 값과 다름 |

`update`와 `delete`의 마지막 인자에는 항목에 있어야 할 값을 적습니다. 항목이 있는지만 확인하려면 `.{}`를 전달하세요. 없는 속성은 `get`이 돌려주는 값, 즉 필드의 기본값이나 `null`로 봅니다.

- 필드 이름이나 타입이 틀리거나, 키 필드가 빠지거나, 키 필드를 바꾸려 하면 컴파일 오류가 납니다. 키에는 문자열, 정수, enum, `mapper.Number`, `mapper.Binary`를 쓸 수 있습니다.
- 값은 [위에서 설명한 방식](#구조체를-dynamodb-항목으로-변환하기)으로 변환합니다. 단, `get`은 구조체에 없는 속성을 무시합니다.
- 중첩 구조체와 리스트는 통째로 쓰고 비교합니다. 저장된 값에 구조체에 없는 속성이 있으면, 그 필드를 바꿀 때 해당 속성이 사라지고 예상 값으로 지정하면 `error.ConditionFailed`를 반환합니다.
- `update`와 `delete`에 구조체 값을 넘길 때는 `mapper.Number{ .text = "1.5" }`처럼 타입 이름을 적으세요.
- 쓰기는 한 번만 보냅니다. 응답을 받지 못했다면 다시 시도하기 전에 항목을 조회하세요.
- 요청과 결과는 호출마다 전달한 아레나가 소유합니다. 클라이언트와 테이블 이름은 참조만 합니다.

Query와 Scan, 그 밖의 표현식에는 `aws.dynamodb.query`, `scan`, `updateItem`을 사용하세요.

예제: [dynamodb/crud.zig](../example/dynamodb/crud.zig)

## 저수준 요청

`client.json`은 직접 정의한 입출력 타입으로 AWS JSON 작업을 호출합니다. `client.request`는 원본 요청과 응답을 다루며 다음 값을 설정할 수 있습니다.

| 필드 | 기본값 | 의미 |
| --- | --- | --- |
| `response_limit` | 8 MiB | 성공 응답 본문의 최대 크기. 넘으면 `error.StreamTooLong`을 반환합니다 |
| `error_limit` | 8 MiB | 오류 응답 본문의 최대 크기 |
| `response_writer` | 없음 | 성공 응답을 메모리에 모으지 않고 `std.Io.Writer`로 스트리밍합니다 |

예제: [client/json.zig](../example/client/json.zig), [client/request.zig](../example/client/request.zig)

## 서비스별 참고 사항

- **EC2와 STS** 응답은 DTD가 없는 XML로 처리합니다. 깊이 48, 문서당 요소 200,000개, 요소당 속성 64개까지 허용합니다. EC2 응답이 너무 크면 `max_results`를 줄이세요.
- **Cost Explorer**는 `us-east-1`에서 서명하며 종료일은 포함하지 않습니다. 지표는 `result.Total.map.get("UnblendedCost")`로 읽습니다. 조회할 때마다 요금이 발생합니다.
- **Bedrock**은 인코딩하지 않은 모델 ID와 요청 구조체를 받아 `std.json.Value`를 반환합니다. 응답을 생성되는 대로 읽으려면 [Bedrock 스트림](#bedrock-스트림)을 참고하세요. 추론에는 요금이 발생합니다.
- **Lambda** `invoke`는 함수가 실패해도 정상적으로 반환하므로 `Payload`를 쓰기 전에 `FunctionError`를 확인하세요. 동기 호출은 최대 30분까지 실행될 수 있지만 한 번의 시도는 기본적으로 30초 뒤에 중단되며, `error.AwsTimeout` 이후에도 함수는 계속 실행될 수 있습니다. [공유 클라이언트](#병렬-요청)를 만들어 `timeout_policy.attempt_ms`를 함수의 제한 시간보다 길게 설정하고 호출하세요. 그러면 원래 클라이언트의 다른 호출은 기존 제한을 유지합니다. 오래 걸리는 작업에는 이벤트가 대기열에 들어가면 바로 반환하는 `.InvocationType = .Event`를 권장합니다.
- **KMS**의 `encrypt`는 1~4096바이트를 받아 원본 암호문을 반환합니다. `decrypt`에는 그 암호문, 암호화할 때 쓴 문맥 또는 `null`, 신뢰하는 키 ARN을 전달합니다. 문맥은 비밀이 아니므로 민감한 값을 넣지 마세요. 평문은 사용한 뒤 `std.crypto.secureZero`로 지우세요.
- **SQS** FIFO 큐에는 `MessageGroupId`가 필요합니다. 큐가 콘텐츠 기반 중복 제거를 쓰지 않으면 `MessageDeduplicationId`도 지정하세요. 처리가 가시성 제한 시간보다 길어지면 최신 수신 핸들로 `changeMessageVisibility`를 호출해 늘리세요.
- **BCM Data Exports**는 항상 `us-east-1` 전역 엔드포인트를 사용합니다.
