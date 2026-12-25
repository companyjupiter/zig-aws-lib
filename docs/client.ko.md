# 클라이언트

[English](client.md) · 한국어

`aws.Client`는 한 리전의 요청에 서명하고 전송합니다. 이 문서의 코드는 `client`와 아레나 할당자 `a`가 있다고 가정합니다.

- [수명과 메모리](#수명과-메모리)
- [재시도](#재시도)
- [제한 시간](#제한-시간)
- [오류](#오류)
- [페이지 처리](#페이지-처리)
- [타입 지정 요청](#타입-지정-요청)
- [저수준 요청](#저수준-요청)
- [서비스별 참고 사항](#서비스별-참고-사항)

## 수명과 메모리

- 초기화한 뒤 `defer client.deinit()`을 등록하세요.
- 클라이언트는 한 번에 한 요청에만 사용하세요. 취소한 요청이 끝난 뒤에는 다시 사용할 수 있습니다.
- 클라이언트는 리전, 자격 증명, 공급자를 참조만 합니다. `deinit`까지 유지하고 변경하지 마세요.
- 응답은 호출할 때 전달한 할당자에 저장됩니다. 요청이나 페이지마다 아레나를 하나씩 쓰면 간단합니다. 계속 쓸 값은 초기화하기 전에 복사하세요.
- 요청은 타이머와 동시에 실행되므로 동시성을 지원하는 `std.Io`가 필요합니다. `-fsingle-threaded` 빌드에서는 `error.ConcurrencyUnavailable`로 실패합니다.

비밀 값과 응답 본문은 수명이 짧은 메모리에 두고, 평문과 임시 URL은 로그에 남기지 마세요.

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
| `attempt_ms` | 30초, S3와 Bedrock은 130초 | `error.AwsTimeout`. 재시도할 수 있는 작업이면 다시 시도합니다 |
| `total_ms` | 제한 없음 | `error.AwsDeadlineExceeded`. 재시도하지 않습니다 |

전체 제한에는 자격 증명 조회, 모든 시도, 그 사이의 대기 시간이 포함됩니다. 호출한 작업을 취소하면 `error.Canceled`를 반환합니다.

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

예제: [sts/error_details.zig](../example/sts/error_details.zig)

## 페이지 처리

목록 조회는 한 페이지씩 반환합니다. 응답의 토큰을 다음 요청에 전달하고, 페이지의 아레나를 해제하더라도 토큰은 유지하세요.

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

## 타입 지정 요청

`aws.typed`는 DynamoDB 항목 작업과 SQS 전송·수신·삭제의 요청과 응답 타입을 컴파일할 때 결정합니다. 필드 이름을 잘못 쓰면 컴파일 오류가 납니다.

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

DynamoDB의 숫자는 문자열로, 바이너리는 base64 문자열로 전송 형식 그대로 유지합니다. 요청은 맵과 슬라이스를 참조만 하고, 응답은 전달한 할당자가 소유합니다.

`aws.dynamodb`와 `aws.sqs` 모듈도 그대로 사용할 수 있습니다. AWS 필드 이름을 가진 Zig 구조체나 `std.json.Value`를 전달하면 됩니다.

예제: [typed/dynamodb.zig](../example/typed/dynamodb.zig), [typed/sqs.zig](../example/typed/sqs.zig)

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
- **Bedrock**은 인코딩하지 않은 모델 ID와 요청 구조체를 받아 `std.json.Value`를 반환합니다. 추론에는 요금이 발생합니다.
- **Lambda** `invoke`는 함수가 실패해도 정상적으로 반환하므로 `Payload`를 쓰기 전에 `FunctionError`를 확인하세요. 동기 호출은 최대 30분까지 실행될 수 있지만 한 번의 시도는 기본적으로 30초 뒤에 중단되며, `error.AwsTimeout` 이후에도 함수는 계속 실행될 수 있습니다. `client.timeout_policy.attempt_ms`를 함수의 제한 시간보다 길게 설정하세요. 이 설정은 그 클라이언트의 모든 호출에 적용되므로 오래 걸리는 호출에는 클라이언트를 따로 두는 편이 좋습니다. 오래 걸리는 작업에는 이벤트가 대기열에 들어가면 바로 반환하는 `.InvocationType = .Event`를 권장합니다.
- **KMS**의 `encrypt`는 1~4096바이트를 받아 원본 암호문을 반환합니다. `decrypt`에는 그 암호문, 암호화할 때 쓴 문맥 또는 `null`, 신뢰하는 키 ARN을 전달합니다. 문맥은 비밀이 아니므로 민감한 값을 넣지 마세요. 평문은 사용한 뒤 `std.crypto.secureZero`로 지우세요.
- **SQS** FIFO 큐에는 `MessageGroupId`가 필요합니다. 큐가 콘텐츠 기반 중복 제거를 쓰지 않으면 `MessageDeduplicationId`도 지정하세요. 처리가 가시성 제한 시간보다 길어지면 최신 수신 핸들로 `changeMessageVisibility`를 호출해 늘리세요.
- **BCM Data Exports**는 항상 `us-east-1` 전역 엔드포인트를 사용합니다.
