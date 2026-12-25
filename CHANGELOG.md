# Changes / 변경 이력

## 0.3.0-dev (unreleased / 미출시)

- Client.initFromEnv reads credentials and region from the environment. Client.init remains available.
- The S3 file CLI compares downloaded bytes, the SQS worker acknowledges successful jobs, and the DynamoDB CLI uses conditional writes.
- Added local fault injection and an isolated archive installation check.
- Fixed retries after a connection reset. Retryable operations now recover instead of returning ReadFailed or WriteFailed.
- Added S3 multipart uploads. Bucket.uploadFile sends a file in parts, one after another, retries failed parts and aborts the upload on failure. The create, upload part, complete and abort calls are also available.

- Client.initFromEnv에서 환경 변수의 인증 정보와 리전을 읽습니다. 기존 Client.init도 유지합니다.
- S3 파일 앱은 다운로드 바이트를 비교하고 SQS 워커는 처리에 성공한 메시지만 삭제합니다. DynamoDB 앱은 조건부 쓰기를 사용합니다.
- 로컬 장애 주입 검사와 외부 프로젝트 설치 검증을 추가했습니다.
- 연결이 재설정된 뒤 재시도하지 않던 문제를 고쳤습니다. 재시도할 수 있는 작업은 ReadFailed나 WriteFailed를 반환하지 않고 복구합니다.
- S3 멀티파트 업로드를 추가했습니다. Bucket.uploadFile은 파일을 파트로 나눠 차례로 보내고, 실패한 파트를 재시도하며, 업로드가 실패하면 중단합니다. 생성, 파트 전송, 완료, 중단 호출도 따로 쓸 수 있습니다.

## Compatibility / 호환성

| Package | Minimum Zig | Tested Zig | Status |
|---|---|---|---|
| 0.3.0-dev | 0.17.1 | 0.17.1 | Development / 개발 중 |

No other compiler versions are verified. During 0.x, breaking API changes or a new minimum Zig version require a minor bump and migration notes. Patch versions contain compatible fixes. From 1.0, use SemVer major for breaking changes, minor for compatible features and patch for compatible fixes. Development builds may share a version. Pin the full commit and Zig package hash.

다른 컴파일러 버전은 검증하지 않았습니다. 0.x에서는 호환성이 깨지거나 최소 Zig 버전이 바뀌면 마이너 버전을 올리고 이전 절차를 기록합니다. 패치에는 호환 가능한 수정만 포함합니다. 1.0부터는 SemVer에 따라 호환성 변경은 메이저, 호환 기능 추가는 마이너, 호환 수정은 패치 버전을 올립니다. 개발 빌드끼리는 버전이 같을 수 있으므로 전체 커밋과 Zig 패키지 해시를 고정하세요.
