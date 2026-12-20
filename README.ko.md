# zig-aws-lib

[English](README.md) · 한국어

Zig 0.17.1 표준 라이브러리로 작성한 AWS 클라이언트입니다. 패키지 식별자는 `zig_aws_lib`, 모듈 이름은 `aws`입니다. 외부 패키지와 AWS CLI가 필요 없습니다.

[세 앱의 API와 오류 복구 가이드](example/APPS.ko.md)

저장소 루트에서 `zig build resilience`로 [로컬 장애 주입 검사](tests/integration/resilience.py)를 실행하세요. 503 응답의 읽기 3회 상한, 429 후 복구, 삭제 요청 1회, S3 토큰 순환, SQS 수신 32회의 메모리 해제를 확인합니다. 테스트 클라이언트는 시도별 제한을 1초로 설정합니다.

`client.retry_policy`의 `max_attempts`, `base_delay_ms`, `max_delay_ms`, `max_elapsed_ms`로 재시도 횟수와 지터를 적용한 지수 지연을 제한합니다. 안전하지 않은 작업은 한 번만 시도합니다. 선택적인 `now_ms`, `sleep_ms`, `random` 콜백과 `context`로 결정적인 테스트를 구성할 수 있으며, 클라이언트가 사용하는 동안 context를 유지해야 합니다. `zig build example-client-retry-policy`를 참고하세요. resilience는 로컬 HTTP 장애 주입이며 공식 AWS Emulator 서비스 검사와 별도입니다.

`max_elapsed_ms`는 다음 재시도 시작을 제한하며 진행 중인 요청은 제한하지 않습니다. `client.timeout_policy.attempt_ms`는 시도별 제한이고 `total_ms`는 자격 증명 조회와 재시도 대기를 포함한 전체 요청 제한입니다. null은 기존 시도별 기본값(30초, S3와 Bedrock은 130초)을 유지하고 전체 제한은 적용하지 않습니다. 시도별 초과는 `error.AwsTimeout`, 전체 초과는 `error.AwsDeadlineExceeded`, 호출자 취소는 `error.Canceled`를 반환합니다. 취소된 요청이 종료된 뒤 직렬 클라이언트를 다시 사용할 수 있습니다. [예제](example/client/timeouts.zig)와 `zig build timeouts`는 로컬 지연·읽기 중단·취소·재사용을 검사하며 공식 AWS Emulator 검증은 `zig build services`로 별도 실행합니다.

`Bucket.getObjectToWriter`는 S3 응답을 호출자 소유 `std.Io.Writer`로 스트리밍하고 flush하되 닫지 않습니다. 바이트 제한을 지정하고 요청이 끝날 때까지 writer를 유지하세요. `Client.request`의 `response_writer`, `response_limit`, `error_limit`도 설정할 수 있으며 기본 성공·오류 응답 제한은 각각 8 MiB입니다. 기존 버퍼 응답도 유지됩니다. 제한 초과는 `error.StreamTooLong`, 고정 길이 응답의 조기 종료는 `error.UnexpectedEndOfStream`을 반환하고 writer 오류도 전파합니다. 출력이 시작된 요청은 재시도하지 않으므로 실패 시 부분 출력을 버려야 합니다. [예제](example/s3/get_object_to_writer.zig)와 `zig build streaming`에서 로컬 HTTP 경계 및 변이 검사를 확인하세요.

