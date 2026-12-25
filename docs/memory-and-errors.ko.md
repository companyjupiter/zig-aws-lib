# 메모리와 오류

[English](memory-and-errors.md) · 한국어

메모리를 누가 소유하고 언제 해제하는지, 각 오류가 무엇을 뜻하고 어떻게 복구하는지 표로 정리했습니다. 배경 설명은 [클라이언트 안내](client.ko.md)에 있습니다.

## 메모리

응답 하나는 여러 번의 할당으로 이루어지며, 응답 하나만 해제하는 함수는 없습니다. 요청이나 페이지마다 아레나를 전달하고, 계속 쓸 값은 복사한 다음 아레나를 초기화하거나 해제하세요. 실패한 호출도 아레나에 일부 데이터를 남길 수 있으므로 오류가 난 뒤에도 똑같이 하세요.

### 돌려받는 값

| 값 | 소유자 | 유효 기간 |
| --- | --- | --- |
| 서비스 함수, `client.json`, `client.request`, `aws.typed.call`의 결과 | 호출할 때 전달한 할당자 | 해제하거나 초기화할 때까지 |
| `client.last_aws_error`와 그 안의 문자열 | 클라이언트 | 그 클라이언트의 다음 요청이나 `deinit`까지. `client.share()`마다 따로 있습니다 |
| `aws.Pages`나 `…Pages` 함수의 페이지 | `next`에 전달한 할당자 | 해제하거나 초기화할 때까지. 다음 페이지를 받기 전에 해제해도 됩니다 |
| Bedrock 스트림의 `next`가 반환한 이벤트 | `next`에 전달한 할당자 | 해제하거나 초기화할 때까지 |
| 저수준 `Client.stream`의 이벤트 | 스트림 | 다음 `next`나 `deinit`까지 |
| `client.resolve`가 반환한 키 | 공급자. `client.credentials`를 설정했다면 설정한 쪽 | 그 클라이언트나 공유 클라이언트의 다음 요청이나 `resolve`, 또는 공급자의 `deinit`까지 |
| `client.resolveOwned`가 반환한 키 | 호출한 쪽 | 같은 할당자로 `release`를 호출할 때까지 |
| `aws.iam`과 버퍼를 받는 `aws.sigv4` 함수의 출력 | 전달한 버퍼 | 버퍼를 다시 쓸 때까지 |
| 실패한 `uploadFile`이 `leftover_upload_id`에 저장한 업로드 ID | `uploadFile`에 전달한 할당자 | 해제하거나 초기화할 때까지. 업로드를 중단할 때까지는 남겨 두세요 |

### 유지해야 하는 값

라이브러리는 다음 값을 복사하지 않고 참조만 합니다. 표에 적힌 시점까지 바꾸지 말고 유지하세요.

| 값 | 유지할 시점 |
| --- | --- |
| 클라이언트의 리전, 키, 환경 변수 맵, 공급자나 `CredentialChain` | 클라이언트의 `deinit`까지 |
| 첫 클라이언트와 그 메모리 주소 | 모든 공유 클라이언트를 해제할 때까지 |
| 열린 스트림이 있는 클라이언트나 공유 클라이언트와 그 메모리 주소 | 스트림을 해제할 때까지 |
| 클라이언트의 할당자와 `std.Io` | 클라이언트의 `deinit`까지 |
| 공급자의 환경 변수 맵과 옵션, `RoleProvider`의 클라이언트, `CredentialChain`의 목록 | 공급자나 체인을 더 쓰지 않을 때까지 |
| 공급자나 재시도 콜백의 컨텍스트 | 그것을 쓰는 마지막 클라이언트의 `deinit`까지 |
| 본문과 열린 파일을 포함한 요청의 입력 | 호출이 반환될 때까지 |
| `aws.Pages`의 인자 | 마지막 `next`까지 |
| `aws.s3.Bucket`을 만든 할당자와 클라이언트 | 버킷을 더 쓰지 않을 때까지 |
| `TypedTable`의 테이블 이름과 클라이언트 | 테이블을 더 쓰지 않을 때까지 |
| 클라이언트가 `config()`로 쓰는 `SharedProfile` | 클라이언트의 `deinit`까지 |

### 해제해야 하는 값

만든 순서의 반대로 해제하세요. `defer`를 쓰면 저절로 그렇게 됩니다.

