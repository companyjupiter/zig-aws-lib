---
hide: [navigation, toc, footer]
---

<div class="hero" markdown>

# 표준 라이브러리만으로 만든 Zig용 AWS 클라이언트

AWS CLI, C SDK, 외부 패키지 없이 Zig에서 100개가 넘는 AWS 서비스를 호출할 수 있습니다.

[시작하기](#빠른-시작){ .md-button .md-button--primary }
[GitHub에서 보기](https://github.com/companyjupiter/zig-aws-lib){ .md-button }

<p class="stats"><!-- stats --></p>

</div>

!!! note "참고"

    아직 개발 중인 0.x 버전이라 마이너 버전 사이에 API가 바뀔 수 있습니다. Zig 0.17.1이 필요합니다.

## 코드 미리보기

[예제](https://github.com/companyjupiter/zig-aws-lib/tree/main/example)에 있는 파일 전체입니다. 거의 모든 작업마다 예제가 하나씩 있습니다.

=== "S3"

    ```zig
    --8<-- "example/s3/get_object_to_writer.zig"
    ```

=== "DynamoDB"

    ```zig
    --8<-- "example/dynamodb/query.zig"
    ```

=== "SQS"

    ```zig
    --8<-- "example/sqs/send_message.zig"
    ```

=== "Bedrock"

    ```zig
    --8<-- "example/bedrock/converse.zig"
    ```

=== "Secrets Manager"

    ```zig
    --8<-- "example/secretsmanager/get_secret_value.zig"
    ```

## 빠른 시작

패키지를 추가하세요.

```sh
zig fetch --save=zig_aws_lib "git+https://github.com/companyjupiter/zig-aws-lib.git#v0.4.1"
```

Zig가 정확한 커밋과 패키지 해시를 `build.zig.zon`에 기록하므로 다음 빌드에서도 같은 코드를 사용합니다. 아직 릴리스되지 않은 변경을 쓰려면 `v0.4.1`을 전체 커밋 ID로 바꾸세요. 새 버전으로 올리는 방법은 [업그레이드](upgrading.ko.md#업그레이드)에 있습니다.

`build.zig`에서 모듈을 연결합니다.

```zig
const dep = b.dependency("zig_aws_lib", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("aws", dep.module("aws"));
```

환경 변수의 자격 증명으로 첫 요청을 보냅니다.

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

실행하기 전에 `AWS_REGION`, `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`를 설정하세요. 프로필, 역할, SSO는 [자격 증명](credentials.ko.md)에서 설명합니다.

## 특징

<div class="grid cards" markdown>

-   :material-memory: __메모리는 호출자가 관리__

    모든 응답은 전달한 할당자에 저장됩니다.

    [수명과 메모리](client.ko.md#수명과-메모리)

-   :material-refresh: __쓰기 요청은 한 번만__

    반복해도 안전한 작업만 재시도합니다.

    [재시도](client.ko.md#재시도)

-   :material-timer-outline: __제한 시간과 취소__

    시도별, 요청 전체의 제한 시간을 `std.Io`로 처리합니다.

    [제한 시간](client.ko.md#제한-시간)

-   :material-key-variant: __실행 환경에 맞는 자격 증명__

    환경 변수, 프로필, IAM 역할, ECS, EKS, EC2, SSO를 지원합니다.

    [자격 증명](credentials.ko.md)

-   :material-file-check-outline: __검증 다운로드__

    SHA-256이 일치한 뒤에만 파일이 나타납니다.

    [S3](s3.ko.md#검증-다운로드)

-   :material-code-braces: __타입 지정 요청__

    DynamoDB나 SQS 필드 이름을 잘못 쓰면 컴파일 오류가 납니다.

    [타입 지정 요청](client.ko.md#타입-지정-요청)

</div>

## 지원 서비스

서비스 페이지마다 함수의 시그니처, 타입, 예제를 볼 수 있습니다.

<!-- services -->

[전체 API 보기](services.ko.md){ .md-button }

## 제한 사항

- 클라이언트 하나는 한 리전만 사용합니다. 병렬로 요청하려면 작업마다 `client.share()`가 필요합니다. [병렬 요청](client.ko.md#병렬-요청)을 참고하세요.
- macOS와 Linux에서 테스트합니다. Windows에서는 단위 테스트와 오프라인 예제만 실행하므로, 실제로 요청을 보내는 동작은 확인하지 않았습니다.
- AWS 상용 리전만 지원합니다.
- 서비스마다 일부 작업만 지원합니다. 필요한 호출이 있는지 [서비스 목록](services.ko.md)에서 확인하세요.
- 테스트는 로컬 서버와 AWS Emulator에서 실행하며 실제 AWS 계정은 사용하지 않습니다.
