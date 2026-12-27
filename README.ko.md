# zig-aws-lib

[English](README.md) · 한국어

[![CI](https://github.com/companyjupiter/zig-aws-lib/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/companyjupiter/zig-aws-lib/actions/workflows/ci.yml)

Zig 표준 라이브러리만으로 작성한 AWS 클라이언트 라이브러리입니다.

- **100개가 넘는 서비스 모듈**을 제공합니다. S3, DynamoDB, SQS, Lambda, EC2, KMS, Bedrock 등이 있으며 전체 목록은 [지원 서비스](docs/services.ko.md)에 있습니다.
- **의존성이 없습니다.** AWS CLI, C SDK, 외부 패키지가 필요 없습니다.
- **메모리는 호출자가 관리합니다.** 모든 응답은 전달한 할당자에 저장됩니다.
- **재시도는 안전한 작업에만 적용합니다.** 쓰기 요청은 한 번만 보냅니다.
- **제한 시간과 취소**를 시도별, 요청별로 지원하며 `std.Io`를 사용합니다.
- **자격 증명**은 환경 변수, 공유 프로필, IAM 역할, ECS, EKS, EC2, IAM Identity Center에서 가져올 수 있습니다.

> [!NOTE]
> 아직 개발 중인 0.x 버전이라 마이너 버전 사이에 API가 바뀔 수 있습니다. 이 프로젝트는 Amazon Web Services와 제휴하거나 보증을 받지 않았습니다.

## 요구 사항

Zig 0.17.1이 필요합니다. 다른 컴파일러 버전에서는 검증하지 않았습니다.

## 설치

패키지를 추가하세요.

```sh
zig fetch --save=zig_aws_lib "git+https://github.com/companyjupiter/zig-aws-lib.git#v0.4.3"
```

Zig가 정확한 커밋과 패키지 해시를 `build.zig.zon`에 기록하므로 다음 빌드에서도 같은 코드를 사용합니다. 아직 릴리스되지 않은 변경을 쓰려면 `v0.4.3`을 전체 커밋 ID로 바꾸세요. 새 버전으로 올리는 방법은 [업그레이드](docs/upgrading.ko.md#업그레이드)에 있습니다.

그다음 `build.zig`에서 `aws` 모듈을 연결합니다.

```zig
const dep = b.dependency("zig_aws_lib", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("aws", dep.module("aws"));
```

## 빠른 시작

현재 자격 증명의 계정 ID를 출력하는 프로그램입니다.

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

```sh
export AWS_REGION=us-east-1
export AWS_ACCESS_KEY_ID=...
export AWS_SECRET_ACCESS_KEY=...
zig build run
```

임시 자격 증명을 쓴다면 `AWS_SESSION_TOKEN`도 설정하세요. 프로필, 역할, SSO는 [자격 증명](docs/credentials.ko.md)에서 설명합니다.

## 사용 예

아래 코드는 `client`와 아레나 할당자 `a`가 있다고 가정합니다.

기존 객체를 덮어쓰지 않고 S3에 업로드합니다.

```zig
const bucket = try aws.s3.Bucket.init(&client, a, "my-bucket");
try bucket.putBytes(a, "hello.txt", "Hello, Zig!", .{ .once = true });
```

SQS 메시지를 받아 처리에 성공한 것만 삭제합니다.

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

실패한 요청의 원인을 확인합니다.

```zig
const identity = aws.sts.getCallerIdentity(&client, a) catch |err| {
    if (client.last_aws_error) |detail|
        std.log.err("HTTP {d} {s}", .{ detail.status, detail.code });
    return err;
};
```

저장소에는 작업별로 정리한 실행 예제가 500개 넘게 있습니다. AWS 계정 없이 오프라인에서 실행할 수 있습니다.

```sh
git clone https://github.com/companyjupiter/zig-aws-lib.git
cd zig-aws-lib
zig build example-s3-put-object
```

## 문서

[companyjupiter.github.io/zig-aws-lib](https://companyjupiter.github.io/zig-aws-lib/ko/)에서 웹사이트로 읽거나 아래 문서를 바로 볼 수 있습니다.

| 문서 | 내용 |
| --- | --- |
| [설치와 업그레이드](docs/upgrading.ko.md) | 버전 고정, 업그레이드, 되돌리기, 버전마다 코드에서 달라지는 점 |
| [클라이언트](docs/client.ko.md) | 메모리 소유권, 요청 주소 바꾸기, 병렬 요청, 재시도, 제한 시간, 오류, 페이지 처리, 상태 대기, 타입 지정 요청과 테이블 |
| [자격 증명](docs/credentials.ko.md) | 환경 변수, 프로필, 역할, 컨테이너, EC2, SSO, 캐시 |
| [메모리와 오류](docs/memory-and-errors.ko.md) | 값마다 소유자와 해제 시점, 오류마다 복구 방법 |
| [S3](docs/s3.ko.md) | 업로드, 멀티파트 업로드, 스트리밍·검증·병렬 다운로드, 바이트 범위, 임시 URL |
| [지원 서비스](docs/services.ko.md) | 모듈별 지원 범위 |
| [요청 서명](docs/signing.ko.md) | 다른 HTTP 클라이언트에서 SigV4와 IAM 토큰 사용 |
| [벤치마크](docs/benchmarks.ko.md) | 로컬 서버에서 잰 처리량, 지연 시간, 메모리, 바이너리 크기 |
| [SDK 비교](docs/sdk-comparison.ko.md) | Python, Go, Java SDK와 비교한 콜드 스타트, 속도, 메모리, 배포 크기 |
| [예제](example/README.ko.md) | 예제 목록과 앱 생성 도구 |
| [변경 이력](CHANGELOG.md) | 변경 사항과 호환성 정책 |

## 제한 사항

- 클라이언트 하나는 한 리전만 사용합니다. 병렬로 요청하려면 작업마다 `client.share()`가 필요합니다. [병렬 요청](docs/client.ko.md#병렬-요청)을 참고하세요.
- macOS와 Linux에서 테스트합니다. Windows에서는 단위 테스트와 오프라인 예제만 실행하므로, 실제로 요청을 보내는 동작은 확인하지 않았습니다.
- AWS 상용 리전만 지원합니다.
- 서비스마다 일부 작업만 지원합니다. 필요한 호출이 있는지 [서비스 목록](docs/services.ko.md)에서 확인하세요.
- 테스트는 로컬 HTTP 서버와 AWS Emulator에서 실행하며 실제 AWS 계정은 사용하지 않습니다.

## 기여

버그 제보와 풀 리퀘스트를 환영합니다. 소스 구조, 테스트, 작업 추가 방법은 [CONTRIBUTING.ko.md](CONTRIBUTING.ko.md)에 있습니다.

## 라이선스

[Apache License 2.0](LICENSE)
