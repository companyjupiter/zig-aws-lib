# 자격 증명

[English](credentials.md) · 한국어

라이브러리는 자격 증명을 스스로 찾지 않습니다. 어디서 가져올지는 호출자가 정하며, 자격 증명 없이 요청하면 네트워크에 접근하기 전에 `error.MissingCredentials`로 실패합니다.

| 출처 | 사용할 API |
| --- | --- |
| [환경 변수](#환경-변수) | `aws.Client.initFromEnv` |
| [정적 키가 있는 공유 프로필](#공유-프로필) | `aws.SharedProfile` |
| [IAM 역할 또는 웹 자격 증명](#iam-역할) | `aws.RoleProvider` |
| [ECS와 EKS 컨테이너](#컨테이너) | `aws.ContainerProvider` |
| [EC2 인스턴스 역할](#ec2-인스턴스) | `aws.ImdsProvider` |
| [IAM Identity Center(SSO)](#iam-identity-center) | `aws.SsoProvider` |

`client.credentials`에 직접 값을 넣거나, 직접 만든 `aws.Provider`를 `client.provider`에 연결할 수도 있습니다. 둘 다 있으면 직접 넣은 값을 사용합니다.

## 환경 변수

```zig
var client = try aws.Client.initFromEnv(init);
defer client.deinit();
```

| 변수 | |
| --- | --- |
| `AWS_REGION` | 없으면 `AWS_DEFAULT_REGION`을 사용합니다. 둘 다 없으면 `error.MissingRegion`을 반환합니다 |
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` | 필수입니다. 하나라도 없으면 `error.MissingCredentials`를 반환합니다 |
| `AWS_SESSION_TOKEN` | 임시 자격 증명을 쓸 때 필요합니다 |
| `AWS_ENDPOINT_URL`, `AWS_ENDPOINT_URL_<서비스>` | 선택 사항입니다. 요청을 [다른 주소](client.ko.md#요청-주소-바꾸기)로 보냅니다 |

클라이언트가 이 값을 참조하므로 `deinit`까지 환경을 변경하지 마세요. 이 초기화 함수는 프로필을 읽거나 자격 증명을 갱신하지 않습니다.

## 여러 출처 조합하기

`Client.initConfigured`는 직접 지정한 자격 증명, 전달한 환경, 공급자 체인 순으로 확인합니다.

```zig
var client = try aws.Client.initConfigured(gpa, io, .{
    .env = init.environ_map,
    .chain = &chain,
});
defer client.deinit();
```

`error.MissingCredentials`일 때만 다음 출처로 넘어갑니다. 다른 오류는 그대로 반환하며, 키가 한쪽만 있으면 요청을 보내기 전에 거부합니다. 입력은 모두 `deinit`까지 유지하고 클라이언트마다 별도의 체인을 사용하세요. `client.share()`로 만든 [공유 클라이언트](client.ko.md#병렬-요청)는 원래 클라이언트와 같은 체인을 씁니다.

실행해 보기: `zig build example-credentials-provider`

## 캐시

AWS를 호출하는 공급자는 `aws.CredentialCache`로 감싸세요. 만료 60초 전부터 자격 증명을 갱신합니다. 다음은 SSO 로그인을 사용하는 클라이언트입니다.

```zig
var source = aws.SsoProvider.init(gpa, .{ .env = init.environ_map });
defer source.deinit();
var cache = aws.CredentialCache{ .io = io, .allocator = gpa, .source = source.provider() };
defer cache.deinit();
var binding = aws.CredentialCache.Binding{ .cache = &cache };
defer binding.deinit();
var chain = aws.CredentialChain{ .providers = &.{binding.provider()} };

var client = try aws.Client.initConfigured(gpa, io, .{ .region = "us-east-1", .chain = &chain });
defer client.deinit();
```

할당자가 스레드 안전하면 캐시 하나를 여러 클라이언트가 함께 쓸 수 있습니다. 클라이언트마다 `Binding`을 따로 두고(공유 클라이언트도 이를 함께 씁니다), 클라이언트와 바인딩을 캐시보다 먼저 해제하세요. 갱신에 실패하면 만료된 키를 쓰지 않고 오류를 반환합니다.

실행해 보기: `zig build example-credentials-cache`

## 공유 프로필

`aws.SharedProfile.load`는 AWS config와 credentials 파일에서 정적 키를 읽습니다.

```zig
var profile = try aws.SharedProfile.load(gpa, io, .{ .env = init.environ_map });
defer profile.deinit();
var client = try aws.Client.initConfigured(gpa, io, profile.config());
defer client.deinit();
```

- `AWS_PROFILE`로 프로필을 선택합니다. 기본값은 `default`입니다.
- 파일 위치는 직접 지정한 경로, `AWS_CONFIG_FILE`과 `AWS_SHARED_CREDENTIALS_FILE`, `~/.aws` 순으로 정합니다. 파일은 각각 1 MiB 미만이어야 합니다.
- 리전은 직접 지정한 값, `AWS_REGION`, `AWS_DEFAULT_REGION`, 파일 순으로 정합니다.
- 키는 config 파일보다 credentials 파일을 우선합니다.
- 역할, SSO, 외부 프로세스를 쓰는 프로필은 거부합니다. 역할과 SSO에는 아래 공급자를 사용하세요.

실행해 보기: `zig build example-credentials-shared-profile`

### config 파일로 주소 바꾸기

`profile.config()`를 쓰는 클라이언트는 프로필의 `endpoint_url`도 따라 [다른 주소](client.ko.md#요청-주소-바꾸기)로 요청을 보냅니다. 서비스 하나의 주소는 `services` 섹션에서 정합니다. 아래 설정은 S3 요청을 MinIO로, 나머지는 LocalStack으로 보냅니다.

```ini
[profile local]
region = us-east-1
endpoint_url = http://localhost:4566
services = local-services

[services local-services]
s3 =
  endpoint_url = http://localhost:9000
```

- 서비스별 주소가 프로필 전체 주소보다 우선합니다. `AWS_ENDPOINT_URL_<서비스>`와 `AWS_ENDPOINT_URL` 변수는 이 둘보다 우선합니다.
- 서비스 이름은 변수에 쓰는 이름을 소문자로 바꾼 것입니다. 예를 들면 `secrets_manager`입니다.
- 프로필에 `ignore_configured_endpoint_urls = true`가 있으면 파일과 환경의 주소를 모두 무시합니다. `AWS_IGNORE_CONFIGURED_ENDPOINT_URLS`가 설정되어 있으면 그 값을 따릅니다.
- `services`에 적은 섹션이 없으면 `load`가 `error.InvalidProfile`을 반환합니다.
- 주소는 config 파일에서만 읽고 credentials 파일에서는 읽지 않습니다. `initFromEnv`, 역할, SSO처럼 다른 방법으로 키를 얻는 클라이언트는 파일의 주소를 읽지 않습니다.

## IAM 역할

`aws.RoleProvider`는 해당 리전의 별도 STS 클라이언트로 역할을 위임받습니다. 다음 구성을 지원합니다.

- `AWS_ROLE_ARN`과 `AWS_WEB_IDENTITY_TOKEN_FILE`
- `role_arn`과 함께 `source_profile` 또는 `web_identity_token_file`을 지정한 config 프로필

토큰 파일은 갱신할 때마다 다시 읽습니다. 이 공급자는 `CredentialCache`로 감싸세요.

직접 만든 역할로 확인하려면 앱을 생성하고 `AWS_REGION`과 함께 `AWS_PROFILE` 또는 웹 자격 증명 변수를 설정하세요. `--live`를 붙이면 STS를 호출하고 계정 ID만 출력합니다.

```sh
python3 example/new_app.py credentials/role ../role-demo
cd ../role-demo
zig build run
```

## 컨테이너

`aws.ContainerProvider.init(gpa, env)`는 ECS 상대 경로와 EKS Pod Identity 전체 URI를 지원합니다.

- HTTP 주소는 `169.254.170.2`, `169.254.170.23`, `[fd00:ec2::23]`만 허용하고 리디렉션은 따르지 않습니다.
- 요청 제한 시간은 2초, 응답 크기 제한은 64 KiB입니다.
- 토큰 파일은 16 KiB까지 지원하며 갱신할 때마다 다시 읽습니다.

실행해 보기: `zig build example-credentials-container`

## EC2 인스턴스

`aws.ImdsProvider.init(gpa, env)`는 IMDSv2만 사용합니다. 요청 제한 시간은 2초이고, 401 응답을 받으면 새 토큰으로 한 번 더 시도합니다. 사용하지 않으려면 `AWS_EC2_METADATA_DISABLED=true`를 설정하세요.

실행해 보기: `zig build example-credentials-imds`

## IAM Identity Center

`aws.SsoProvider.init(gpa, .{ .env = env })`는 `AWS_PROFILE`과 `aws sso login`이 만든 로그인 캐시를 사용합니다.

- 이름 있는 세션은 메모리에서만 갱신하고 캐시 파일은 수정하지 않습니다.
- `error.SsoLoginRequired`가 발생하거나 기존 방식의 로그인이 만료되면 AWS CLI로 다시 로그인하세요.
- `error.SsoRefreshFailed`는 나중에 다시 시도할 수 있습니다.

실행해 보기: `zig build example-credentials-sso`

## 공급자의 수명

클라이언트가 사용하는 동안 환경 맵과 공급자를 유지하세요. 컨테이너, EC2, SSO 공급자가 반환한 키는 다음 갱신이나 `deinit` 전까지만 유효합니다. `CredentialCache`를 사용하면 이 수명을 대신 관리합니다.
