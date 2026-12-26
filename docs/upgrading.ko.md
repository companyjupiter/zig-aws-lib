# 설치와 업그레이드

[English](upgrading.md) · 한국어

프로젝트에 zig-aws-lib을 추가하고, 새 버전으로 올리고, 이전 버전으로 되돌리는 방법입니다. 버전별 변경 사항은 [변경 이력](../CHANGELOG.md)에 있습니다.

## 설치

Zig 0.17.1이 필요합니다. `build.zig.zon`이 있는 폴더에서 다음 명령을 실행하세요. 아직 없다면 `zig init`으로 먼저 만드세요.

```sh
zig fetch --save=zig_aws_lib "git+https://github.com/companyjupiter/zig-aws-lib.git#v0.4.3"
```

Zig가 정확한 커밋과 패키지 해시를 `build.zig.zon`에 기록합니다. 이 파일을 커밋하면 언제 빌드해도 같은 코드를 씁니다. 아직 릴리스하지 않은 변경을 써 보려면 `v0.4.3` 대신 전체 커밋 ID를 넣으세요. 브랜치 이름은 가리키는 내용이 바뀌므로 쓰지 마세요.

그런 다음 `build.zig`에서 모듈을 가져옵니다.

```zig
const dep = b.dependency("zig_aws_lib", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("aws", dep.module("aws"));
```