| 값 | 해제 방법 | 먼저 할 일 |
| --- | --- | --- |
| `Client` | `deinit` | 요청을 끝내거나 취소하고, 공유 클라이언트와 스트림을 해제합니다 |
| `client.share()` | `deinit` | 요청을 끝내거나 취소하고, 스트림을 해제합니다 |
| Bedrock 스트림 | `deinit`, 언제든 가능 | 없습니다 |
| 페이지 반복자 | `deinit`, 언제든 가능 | 없습니다. 이미 받은 페이지는 계속 유효합니다 |
| `CredentialCache.Binding` | `deinit` | 이 값을 쓰는 클라이언트를 해제합니다 |
| `CredentialCache` | `deinit` | 바인딩을 해제합니다 |
| `RoleProvider`, `ContainerProvider`, `ImdsProvider`, `SsoProvider`, `SharedProfile` | `deinit` | 이 값을 쓰는 클라이언트와 캐시를 해제합니다 |

## 오류

오류가 나면 AWS가 작업을 이미 처리했을 가능성이 있는지부터 확인하세요. 연결 오류, 제한 시간 초과, 취소, 중간에 끊긴 응답, HTTP 5xx에서는 응답만 받지 못했을 수 있습니다. 읽기는 그대로 다시 보내면 됩니다. 쓰기였다면 상태를 먼저 읽거나, 다시 보내도 안전하도록 조건이나 토큰을 쓰세요.

