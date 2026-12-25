# CLI 앱 세 가지

[English](APPS.md) · [환경 설정](README.ko.md)

Zig 0.17.1을 준비하고 저장소 루트에서 독립 프로젝트를 생성하세요.

```sh
python3 example/new_app.py s3/file_roundtrip ../files
python3 example/new_app.py sqs/worker ../worker
python3 example/new_app.py dynamodb/crud ../items
for app in files worker items; do (cd ../"$app" && zig build run); done
```

위 명령은 사용법만 출력합니다. 아래 실행 명령은 실제 요청을 보내며 비용이 발생하거나 데이터가 삭제될 수 있습니다. 테스트 리소스를 사용하고 src/operation.zig를 먼저 확인하세요.

**메모리 관리** Client.initFromEnv(init)은 환경 변수 문자열을 참조합니다. 클라이언트로는 한 번에 한 요청만 보내거나 동시에 실행할 작업마다 client.share()를 따로 쓰고, defer client.deinit()으로 해제하세요. 서비스가 반환한 문자열, JSON, 슬라이스는 전달한 아레나를 참조합니다. 유지할 값은 초기화 전에 복사하세요. error.Aws 발생 시 다음 호출 전에 client.last_error를 확인하세요. 비밀값과 메시지 본문은 기록하지 마세요.

## [S3](s3/file_roundtrip.zig)

files에서 `zig build run -- --live 버킷 입력경로 새출력경로`를 실행합니다. 버전 관리가 없는 버킷과 8 MiB 미만 파일을 사용하세요.

| 함수 | 입력과 반환값 | 오류 대응 |
|---|---|---|
| Bucket.init | 클라이언트, 할당자, 버킷 이름 → 클라이언트를 참조하는 버킷 | InvalidBucket이면 이름과 리전 확인 |
| putBytes | 키, 바이트, once=true → void | PreconditionFailed이면 기존 키 보존 |
| getVerifiedObject | 키와 예상 바이트 → 일치하는 다운로드 데이터 | ObjectMismatch이면 출력 파일을 정리하므로 원본과 키 확인 |
| deleteObject | 임시 키 → void | 정리 실패 시 출력된 키와 소유권 확인 후 삭제 |

PathAlreadyExists이면 기존 파일이 보존되므로 새 경로를 선택하세요. 업로드가 시간 초과되면 임시 객체가 남을 수 있습니다.

## [SQS](sqs/worker.zig)

worker에서 `zig build run -- --live jobs 10`을 실행합니다. 테스트 큐에 ping 메시지를 넣으세요.

| 함수 | 입력과 반환값 | 오류 대응 |
|---|---|---|
| getQueueUrl | 큐 이름 → URL | QueueDoesNotExist이면 계정, 리전, 이름 확인 |
| processOne | 해제 가능한 할당자, 단일 메시지 Receive, 핸들러 → empty, processed, retry | 처리 실패 시 재전달되며 삭제 오류는 호출자에게 전달 |
| handle | 수신별 아레나와 Message → 성공 시 void | 중복 실행에 안전한 작업으로 교체하고 보관할 값은 반환 전에 복사 |

매 수신 후 아레나를 해제합니다. 가시성 제한 시간은 처리 시간보다 길게 지정하고 실패 메시지용 큐를 설정하세요. 시간 초과 후에는 작업 기록을 조회해 중복 처리를 방지하세요.

## [DynamoDB](dynamodb/crud.zig)

items에서 `zig build run -- --live Example demo-42`를 실행합니다. 문자열 파티션 키 pk만 있는 테이블을 사용하세요.

| 함수 | 입력과 반환값 | 오류 대응 |
|---|---|---|
| putItem | 테이블, 항목, 키 부재 조건 → Write | 앱에서 조건 실패를 KeyAlreadyExists로 변환하므로 다른 키 선택 |
| getItem | 테이블, 키, ConsistentRead → Get의 선택적 Item | 쓰기 결과가 불확실하면 재시도 전 재조회 |
| stringAttribute | 항목과 이름 → 참조 문자열 또는 null | ExpectedStringAttribute이면 저장된 자료형 확인 |
| updateItem | 키, 소유자와 단계 조건, 새 단계 → ALL_NEW 속성을 담은 Write | ConditionalCheckFailedException이면 재조회 후 변경 내용 대조 |
| deleteItem | 키, 소유자와 최종 단계 조건 → Write | 강제 삭제를 위해 조건을 제거하지 않도록 주의 |

**재시도 정책** GetObject, GetQueueUrl, GetItem은 HTTP 429, 5xx, ThrottlingException, 연결 끊김, AwsTimeout에 대해 최초 요청을 포함해 최대 3회 시도합니다. 쓰기와 삭제는 한 번만 보냅니다. 자세한 조건은 [재시도](../docs/client.ko.md#재시도)를 참고하세요. 수정 요청이 시간 초과되면 다시 쓰기 전에 강력한 일관성으로 demoOwner와 demoStage를 조회하세요. 소유자가 같고 완료 단계인 경우에만 정리하세요.