첫 프로그램은 [빠른 시작](../README.ko.md#빠른-시작)에 있습니다.

## 업그레이드

1. 지금 버전과 새 버전 사이에 있는 각 버전의 설명을 아래에서 읽습니다.
2. 위의 `zig fetch` 명령을 새 태그로 실행합니다. 기존 항목이 바뀝니다.
3. 빌드하고 테스트를 실행합니다. 제거되거나 바뀐 함수는 컴파일 오류로 드러나지만, 코드에서 호출하는 함수만 해당합니다.

되돌리려면 이전 태그로 `zig fetch`를 실행하거나 버전 관리에서 `build.zig.zon`을 복원하세요. 발행한 태그는 옮기지 않으며, 내용이 `build.zig.zon`의 해시와 다른 패키지는 Zig가 거부합니다.

## 바뀔 수 있는 부분

0.x에서는 0.5.0 같은 새 마이너 버전에서만 기존 코드가 깨질 수 있습니다. 패치 버전에는 호환되는 수정과 추가만 들어갑니다. 변경을 병합하기 전에 공개 함수, 타입, 필드를 마지막 릴리스와 비교하는 테스트를 실행합니다. 기존 코드의 컴파일을 막을 수 있는 변경은 되돌리거나 이 문서에서 설명합니다.

다음은 호환성을 깨는 변경으로 보지 않으므로, 이런 변경이 있어도 괜찮도록 코드를 작성하세요.

| 변경 | 대비 방법 |
| --- | --- |
| enum이나 union에 추가된 값 | `switch`에 `else`를 넣습니다 |
| 기본값이 있는 새 필드 | `.{ .QueueUrl = url }`처럼 필드 이름을 적어 구조체를 만듭니다 |
| 새로운 오류, 또는 같은 실패에 대한 다른 오류 | 아는 오류만 처리하고 나머지는 그대로 반환합니다 |
| 새 함수와 모듈 | 할 일이 없습니다 |

```zig
fn isRead(op: aws.typed.Operation) bool {
    return switch (op) {
        .dynamo_get, .s3_get, .s3_head, .s3_list => true,
        else => false, // 나중에 추가된 작업도 포함합니다.
    };
}
```

`Client.owner`, `Client.in_flight`처럼 클라이언트가 직접 관리하는 필드는 어느 버전에서든 바뀔 수 있습니다.

## 0.4.4

아직 출시하지 않았습니다. 0.4.3에서 올릴 때의 설명입니다. 고쳐야 할 코드는 없습니다.

- `aws.SharedProfile`을 쓰는 클라이언트가 이제 config 파일의 `endpoint_url`과 `AWS_ENDPOINT_URL` 같은 주소 변수를 따릅니다. AWS CLI 때문에 둘 중 하나를 설정해 둔 곳에서 앱을 실행하면 요청이 그 주소로 갑니다. 계속 AWS로 보내려면 `AWS_IGNORE_CONFIGURED_ENDPOINT_URLS=true`를 설정하세요.
- `profile.config()`가 이제 `.env`도 설정합니다. 코드에서 이 필드를 바꾸면 config 파일의 주소가 적용되지 않습니다.

## 0.4.3

0.4.2에서 올릴 때의 설명입니다. 대부분의 코드는 고치지 않아도 됩니다.

- `initFromEnv`와 환경을 전달한 `initConfigured`가 `AWS_ENDPOINT_URL_S3`처럼 서비스 하나에 적용되는 변수도 따릅니다. `AWS_IGNORE_CONFIGURED_ENDPOINT_URLS=true`이면 이 변수들도 무시합니다.
- `client.endpoint`에는 이제 코드에서 설정한 주소만 들어 있습니다. 주소를 환경에서 읽으면 이 값은 null입니다. AWS로 되돌리려고 이 값을 null로 바꾸던 코드는 `client.endpoint_env`도 null로 바꾸세요.

## 0.4.2

0.4.1에서 올릴 때의 설명입니다. 고쳐야 할 코드는 없습니다.

- `initFromEnv`와 환경을 전달한 `initConfigured`가 이제 `AWS_ENDPOINT_URL`을 따릅니다. AWS CLI 때문에 이 변수를 설정해 둔 곳에서 앱을 실행하면 요청이 그 주소로 갑니다. 계속 AWS로 보내려면 `AWS_IGNORE_CONFIGURED_ENDPOINT_URLS=true`를 설정하세요.

## 0.4.1

0.4.0에서 올릴 때의 설명입니다. 고쳐야 할 코드는 없습니다.

## 0.4.0

0.3.0에서 올릴 때의 설명입니다. 제거하거나 이름을 바꾼 함수가 없고, 0.3.0의 예제를 고치지 않고 빌드할 수 있습니다.

- `aws.typed.Operation`에 값이 추가되었습니다. 이 값을 나누는 `switch`에는 `else`나 새 항목이 필요합니다.
- 서버가 이미 끊은 연결에서 요청이 실패하면 `error.WriteFailed` 대신 `error.HttpConnectionClosing`처럼 다른 오류가 나올 수 있습니다. 재시도는 전과 같습니다. 오류 이름을 비교한다면 [연결 오류](memory-and-errors.ko.md#연결과-제한-시간)를 모두 같게 처리하세요.

직접 작성한 코드를 다음 기능으로 바꿀 수 있습니다.

| 직접 작성한 코드 | 쓸 수 있는 기능 |
| --- | --- |
| 원하는 상태가 될 때까지 `describeTable`이나 `describeInstances`를 반복하는 코드 | [`aws.dynamodb.waitForTable`, `aws.ec2.waitForInstances`, `aws.wait.until`](client.ko.md#상태-대기) |
| 구조체 하나를 위해 DynamoDB 키, 조건식, 수정식을 만드는 코드 | [`aws.dynamodb.TypedTable`](client.ko.md#타입-기반-dynamodb-테이블) |

## 0.3.0

첫 릴리스입니다. 그 전의 커밋을 고정해 쓰고 있다면 릴리스 태그로 옮기세요. 다음 이전 방식도 계속 동작합니다.

| 이전 방식 | 권장 방식 |
| --- | --- |
| 모르는 코드를 다른 값으로 바꾸는 `client.last_error` | AWS가 보낸 코드를 그대로 담는 [`client.last_aws_error`](client.ko.md#오류) |
| `aws.Client.init` 뒤에 `client.credentials`를 설정하는 코드 | `aws.Client.initFromEnv`, [여러 출처](credentials.ko.md#여러-출처-조합하기)를 쓴다면 `aws.Client.initConfigured` |
| 페이지 토큰을 직접 전달하는 코드 | [`aws.Pages`](client.ko.md#페이지-처리)와 `…Pages` 함수 |