`Bucket.downloadVerifiedFile`은 목적지 디렉터리의 임시 파일로 스트리밍하고 SHA-256 검증과 파일 동기화가 끝난 뒤에만 원자적으로 연결합니다. 기존 목적지는 덮어쓰지 않습니다. 파일 시스템이 삭제를 거부하면 임시 파일 정리는 보장되지 않습니다. 기본적으로 S3의 전체 객체 SHA-256 응답 체크섬이 필요하며, 헤더가 없으면 신뢰할 수 있는 전체 객체 해시를 `expected_sha256`으로 지정할 수 있습니다. 복합 체크섬은 전체 객체 체크섬으로 취급하지 않습니다. `max_bytes`로 크기를 제한하고 디렉터리·목적지·키는 호출이 끝날 때까지 유지하세요. [독립 실행 예제](example/s3/download_file.zig)와 [S3 GetObject 체크섬 문서](https://docs.aws.amazon.com/AmazonS3/latest/API/API_GetObject.html)를 참고하세요. `zig build download`는 로컬 HTTP 실패·취소·정리와 POSIX 파일 크기 제한 오류를 검사하며 공식 AWS Emulator 검증은 `zig build services`로 별도 실행합니다.

`aws.typed.Request(op)`, `Response(op)`, `call`은 DynamoDB 항목 CRUD와 SQS 전송·수신·삭제의 요청과 응답 타입을 컴파일 시 선택합니다. DynamoDB `AttributeValue`는 AWS 전송 태그를 사용하며 숫자는 문자열, 바이너리는 base64 문자열로 유지합니다. 요청의 맵과 슬라이스는 빌려 쓰고 응답은 전달한 allocator가 소유합니다. 기존 저수준 `dynamodb`와 `sqs` 호출도 그대로 사용할 수 있습니다. [DynamoDB](example/typed/dynamodb.zig)와 [SQS](example/typed/sqs.zig) 예제를 참고하세요. `zig build typed-api`는 로컬 HTTP에서 전송 필드, 컴파일 오류 및 동작 변이를 검사하며 공식 AWS Emulator 검증은 별도입니다.

`aws.dynamodb.mapper.marshal`과 `unmarshal`은 Zig 구조체와 타입이 지정된 DynamoDB 속성 맵을 변환합니다. 바이트 슬라이스는 UTF-8 문자열로 처리하고 바이너리는 `mapper.Binary`, 정확한 10진 문자열은 `mapper.Number`로 감쌉니다. 정수, 유한 실수, 불리언, enum, optional, 중첩 구조체, 리스트와 고정 배열을 지원합니다. 중첩은 32단계로 제한하며 일반 슬라이스 이외의 포인터와 sentinel 슬라이스는 지원하지 않습니다. DynamoDB의 38자리 정밀도와 숫자 범위를 검사하며 정수 디코딩은 10진 정수 표현과 대상 타입 범위도 검사합니다. 필수 필드 누락과 알 수 없는 속성은 오류이며 `.ignore_unknown_fields = true`로 알 수 없는 속성을 허용할 수 있습니다. 누락된 optional과 기본값 필드는 기본값을 사용합니다. arena allocator를 사용해 결과가 필요한 동안 유지하세요. 복사·디코딩 데이터와 할당 실패 시의 중간 데이터도 arena가 소유합니다. [오프라인 예제](example/dynamodb/map_struct.zig)와 `zig build services`의 AWS Emulator 왕복 검증을 참고하세요.

Client.initConfigured(gpa, io, .{ .env = init.environ_map, .chain = &chain })는 명시한 키, 전달한 환경 변수, aws.CredentialChain 순으로 확인합니다. MissingCredentials일 때만 다음 공급자를 호출합니다. 불완전한 키는 요청 전에 거부합니다. 입력은 클라이언트 해제까지 유지하고 직렬 클라이언트마다 체인을 따로 두세요. zig build example-credentials-provider로 가짜 키를 사용해 확인할 수 있습니다.

aws.SharedProfile.load로 정적 프로필을 읽습니다.
CredentialCache는 스레드 안전 할당자로 공유하고 직렬 클라이언트별로 Binding을 두세요. 공급자를 유지하고 클라이언트와 바인딩을 먼저 해제하세요. 기본적으로 만료 60초 전부터 조회 시 갱신하며 실패하면 오류를 반환합니다. 예제는 가상 시각과 가짜 키를 사용합니다. `zig build example-credentials-cache`

RoleProvider.init에 별도 리전 STS 클라이언트와 환경 맵을 전달하세요. AWS_ROLE_ARN과 AWS_WEB_IDENTITY_TOKEN_FILE 또는 config의 role_arn과 source_profile이나 web_identity_token_file 조합을 지원합니다. 조회 시 토큰 파일을 다시 읽습니다. 공급자를 유지하고 CredentialCache로 재사용하세요. 예제는 오프라인으로 동작합니다. `zig build example-credentials-role`

ContainerProvider.init(gpa, env)는 ECS 상대 경로와 EKS 전체 URI를 지원합니다. HTTP 주소는 169.254.170.2, 169.254.170.23, [fd00:ec2::23]만 허용합니다. 갱신마다 토큰 파일(16 KiB)을 다시 읽습니다. 리디렉션은 금지하며 HTTP 제한은 2초, 응답은 64 KiB입니다. 환경 맵을 유지하고 갱신 또는 deinit 전에 키를 사용하세요. 오프라인 예제입니다. `zig build example-credentials-container`

EC2는 ImdsProvider.init(gpa, env)로 선택합니다. IMDSv2만 사용하며 요청당 2초 제한과 401 응답 시 한 번의 재시도를 적용합니다. 환경 맵을 유지하고 갱신 또는 deinit 전에 키를 사용하세요. 예제는 AWS_EC2_METADATA_DISABLED=true로 실행합니다. `zig build example-credentials-imds`

SsoProvider.init(gpa, .{ .env = env })는 AWS_PROFILE과 CLI 로그인 캐시를 읽습니다. 이름 있는 세션은 메모리에서만 갱신합니다. 기존 방식의 캐시 만료 또는 SsoLoginRequired 발생 시 CLI에서 다시 로그인하세요. SsoRefreshFailed는 나중에 재시도하세요. 환경 맵을 유지하고 갱신 또는 deinit 전에 키를 사용하세요. 오프라인 예제입니다. `zig build example-credentials-sso`

## 버전 고정 및 설치 검증

Zig 0.17.1에서 [호환성 및 변경 이력](CHANGELOG.md)을 확인하세요. Git 체크아웃 루트에서 아래 명령을 실행하면 HEAD 커밋만 패키징합니다. 미커밋 변경은 제외합니다. 로컬 서버에서 임시 앱으로 설치해 잘못된 해시의 거부와 정상 빌드를 확인합니다. 배포하지 않습니다.

```sh
zig build release-check
```

출력된 zig-out/커밋/ 경로의 파일과 패키지 해시를 보관하세요. 아래 명령에서 전체 커밋 ID를 지정해 프로젝트에 설치하고 build.zig.zon의 URL과 해시를 함께 커밋하세요. 비공개 저장소 접근 권한이 필요합니다. 로컬 파일로 설치했다면 다른 컴퓨터에서도 같은 파일로 zig fetch를 다시 실행해야 합니다.

```sh
zig fetch --save=zig_aws_lib "git+https://github.com/companyjupiter/zig-aws-lib.git#COMMIT"
```

## 내 앱에서 사용하기

[SQS 조회 앱](example/application/src/main.zig)은 리전과 임시 자격 증명을 환경에서 읽고 큐 이름으로 URL과 메시지 가시성 제한 시간을 조회합니다. [서비스별 예제](example/README.ko.md)에서 원하는 파일을 선택해 독립 실행 프로젝트를 생성할 수도 있습니다.

```sh
python3 example/new_app.py dynamodb/get_item ../lookup
cd ../lookup
zig build run
```

기본 실행은 사용법만 출력합니다. 실제 호출 전 [설정과 주의 사항](example/README.ko.md)을 확인하세요.

## 환경 변수로 첫 호출하기

생성 앱과 [SQS CLI](example/application/src/main.zig)는 같은 초기화 함수를 사용합니다. 아래 코드는 AWS STS를 실제로 호출하고 계정 ID를 출력합니다.

```zig
const std = @import("std");
const aws = @import("aws");

pub fn main(init: std.process.Init) !void {
    var client = try aws.Client.initFromEnv(init);
    defer client.deinit();
    const identity = try aws.sts.getCallerIdentity(&client, init.arena.allocator());
    std.debug.print("Account {s}\n", .{identity.account});
}
```

AWS_REGION이 없을 때만 AWS_DEFAULT_REGION을 사용합니다. 둘 다 없으면 MissingRegion, 키가 누락되면 MissingCredentials가 발생합니다. AWS_ACCESS_KEY_ID와 AWS_SECRET_ACCESS_KEY를 설정하고 임시 자격 증명에는 AWS_SESSION_TOKEN도 지정하세요. 클라이언트가 환경 변수 메모리를 참조하므로 해제 전까지 변경하지 마세요. 프로필 조회와 자동 갱신은 지원하지 않습니다.

## 1분 안에 실행하기

Zig 0.17.1과 저장소 읽기 권한이 있으면 다음 명령으로 [독립 예제](example/README.ko.md)를 실행할 수 있습니다.

```sh
git clone https://github.com/companyjupiter/zig-aws-lib.git
cd zig-aws-lib
zig build example-s3-put-object
zig build example-dynamodb-get-item
zig build examples  # 전체 예제
```

서비스 요청은 인증 단계에서 멈추며, 서명·토큰 예제에는 가짜 자격 증명을 사용합니다. AWS 계정이나 네트워크 연결은 실행에 필요 없습니다. 저장소 루트에서 아래 명령으로 전체 테스트를 실행합니다.

```sh
zig build test
```

## 내 프로젝트에 추가하기

라이브러리 압축 파일이 있다면 프로젝트 루트에서 다음 명령으로 의존성을 등록합니다.

```sh
zig fetch --save=zig_aws_lib /path/to/zig-aws-lib-0.3.0-dev.tar.gz
```

압축 파일 루트에 `build.zig`와 `build.zig.zon`이 있습니다. 직접 압축을 풀 때는 비어 있는 디렉터리를 지정하세요. 디렉터리로 연결하려면 소비 프로젝트 옆에 `zig-aws-lib`라는 이름으로 놓고 아래 의존성을 `build.zig.zon`에 추가합니다.

```zig
.dependencies = .{
    .zig_aws_lib = .{ .path = "../zig-aws-lib" },
},
```

소비 프로젝트의 `build.zig`에서 모듈을 연결합니다.

```zig
const dep = b.dependency("zig_aws_lib", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("aws", dep.module("aws"));
```

```zig
const aws = @import("aws");
```

## S3에 문자열 올리기

인증을 설정한 클라이언트와 아레나 할당자를 전달합니다. 다음 함수는 실제로 S3에 쓰며, 같은 키가 이미 있으면 덮어쓰지 않습니다. 버킷 리전과 클라이언트 리전을 일치시키세요.

```zig
const std = @import("std");
const aws = @import("aws");

pub fn uploadHello(client: *aws.Client, a: std.mem.Allocator, name: []const u8) !void {
    const bucket = try aws.s3.Bucket.init(client, a, name);
    try bucket.putBytes(a, "hello.txt", "Hello, Zig!", .{ .once = true });
}
```

`putBytes`는 문자열과 바이너리 데이터(`[]const u8`)를 받으며 SHA-256을 자동 계산합니다. 호출이 끝날 때까지 데이터를 변경하지 마세요. `putObject`와 동일하게 `.encryption`과 `.mtime`을 지원합니다. 두 함수 모두 기본값은 덮어쓰기 허용입니다.

## SQS 메시지 처리

인증된 클라이언트와 같은 리전의 큐를 사용합니다. 아래 코드는 실제 메시지를 수신하고, 애플리케이션의 `processJob`이 성공한 뒤에만 삭제합니다. 메시지가 없으면 빈 슬라이스를 반환합니다.

```zig
const url = try aws.sqs.getQueueUrl(&client, a, "jobs");
const messages = try aws.sqs.receiveMessage(&client, a, .{
    .QueueUrl = url,
    .WaitTimeSeconds = 10,
    .MaxNumberOfMessages = 5,
});
for (messages) |message| {
    try processJob(message.Body);
    try aws.sqs.deleteMessage(&client, a, url, message.ReceiptHandle);
}
```

FIFO 큐에 보낼 때는 `MessageGroupId`와 필요에 따라 `MessageDeduplicationId`를 지정하세요. 처리가 길어지면 최신 `ReceiptHandle`로 `changeMessageVisibility`를 호출하세요. 전송·수신·삭제·가시성 변경은 자동 재시도하지 않습니다. 개별 예제는 `zig build example-sqs-receive-message`로 오프라인에서 실행할 수 있습니다.

## 소스 구조

공개 진입점은 [src/root.zig](src/root.zig)입니다. [core](src/core)는 클라이언트·인증·서명을, [protocol](src/protocol)은 JSON·Query·XML 처리를 담당합니다. [services](src/services)의 각 서비스는 root.zig에서 공개 API를 정의합니다.

[연산 정의](src/core/operations.zig)는 서비스별로 서명 이름, 프로토콜과 엔드포인트를 묶습니다. 새 ID를 `Operation` 끝에 추가하고 담당 서비스에 한 번 등록하세요. 누락과 중복은 컴파일 단계에서 거부합니다. 기본 요청은 POST 한 번입니다. 다른 HTTP 메서드는 `method`, AWS 작업 이름이 ID와 다를 때는 `action`을 지정하세요. `retry`는 반복 호출해도 안전한 조회에만 켭니다.

## 제공 기능

| 모듈 | 기능 |
| --- | --- |
| [s3](src/services/s3/root.zig) | [파일 왕복 예제](example/s3/file_roundtrip.zig)로 별도 경로에 내려받아 검증합니다. 버킷·객체 태그 조회. 버킷 목록·리전·버전 관리 상태 조회. 일반 버킷의 목록·조회·체크섬·메모리·파일 단일 PUT·삭제, 임시 다운로드 및 업로드 URL, SSE-S3와 SSE-KMS |
| [lambda](src/services/lambda/root.zig) | 이벤트 소스 매핑과 배치 설정 조회. 함수 태그 관리와 담당 팀 조회. 함수 버전·별칭 목록과 별칭의 기본 버전 조회. NextMarker로 함수 목록을 탐색하고 이름 또는 ARN으로 설정을 조회합니다. |
| [cloudwatch](src/services/cloudwatch/root.zig) | 경보 작업 활성화 및 비활성화. 대시보드 관리 및 위젯 수 집계. 고정 임계값 지표 경보 생성·수정·조회·삭제. 사용자 지정 지표 값을 전송하고 NextToken으로 지표 목록을 탐색합니다. |
| [eventbridge](src/services/eventbridge/root.zig) | 이벤트 버스별 대상 규칙 역조회. 규칙 관리 및 대상 메타데이터 조회. 사용자 지정 이벤트 버스 생성·조회·삭제, 이벤트 발행 및 항목별 실패 확인 |
| [cloudwatchlogs](src/services/cloudwatchlogs/root.zig) | 여러 스트림의 이벤트 검색. 로그 필터 조회 및 예시 메시지 매칭 검사. 로그 보존 정책 설정·해제. 로그 그룹과 스트림 목록 페이지 조회 및 스트림 삭제. 로그 그룹 생성·삭제, 스트림 생성, 로그 전송·조회 |
| [kinesis](src/services/kinesis/root.zig) | 향상된 팬아웃 소비자 관리. 원본 바이트 레코드 일괄 전송. 스트림 태그 추가·조회·삭제. 스트림·샤드 목록 및 보존 기간 조회. 스트림 생성·조회·삭제, 레코드 쓰기 및 샤드 반복자로 읽기. `HasMoreShards`가 참이면 마지막 샤드 ID를 `describeStreamPage`의 `ExclusiveStartShardId`에 전달해 다음 페이지를 읽습니다. `Limit`은 생략하거나 1~10,000으로 지정합니다. |
| [stepfunctions](src/services/stepfunctions/root.zig) | 입출력 데이터 없이 실행 기록 페이지 조회. 상태 머신과 Standard 워크플로 실행 목록 조회. 상태 머신 생성·조회·삭제 및 실행 시작·조회 |
| [ecr](src/services/ecr/root.zig) | 리소스 태그 관리. 이미지 태그 및 레지스트리 검사 규칙 조회. 저장소 생성·조회, 빈 저장소 삭제 및 이미지 ID 목록 조회 |
| [codebuild](src/services/codebuild/root.zig) | 리전 전체 빌드 이력 조회. 빌드 시작 및 결과·누락 ID 조회. 빌드 프로젝트 생성·목록 조회·일괄 조회·삭제 |
| [cognito](src/services/cognito/root.zig) | 비밀 값 노출 없이 앱 클라이언트 설정 조회. Cognito 사용자 풀 생성·목록 조회·상세 조회·삭제 |
| [ecs](src/services/ecs/root.zig) | 리소스 태그 관리. 서비스별 태스크 실행 현황 조회. ECS 클러스터 생성·목록 조회·일괄 조회·삭제 |
| [glue](src/services/glue/root.zig) | 테이블 버전 이력 조회. 테이블 스키마와 파티션 수 조회. Glue 데이터 카탈로그 데이터베이스 생성·조회·목록 조회·삭제 |
| [athena](src/services/athena/root.zig) | 저장 쿼리 생성·수정·삭제. 워크그룹별 저장된 쿼리 조회. Athena 워크그룹 생성·조회·목록 조회·삭제 |
| [acm](src/services/acm/root.zig) | 인증서 태그 조회·추가·삭제. ACM 인증서 요청·상세 조회·목록 조회·삭제 |
| [rekognition](src/services/rekognition/root.zig) | Rekognition 컬렉션 생성·상세 조회·목록 조회·삭제 |
| [transcribe](src/services/transcribe/root.zig) | 사용자 지정 어휘 생성·조회·목록 조회·삭제 |
| [translate](src/services/translate/root.zig) | 텍스트 번역, 지원 언어 및 사용자 지정 용어 목록 조회 |
| [comprehend](src/services/comprehend/root.zig) | 텍스트의 주요 언어·감정·핵심 문구·개체 분석 |
| [cloudtrail](src/services/cloudtrail/root.zig) | 추적별 로깅 상태와 이벤트 선택기 조회. 추적 목록과 설정 조회, 필터 및 페이지 토큰을 이용한 이벤트 검색 |
| [tagging](src/services/tagging/root.zig) | 태그로 리소스 검색 및 태그 키·값 목록 조회 |
| [config](src/services/config/root.zig) | 구성 레코더 작동 상태와 S3 전송 채널 조회. AWS Config 관리형 규칙 등록·조회·삭제 |
| [sagemaker](src/services/sagemaker/root.zig) | SageMaker 모델 생성·상세 조회·목록 조회·삭제 |
| [firehose](src/services/firehose/root.zig) | 레코드 일괄 전송과 항목별 결과 확인. 전송 스트림 태그 관리. S3 대상 전송 스트림 관리 및 바이너리 레코드 전송 |
| [cloudmap](src/services/cloudmap/root.zig) | 네임스페이스와 서비스별 등록 인스턴스 수 조회. HTTP 네임스페이스 관리 및 Cloud Map 비동기 작업 상태 조회 |
| [codecommit](src/services/codecommit/root.zig) | 저장소 메타데이터 일괄 조회. 브랜치 및 최신 커밋 조회. CodeCommit 저장소 생성·상세 조회·목록 조회·삭제 |
| [codedeploy](src/services/codedeploy/root.zig) | CodeDeploy 애플리케이션 생성·조회·목록 조회·삭제 |
| [codepipeline](src/services/codepipeline/root.zig) | 파이프라인 목록 조회 및 사용자 지정 작업 유형 관리 |
| [servicecatalog](src/services/servicecatalog/root.zig) | Service Catalog 포트폴리오 생성·상세 조회·목록 조회·삭제 |
| [personalize](src/services/personalize/root.zig) | Personalize 데이터세트 그룹 생성·상세 조회·목록 조회·삭제 |
| [appstream](src/services/appstream/root.zig) | AppStream 스택 생성·조회·수정·삭제 |
| [route53resolver](src/services/route53resolver/root.zig) | Route 53 Resolver SYSTEM 규칙 생성 및 규칙 조회·목록 조회·삭제 |
| [dax](src/services/dax/root.zig) | DAX 파라미터 그룹 관리 및 캐시 설정 조회·변경 |
| [workspaces](src/services/workspaces/root.zig) | WorkSpaces IP 액세스 제어 그룹 생성·조회·삭제 및 규칙 교체 |
| [redshiftserverless](src/services/redshiftserverless/root.zig) | Redshift Serverless 네임스페이스와 워크그룹 생성·조회·목록 조회·삭제 |
| [redshiftdata](src/services/redshiftdata/root.zig) | Redshift Data API SQL 실행·상태 조회·목록 조회 및 결과 페이지 조회 |
| [applicationautoscaling](src/services/applicationautoscaling/root.zig) | Application Auto Scaling 조정 대상 등록·조회·해제 |
| [cognitoidentity](src/services/cognitoidentity/root.zig) | Cognito 자격 증명 풀 생성·상세 조회·목록 조회·삭제, 기본 게스트 접근 비활성화 |
| [emr](src/services/emr/root.zig) | EMR 보안 구성 생성·상세 조회·목록 조회·삭제 |
| [ssoadmin](src/services/ssoadmin/root.zig) | IAM Identity Center 인스턴스 조회 및 권한 세트 관리 |
| [identitystore](src/services/identitystore/root.zig) | IAM Identity Store 그룹 생성·상세 조회·목록 조회·삭제 |
| [transfer](src/services/transfer/root.zig) | SFTP 서버 생성 및 Transfer Family 서버 상세 조회·목록 조회·삭제 |
| [dms](src/services/dms/root.zig) | S3 대상 엔드포인트 생성, 엔드포인트 조회·삭제 및 복제 인스턴스·작업 조회 |
| [servicequotas](src/services/servicequotas/root.zig) | 서비스 목록 및 적용 할당량·기본 할당량 목록과 상세 조회 |
| [bcmdataexports](src/services/bcmdataexports/root.zig) | Data Exports 테이블 목록과 열 스키마 및 테이블 속성을 조회합니다. AWS 전역 엔드포인트와 us-east-1 서명 리전을 사용합니다. |
| [pricing](src/services/pricing/root.zig) | us-east-1 등 Pricing 지원 리전에서 서비스·속성값·필터별 가격표 JSON 조회 |
| [textract](src/services/textract/root.zig) | Textract 쿼리 어댑터 생성·조회·목록 조회·수정·삭제 |
| [wafv2](src/services/wafv2/root.zig) | 잠금 토큰을 이용한 WAF v2 IP 세트 생성·상세 조회·목록 조회·수정·삭제 |
| [networkfirewall](src/services/networkfirewall/root.zig) | Network Firewall 정책 생성·상세 조회·목록 조회·삭제 |
| [datasync](src/services/datasync/root.zig) | DataSync S3 위치 생성·상세 조회·목록 조회·삭제 |
| [fsx](src/services/fsx/root.zig) | FSx for Lustre SCRATCH_2 파일 시스템 생성 및 파일 시스템 조회·삭제. 생성·삭제 재시도 시 같은 ClientRequestToken을 지정하세요. 생략하면 호출마다 새 토큰을 생성합니다. |
| [directconnect](src/services/directconnect/root.zig) | Direct Connect 게이트웨이 관리 및 위치·연결·가상 인터페이스 조회 |
| [globalaccelerator](src/services/globalaccelerator/root.zig) | 표준 액셀러레이터 생성·조회·목록·삭제 |
| [budgets](src/services/budgets/root.zig) | 월별 비용 예산 생성, 예산 한도와 실제 지출 조회, 목록 및 삭제 |
| [codeconnections](src/services/codeconnections/root.zig) | 소스 공급자 연결 생성·상태 조회·필터링·삭제 |
| [directoryservice](src/services/directoryservice/root.zig) | 디렉터리 목록과 계정 한도 및 로그 구독 조회 |
| [autoscalingplans](src/services/autoscalingplans/root.zig) | 사전 정의 지표로 목표 추적 플랜 생성, 플랜·리소스 조회 및 버전 삭제 |
| [ecrpublic](src/services/ecrpublic/root.zig) | 공개 리포지토리 생성·조회, 이미지 목록 조회 및 빈 리포지토리 삭제 |
| [rds](src/services/rds/root.zig) | 엔진 버전별 파라미터 그룹 패밀리 비교. DB 서브넷 그룹 구성 조회. DB 파라미터 그룹과 사용자 설정 조회. DB 인스턴스·클러스터·인스턴스 스냅샷 페이지 조회 |
| [elasticache](src/services/elasticache/root.zig) | 파라미터 그룹 및 공통 설정 조회. 캐시 클러스터·복제 그룹·서브넷 그룹 페이지 조회 |
| [cloudformation](src/services/cloudformation/root.zig) | 스택 리소스별 상세 상태 및 사유 확인. 스택·리소스·배포 이벤트 페이지 조회 |
| [elasticbeanstalk](src/services/elasticbeanstalk/root.zig) | 환경별 사용 가능한 솔루션 스택 비교. 애플리케이션·버전·배포 환경 조회 |
| [ses](src/services/ses/root.zig) | 이메일 발송 없이 발신자 인증 상태 확인. 템플릿 생성·조회·목록·삭제와 리전별 전송 한도 조회 |
| [route53](src/services/route53/root.zig) | 호스팅 영역과 상태 확인 리소스의 태그 조회. 호스팅 영역·레코드·별칭 대상 조회 및 복합 커서 페이지 처리 |
| [cloudfront](src/services/cloudfront/root.zig) | 캐시 무효화 이력 및 경로 조회. 배포와 기본 캐시 동작 및 캐시 정책 조회 |
| [apigatewayv2](src/services/apigatewayv2/root.zig) | 라우트별 통합 설정 조회. HTTP·WebSocket API와 라우트·스테이지 조회 |
| [opensearch](src/services/opensearch/root.zig) | OpenSearch 도메인·데이터 노드·엔진 버전 조회 |
| [kinesisvideo](src/services/kinesisvideo/root.zig) | 비디오 스트림 태그 관리. 비디오 스트림 보존 기간과 미디어 엔드포인트 조회 |
| [backup](src/services/backup/root.zig) | AWS Backup 저장소와 잠금 상태·복구 지점 조회 |
| [efs](src/services/efs/root.zig) | EFS 사용량과 마운트 대상·액세스 포인트 조회 |
| [scheduler](src/services/scheduler/root.zig) | 일정별 실행 시간과 대상 조회. EventBridge Scheduler 그룹과 일정 상태 조회 |
| [schemas](src/services/schemas/root.zig) | 스키마 버전 및 정의 조회. EventBridge 스키마 레지스트리와 버전 수 조회 |
| [iot](src/services/iot/root.zig) | IoT Core 등록 기기와 연결된 인증 주체 수 조회 |
| [xray](src/services/xray/root.zig) | X-Ray 그룹별 인사이트 알림과 샘플링 규칙 조회 |
| [resourcegroups](src/services/resourcegroups/root.zig) | 그룹별 리소스 유형과 수량 조회 |
| [eks](src/services/eks/root.zig) | EKS 클러스터 버전·상태와 관리형 노드 그룹 조회 |
| [batch](src/services/batch/root.zig) | AWS Batch 대기열·컴퓨팅 환경·작업 정의 조회 |
| [appconfig](src/services/appconfig/root.zig) | AppConfig 애플리케이션별 환경과 구성 프로필 조회 |
| [autoscaling](src/services/autoscaling/root.zig) | 예약된 용량 변경 조회. EC2 Auto Scaling 그룹 용량과 정책·활동 조회 |
| [elbv2](src/services/elbv2/root.zig) | 대상 상태와 실패 사유 확인. 로드 밸런서별 리스너와 대상 그룹 조회 |
| [redshift](src/services/redshift/root.zig) | 프로비저닝된 클러스터, 파라미터 그룹 계열 및 서브넷 그룹 조회. |
| [apigateway](src/services/apigateway/root.zig) | API Gateway REST API 및 리소스 경로 조회. |
| [codeartifact](src/services/codeartifact/root.zig) | 패키지 도메인, 저장소 및 업스트림 조회. |
| [dynamodbstreams](src/services/dynamodbstreams/root.zig) | 체크포인트에서 샤드 이벤트 읽기. 테이블 변경 스트림 및 샤드 정보 조회. |
| [kafka](src/services/kafka/root.zig) | 브로커 설정 버전 조회. Amazon MSK Kafka 버전과 브로커 구성 조회. |
| [organizations](src/services/organizations/root.zig) | 조직 정보와 관리 계정 여부 확인. |
| [account](src/services/account/root.zig) | 계정 상태와 리전 활성화 여부 조회. |
| [polly](src/services/polly/root.zig) | 언어별 Polly 음성 및 발음 사전 조회. |
| [guardduty](src/services/guardduty/root.zig) | GuardDuty 탐지기 상태와 결과 게시 주기 조회. |
| [macie2](src/services/macie2/root.zig) | Macie 세션 및 자동 민감 데이터 검색 상태 확인. |
| [securityhub](src/services/securityhub/root.zig) | Security Hub CSPM 설정 및 표준 구독 상태 확인. |
| [accessanalyzer](src/services/accessanalyzer/root.zig) | 리전별 IAM Access Analyzer 상태 확인. |
| [resourceexplorer2](src/services/resourceexplorer2/root.zig) | Resource Explorer 리전별 인덱스 상태 및 뷰 조회. |
| [computeoptimizer](src/services/computeoptimizer/root.zig) | Compute Optimizer 등록 상태와 권장 사항 요약 조회. |
| [savingsplans](src/services/savingsplans/root.zig) | Savings Plans 계약 목록 및 상품별 활성 계약 조회. |
| [sns](src/services/sns/root.zig) | 구독 확인 상태와 원본 메시지 전달 설정 조회. 구독 생성·토픽별 목록 조회·구독 해제. 표준 주제 생성·목록 조회·발행·삭제. 발행은 자동 재시도하지 않습니다. |
| [sqs](src/services/sqs/root.zig) | [메시지 처리 워커](example/sqs/worker.zig)를 실행할 수 있습니다. 데드 레터 큐의 원본 큐 조회. 처리한 메시지 일괄 삭제. 메시지 일괄 전송 및 항목별 실패 처리. 대기열 태그 관리와 담당 팀 확인. 표준 큐와 .fifo로 끝나는 FIFO 큐 생성·삭제. 큐 URL·속성 조회와 큐 목록 페이지 처리. 메시지 전송·수신을 지원하며 수신은 자동 재시도하지 않습니다. 최신 수신 핸들로 가시성 제한 시간을 바꾸거나 메시지를 삭제합니다. |
| [ssm](src/services/ssm/root.zig) | 파라미터 변경 이력 조회. 파라미터 최대 10개 일괄 조회. 파라미터 값을 읽지 않고 메타데이터와 태그 조회. String, StringList, SecureString 설정 생성·수정·삭제. Parameter Store의 단일 값과 재귀 경로 조회, 복호화 선택 |
| [secretsmanager](src/services/secretsmanager/root.zig) | 시크릿 소유자 태그 조회 및 관리. 값을 읽지 않고 자동 교체와 버전 단계 조회. 현재 버전의 문자열 또는 바이너리 비밀값 조회 |
| [kms](src/services/kms/root.zig) | 키 태그 조회 및 관리. 자동 키 교체 상태 조회. 키 상태·용도·별칭 조회. 대칭 키 암호화·복호화. 입력과 별도로 신뢰하는 키 ARN을 지정하고 반환된 키와 대조 |
| [iam](src/services/iam/root.zig) | RDS와 ElastiCache(프로비저닝·서버리스)의 15분 접속 토큰. 호출자가 제공한 버퍼에 기록 |
| [dynamodb](src/services/dynamodb/root.zig) | 키를 지정하는 [조건부 CRUD 앱](example/dynamodb/crud.zig)을 제공합니다. 테이블별 미처리 키를 구분하는 일괄 조회. 온디맨드 백업 생성 및 조회. TTL 설정과 백업·시점 복구 상태 조회. 온디맨드 테이블 생성·조회·삭제. `getItem`, `putItem`, `updateItem`, `deleteItem`, `listTables`, `query`, `scan` |
| [sts](src/services/sts/root.zig) | 리전별 `getCallerIdentity`와 `assumeRole`. 임시 자격 증명은 호출자에게 반환하며 기존 클라이언트의 인증 상태를 바꾸지 않음 |
| [ec2](src/services/ec2/root.zig) | 기본 경로와 인터넷 게이트웨이 조회. 리전 및 가용 영역 상태 조회. VPC별 보안 그룹 조회. VPC와 서브넷별 가용 IPv4 수 조회. `describeInstances`로 한 페이지의 인스턴스 ID·상태·타입·소유자·이름·IP 조회 |
| [bedrock](src/services/bedrock/root.zig) | [Converse](https://docs.aws.amazon.com/bedrock/latest/APIReference/API_runtime_Converse.html)와 `invokeModel`의 비스트리밍 JSON 요청과 응답 |
| [costexplorer](src/services/costexplorer/root.zig) | [GetCostAndUsage](https://docs.aws.amazon.com/aws-cost-management/latest/APIReference/API_GetCostAndUsage.html)의 기간·지표·필터·그룹·페이지 토큰. 금액과 단위는 원문 문자열로 유지 |
| [sigv4](src/core/sigv4.zig) | 헤더 서명, URI 인코딩, 시각과 서명 키 계산. [AWS 서명 예제](https://docs.aws.amazon.com/AmazonS3/latest/developerguide/sigv4-query-string-auth.html)로 대조 |

## 한 페이지씩 읽기

인증을 설정한 `client`와 아레나 할당자 `a`가 있으면 다음과 같이 호출합니다. 페이지를 해제하기 전에 다음 요청에 쓸 토큰을 보관하세요.

```zig
const tables = try aws.dynamodb.listTables(&client, a, .{ .Limit = 10 });
if (tables.LastEvaluatedTableName) |name| {
    const next = try aws.dynamodb.listTables(&client, a, .{
        .Limit = 10, .ExclusiveStartTableName = name,
    });
    for (next.TableNames) |table| std.debug.print("{s}\n", .{table});
}
```

- DynamoDB의 항목 요청은 AWS 필드명을 가진 Zig 구조체나 `std.json.Value`로 전달합니다. 숫자는 `.{ .N = "42" }`처럼 표현합니다. Query와 Scan은 응답의 `LastEvaluatedKey`를 같은 작업의 `ExclusiveStartKey`에 전달합니다.
- EC2는 `next_token`, Cost Explorer는 `NextPageToken`을 같은 요청에 넣어 다음 페이지를 받습니다. Cost Explorer는 `us-east-1`에서 서명하며 종료일은 포함하지 않습니다. 지표별 금액은 예를 들어 `result.Total.map.get("UnblendedCost")`로 조회합니다.
- Bedrock은 인코딩 전 모델 ID와 요청 구조체를 받습니다. 응답은 `std.json.Value`입니다. 모델 호출과 비용 조회는 요금이 발생할 수 있습니다. 이 두 작업과 DynamoDB 쓰기, AssumeRole은 자동 재시도하지 않습니다.

## 사용 계약

- 클라이언트 한 개는 한 리전에서 순차 사용합니다. `Client.init` 후 `defer client.deinit()`을 등록합니다. AWS 상용 리전의 HTTPS 주소를 사용합니다.
- `client.credentials`에 자격 증명을 제공하거나 `client.provider`에 갱신 가능한 [공급자](src/core/credentials.zig)를 연결합니다. 둘 다 지정하면 직접 제공한 값이 우선합니다. 둘 다 없으면 네트워크 접근 전에 `MissingCredentials`를 반환합니다. 자격 증명·공급자·리전 문자열의 수명은 호출자가 관리합니다. 환경 변수·로컬 프로필·메타데이터를 자동으로 조회하지 않습니다.
- 요청과 응답에는 호출자가 제공한 아레나를 사용합니다. 버킷을 만든 아레나는 버킷의 수명 동안 유지합니다. 비밀값과 응답 본문은 짧은 수명의 전용 메모리에서 다루고 평문과 임시 URL을 로그에 남기지 마세요.
- STS와 EC2 응답은 DTD가 없는 XML로 처리합니다. 루트 깊이를 0으로 세어 깊이 48, 문서당 요소 20만 개, 요소당 속성과 네임스페이스 선언 합계 64개까지 허용합니다. 크기 제한을 넘긴 EC2 요청은 `max_results`를 줄여 다시 호출하세요.
- 0.2.0-dev에서 저수준 `Client.request`의 본문 필드가 `.json`에서 `.body`로 바뀌었습니다. 서비스별 함수에서는 직렬화를 직접 할 필요가 없습니다.
- `getObject` 등 단일 응답은 최대 8 MiB입니다. 큰 다운로드는 임시 URL을 사용할 수 있습니다. 업로드는 단일 PUT이며 멀티파트 전송은 지원하지 않습니다. `putObject`에는 미리 연 파일과 SHA-256 소문자 16진 문자열을 전달합니다. PUT과 DELETE를 자동 재전송하지 않습니다.
- 임시 URL의 유효 시간은 1~604800초입니다. 자격 증명의 만료 시각을 넘길 수 없습니다. 업로드할 때는 반환된 헤더와 값을 그대로 사용합니다. 길이, 콘텐츠 유형, 체크섬, 덮어쓰기 방지와 선택한 암호화 설정도 서명됩니다.
- `kms.encrypt`는 1~4096바이트의 평문을 받아 원본 암호문 바이트를 반환합니다. 암호화 문맥에 비밀을 넣지 마세요.
- `kms.decrypt`는 원본 암호문 바이트와 암호화 당시 사용한 문맥을 받습니다. 문맥이 없으면 `null`을 넘깁니다. 일반 대칭 키와 상용 리전의 키 ARN을 지원합니다. 복호화 결과를 다 쓴 뒤 `std.crypto.secureZero`로 지웁니다.

## 기존 전송 코드에 연결하기

오프라인 서명에는 `src/core/sigv4.zig`와 `src/core/credentials.zig`를 사용합니다. IAM 토큰이 필요하면 `src/services/iam/root.zig`도 함께 두세요. 같은 커밋의 경로 구조와 LICENSE를 유지하세요.

- 새 HTTP 호출에는 헤더 이름과 값, 자격 증명을 검사하는 `sigv4.authorization`을 사용합니다.
- 이미 검증한 전송 계층에는 `sigv4.signPrepared`를 사용할 수 있습니다. 메서드와 인코딩된 경로·질의, 소문자로 정렬한 헤더, 임시 세션 헤더, 날짜와 서비스는 호출자가 준비합니다. 값 양끝 공백을 제거하며 서명 도중 할당이 실패하면 `OutOfMemory`를 반환합니다.
- 고정 버퍼를 사용하는 경우 `credentialScope`, `stringToSign`, `deriveSigningKey`, `signWithKey`, `authorizationHeader`를 순서대로 사용할 수 있습니다. 출력 공간이 모자라면 `NoSpaceLeft`가 반환됩니다. 파생 키는 사용 후 지우세요.
- ElastiCache 복제 그룹에는 `iam.elastiCache`, 서버리스 캐시에는 `iam.elastiCacheServerless`를 사용합니다. 서버리스 호출에는 캐시 이름을 넘깁니다.

## AWS Emulator로 SQS 테스트하기

`zig build emulator`는 [AWS 공식 에뮬레이터](https://github.com/aws/aws-emulator)를 사용합니다. 로컬 Docker, AWS CLI v2와 Python 3.9 이상이 필요합니다. 저장소 루트에서 [AWS의 Docker 안내](https://docs.aws.amazon.com/emulator/latest/userguide/getting-started-docker.html)에 맞춰 이미지를 한 번 빌드하세요.

```sh
docker build --build-arg RPM_ARCH="$(docker version --format '{{.Server.Arch}}' | sed 's/arm64/aarch64/;s/amd64/x86_64/')" -t aws-emulator -f tests/integration/aws-emulator.Dockerfile tests/integration
zig build emulator
```

이미 빌드한 이미지가 있다면 `AWS_EMULATOR_IMAGE=my-image:tag zig build emulator`로 실행하세요. AWS Emulator 1.0.385와 1.0.1295에서 검증했습니다. [실행기](tests/integration/emulator.py)는 임시 컨테이너를 로컬 임의 포트에 연결하고 텔레메트리를 끕니다. 컨테이너가 발급한 키와 CA로 HTTPS 및 SigV4 인증을 사용합니다. AWS CLI로 큐를 준비하고 Zig로 SQS API 7종을 호출합니다. 실제 AWS 계정은 필요 없습니다.

[시나리오](tests/integration/emulator.zig)는 큐 조회, 한글 본문 송수신, 가시성 변경 후 재수신, 삭제, FIFO 중복 제거를 검증합니다. 가시성 오류와 TLS 연결 버퍼 전송 누락 변이를 각각 검사합니다. 후자는 30초 시간 초과를 기다립니다. 실행이 끝나면 컨테이너와 임시 인증 파일을 삭제합니다.

기존 LocalStack 3 검사는 `zig build localstack`으로 실행하세요. 두 명령은 기본 `zig build test`에 포함되지 않으며 실제 AWS IAM 권한은 확인하지 않습니다.

### 전체 API 검사

이미지를 준비한 뒤 `zig build services`를 실행하세요. SQS 시나리오와 [나머지 예제](tests/integration/services.zig)를 별도의 임시 컨테이너에서 실행합니다. AWS CLI로 테스트 리소스를 만들고 Zig로 호출합니다. S3 임시 URL은 실제로 업로드와 다운로드에 사용하며 KMS는 복호화한 값을 대조합니다. IAM 토큰 생성, 자격 증명 공급자와 SigV4는 로컬에서 검사합니다.

AWS Emulator 1.0.1295에서 Cost Explorer의 GetCostAndUsage와 Translate의 ListLanguages는 NotImplemented를 반환합니다. IAM Identity Center의 권한 세트에는 조직 인스턴스가 필요합니다. 에뮬레이터에서는 인스턴스 조회를 검증하고 계정 인스턴스 제약이 확인되면 권한 세트 작업을 SKIP으로 표시합니다. 권한 세트 API 4개는 로컬 HTTP 테스트로 검증합니다. 로컬 HTTP 테스트에서 Translate 서명 범위, 표시 언어와 페이지 토큰을 확인합니다. [로컬 HTTP 검사](tests/integration/loopback.py)는 고정된 비용 데이터로 요청 형식, 금액의 소수 자릿수와 단위를 검증합니다. Bedrock의 응답은 에뮬레이션 결과입니다.

## 테스트와 뮤테이션 검사

라이브러리 사용에는 Zig만 필요합니다. 저장소 전체 검사는 Python 3.9 이상도 사용합니다.

- `zig build test`는 단위 테스트, 예제 실행, 패키지 설치와 뮤테이션 검사를 실행합니다.
- `zig build unit`은 개발 중 단위 테스트만 빠르게 실행합니다.
- `zig build integration`은 임시 프로젝트에 압축 패키지를 설치하고 로컬 HTTP 서버에서 요청 본문, 대상, 서명 범위를 대조합니다. Step Functions 5개 작업 모두 AWS JSON 1.0을 사용합니다. 인증 오류와 삭제 요청 필드를 바꾼 변이도 검출합니다.
- `zig build mutation`은 호스트의 기본 디버그 설정에서 원본을 실행하고 각 테스트에 지정한 변이를 임시 복사본에 하나씩 적용합니다. 최대 세 프로세스가 동시에 실행됩니다.

구현 계획은 작업별 GitHub 이슈로 먼저 등록하고 해당 번호를 커밋에 남깁니다. 구현이 바뀔 때마다 README.md와 README.ko.md를 함께 갱신합니다. 공개 API를 추가하면 [example/](example/)에 작업별 예제를 만들고 [목록](example/catalog.zig)과 [빌드 명령](build.zig)에 등록한 뒤 두 언어의 예제 문서를 갱신합니다.

테스트를 추가할 때 [검사 목록](tests/mutation/run.py)의 `CASES`에 고유한 테스트 이름 접두사, 구현 모듈, 교체할 코드, 대체 코드를 추가하세요. 원본이 통과하고 지정한 테스트가 변이를 검출해야 합니다. 등록 누락, 교체 위치 불일치, 빌드 오류, 비정상 종료는 검사를 통과하지 못합니다. 검출률의 분모는 명시적으로 선택한 변이 수입니다.

BCM Data Exports는 `us-east-1` 전역 엔드포인트를 사용합니다. [ListTables](https://docs.aws.amazon.com/aws-cost-management/latest/APIReference/API_DataExports_ListTables.html)와 [GetTable](https://docs.aws.amazon.com/aws-cost-management/latest/APIReference/API_DataExports_GetTable.html)의 응답은 호출자 allocator가 소유합니다. AWS Emulator로 서비스를 검증하고 로컬 HTTP 검사로 요청 형식과 잘못된 동작 변이를 확인합니다.

AWS 요청 실패 시 `error.Aws`와 함께 `client.last_aws_error`에서 HTTP 상태,
정규화된 오류 코드, 요청 ID, 시도 횟수 및 재시도 가능 여부를 확인할 수 있습니다.
이 정보는 클라이언트가 소유하며 다음 요청 또는 `deinit` 전까지 유효합니다.
기존 `last_error`는 알 수 없는 코드에 상태별 기본값을 사용하고,
`last_aws_error.code`는 AWS가 보낸 정규화된 코드를 보존합니다.

예제: [구조화된 AWS 오류](example/sts/error_details.zig), `zig build example-sts-error-details`. resilience 검사는 로컬 HTTP 대체 검증이며 공식 AWS Emulator가 아닙니다.
