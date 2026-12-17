# AWS 호출 예제

저장소 루트에서 `zig build examples`를 실행하거나, 이 디렉터리에서 `zig build run`을 실행하세요. Zig 0.17.1을 사용합니다.

[main.zig](main.zig)는 자격 증명을 설정하지 않은 클라이언트로 각 요청을 만들고 `MissingCredentials`가 반환되는지 확인합니다. 로컬에서 서명할 때만 예제용 키를 사용합니다. 실제 AWS 응답과 권한은 확인하지 않습니다.

| 파일 | 사용 예시 |
| --- | --- |
| [credentials.zig](credentials.zig) | 직접 인증, 공급자 연결, S3 다운로드·업로드 URL과 KMS 암호화 |
| [s3.zig](s3.zig) | 바이트·파일 업로드, 다운로드, 체크섬, 목록, 삭제. 파일 예제는 현재 디렉터리의 build.zig를 읽습니다. |
| [dynamodb.zig](dynamodb.zig) | 문자열 파티션 키 pk로 읽기·쓰기·수정·삭제, Query, Scan, 테이블 목록과 다음 페이지 |
| [sts.zig](sts.zig) | 호출자 계정 확인, 역할 전환 |
| [ec2.zig](ec2.zig) | 인스턴스 ID와 상태 조회 |
| [ssm.zig](ssm.zig) | 단일 파라미터와 하위 경로 복호화 조회 |
| [secretsmanager.zig](secretsmanager.zig) | 현재 비밀값 조회 |
| [kms.zig](kms.zig) | 신뢰하는 키 ARN과 암호화 문맥을 사용한 복호화, 평문 지우기 |
| [iam.zig](iam.zig) | RDS, ElastiCache 복제 그룹과 서버리스 토큰 |
| [bedrock.zig](bedrock.zig) | Converse와 InvokeModel |
| [costexplorer.zig](costexplorer.zig) | 서비스별 비용 조회 |
| [client.zig](client.zig) | 저수준 request, json, jsonAt |
| [sigv4.zig](sigv4.zig) | URI 인코딩, 정렬된 헤더, 고정 버퍼로 서명 재현 |

## 실제 프로젝트에서 사용하기

[빌드 설정](build.zig)과 [의존성](build.zig.zon)을 참고해 aws 모듈을 연결한 뒤 필요한 함수만 복사하세요. 전체 예제 실행기에 실제 키를 넣지 마세요. 쓰기와 삭제는 리소스를 변경하고 모델 호출과 비용 조회에는 요금이 발생할 수 있습니다.

다음 함수는 호출자가 제공한 자격 증명으로 계정만 조회합니다.

```zig
const std = @import("std");
const aws = @import("aws");

pub fn account(init: std.process.Init, credentials: aws.Credentials) !void {
    var client = try aws.Client.init(init.gpa, init.io, "us-east-1");
    defer client.deinit();
    client.credentials = credentials;
    const identity = try aws.sts.getCallerIdentity(&client, init.arena.allocator());
    std.debug.print("{s}\\n", .{identity.account});
}
```