"재시도"는 [다시 보내도 안전한 작업](client.ko.md#재시도)을 라이브러리가 이미 재시도했다는 뜻입니다. 이때 받는 오류는 마지막 시도의 오류입니다.

### AWS의 응답

| 오류 | 원인 | 재시도 | 대처 방법 |
| --- | --- | --- | --- |
| `error.Aws` | AWS가 요청을 거부했습니다. `client.last_aws_error`에 상태, 코드, 요청 ID가 있습니다. AWS가 자격 증명 공급자의 요청을 거부했다면 `null`입니다 | HTTP 429, 5xx, `ThrottlingException` | `code`에 따라 처리합니다. `retryable`이 true이면 더 기다렸다가 다시 시도합니다. 값이 `null`이면 `RoleProvider`에 전달한 클라이언트를 확인합니다 |
| `ExpiredToken`이나 `ExpiredTokenException` 코드의 `error.Aws` | 임시 키가 만료되었습니다 | 안 함. 공급자에 새 키를 받도록 알립니다 | 요청을 다시 보냅니다. `client.credentials`를 직접 설정했다면 새 키부터 설정합니다 |
| `error.ConditionFailed` | `TypedTable` 쓰기에서 항목이 예상과 달랐습니다 | 안 함 | 항목을 읽고 다시 판단합니다 |
| `error.WaitFailed`, `error.WaitTimeout` | [상태 대기](client.ko.md#상태-대기)가 원하는 상태에 이르지 못하고 끝났습니다 | 안 함 | 리소스를 확인합니다. 시간이 초과되었다면 다시 기다릴 수 있습니다 |
| `error.InvalidResponse`, `error.MissingField`, `error.UnexpectedToken` 같은 JSON 오류 | 응답의 형식이 예상과 달랐습니다 | 안 함 | 요청은 대부분 성공했으므로 쓰기를 반복하기 전에 결과를 확인합니다. 자격 증명 공급자도 요청을 보내기 전에 같은 오류를 반환할 수 있습니다. 결과 타입을 직접 지정했다면 타입을 고치고, 아니라면 이슈로 알려 주세요 |
| `error.StreamTooLong` | 본문이 크기 제한보다 큽니다. 기본값은 8 MiB입니다 | 안 함 | 요청 자체는 성공했습니다. 페이지 크기를 줄이거나, S3 객체라면 [스트리밍](s3.ko.md#스트리밍)을 씁니다. `client.request`에서는 제한을 늘릴 수 있습니다 |

### 연결과 제한 시간

| 오류 | 원인 | 재시도 | 대처 방법 |
| --- | --- | --- | --- |
| `error.ConnectionRefused`, `error.ConnectionResetByPeer`, `error.ConnectionTimedOut`, `error.BrokenPipe`, `error.EndOfStream`, `error.HttpConnectionClosing`, `error.ReadFailed`, `error.WriteFailed` | 연결에 실패했거나 연결이 끊겼습니다 | 함 | 모두 같게 처리합니다. 네트워크를 확인하고, 읽기는 다시 보내고 쓰기는 결과를 확인합니다 |
| `error.UnexpectedEndOfStream` | 응답이 끝나기 전에 끊겼습니다 | 안 함 | 위와 같습니다. 다운로드나 Bedrock 스트림이라면 [아래](#다운로드-스트림-페이지)를 참고합니다 |
| `error.AwsTimeout` | 한 번의 시도가 `attempt_ms`를 넘었습니다 | 함 | 위와 같습니다. 오래 걸리는 작업이라면 `attempt_ms`를 늘립니다 |
| `error.AwsDeadlineExceeded` | 전체 요청이 `total_ms`를 넘었습니다 | 안 함 | 위와 같습니다. `total_ms`를 늘리거나 시도 횟수를 줄입니다 |
| `error.Canceled` | 코드에서 작업을 취소했습니다 | 안 함 | 그대로 반환합니다. 클라이언트는 다시 쓸 수 있습니다 |
| `error.ConcurrencyUnavailable` | `std.Io`가 두 번째 작업을 실행하지 못합니다 | 안 함 | 동시성을 지원하는 `std.Io`를 쓰고 `-fsingle-threaded`로 빌드하지 않습니다 |

이름을 찾지 못하거나 인증서를 신뢰할 수 없는 경우처럼 그 밖의 연결 오류는 표준 라이브러리에서 나오며 재시도하지 않습니다.

### 자격 증명과 설정

모두 재시도하지 않으며, AWS는 아직 요청을 받지 않은 상태입니다.

| 오류 | 원인 | 대처 방법 |
| --- | --- | --- |
| `error.MissingRegion` | 리전이 없습니다 | `AWS_REGION`을 설정하거나 리전을 전달합니다 |
| `error.MissingCredentials` | 어느 출처에도 키가 없거나, 환경 변수에 둘 중 하나만 있습니다 | 키 ID와 비밀 키를 모두 설정하거나 [공급자](credentials.ko.md)를 추가합니다 |
| `error.InvalidCredentials` | 키가 일부만 있거나 형식이 잘못되었습니다 | 키 ID와 비밀 키를 공백이나 줄바꿈 없이 모두 설정합니다 |
| `error.ExpiredCredentials` | 출처가 이미 만료된 키를 반환했습니다 | 새 키를 받습니다. 컴퓨터의 시계도 확인합니다 |
| `error.ProfileNotFound`, `error.InvalidProfile`, `error.UnsupportedProfile` | [공유 프로필](credentials.ko.md#공유-프로필)이 없거나, 잘못되었거나, 지원하지 않는 종류입니다 | `AWS_PROFILE`이나 파일을 고칩니다 |
| `error.SsoLoginRequired` | Identity Center 로그인이 만료되었습니다 | `aws sso login`을 실행합니다 |
| `error.SsoRefreshFailed`, `error.MetadataTimeout` | 키를 제공하는 곳이 제때 응답하지 않았거나 키를 갱신하지 못했습니다 | 나중에 다시 시도합니다 |
| `error.MetadataUnavailable`, `error.MetadataUnauthorized` | 인스턴스에 역할이 없는 경우처럼, 키를 제공하는 곳이 거부했습니다 | 인스턴스나 컨테이너의 역할, 또는 SSO 프로필의 계정과 역할을 확인합니다 |

`error.InvalidPartSize`처럼 `Invalid`로 시작하는 오류는 대부분 인자가 잘못되었다는 뜻입니다. 요청은 보내지 않았으므로 인자를 고치세요. 다만 `Response`나 `Results`로 끝나는 이름과 `error.InvalidList`는 응답이 예상과 달랐다는 뜻이므로 위의 `error.InvalidResponse`처럼 처리하세요. `kinesis.putRecords` 같은 일괄 쓰기에서는 AWS가 이미 레코드를 저장했을 수 있습니다.

### 다운로드, 스트림, 페이지

| 오류 | 원인 | 대처 방법 |
| --- | --- | --- |
| `error.ChecksumMismatch` | 데이터가 SHA-256과 맞지 않습니다 | 데이터를 버립니다. 대상 파일은 바뀌지 않았습니다. 다시 내려받습니다 |
| `error.ObjectChanged` | 병렬 다운로드 중에 객체가 바뀌었습니다 | 다운로드를 처음부터 다시 시작합니다 |
| `error.RangeNotHonored`, `error.InvalidContentRange` | 서버가 요청한 범위를 보내지 않았습니다 | 데이터를 버립니다 |
| `error.UnexpectedEndOfStream` | 다운로드나 Bedrock 응답이 중간에 끊겼습니다 | 다운로드가 쓴 데이터는 버립니다. 이미 받은 이벤트는 유효합니다. Bedrock에 다시 요청하면 요금이 다시 청구됩니다 |
| `error.EventChecksumMismatch`, `error.InvalidEventStream` | Bedrock 데이터가 손상되었습니다 | 위와 같습니다 |
| `error.InvalidNextToken` | 서비스가 페이지 토큰을 반복해서 보냈습니다 | 중단합니다. 반복자는 그 토큰이 있는 페이지를 이미 반환했습니다. 목록 함수를 직접 호출하면 토큰이 반복된 페이지를 받지 못할 수 있습니다 |

페이지 반복자에서 다른 오류가 나면 `next`를 다시 호출해 같은 페이지를 요청하세요.
