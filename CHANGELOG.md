# Changes / 변경 이력

## 0.4.4-dev (unreleased / 미출시)

- `aws.SharedProfile` now reads `endpoint_url` from the AWS config file, for all services or for [single services](docs/credentials.md#endpoints-in-the-config-file), and follows the endpoint variables. See [upgrading](docs/upgrading.md#044).
- Fixed settings indented under another one in a profile, such as those under `s3 =`, being read as settings of the profile itself.
- Added [Python (boto3)](docs/sdk-comparison.md#python) to the SDK comparison.
- Added [`sqs.listQueuesPages`](example/sqs/list_queues_pages.zig) to iterate over queue URLs without passing `NextToken` by hand.

- `aws.SharedProfile`이 AWS config 파일의 `endpoint_url`을 읽습니다. 모든 서비스나 [서비스 하나](docs/credentials.ko.md#config-파일로-주소-바꾸기)의 주소를 정할 수 있고, 주소 변수도 따릅니다. [업그레이드 안내](docs/upgrading.ko.md#044)를 확인하세요.
- 프로필에서 `s3 =`처럼 다른 설정 아래에 들여쓴 설정을 프로필의 설정으로 읽던 문제를 고쳤습니다.
- SDK 비교에 [Python(boto3)](docs/sdk-comparison.ko.md#python)을 추가했습니다.

## 0.4.3

Sends requests for a single service, such as S3, to another address while the rest go to AWS. Most code that uses 0.4.2 needs no change, but see [what changed in `client.endpoint`](docs/upgrading.md#043).

S3처럼 서비스 하나의 요청만 다른 주소로 보내고 나머지는 AWS로 보낼 수 있습니다. 0.4.2를 쓰는 코드는 대부분 고치지 않아도 되지만 [`client.endpoint`에서 달라진 점](docs/upgrading.ko.md#043)을 확인하세요.

- Added support for `AWS_ENDPOINT_URL_<SERVICE>` variables, such as `AWS_ENDPOINT_URL_S3`, which set a [custom endpoint](docs/client.md#custom-endpoints) for one service.
- `Client.endpoint` no longer contains an address from the environment. Such an address is looked up in the environment in `Client.endpoint_env`.

- `AWS_ENDPOINT_URL_S3`처럼 서비스 하나의 [요청 주소](docs/client.ko.md#요청-주소-바꾸기)를 정하는 `AWS_ENDPOINT_URL_<서비스>` 변수를 지원합니다.
- 환경에서 읽은 주소는 이제 `Client.endpoint`에 들어가지 않습니다. 이런 주소는 `Client.endpoint_env`의 환경에서 찾습니다.

## 0.4.2

Sends requests to LocalStack, AWS Emulator, a VPC endpoint or another address of your choice. Code that uses 0.4.1 needs no change, but see [`AWS_ENDPOINT_URL`](docs/upgrading.md#042).

LocalStack, AWS Emulator, VPC 엔드포인트 등 원하는 주소로 요청을 보낼 수 있습니다. 0.4.1을 쓰는 코드는 고치지 않아도 되지만 [`AWS_ENDPOINT_URL`](docs/upgrading.ko.md#042) 설명을 확인하세요.

- Added `Client.endpoint` and support for `AWS_ENDPOINT_URL`, which send requests to LocalStack, AWS Emulator, a VPC endpoint or another [custom endpoint](docs/client.md#custom-endpoints).
- Added results for [Linux and TLS](docs/benchmarks.md#linux-and-tls) to the benchmarks and the comparison with Go. For arm64 Linux builds from another system, they show why to set `-mcpu`.

- LocalStack, AWS Emulator, VPC 엔드포인트 등 [다른 주소](docs/client.ko.md#요청-주소-바꾸기)로 요청을 보내는 `Client.endpoint`와 `AWS_ENDPOINT_URL` 지원을 추가했습니다.
- 벤치마크와 Go 비교에 [Linux와 TLS](docs/benchmarks.ko.md#linux와-tls) 결과를 추가했습니다. 다른 시스템에서 arm64용 Linux로 빌드할 때 `-mcpu`를 지정해야 하는 이유도 보여 줍니다.

## 0.4.1

Removes a pause from TLS requests on Linux and lets profile, role, SSO and container credentials compile for Windows. Code that uses 0.4.0 needs no change.

리눅스에서 TLS 요청이 멈추던 시간을 없애고, 프로필, 역할, SSO, 컨테이너 자격 증명을 Windows용으로 컴파일할 수 있게 했습니다. 0.4.0을 쓰는 코드는 고치지 않아도 됩니다.

- Fixed a pause of about 40 ms on Linux in the first request of a TLS connection and in larger uploads. Connections now set TCP_NODELAY, including those that fetch credentials. Windows keeps its default.
- Fixed shared profiles, roles, SSO and container credentials, which did not compile for Windows. The unit tests and offline examples now run on Windows for every change.
- Added an [installing and upgrading guide](docs/upgrading.md) and [tables of memory ownership and error recovery](docs/memory-and-errors.md). The site's API reference now includes the client, credentials, pagination, waiting, typed requests and signing.
- Every change is now checked against the public API of the last release. A change that can break code has to be explained in the upgrade guide, and only a new minor version can contain one.
- Every change is now packaged like a release and installed over the last one in a clean app. The check then goes back to the last release, and confirms that Zig rejects a changed package.

- 리눅스에서 TLS 연결의 첫 요청과 큰 업로드가 약 40ms씩 멈추던 문제를 고쳤습니다. 자격 증명을 가져오는 연결을 포함해 모든 연결에 TCP_NODELAY를 설정합니다. Windows는 기본값을 유지합니다.
- 공유 프로필, 역할, SSO, 컨테이너 자격 증명이 Windows용으로 컴파일되지 않던 문제를 고쳤습니다. 이제 변경마다 Windows에서 단위 테스트와 오프라인 예제를 실행합니다.
- [설치와 업그레이드 안내](docs/upgrading.ko.md)와 [메모리 소유권과 오류 복구 표](docs/memory-and-errors.ko.md)를 추가했습니다. 사이트의 API 목록에 클라이언트, 자격 증명, 페이지 처리, 상태 대기, 타입 지정 요청, 서명도 나옵니다.
- 모든 변경을 마지막 릴리스의 공개 API와 비교합니다. 기존 코드를 깨뜨릴 수 있는 변경은 업그레이드 안내에서 설명해야 하고, 새 마이너 버전에만 넣을 수 있습니다.
- 변경마다 릴리스와 같은 방식으로 패키징해, 빈 앱에 설치된 마지막 릴리스를 새 패키지로 올려 봅니다. 이어서 마지막 릴리스로 되돌리고, 내용이 바뀐 패키지를 Zig가 거부하는지도 확인합니다.

### Known limitations / 알려진 제한

- On Windows only the unit tests and offline examples run. Sending requests from there is untested.
- The other [known limitations](#known-limitations) of 0.3.0 still apply, except that the library now compiles for Windows.

- Windows에서는 단위 테스트와 오프라인 예제만 실행합니다. 실제로 요청을 보내는 동작은 확인하지 않았습니다.
- 이제 Windows용으로 컴파일된다는 점을 빼면 0.3.0의 [알려진 제한](#known-limitations)은 그대로입니다.

## 0.4.0

Adds waiting for AWS resources and typed DynamoDB tables, and makes small requests faster.

AWS 리소스의 상태를 기다리는 기능과 타입 기반 DynamoDB 테이블을 추가하고, 작은 요청을 더 빠르게 처리합니다.

- Added dynamodb.waitForTable, ec2.waitForInstances and aws.wait.until for other states. Waits use growing random delays, limit the whole wait including a request in progress, and send nothing after cancellation.
- Added dynamodb.TypedTable, which creates, reads, updates and deletes items as Zig structs. Key fields are checked at compile time, and a failed condition returns ConditionFailed.
- Extended aws.typed.call to the main S3, STS and Lambda operations. They send the same requests as the service modules. The docs now list every call that takes untyped input.
- Added a benchmark with a first baseline for S3, SQS and DynamoDB requests against a local server. zig build benchmark runs it.
- Added a comparison with the AWS SDKs for Go v2 and Java 2.x. Their code and pinned versions stay in the benchmark folder.
- Made requests cheaper. A request with a body is sent in one write instead of two, and time limits no longer start and cancel a timer for every attempt. Small requests with many parallel tasks gain the most. Time limits and cancellation work as before.

- dynamodb.waitForTable과 ec2.waitForInstances, 다른 상태를 기다리는 aws.wait.until을 추가했습니다. 간격을 늘려 가며 무작위로 조회하고, 진행 중인 요청까지 포함해 전체 시간을 제한하며, 취소한 뒤에는 요청을 보내지 않습니다.
- 항목을 Zig 구조체로 생성, 조회, 수정, 삭제하는 dynamodb.TypedTable을 추가했습니다. 키 필드는 컴파일할 때 검증하고, 조건이 맞지 않으면 ConditionFailed를 반환합니다.
- aws.typed.call에서 S3, STS, Lambda의 주요 작업을 사용할 수 있습니다. 서비스 모듈과 같은 요청을 보냅니다. 타입이 고정되지 않은 호출의 전체 목록도 문서에 추가했습니다.
- 로컬 서버에서 S3, SQS, DynamoDB 요청을 재는 벤치마크와 첫 기준선을 추가했습니다. zig build benchmark로 실행합니다.
- AWS SDK for Go v2, AWS SDK for Java 2.x와 비교한 결과를 추가했습니다. 관련 코드와 고정한 버전은 벤치마크 폴더에만 있습니다.
- 요청 비용을 줄였습니다. 본문이 있는 요청을 두 번이 아니라 한 번에 보내고, 제한 시간을 위해 시도마다 타이머를 시작하고 취소하지 않습니다. 작은 요청을 여러 작업에서 동시에 보낼 때 가장 크게 빨라집니다. 제한 시간과 취소는 전과 같이 동작합니다.

### Upgrading from 0.3.0 / 0.3.0에서 올리기

- No function was removed or renamed. The examples of 0.3.0 build without changes.
- aws.typed.Operation has new values. A switch over it needs an else branch or the new cases.
- A request that fails on a connection the server has already closed can return a different error name, such as HttpConnectionClosing instead of WriteFailed. It is retried as before.
- The [known limitations](#known-limitations) of 0.3.0 still apply.

- 제거하거나 이름을 바꾼 함수는 없습니다. 0.3.0의 예제를 고치지 않고 빌드할 수 있습니다.
- aws.typed.Operation에 값이 추가되었습니다. 이 값을 switch로 나누는 코드에는 else나 새 항목이 필요합니다.
- 서버가 이미 끊은 연결에서 요청이 실패하면 WriteFailed 대신 HttpConnectionClosing처럼 다른 이름의 오류가 나올 수 있습니다. 재시도는 전과 같습니다.
- 0.3.0의 [알려진 제한](#known-limitations)은 그대로입니다.

## 0.3.0

The first tagged release. The [service list](docs/services.md) shows every supported call.

첫 번째 릴리스입니다. 지원하는 호출은 [서비스 목록](docs/services.ko.md)에 있습니다.

- Client.initFromEnv reads credentials and region from the environment. Client.init remains available.
- The S3 file CLI compares downloaded bytes, the SQS worker acknowledges successful jobs, and the DynamoDB CLI uses conditional writes.
- Added local fault injection and an isolated archive installation check.
- Fixed retries after a connection reset. Retryable operations now recover instead of returning ReadFailed or WriteFailed.
- Added page iterators for DynamoDB Query and Scan, KMS ListKeys, SNS ListTopics and SSM DescribeParameters, and aws.Pages for other list functions. Each page can be freed before the next one, and repeated tokens return InvalidNextToken.
- Added lambda.invoke for synchronous, asynchronous and dry-run calls. FunctionError reports a failure inside the function, and the request is never retried.
- Added S3 multipart uploads. Bucket.uploadFile sends a file in parallel parts, 4 at a time by default, retries failed parts and aborts the upload on failure. Set parallel to 1 to send one part at a time. The create, upload part, complete and abort calls are also available.
- Added Bucket.downloadFile, which saves an S3 object to a file in parallel ranges, 4 at a time by default. It retries only the failed range, returns ObjectChanged if the object is replaced during the download, and can check a SHA-256 you supply.
- Added Client.share for parallel requests. Shares use one connection pool, credential provider and request limit, 32 by default, and keep separate error details.
- Added bedrock.converseStream and bedrock.invokeModelWithResponseStream, which return events as they arrive. Errors inside the stream and streams that are cut off are reported as errors, and nothing is retried.
- Fixed a hang after a request was canceled or timed out while sending its body. The next request could reuse the unfinished connection.

- Client.initFromEnv에서 환경 변수의 인증 정보와 리전을 읽습니다. 기존 Client.init도 유지합니다.
- S3 파일 앱은 다운로드 바이트를 비교하고 SQS 워커는 처리에 성공한 메시지만 삭제합니다. DynamoDB 앱은 조건부 쓰기를 사용합니다.
- 로컬 장애 주입 검사와 외부 프로젝트 설치 검증을 추가했습니다.
- 연결이 재설정된 뒤 재시도하지 않던 문제를 고쳤습니다. 재시도할 수 있는 작업은 ReadFailed나 WriteFailed를 반환하지 않고 복구합니다.
- DynamoDB Query와 Scan, KMS ListKeys, SNS ListTopics, SSM DescribeParameters에 페이지 반복자를 추가했습니다. 다른 목록 함수에는 aws.Pages를 사용합니다. 다음 페이지를 받기 전에 이전 페이지를 해제할 수 있고, 토큰이 반복되면 InvalidNextToken을 반환합니다.
- 함수를 동기, 비동기, 시험 실행으로 호출하는 lambda.invoke를 추가했습니다. 함수 내부의 실패는 FunctionError로 알리며 요청은 재시도하지 않습니다.
- S3 멀티파트 업로드를 추가했습니다. Bucket.uploadFile은 파일을 파트로 나눠 기본 4개씩 동시에 보내고, 실패한 파트를 재시도하며, 업로드가 실패하면 중단합니다. 하나씩 보내려면 parallel을 1로 설정합니다. 생성, 파트 전송, 완료, 중단 호출도 따로 쓸 수 있습니다.
- S3 객체를 여러 범위로 나눠 기본 4개씩 동시에 받아 파일로 저장하는 Bucket.downloadFile을 추가했습니다. 실패한 범위만 다시 요청하고, 받는 중에 객체가 바뀌면 ObjectChanged를 반환합니다. 직접 지정한 SHA-256으로 검증할 수도 있습니다.
- 병렬 요청을 위한 Client.share를 추가했습니다. 연결 풀, 자격 증명 공급자, 요청 제한(기본 32개)을 함께 쓰고 오류 정보는 따로 보관합니다.
- 이벤트를 도착하는 대로 돌려주는 bedrock.converseStream과 bedrock.invokeModelWithResponseStream을 추가했습니다. 스트림 안의 오류와 중간에 끊긴 스트림은 오류로 알리며, 재시도하지 않습니다.
- 본문을 보내는 중에 요청이 취소되거나 제한 시간을 넘기면 다음 요청이 멈출 수 있던 문제를 고쳤습니다. 끝나지 않은 연결을 다시 사용하지 않습니다.

<a id="known-limitations"></a>

### Known limitations / 알려진 제한

- The library does not compile for Windows.
- Nothing was tested against live AWS accounts. Tests use local HTTP servers and AWS Emulator.
- In Debug builds, canceling a request while it connects can panic in Zig 0.17.1's standard library. See [Parallel requests](docs/client.md#parallel-requests).

- Windows용으로 컴파일되지 않습니다.
- 실제 AWS 계정으로는 테스트하지 않았습니다. 로컬 HTTP 서버와 AWS Emulator를 사용합니다.
- Debug 빌드에서 연결 중인 요청을 취소하면 Zig 0.17.1 표준 라이브러리에서 패닉이 날 수 있습니다. [병렬 요청](docs/client.ko.md#병렬-요청)을 참고하세요.

## Compatibility / 호환성

| Package | Minimum Zig | Tested Zig | Status |
|---|---|---|---|
| 0.4.4-dev | 0.17.1 | 0.17.1 | In development / 개발 중 |
| 0.4.3 | 0.17.1 | 0.17.1 | Current release / 현재 릴리스 |
| 0.4.2 | 0.17.1 | 0.17.1 | Earlier release / 이전 릴리스 |
| 0.4.1 | 0.17.1 | 0.17.1 | Earlier release / 이전 릴리스 |
| 0.4.0 | 0.17.1 | 0.17.1 | Earlier release / 이전 릴리스 |
| 0.3.0 | 0.17.1 | 0.17.1 | First release / 첫 릴리스 |

No other compiler versions are verified. During 0.x, breaking API changes or a new minimum Zig version require a minor bump and migration notes. Patch versions contain compatible fixes and additions. From 1.0, use SemVer major for breaking changes, minor for compatible features and patch for compatible fixes. Commits between releases may share a version, so pin a release tag or a full commit. Zig records the package hash.

다른 컴파일러 버전은 검증하지 않았습니다. 0.x에서는 호환성이 깨지거나 최소 Zig 버전이 바뀌면 마이너 버전을 올리고 이전 절차를 기록합니다. 패치에는 호환되는 수정과 추가만 포함합니다. 1.0부터는 SemVer에 따라 호환성 변경은 메이저, 호환 기능 추가는 마이너, 호환 수정은 패치 버전을 올립니다. 릴리스 사이의 커밋끼리는 버전이 같을 수 있으므로 릴리스 태그나 전체 커밋을 고정하세요. 패키지 해시는 Zig가 기록합니다.
