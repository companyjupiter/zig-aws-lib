# 요청 서명

[English](signing.md) · 한국어

기존 HTTP 클라이언트를 쓰는 경우처럼 `aws.Client` 없이 서명 코드만 사용할 수 있습니다.

## SigV4

| 함수 | 사용할 때 |
| --- | --- |
| `aws.sigv4.authorization` | 서명 전에 헤더와 자격 증명을 검사합니다. 보통은 이 함수를 쓰세요 |
| `aws.sigv4.signPrepared` | 전송 계층이 요청을 이미 검사하고 정규화한 경우에 씁니다 |

`signPrepared`에는 메서드, 인코딩한 경로와 쿼리, 소문자 이름으로 정렬한 헤더, 세션 토큰 헤더(있는 경우), 날짜, 서비스를 전달합니다. 헤더 값의 양끝 공백은 제거합니다.

할당 없이 서명하려면 `credentialScope`, `stringToSign`, `deriveSigningKey`, `signWithKey`, `authorizationHeader`를 순서대로 호출하고 버퍼를 직접 제공하세요. 버퍼가 작으면 `error.NoSpaceLeft`를 반환합니다. 파생 키는 사용한 뒤 지우세요.

구현은 [AWS 서명 예제](https://docs.aws.amazon.com/AmazonS3/latest/developerguide/sigv4-query-string-auth.html)와 대조해 검증합니다. 소스: [src/core/sigv4.zig](../src/core/sigv4.zig)

## IAM 데이터베이스 토큰

`aws.iam`은 RDS와 ElastiCache에 접속할 15분짜리 로그인 토큰을 호출자의 버퍼에 만듭니다. RDS에는 `rds`, 복제 그룹에는 `elastiCache`, 서버리스 캐시에는 캐시 이름과 함께 `elastiCacheServerless`를 사용하세요.

소스: [src/services/iam/root.zig](../src/services/iam/root.zig)

## 서명 코드만 복사하기

전체 패키지가 필요 없다면 `src/core/sigv4.zig`와 `src/core/credentials.zig`를 복사하세요. IAM 토큰을 쓰려면 `src/services/iam/root.zig`도 필요합니다. 모두 같은 커밋에서 가져와 상대 경로를 유지하고 [LICENSE](../LICENSE)를 함께 두세요.
