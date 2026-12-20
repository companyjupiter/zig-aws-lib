# AWS 작업별 실행 예제

[English](README.md) · 한국어

저장소 루트에서 원하는 작업 하나를 선택하세요. Zig 0.17.1을 사용합니다.

```sh
zig build example-s3-put-object
zig build example-dynamodb-get-item
zig build example-s3-presign-download
zig build examples  # 전체 실행
```

`example/` 안에서도 같은 개별 명령을 쓸 수 있습니다. 이 디렉터리에서 전체 실행은 `zig build run`입니다. [목록](catalog.zig)과 [빌드 설정](../build.zig)에 등록한 이름은 두 프로젝트 모두에 적용됩니다.

[main.zig](main.zig)는 자격 증명을 설정하지 않은 클라이언트로 각 요청을 만들고 `MissingCredentials`가 반환되는지 확인합니다. 로컬에서 서명할 때만 예제용 키를 사용합니다. 실제 AWS 응답과 권한은 확인하지 않습니다.

각 파일의 `run`은 클라이언트와 아레나 할당자를 받습니다. S3 파일 업로드 예제는 작업 디렉터리의 `build.zig`를 읽어 체크섬을 계산합니다. DynamoDB 예제는 문자열 파티션 키 `pk`를 가정합니다.

[세 앱의 API와 오류 복구 가이드](APPS.ko.md)

저장소 루트에서 `zig build resilience`로 [로컬 장애 주입 검사](../tests/integration/resilience.py)를 실행하세요. 503 응답의 읽기 3회 상한, 429 후 복구, 삭제 요청 1회, S3 토큰 순환, SQS 수신 32회의 메모리 해제를 확인합니다. 테스트 클라이언트는 시도별 제한을 1초로 설정합니다.

Client.initConfigured(gpa, io, .{ .env = init.environ_map, .chain = &chain })는 명시한 키, 전달한 환경 변수, aws.CredentialChain 순으로 확인합니다. MissingCredentials일 때만 다음 공급자를 호출합니다. 불완전한 키는 요청 전에 거부합니다. 입력은 클라이언트 해제까지 유지하고 직렬 클라이언트마다 체인을 따로 두세요. zig build example-credentials-provider로 가짜 키를 사용해 확인할 수 있습니다.

CredentialCache는 스레드 안전 할당자로 공유하고 직렬 클라이언트별로 Binding을 두세요. 공급자를 유지하고 클라이언트와 바인딩을 먼저 해제하세요. 기본적으로 만료 60초 전부터 조회 시 갱신하며 실패하면 오류를 반환합니다. 예제는 가상 시각과 가짜 키를 사용합니다. `zig build example-credentials-cache`

RoleProvider.init에 별도 리전 STS 클라이언트와 환경 맵을 전달하세요. AWS_ROLE_ARN과 AWS_WEB_IDENTITY_TOKEN_FILE 또는 config의 role_arn과 source_profile이나 web_identity_token_file 조합을 지원합니다. 조회 시 토큰 파일을 다시 읽습니다. 공급자를 유지하고 CredentialCache로 재사용하세요. 예제는 오프라인으로 동작합니다. `zig build example-credentials-role`

생성 앱에서 AWS_REGION과 AWS_PROFILE 또는 웹 자격 증명 변수를 설정하세요. --live는 STS를 호출하고 계정 번호만 출력합니다.

```sh
python3 example/new_app.py credentials/role ../role-demo
cd ../role-demo
zig build run
```

ContainerProvider.init(gpa, env)는 ECS 상대 경로와 EKS 전체 URI를 지원합니다. HTTP 주소는 169.254.170.2, 169.254.170.23, [fd00:ec2::23]만 허용합니다. 갱신마다 토큰 파일(16 KiB)을 다시 읽습니다. 리디렉션은 금지하며 HTTP 제한은 2초, 응답은 64 KiB입니다. 환경 맵을 유지하고 갱신 또는 deinit 전에 키를 사용하세요. 오프라인 예제입니다. `zig build example-credentials-container`

EC2는 ImdsProvider.init(gpa, env)로 선택합니다. IMDSv2만 사용하며 요청당 2초 제한과 401 응답 시 한 번의 재시도를 적용합니다. 환경 맵을 유지하고 갱신 또는 deinit 전에 키를 사용하세요. 예제는 AWS_EC2_METADATA_DISABLED=true로 실행합니다. `zig build example-credentials-imds`

SsoProvider.init(gpa, .{ .env = env })는 AWS_PROFILE과 CLI 로그인 캐시를 읽습니다. 이름 있는 세션은 메모리에서만 갱신합니다. 기존 방식의 캐시 만료 또는 SsoLoginRequired 발생 시 CLI에서 다시 로그인하세요. SsoRefreshFailed는 나중에 재시도하세요. 환경 맵을 유지하고 갱신 또는 deinit 전에 키를 사용하세요. 오프라인 예제입니다. `zig build example-credentials-sso`

## 버전 고정 및 설치 검증

Zig 0.17.1에서 [호환성 및 변경 이력](../CHANGELOG.md)을 확인하세요. Git 체크아웃 루트에서 아래 명령을 실행하면 HEAD 커밋만 패키징합니다. 미커밋 변경은 제외합니다. 로컬 서버에서 임시 앱으로 설치해 잘못된 해시의 거부와 정상 빌드를 확인합니다. 배포하지 않습니다.

```sh
zig build release-check
```

출력된 zig-out/커밋/ 경로의 파일과 패키지 해시를 보관하세요. 아래 명령에서 전체 커밋 ID를 지정해 프로젝트에 설치하고 build.zig.zon의 URL과 해시를 함께 커밋하세요. 비공개 저장소 접근 권한이 필요합니다. 로컬 파일로 설치했다면 다른 컴퓨터에서도 같은 파일로 zig fetch를 다시 실행해야 합니다.

```sh
zig fetch --save=zig_aws_lib "git+https://github.com/companyjupiter/zig-aws-lib.git#COMMIT"
```

## 실제 앱에서 호출하기

저장소 루트에서 아래 명령으로 [SQS 앱](application/src/main.zig)을 빌드합니다. [조회 로직](application/src/operation.zig)은 큐 이름으로 URL을 찾고 가시성 제한 시간을 초 단위 정수로 반환합니다. 기존 큐와 `sqs:GetQueueUrl`, `sqs:GetQueueAttributes` 권한이 필요합니다.

```sh
(cd example/application && zig build run)
```

기본 실행은 사용법만 표시합니다. 실제 AWS에 연결하려면 셸에 `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`를 설정하고 임시 자격 증명에는 `AWS_SESSION_TOKEN`도 설정하세요. 아래 리전과 jobs를 실제 값으로 바꾸세요. 키는 코드에 넣지 마세요.

```sh
(cd example/application && AWS_REGION=us-east-1 zig build run -- --live jobs)
```

### 원하는 예제로 새 앱 만들기

아래 표의 경로에서 확장자를 빼고 첫 번째 인수로 사용하세요. Python 3는 파일을 생성할 때만 필요합니다. 두 번째 인수에는 저장소 밖의 새 경로를 지정하세요.

```sh
python3 example/new_app.py sqs/send_message ../sender
cd ../sender
zig build run
```

**실제 AWS 호출은 비용이 들거나 리소스를 변경·삭제할 수 있습니다.** 먼저 `src/operation.zig`의 대상과 입력을 확인하세요. 발송 예제의 큐 이름 jobs와 MessageBody를 바꾼 뒤 큐와 같은 리전에서 `AWS_REGION=us-east-1 zig build run -- --live`를 실행하면 메시지 ID를 확인할 수 있습니다. 생성한 앱은 상대 경로로 라이브러리를 참조합니다. 앱을 옮기면 `build.zig.zon`의 경로도 수정하세요.

기존 앱에서는 [빌드 설정](application/build.zig)으로 aws 모듈을 연결하고 원하는 파일을 src/operation.zig로 복사하세요. 초기화한 클라이언트와 요청별 아레나 할당자를 `try @import("operation.zig").run(&client, arena.allocator());`에 전달합니다. 응답을 다 사용한 후 아레나를 해제하세요.

큐 이름으로 URL을 조회하므로 발송 앱에는 sqs:GetQueueUrl과 sqs:SendMessage 권한이 필요합니다. create_queue는 같은 이름과 속성의 기존 큐 URL을 반환할 수 있습니다. delete_queue는 남은 메시지까지 삭제하므로 테스트용 큐인지 먼저 확인하세요.

### Parameter Store 저장 결과 확인

앱은 /zig-demo/feature-flag를 만든 뒤 값을 출력하지 않고 확인합니다. 기존 설정을 변경하려면 Overwrite를 true로 지정하세요. 비밀 값에는 SecureString을 사용하고 delete_parameter는 직접 만든 테스트 설정에만 실행하세요.

```sh
python3 example/new_app.py ssm/put_parameter ../ssm-demo
cd ../ssm-demo
zig build run
```

### 플랜별 리소스 확인

조회 앱은 각 플랜의 이름과 버전을 사용해 리소스 상태를 조회합니다. 별도 생성 예제는 app=demo 태그와 ECS 클러스터 demo의 api 서비스를 가정합니다. 실제 생성 전 대상과 최소·최대 작업 수를 확인하세요. 용량 변경에 비용이 발생할 수 있습니다.

```sh
python3 example/new_app.py autoscalingplans/describe_scaling_plans ../scaling-report
cd ../scaling-report
zig build run
```

### CloudWatch Logs 목록 조회

그룹과 스트림의 다음 페이지를 각각 조회하며 이름만 출력합니다. src/operation.zig의 zig- 접두사를 앱에 맞게 바꾸세요. logs:DescribeLogGroups와 logs:DescribeLogStreams 권한이 필요합니다.

```sh
python3 example/new_app.py cloudwatchlogs/describe_log_groups ../cloudwatchlogs-demo
cd ../cloudwatchlogs-demo
zig build run
```

### ECR Public 이미지 조회

리전은 us-east-1로 설정하세요. 조회 앱은 공개 리포지토리의 이름과 레지스트리 ID로 이미지 다이제스트와 태그 수를 조회합니다. ecr-public:DescribeRepositories와 ecr-public:DescribeImages 권한이 필요합니다. 공개 리포지토리에 올린 이미지는 누구나 받을 수 있습니다.

```sh
python3 example/new_app.py ecrpublic/describe_repositories ../public-images
cd ../public-images
zig build run
```

### DynamoDB 주문 저장

문자열 파티션 키와 숫자 정렬 키로 zig-order-demo를 생성합니다. ACTIVE 상태를 기다려 주문을 조건부로 저장하고 강력한 일관성으로 읽어 확인합니다. 실행 후에도 테이블이 남아 비용이 발생할 수 있습니다. 직접 만든 테이블인지 확인한 뒤 dynamodb/delete_table로 정리하세요.

```sh
python3 example/new_app.py dynamodb/create_table ../dynamodb-demo
cd ../dynamodb-demo
zig build run
```

### RDS 인스턴스별 스냅샷 수 조회

각 인스턴스 ID로 스냅샷을 끝까지 조회합니다. 클러스터 스냅샷은 집계에서 제외됩니다. rds:DescribeDBInstances와 rds:DescribeDBSnapshots 권한이 필요합니다.

```sh
python3 example/new_app.py rds/describe_db_instances ../snapshot-report
cd ../snapshot-report
zig build run
```

### ElastiCache 상태 확인

복제 그룹을 ID로 찾아 클러스터와 그룹 상태를 함께 표시합니다. 단독 클러스터도 조회합니다. elasticache:DescribeCacheClusters와 elasticache:DescribeReplicationGroups 권한이 필요합니다.

```sh
python3 example/new_app.py elasticache/describe_cache_clusters ../elasticache-report
cd ../elasticache-report
zig build run
```

### CloudFormation 배포 상태 확인

src/operation.zig에서 zig-demo를 스택 이름으로 바꾸세요. 조회된 스택 ID로 리소스 상태를 끝까지 읽습니다. cloudformation:DescribeStacks와 cloudformation:ListStackResources 권한이 필요합니다.

```sh
python3 example/new_app.py cloudformation/describe_stacks ../cloudformation-report
cd ../cloudformation-report
zig build run
```

### SNS와 SQS 연결

src/operation.zig의 토픽 ARN과 큐 이름을 바꾸세요. 앱은 QueueArn을 조회해 구독을 생성합니다. 메시지를 받으려면 큐 정책에서 sns.amazonaws.com에 sqs:SendMessage를 허용하고 aws:SourceArn을 해당 토픽으로 제한하세요. 앱은 큐 정책을 변경하지 않습니다. sns/list_subscriptions_by_topic은 엔드포인트를 출력하지 않고 구독 상태를 보여줍니다.

```sh
python3 example/new_app.py sns/subscribe ../sns-demo
cd ../sns-demo
zig build run
```

### Elastic Beanstalk 배포 확인

애플리케이션별로 버전 레이블을 대조해 환경과 버전 상태를 표시합니다. elasticbeanstalk:DescribeApplications, elasticbeanstalk:DescribeApplicationVersions, elasticbeanstalk:DescribeEnvironments 권한이 필요합니다.

```sh
python3 example/new_app.py elasticbeanstalk/describe_applications ../elasticbeanstalk-report
cd ../elasticbeanstalk-report
zig build run
```

### CloudWatch 지표 경보 확인

Demo/Jobs 지표의 1분 최댓값을 감시하는 경보를 만들고 상태를 조회합니다. 경보 동작은 비활성화합니다. 같은 이름의 설정을 덮어쓰므로 실행 전 사용하지 않는 이름을 지정하세요. 경보에는 비용이 발생할 수 있습니다. 직접 만든 경보는 cloudwatch/delete_alarms로 정리하세요.

```sh
python3 example/new_app.py cloudwatch/put_metric_alarm ../cloudwatch-demo
cd ../cloudwatch-demo
zig build run
```

### SES 템플릿 확인

zig-demo-welcome을 생성하고 제목과 일반 텍스트, HTML이 일치하는지 확인합니다. 이메일은 보내지 않습니다. ses:CreateTemplate과 ses:GetTemplate 권한이 필요합니다. 이름을 확인하고 ses/delete_template로 테스트 템플릿을 정리하세요.

```sh
python3 example/new_app.py ses/create_template ../ses-report
cd ../ses-report
zig build run
```

### Lambda 배포 확인

src/operation.zig에서 함수 이름을 바꾸세요. lambda:ListVersionsByFunction과 lambda:ListAliases 권한으로 버전별 런타임을 별칭에 연결합니다. 기본 버전만 표시하며 가중치 기반 트래픽 비율은 제외합니다.

```sh
python3 example/new_app.py lambda/list_aliases ../lambda-demo
cd ../lambda-demo
zig build run
```

### Route 53 레코드 확인

각 호스팅 영역의 레코드 이름과 유형을 출력합니다. route53:ListHostedZones와 route53:ListResourceRecordSets 권한이 필요합니다. 레코드 이름에 내부 호스트 이름이 포함될 수 있으니 출력 공유에 주의하세요.

```sh
python3 example/new_app.py route53/list_hosted_zones ../dns-report
cd ../dns-report
zig build run
```

### S3 버킷 버전 관리 확인

AWS_REGION의 일반 버킷을 조회하고 각 버킷의 버전 관리 상태를 표시합니다. s3:ListAllMyBuckets와 s3:GetBucketVersioning 권한이 필요합니다. 버전 관리를 사용한 적 없는 버킷과 일시 중지한 버킷을 구분합니다.

```sh
python3 example/new_app.py s3/list_buckets ../s3-demo
cd ../s3-demo
zig build run
```

### CloudFront 기본 캐시 정책 확인

배포의 기본 캐시 동작에서 정책 ID를 읽고 같은 ID는 한 번만 조회합니다. 경로별 캐시 동작은 제외됩니다. cloudfront:ListDistributions와 cloudfront:GetCachePolicy 권한이 필요합니다.

```sh
python3 example/new_app.py cloudfront/list_distributions ../cdn-report
cd ../cdn-report
zig build run
```

### API Gateway v2 배포 확인

리전의 API ID로 라우트와 스테이지를 각각 조회합니다. 라우트 목록은 현재 설정이며 각 스테이지에 배포된 버전과 다를 수 있습니다. /apis 및 하위 리소스에 apigateway:GET 권한이 필요합니다.

```sh
python3 example/new_app.py apigatewayv2/get_apis ../gateway-report
cd ../gateway-report
zig build run
```

### EventBridge 규칙별 대상 확인

기본 버스에서 zig-demo-로 시작하는 규칙을 조회하고 입력 내용을 출력하지 않고 대상 수만 집계합니다. events:ListRules와 events:ListTargetsByRule 권한이 필요합니다. 별도 put_rule 예제는 비활성 규칙을 만들며 이름이 같으면 설정을 덮어씁니다.

```sh
python3 example/new_app.py eventbridge/list_rules ../eventbridge-demo
cd ../eventbridge-demo
zig build run
```

### OpenSearch 도메인 현황 확인

es:ListDomainNames와 es:DescribeDomain 권한으로 리전 내 각 도메인의 엔진 버전과 데이터 노드 수, 유형을 조회합니다.

```sh
python3 example/new_app.py opensearch/list_domain_names ../search-report
cd ../search-report
zig build run
```

### DynamoDB 보존 정책 확인

Example을 대상 테이블명으로 바꾸고 DescribeTable, DescribeTimeToLive, DescribeContinuousBackups 권한을 부여하세요. 보고서는 읽기 전용입니다. 별도 update_time_to_live 예제는 expiresAt(숫자형 Unix 초)에 따라 항목을 자동 삭제하므로 테스트 테이블에서만 실행하세요.

```sh
python3 example/new_app.py dynamodb/describe_continuous_backups ../dynamodb-demo
cd ../dynamodb-demo
zig build run
```

### Kinesis 보존 기간 확인

kinesis:ListStreams와 kinesis:DescribeStreamSummary 권한으로 모든 페이지를 순회하며 레코드를 읽지 않고 스트림별 열린 샤드 수와 보존 시간을 확인합니다.

```sh
python3 example/new_app.py kinesis/list_streams ../kinesis-demo
cd ../kinesis-demo
zig build run
```

### 비디오 스트림 보존 시간 확인

kinesisvideo:ListStreams와 kinesisvideo:GetDataEndpoint 권한으로 보존 시간과 활성 스트림의 GET_MEDIA 주소를 확인합니다. 영상은 다운로드하지 않습니다.

```sh
python3 example/new_app.py kinesisvideo/list_streams ../video-report
cd ../video-report
zig build run
```

### AWS Backup 저장소 확인

backup:ListBackupVaults와 backup:DescribeBackupVault 권한으로 저장소별 잠금 여부와 복구 지점 수를 확인합니다. null은 응답에 값이 없다는 뜻입니다.

```sh
python3 example/new_app.py backup/list_backup_vaults ../vault-report
cd ../vault-report
zig build run
```

### EFS 사용량 확인

elasticfilesystem 서비스의 DescribeFileSystems, DescribeMountTargets, DescribeAccessPoints 권한으로 파일 시스템별 사용량과 연결 구성을 확인합니다.

```sh
python3 example/new_app.py efs/describe_file_systems ../efs-report
cd ../efs-report
zig build run
```

### CloudWatch Logs 보존 기간 확인

읽기 전용 앱은 zig-로 시작하는 그룹의 보존 기간과 스트림을 표시합니다. logs:DescribeLogGroups와 logs:DescribeLogStreams 권한이 필요합니다. 별도 쓰기 예제는 테스트 그룹 zig-demo에서 실행하세요. 7일이 지난 이벤트는 삭제될 수 있으며 정책을 해제하면 무기한 보관됩니다.

```sh
python3 example/new_app.py cloudwatchlogs/describe_log_groups ../cloudwatchlogs-demo
cd ../cloudwatchlogs-demo
zig build run
```

### 그룹별 일정 확인

scheduler:ListScheduleGroups와 scheduler:ListSchedules 권한으로 그룹별 일정과 활성화 상태를 조회합니다.

```sh
python3 example/new_app.py scheduler/list_schedule_groups ../schedule-report
cd ../schedule-report
zig build run
```

### 스키마별 버전 수 확인

schemas:ListRegistries와 schemas:ListSchemas 권한으로 레지스트리별 스키마 이름과 버전 수를 조회합니다.

```sh
python3 example/new_app.py schemas/list_registries ../schema-report
cd ../schema-report
zig build run
```

### IoT 기기별 연결 현황 확인

iot:ListThings와 iot:ListThingPrincipals 권한으로 기기별 버전과 인증 주체 수를 조회합니다.

```sh
python3 example/new_app.py iot/list_things ../iot-report
cd ../iot-report
zig build run
```

### ECR 이미지 태그와 검사 규칙 확인

ecr:GetRegistryScanningConfiguration, ecr:DescribeRepositories, ecr:DescribeImages 권한으로 검사 규칙과 이미지 태그를 조회합니다. 취약점 검사를 시작하거나 검사 결과를 조회하지 않습니다.

```sh
python3 example/new_app.py ecr/get_registry_scanning_configuration ../ecr-demo
cd ../ecr-demo
zig build run
```

### 비밀 값 없이 자동 교체 상태 확인

secretsmanager:ListSecrets, secretsmanager:DescribeSecret, secretsmanager:ListSecretVersionIds 권한으로 자동 교체 설정과 AWSCURRENT 누락 건수를 집계합니다. GetSecretValue 권한은 필요하지 않습니다.

```sh
python3 example/new_app.py secretsmanager/list_secrets ../secretsmanager-demo
cd ../secretsmanager-demo
zig build run
```

### KMS 키와 별칭 확인

kms:ListKeys, kms:DescribeKey, kms:ListAliases 권한으로 리전별 키 상태와 용도, 별칭을 조회합니다. 단일 키 예제에서는 alias/zig-demo를 실제 별칭으로 바꾸세요.

```sh
python3 example/new_app.py kms/list_keys ../kms-demo
cd ../kms-demo
zig build run
```

### Parameter Store 담당 팀 누락 확인

ssm:DescribeParameters와 ssm:ListTagsForResource 권한으로 모든 페이지를 순회하며 team 태그가 없거나 비어 있는 파라미터 수를 집계합니다. 이름과 태그 값은 출력하지 않습니다.

```sh
python3 example/new_app.py ssm/describe_parameters ../ssm-demo
cd ../ssm-demo
zig build run
```

### 대기열 담당 팀 확인

sqs:ListQueues와 sqs:ListQueueTags 권한으로 모든 대기열의 team 태그를 확인합니다. 별도 tag_queue와 untag_queue 예제는 zig-demo의 team 값을 덮어쓰거나 삭제하므로 테스트 대기열에서 실행하세요.

```sh
python3 example/new_app.py sqs/list_queue_tags ../sqs-demo
cd ../sqs-demo
zig build run
```

### Standard 워크플로 실행 실패 집계

states:ListStateMachines와 states:ListExecutions 권한으로 Standard 워크플로별 전체 조회 결과에서 FAILED 상태를 집계합니다. Express 워크플로는 건너뛰며 실행 입력과 출력은 조회하지 않습니다.

```sh
python3 example/new_app.py stepfunctions/list_state_machines ../stepfunctions-demo
cd ../stepfunctions-demo
zig build run
```

### CodeBuild 결과 확인

읽기 전용 보고서에 codebuild:ListProjects, codebuild:ListBuildsForProject, codebuild:BatchGetBuilds 권한이 필요합니다. 별도 start_build 예제는 zig-demo 빌드를 실행하며 비용이 발생할 수 있습니다.

```sh
python3 example/new_app.py codebuild/list_builds_for_project ../codebuild-demo
cd ../codebuild-demo
zig build run
```

### X-Ray 그룹별 인사이트 확인

xray:GetGroups와 xray:GetGroup 권한으로 그룹별 인사이트 및 알림 설정을 확인합니다.

```sh
python3 example/new_app.py xray/get_groups ../xray-report
cd ../xray-report
zig build run
```

### 그룹별 리소스 집계

resource-groups:ListGroups와 resource-groups:ListGroupResources 권한으로 그룹별 리소스 수를 유형별로 집계합니다. 쿼리 오류가 있으면 집계를 중단합니다.

```sh
python3 example/new_app.py resourcegroups/list_groups ../group-report
cd ../group-report
zig build run
```

### 대시보드별 위젯 수 확인

읽기 전용 보고서에 cloudwatch:ListDashboards와 cloudwatch:GetDashboard 권한이 필요합니다. put_dashboard와 delete_dashboards는 계정의 zig-demo 대시보드 전체를 덮어쓰거나 삭제하므로 테스트용 이름을 사용하세요.

```sh
python3 example/new_app.py cloudwatch/list_dashboards ../cloudwatch-demo
cd ../cloudwatch-demo
zig build run
```

### Lambda 함수 담당 팀 확인

lambda:ListFunctions와 lambda:ListTags 권한으로 모든 함수의 team 태그를 확인합니다. 별도 쓰기 예제는 zig-demo의 team 값을 덮어쓰거나 삭제하므로 테스트 함수에서 실행하세요.

```sh
python3 example/new_app.py lambda/list_tags ../lambda-demo
cd ../lambda-demo
zig build run
```

### DynamoDB 백업 확인

Example을 테이블명으로 교체하고 dynamodb:ListBackups와 dynamodb:DescribeBackup 권한으로 상태와 용량을 조회하세요. 별도 create_backup 예제는 비동기 백업을 시작하며 보관 비용이 발생할 수 있습니다.

```sh
python3 example/new_app.py dynamodb/list_backups ../dynamodb-demo
cd ../dynamodb-demo
zig build run
```

### ECS 서비스별 태스크 확인

ecs:ListClusters, ecs:ListServices, ecs:DescribeServices, ecs:ListTasks 권한으로 서비스별 실행 수와 목표 수를 비교합니다. 클러스터 합계에는 목표 상태가 RUNNING인 독립 태스크도 포함됩니다.

```sh
python3 example/new_app.py ecs/list_services ../ecs-demo
cd ../ecs-demo
zig build run
```

### EKS 관리형 노드 그룹 확인

eks:ListClusters, eks:DescribeCluster, eks:ListNodegroups 권한으로 클러스터별 Kubernetes 버전과 관리형 노드 그룹을 조회합니다.

```sh
python3 example/new_app.py eks/list_clusters ../eks-report
cd ../eks-report
zig build run
```

### 서브넷별 가용 주소 확인

ec2:DescribeVpcs와 ec2:DescribeSubnets 권한으로 VPC별 서브넷의 가용 IPv4 주소 수를 합산합니다. 서브넷에 할당되지 않은 VPC 주소 범위는 제외합니다.

```sh
python3 example/new_app.py ec2/describe_vpcs ../ec2-demo
cd ../ec2-demo
zig build run
```

### RDS 사용자 설정 확인

rds:DescribeDBParameterGroups와 rds:DescribeDBParameters 권한으로 그룹별 사용자 설정 이름과 적용 유형을 확인합니다. 설정값은 출력하지 않습니다.

```sh
python3 example/new_app.py rds/describe_db_parameter_groups ../rds-demo
cd ../rds-demo
zig build run
```

### S3 태그 지정 현황 확인

examplebucket과 demo/를 대상 버킷과 작은 접두사로 교체하세요. s3:GetBucketTagging, s3:ListBucket, s3:GetObjectTagging 권한이 필요합니다. 객체마다 태그 요청을 한 번 보내고 개수만 출력합니다.

```sh
python3 example/new_app.py s3/get_bucket_tagging ../s3-demo
cd ../s3-demo
zig build run
```

### Batch 대기열별 컴퓨팅 환경 확인

batch:DescribeJobQueues와 batch:DescribeComputeEnvironments 권한으로 대기열별 컴퓨팅 환경 순서와 상태를 확인합니다.

```sh
python3 example/new_app.py batch/describe_job_queues ../batch-report
cd ../batch-report
zig build run
```

### CloudTrail 로깅 확인

cloudtrail:DescribeTrails, cloudtrail:GetTrailStatus, cloudtrail:GetEventSelectors 권한으로 현재 리전에서 생성한 추적의 로깅 상태와 전달 오류 여부, 선택기 수를 확인합니다. 이벤트 본문은 출력하지 않습니다.

```sh
python3 example/new_app.py cloudtrail/get_trail_status ../cloudtrail-demo
cd ../cloudtrail-demo
zig build run
```

### AWS Config 기록 상태 확인

config:DescribeConfigurationRecorders, config:DescribeConfigurationRecorderStatus, config:DescribeDeliveryChannels 권한으로 레코더 이름별 작동 상태를 확인하고 리전의 전송 대상을 별도로 표시합니다.

```sh
python3 example/new_app.py config/describe_configuration_recorders ../config-demo
cd ../config-demo
zig build run
```

### SNS 구독 상태 확인

sns:ListTopics, sns:GetTopicAttributes, sns:ListSubscriptionsByTopic, sns:GetSubscriptionAttributes 권한으로 주제별 구독 상태를 조회합니다. ARN이 없는 구독은 속성 조회를 건너뛰며 엔드포인트 주소는 출력하지 않습니다.

```sh
python3 example/new_app.py sns/get_topic_attributes ../sns-demo
cd ../sns-demo
zig build run
```

### Athena 저장 쿼리 확인

athena:ListWorkGroups, athena:ListNamedQueries, athena:BatchGetNamedQuery 권한으로 데이터베이스와 저장된 쿼리 이름, 미처리 ID를 확인합니다. 쿼리를 실행하거나 SQL을 출력하지 않습니다.

```sh
python3 example/new_app.py athena/list_named_queries ../athena-demo
cd ../athena-demo
zig build run
```

### Glue 카탈로그 테이블 확인

glue:GetDatabases, glue:GetTables, glue:GetPartitions 권한으로 파티션 키를 제외한 데이터 열 수와 전체 파티션 수를 조회합니다. 파티션 값은 출력하지 않습니다.

```sh
python3 example/new_app.py glue/get_tables ../glue-demo
cd ../glue-demo
zig build run
```

### AppConfig 환경과 프로필 확인

appconfig:ListApplications, appconfig:ListEnvironments, appconfig:ListConfigurationProfiles 권한으로 앱별 환경과 프로필을 조회합니다. 개별 예제에서는 abc1234를 앱 ID로 바꾸세요.

```sh
python3 example/new_app.py appconfig/list_applications ../appconfig-report
cd ../appconfig-report
zig build run
```

### EC2 Auto Scaling 그룹 용량 확인

autoscaling:DescribeAutoScalingGroups, autoscaling:DescribePolicies, autoscaling:DescribeScalingActivities 권한으로 그룹별 목표 용량과 정책 및 활동 내역을 조회합니다.

~~~sh
python3 example/new_app.py autoscaling/describe_auto_scaling_groups ../autoscaling-report
cd ../autoscaling-report
zig build run
~~~

### 로드 밸런서 설정 확인

elasticloadbalancing:DescribeLoadBalancers, elasticloadbalancing:DescribeListeners, elasticloadbalancing:DescribeTargetGroups 권한으로 로드 밸런서별 리스너 포트와 대상 그룹을 조회합니다.

~~~sh
python3 example/new_app.py elbv2/describe_load_balancers ../elbv2-report
cd ../elbv2-report
zig build run
~~~

### ACM 인증서 담당 팀 확인

acm:ListCertificates와 acm:ListTagsForCertificate 권한으로 기본 필터에 해당하는 인증서의 담당 팀을 조회합니다. team=demo를 설정하거나 삭제하는 예제에서는 ARN을 테스트 인증서의 값으로 교체하세요.

```sh
python3 example/new_app.py acm/list_tags_for_certificate ../acm-demo
cd ../acm-demo
zig build run
```

### 로그 그룹별 필터 확인

logs:DescribeLogGroups, logs:DescribeMetricFilters, logs:DescribeSubscriptionFilters 권한으로 그룹별 지표와 구독 대상을 확인합니다. 별도 TestMetricFilter 예제는 가상 메시지만 전송합니다.

```sh
python3 example/new_app.py cloudwatchlogs/describe_metric_filters ../cloudwatchlogs-demo
cd ../cloudwatchlogs-demo
zig build run
```

### Cloud Map 등록 현황 확인

servicediscovery:ListNamespaces, servicediscovery:ListServices, servicediscovery:ListInstances 권한으로 상태와 무관하게 등록된 인스턴스 수를 집계합니다. 개별 예제에서는 서비스 ID를 교체하세요.

```sh
python3 example/new_app.py cloudmap/list_services ../cloudmap-demo
cd ../cloudmap-demo
zig build run
```

### CodeCommit 브랜치별 최신 커밋 확인

codecommit:ListRepositories, codecommit:ListBranches, codecommit:GetBranch, codecommit:GetCommit 권한으로 저장소별 브랜치의 최신 커밋 ID와 부모 수를 조회합니다. 개별 예제에서는 zig-source와 main을 교체하세요.

```sh
python3 example/new_app.py codecommit/list_branches ../codecommit-demo
cd ../codecommit-demo
zig build run
```

### Cognito 앱 클라이언트 확인

cognito-idp:ListUserPools, cognito-idp:ListUserPoolClients, cognito-idp:DescribeUserPoolClient 권한으로 앱 설정을 조회합니다. 비밀 값은 출력하지 않으며 null은 응답에 설정이 없다는 뜻입니다. 개별 예제에서는 풀과 클라이언트 ID를 교체하세요.

```sh
python3 example/new_app.py cognito/list_user_pool_clients ../cognito-demo
cd ../cognito-demo
zig build run
```

### Kinesis 스트림별 태그 수 확인

스트림과 태그를 끝까지 조회해 값은 출력하지 않고 개수만 표시합니다. 실행 권한은 kinesis:ListStreams와 kinesis:ListTagsForStream입니다. 별도 쓰기 예제는 zig-demo의 demo-owner를 덮어쓰거나 삭제하므로 테스트용 스트림을 사용하세요.

```sh
python3 example/new_app.py kinesis/list_tags_for_stream ../kinesis-demo
cd ../kinesis-demo
zig build run
```

### Firehose 소유자 누락 확인

owner 태그가 없거나 비어 있는 전송 스트림을 표시합니다. firehose:ListDeliveryStreams와 firehose:ListTagsForDeliveryStream 권한이 필요합니다. 쓰기 예제는 zig-demo의 owner를 변경하거나 삭제하므로 테스트용 스트림을 사용하세요.

```sh
python3 example/new_app.py firehose/list_tags_for_delivery_stream ../firehose-demo
cd ../firehose-demo
zig build run
```

### Standard 워크플로 최신 실행 추적

각 Standard 워크플로에서 가장 최근 실행의 이벤트를 최신순으로 표시합니다. 입출력 데이터는 요청하지 않습니다. states:ListStateMachines, states:ListExecutions, states:GetExecutionHistory 권한이 필요합니다.

```sh
python3 example/new_app.py stepfunctions/get_execution_history ../stepfunctions-demo
cd ../stepfunctions-demo
zig build run
```

### 로그 스트림 전체 오류 집계

src/operation.zig에서 logGroupName과 filterPattern을 설정하세요. 기본값은 zig-demo 전체의 ERROR 건수이며 메시지는 출력하지 않습니다. startTime과 endTime을 Unix 밀리초로 지정해 범위를 좁힐 수 있습니다. logs:FilterLogEvents 권한이 필요합니다.

```sh
python3 example/new_app.py cloudwatchlogs/filter_log_events ../cloudwatchlogs-demo
cd ../cloudwatchlogs-demo
zig build run
```

### 경보 작업 일시 중지 및 재개

테스트 전용 zig-demo-high-jobs 지표 경보를 사용하세요. 앱은 작업 중지 전후에 ActionsEnabled를 확인합니다. 알림이 중단될 수 있습니다. 원래 활성 상태였다면 점검 후 enable_alarm_actions로 재개하세요. cloudwatch:DescribeAlarms와 해당 작업의 cloudwatch:DisableAlarmActions 또는 cloudwatch:EnableAlarmActions 권한이 필요합니다.

```sh
python3 example/new_app.py cloudwatch/disable_alarm_actions ../cloudwatch-demo
cd ../cloudwatch-demo
zig build run
```

### 앱 필수 설정 확인

src/operation.zig에서 names를 수정하고 ssm:GetParameters 권한을 부여하세요. 복호화 없이 두 설정의 이름과 유형만 출력하며 누락 시 IncompleteConfiguration 오류로 종료합니다.

```sh
python3 example/new_app.py ssm/get_parameters ../ssm-demo
cd ../ssm-demo
zig build run
```

### 별칭으로 키 자동 교체 확인

src/operation.zig에 대칭 KMS 키의 별칭을 지정하세요. 키 ARN을 조회한 뒤 설정 변경 없이 자동 교체 여부와 일정을 표시합니다. kms:DescribeKey와 kms:GetKeyRotationStatus 권한이 필요합니다.

```sh
python3 example/new_app.py kms/get_key_rotation_status ../kms-demo
cd ../kms-demo
zig build run
```

### ECR 저장소 소유자 태그 점검

저장소에서 owner 태그가 없거나 비어 있는 ARN을 표시합니다. ecr:DescribeRepositories 및 ecr:ListTagsForResource 권한이 필요합니다. 쓰기 예제는 zig-demo의 owner를 변경하거나 삭제하므로 테스트 리소스에서 실행하세요.

```sh
python3 example/new_app.py ecr/list_tags_for_resource ../ecr-demo
cd ../ecr-demo
zig build run
```

### ECS 클러스터 소유자 태그 점검

클러스터에서 owner 태그가 없거나 비어 있는 ARN을 표시합니다. ecs:ListClusters 및 ecs:ListTagsForResource 권한이 필요합니다. 쓰기 예제는 zig-demo의 owner를 변경하거나 삭제하므로 테스트 리소스에서 실행하세요.

```sh
python3 example/new_app.py ecs/list_tags_for_resource ../ecs-demo
cd ../ecs-demo
zig build run
```

### 청구서 작업 일괄 전송

테스트용 표준 큐 zig-batch와 sqs:GetQueueUrl, sqs:SendMessage 권한이 필요합니다. 실제 실행 시 두 작업을 전송합니다. 성공한 작업의 중복 전송을 피하려면 Id로 실패 항목을 찾아 일시적 오류만 재시도하세요.

```sh
python3 example/new_app.py sqs/send_message_batch ../sqs-demo
cd ../sqs-demo
zig build run
```

### 센서 측정값 일괄 전송

실행 시 kinesis:PutRecords 권한으로 테스트 스트림 zig-demo에 측정값 두 개를 씁니다. 원본 바이트를 전달하고 응답 순서로 입력과 연결해 일시적으로 실패한 항목만 재시도하세요.

```sh
python3 example/new_app.py kinesis/put_records ../kinesis-demo
cd ../kinesis-demo
zig build run
```

### 결제 이벤트 일괄 전송

firehose:PutRecordBatch 권한으로 테스트 스트림 zig-demo에 줄바꿈으로 구분된 JSON 두 건을 전송합니다. 응답 인덱스로 입력을 찾아 일시적으로 실패한 항목만 재시도하세요. 수락 후 최종 목적지 도착 여부는 별도로 확인하세요.

```sh
python3 example/new_app.py firehose/put_record_batch ../firehose-demo
cd ../firehose-demo
zig build run
```

### 처리된 내보내기 작업 일괄 삭제

다른 소비자가 없는 빈 테스트 큐 zig-batch를 사용하세요. 두 작업을 전송하고 메시지 ID가 일치하는 항목만 수신 핸들로 삭제합니다. 다른 메시지도 일시적으로 숨겨질 수 있습니다. sqs:GetQueueUrl, sqs:SendMessage, sqs:ReceiveMessage, sqs:DeleteMessage 권한이 필요합니다.

```sh
python3 example/new_app.py sqs/delete_message_batch ../sqs-demo
cd ../sqs-demo
zig build run
```

### CodeCommit 기본 브랜치 점검

codecommit:ListRepositories와 codecommit:BatchGetRepositories 권한이 필요합니다. 저장소를 25개씩 조회해 기본 브랜치와 누락된 이름, 개별 오류를 표시합니다. 조회 실패 시 IncompleteInventory로 종료합니다.

```sh
python3 example/new_app.py codecommit/batch_get_repositories ../codecommit-demo
cd ../codecommit-demo
zig build run
```

### SQL 실행 없이 Athena 저장 쿼리 편집

수정 앱은 primary에 쿼리를 저장한 뒤 내용을 수정하고 SQL을 확인한 후 삭제합니다. athena:CreateNamedQuery, athena:UpdateNamedQuery, athena:GetNamedQuery, athena:DeleteNamedQuery 권한이 필요합니다. 별도 생성 예제는 쿼리를 남기고 ID를 출력합니다.

```sh
python3 example/new_app.py athena/update_named_query ../athena-demo
cd ../athena-demo
zig build run
```

### Redshift 클러스터별 VPC 확인

클러스터의 서브넷 그룹으로 VPC를 조회해 노드 유형, 상태와 함께 출력합니다. redshift:DescribeClusters와 redshift:DescribeClusterSubnetGroups 권한이 필요합니다.

```sh
python3 example/new_app.py redshift/describe_clusters ../redshift-demo
cd ../redshift-demo
zig build run
```

### ElastiCache 수정 가능 설정 집계

노드 유형별 설정을 제외하고 그룹별로 수정 가능한 공통 파라미터 수를 표시합니다. elasticache:DescribeCacheParameterGroups 및 elasticache:DescribeCacheParameters 권한이 필요합니다.

```sh
python3 example/new_app.py elasticache/describe_cache_parameters ../elasticache-demo
cd ../elasticache-demo
zig build run
```

### VPC별 보안 그룹 집계

ec2:DescribeVpcs와 ec2:DescribeSecurityGroups 권한이 필요합니다. 각 VPC ID로 필터링하여 보안 그룹 이름과 ID를 표시하고 전체 페이지의 그룹 수를 집계합니다.

```sh
python3 example/new_app.py ec2/describe_security_groups ../ec2-demo
cd ../ec2-demo
zig build run
```

### Auto Scaling 예약 작업 검토

그룹별 현재 희망 용량과 예약된 변경을 비교합니다. 지정된 용량만 출력합니다. autoscaling:DescribeAutoScalingGroups 및 autoscaling:DescribeScheduledActions 권한이 필요합니다.

```sh
python3 example/new_app.py autoscaling/describe_scheduled_actions ../autoscaling-demo
cd ../autoscaling-demo
zig build run
```

### 대상 그룹별 상태 확인

elasticloadbalancing:DescribeTargetGroups와 elasticloadbalancing:DescribeTargetHealth 권한이 필요합니다. 그룹별 정상 대상 수와 나머지 대상의 상태 및 사유를 표시합니다.

```sh
python3 example/new_app.py elbv2/describe_target_health ../elbv2-demo
cd ../elbv2-demo
zig build run
```

### 스택 논리 ID로 배포 리소스 확인

src/operation.zig의 stack에 스택 이름 또는 ID를 지정하세요. 물리 ID, 갱신 시각과 상태 사유를 표시합니다. cloudformation:ListStackResources 및 cloudformation:DescribeStackResource 권한이 필요합니다.

```sh
python3 example/new_app.py cloudformation/describe_stack_resource ../cloudformation-demo
cd ../cloudformation-demo
zig build run
```

### SES 발신자 인증 점검

ses:ListIdentities와 ses:GetIdentityVerificationAttributes 권한이 필요합니다. 이메일 주소와 인증 토큰은 출력하지 않고 설정한 리전의 인증 현황을 집계합니다.

```sh
python3 example/new_app.py ses/get_identity_verification_attributes ../ses-demo
cd ../ses-demo
zig build run
```

### 환경별 배포 파일 형식 확인

환경별 솔루션 스택 이름을 리전 목록과 비교해 허용되는 배포 파일 형식을 표시합니다. elasticbeanstalk:ListAvailableSolutionStacks와 elasticbeanstalk:DescribeEnvironments 권한이 필요합니다.

```sh
python3 example/new_app.py elasticbeanstalk/list_available_solution_stacks ../elasticbeanstalk-demo
cd ../elasticbeanstalk-demo
zig build run
```

### 호스팅 영역 소유자 점검

route53:ListHostedZones와 route53:ListTagsForResource 권한이 필요합니다. 태그 값은 출력하지 않고 owner 태그가 없거나 비어 있는 영역을 표시합니다.

```sh
python3 example/new_app.py route53/list_tags_for_resource ../route53-demo
cd ../route53-demo
zig build run
```

### CloudFront 최근 캐시 무효화 확인

배포별 최근 캐시 무효화의 상태와 경로 개수를 표시합니다. cloudfront:ListDistributions, cloudfront:ListInvalidations, cloudfront:GetInvalidation 권한이 필요합니다.

```sh
python3 example/new_app.py cloudfront/get_invalidation ../cloudfront-demo
cd ../cloudfront-demo
zig build run
```

### API Gateway 라우트별 통합 대상 확인

API, 라우트, 통합 리소스에 apigateway:GET 권한이 필요합니다. 라우트 대상에서 통합 ID를 추출해 유형과 메서드를 표시합니다. 백엔드를 호출하거나 URI를 출력하지 않습니다.

```sh
python3 example/new_app.py apigatewayv2/get_integration ../apigatewayv2-demo
cd ../apigatewayv2-demo
zig build run
```

### REST API 경로 목록 확인

REST API 및 리소스에 apigateway:GET 권한이 필요합니다. 엔드포인트 호출 없이 API별 리소스 경로와 개수를 표시합니다.

```sh
python3 example/new_app.py apigateway/get_resources ../rest-demo
cd ../rest-demo
zig build run
```

### Lambda 이벤트 소스 점검

lambda:ListEventSourceMappings와 lambda:GetEventSourceMapping 권한이 필요합니다. 함수를 호출하지 않고 매핑 ID로 이벤트 소스와 함수 ARN, 상태, 배치 설정을 조회합니다.

```sh
python3 example/new_app.py lambda/get_event_source_mapping ../lambda-demo
cd ../lambda-demo
zig build run
```

### 데드 레터 큐로 연결된 원본 큐 확인

src/operation.zig의 zig-dlq를 데드 레터 큐 이름으로 바꾸세요. sqs:GetQueueUrl 및 sqs:ListDeadLetterSourceQueues 권한이 필요합니다. 메시지 수신 없이 모든 페이지의 원본 큐를 조회합니다.

```sh
python3 example/new_app.py sqs/list_dead_letter_source_queues ../sqs-demo
cd ../sqs-demo
zig build run
```

### SQS 큐를 대상으로 하는 규칙 검색

src/operation.zig에서 큐 이름을 지정하세요. 큐 ARN으로 모든 버스에서 비활성 규칙까지 검색합니다. sqs:GetQueueUrl, sqs:GetQueueAttributes, events:ListEventBuses, events:ListRuleNamesByTarget 권한이 필요합니다.

```sh
python3 example/new_app.py eventbridge/list_rule_names_by_target ../eventbridge-demo
cd ../eventbridge-demo
zig build run
```

### 그룹별 일정과 전송 대상 확인

scheduler:ListScheduleGroups, scheduler:ListSchedules, scheduler:GetSchedule 권한이 필요합니다. 대상에 전달되는 데이터는 출력하지 않고 실행 일정, 상태와 대상 ARN만 표시합니다.

```sh
python3 example/new_app.py scheduler/get_schedule ../scheduler-demo
cd ../scheduler-demo
zig build run
```

### EventBridge 스키마 버전 확인

src/operation.zig에서 registry를 지정하세요. 버전별 정의를 조회하고 본문을 제외한 형식과 바이트 수를 표시합니다. schemas:ListSchemas, schemas:ListSchemaVersions, schemas:DescribeSchema 권한이 필요합니다.

```sh
python3 example/new_app.py schemas/describe_schema ../schemas-demo
cd ../schemas-demo
zig build run
```

### CodeArtifact 업스트림 저장소 확인

도메인 소유자와 저장소 이름을 이용해 업스트림을 조회합니다. codeartifact:ListDomains, codeartifact:ListRepositoriesInDomain, codeartifact:DescribeRepository 권한이 필요합니다.

```sh
python3 example/new_app.py codeartifact/describe_repository ../artifact-demo
cd ../artifact-demo
zig build run
```

### 프로젝트별 빌드 결과 집계

codebuild:ListBuilds와 codebuild:BatchGetBuilds 권한이 필요합니다. 전체 페이지에서 프로젝트 및 상태별 빌드 건수를 집계하고 누락 ID 수를 따로 표시합니다.

```sh
python3 example/new_app.py codebuild/list_builds ../codebuild-demo
cd ../codebuild-demo
zig build run
```

### Glue 테이블 스키마 이력 확인

src/operation.zig에서 db를 지정하세요. 각 테이블의 과거 버전까지 조회해 열과 파티션 키 개수를 표시합니다. glue:GetTables와 glue:GetTableVersions 권한이 필요합니다.

```sh
python3 example/new_app.py glue/get_table_versions ../glue-demo
cd ../glue-demo
zig build run
```

### 주문 항목 일괄 조회 및 미처리 키 재시도

create_table 예제의 zig-order-demo 테이블을 사용하거나 src/operation.zig의 테이블과 키를 바꾸세요. dynamodb:BatchGetItem 권한이 필요합니다. 미처리 키만 100, 200, 400ms 간격으로 재시도하고 처리가 끝나면 누락 건수를 표시합니다.

```sh
python3 example/new_app.py dynamodb/batch_get_item ../dynamodb-demo
cd ../dynamodb-demo
zig build run
```

### DynamoDB 스트림별 샤드 집계

스트림과 샤드를 끝까지 조회해 레코드를 읽지 않고 테이블, 상태, 뷰 유형, 샤드 수를 표시합니다. dynamodb:ListStreams와 dynamodb:DescribeStream 권한이 필요합니다.

```sh
python3 example/new_app.py dynamodbstreams/describe_stream ../streams-demo
cd ../streams-demo
zig build run
```

### DynamoDB 변경 이벤트 집계

src/operation.zig에서 테이블 이름을 지정하세요. 샤드당 최대 세 페이지를 읽고 항목 내용 없이 건수를 표시합니다. 처리 후 스트림과 샤드별 시퀀스 번호를 저장하고 AFTER_SEQUENCE_NUMBER로 재개하세요. dynamodb:ListStreams, dynamodb:DescribeStream, dynamodb:GetShardIterator, dynamodb:GetRecords 권한이 필요합니다.

```sh
python3 example/new_app.py dynamodbstreams/get_records ../dynamodbstreams-demo
cd ../dynamodbstreams-demo
zig build run
```

### Kinesis 스트림 소비자 확인

zig-demo의 ARN을 조회하고 각 소비자의 상태를 확인합니다. kinesis:DescribeStreamSummary, kinesis:ListStreamConsumers, kinesis:DescribeStreamConsumer 권한이 필요합니다. 등록 시 비용이 발생할 수 있고 해제하면 읽기가 중단됩니다. 쓰기 예제는 테스트 전용 스트림과 zig-worker 소비자에서만 사용하세요.

```sh
python3 example/new_app.py kinesis/describe_stream_consumer ../kinesis-demo
cd ../kinesis-demo
zig build run
```

### Amazon MSK 구성 확인

구성 ARN으로 최신 리비전과 연결된 Kafka 버전을 조회합니다. kafka:ListConfigurations와 kafka:DescribeConfiguration 권한이 필요합니다.

```sh
python3 example/new_app.py kafka/describe_configuration ../msk-demo
cd ../msk-demo
zig build run
```

### 소유자 없는 비디오 스트림 보존 기간 점검

kinesisvideo:ListStreams와 kinesisvideo:ListTagsForStream 권한이 필요합니다. owner 태그가 없거나 비어 있는 스트림의 보존 시간을 표시합니다. 쓰기 예제는 zig-demo의 owner를 덮어쓰거나 삭제하므로 테스트 스트림을 사용하세요.

```sh
python3 example/new_app.py kinesisvideo/list_tags_for_stream ../kinesisvideo-demo
cd ../kinesisvideo-demo
zig build run
```

### 기능 플래그 변경 이력 확인

src/operation.zig의 name에 기존 파라미터 이름을 지정하세요. ssm:GetParameterHistory 권한으로 현재 값과 이전 값까지 조회할 수 있으므로 해당 파라미터에만 허용하세요. 앱은 복호화를 요청하지 않고 모든 페이지의 메타데이터만 출력합니다.

```sh
python3 example/new_app.py ssm/get_parameter_history ../ssm-demo
cd ../ssm-demo
zig build run
```

### 브로커 설정 크기 확인

kafka:ListConfigurations와 kafka:DescribeConfigurationRevision 권한으로 각 최신 버전의 설정 내용을 출력하지 않고 디코딩 후 크기를 표시합니다. 전체 이력은 kafka:ListConfigurationRevisions 권한을 추가하고 list_configuration_revisions를 실행하세요.

```sh
python3 example/new_app.py kafka/describe_configuration_revision ../kafka-demo
cd ../kafka-demo
zig build run
```

### 소유자가 없는 시크릿 찾기

app/database에 secretsmanager:DescribeSecret 권한을 부여하세요. 앱은 시크릿 값을 읽지 않고 owner 태그와 교체 설정을 확인합니다. 태그가 접근 권한에 영향을 줄 수 있고 확인과 변경이 별도 요청이므로 tag_resource와 untag_resource는 테스트 시크릿에서만 각각 TagResource와 UntagResource 권한으로 실행하세요.

```sh
python3 example/new_app.py secretsmanager/describe_secret ../secretsmanager-demo
cd ../secretsmanager-demo
zig build run
```

### 키 소유자와 자동 교체 확인

alias/zig-demo에 고객 관리형 대칭 암호화 테스트 키를 연결하세요. 조회 앱에는 kms:DescribeKey, kms:ListResourceTags, kms:GetKeyRotationStatus 권한이 필요합니다. 쓰기 예제는 kms:TagResource 또는 kms:UntagResource로 demo-owner를 덮어쓰거나 삭제합니다. 태그 변경은 접근 권한에 영향을 줄 수 있습니다.

```sh
python3 example/new_app.py kms/list_resource_tags ../kms-demo
cd ../kms-demo
zig build run
```

### 설정한 리전의 가용 영역 상태 확인

ec2:DescribeRegions와 ec2:DescribeAvailabilityZones 권한이 필요합니다. 활성 리전 목록에서 AWS_REGION을 찾고 가용 영역 이름과 ID, 상태를 출력합니다. 계정 간 비교에는 ID를 사용하세요.

```sh
python3 example/new_app.py ec2/describe_availability_zones ../ec2-demo
cd ../ec2-demo
zig build run
```

### 데이터베이스 네트워크 여유 확인

rds:DescribeDBSubnetGroups와 ec2:DescribeSubnets 권한을 부여하세요. 그룹별 VPC의 서브넷과 가용 영역, 남은 IPv4 주소 수를 출력합니다. listed member=true인 행만 RDS에서 반환한 그룹 구성원 ID와 일치합니다.

```sh
python3 example/new_app.py rds/describe_db_subnet_groups ../rds-demo
cd ../rds-demo
zig build run
```

### 기본 경로와 인터넷 게이트웨이 연결 확인

ec2:DescribeRouteTables와 ec2:DescribeInternetGateways 권한이 필요합니다. IPv4와 IPv6 기본 경로를 게이트웨이 ID와 VPC로 대조합니다. NAT 경로도 유효할 수 있으며 이 결과만으로 외부 접근 가능 여부를 판단할 수 없습니다.

```sh
python3 example/new_app.py ec2/describe_route_tables ../ec2-demo
cd ../ec2-demo
zig build run
```

### PostgreSQL 버전별 파라미터 그룹 찾기

rds:DescribeDBEngineVersions와 rds:DescribeDBParameterGroups 권한이 필요합니다. src/operation.zig에서 engine을 지정하면 모든 페이지에서 버전별 패밀리와 일치하는 기존 그룹 수를 집계합니다. 개별 설정이나 업그레이드 가능 여부는 별도 확인이 필요합니다.

```sh
python3 example/new_app.py rds/describe_db_engine_versions ../rds-demo
cd ../rds-demo
zig build run
```

### 조직 관리 계정 여부 확인

상용 AWS 파티션의 조직 소속 계정에 organizations:DescribeOrganization 권한이 필요합니다. 앱은 STS 호출자와 관리 계정을 비교하고 계정 번호와 이메일은 출력하지 않습니다. 결과는 관리자 권한 보유 여부를 의미하지 않습니다.

```sh
python3 example/new_app.py organizations/describe_organization ../org-demo
cd ../org-demo
zig build run
```

### 현재 계정의 활성 리전 확인

상용 AWS 계정에서 account:GetAccountInformation과 account:ListRegions 권한을 부여하세요. 계정 상태와 전체 페이지의 활성 리전 수를 출력하며 변경 진행 중인 리전은 집계에서 제외합니다. 단일 리전 예제에는 account:GetRegionOptStatus 권한이 필요합니다.

```sh
python3 example/new_app.py account/list_regions ../account-demo
cd ../account-demo
zig build run
```

### Polly 한국어 음성과 발음 사전 찾기

polly:DescribeVoices와 polly:ListLexicons 권한이 필요합니다. src/operation.zig의 language를 바꾸면 다른 언어의 음성 ID와 지원 엔진, 발음 사전도 확인할 수 있습니다. 음성 합성 요청은 보내지 않습니다.

```sh
python3 example/new_app.py polly/describe_voices ../polly-demo
cd ../polly-demo
zig build run
```

### 선택한 리전의 GuardDuty 상태 확인

guardduty:ListDetectors와 guardduty:GetDetector 권한을 부여하고 AWS_REGION을 지정하세요. 조회한 각 탐지기의 상태와 결과 게시 주기를 출력하며 탐지기가 없는 경우와 비활성 상태를 구분합니다.

```sh
python3 example/new_app.py guardduty/get_detector ../guard-demo
cd ../guard-demo
zig build run
```

### 자동 민감 데이터 검색 설정 확인

Macie를 사용하는 리전을 선택하고 macie2:GetMacieSession과 macie2:GetAutomatedDiscoveryConfiguration 권한을 부여하세요. 세션과 자동 검색 설정을 조직 구성원 정책과 구분해 출력합니다. 개별 버킷의 검사 여부는 별도로 확인하세요.

```sh
python3 example/new_app.py macie2/get_automated_discovery_configuration ../macie-demo
cd ../macie-demo
zig build run
```

### Security Hub 표준 구독 확인

Security Hub CSPM이 활성화된 리전에서 securityhub:DescribeStandards와 securityhub:GetEnabledStandards 권한을 부여하세요. 앱은 전체 페이지에서 ARN으로 표준 이름을 찾아 구독 상태와 함께 출력합니다. READY는 구독 준비 상태를 뜻하며 개별 통제 항목의 준수 여부는 별도 확인이 필요합니다.

```sh
python3 example/new_app.py securityhub/get_enabled_standards ../hub-demo
cd ../hub-demo
zig build run
```

### IAM Access Analyzer 상태 확인

access-analyzer:ListAnalyzers와 access-analyzer:GetAnalyzer 권한을 부여하고 AWS_REGION을 지정하세요. 각 분석기를 이름으로 조회하고 ARN이 일치하면 유형과 상태를 출력합니다. ACTIVE는 분석기가 활성 상태라는 뜻이며 발견 항목 수는 별도로 확인해야 합니다.

```sh
python3 example/new_app.py accessanalyzer/get_analyzer ../analyzer-demo
cd ../analyzer-demo
zig build run
```

### Resource Explorer 리전별 인덱스 확인

resource-explorer-2:ListIndexes, resource-explorer-2:GetIndex, resource-explorer-2:ListViews 권한이 필요합니다. 앱은 AWS_REGION에 해당하는 인덱스의 ARN을 대조하고 활성 상태일 때만 뷰 ARN을 조회합니다.

```sh
python3 example/new_app.py resourceexplorer2/get_index ../explorer-demo
cd ../explorer-demo
zig build run
```

### Compute Optimizer 권장 사항 확인

compute-optimizer:GetEnrollmentStatus와 compute-optimizer:GetRecommendationSummaries 권한이 필요합니다. 등록 상태가 Active인 경우 전체 페이지의 계정 ID와 리소스 유형별 권장 사항 수를 출력합니다. 등록 설정은 변경하지 않습니다.

```sh
python3 example/new_app.py computeoptimizer/get_recommendation_summaries ../computeoptimizer-demo
cd ../computeoptimizer-demo
zig build run
```

### Savings Plans 상품별 활성 계약 확인

savingsplans:DescribeSavingsPlans와 savingsplans:DescribeSavingsPlansOfferings 권한이 필요합니다. 앱은 상품 ID별 활성 계약 수와 목록에서 찾지 못한 계약 수를 출력합니다. 상용 글로벌 엔드포인트에서 조회만 수행합니다.

```sh
python3 example/new_app.py savingsplans/describe_savings_plans_offerings ../savingsplans-demo
cd ../savingsplans-demo
zig build run
```

### S3 파일 왕복 검증

AWS_REGION의 버전 관리가 없는 테스트 버킷에서 zig-roundtrip/*에 s3:PutObject, s3:GetObject, s3:DeleteObject를 허용하세요. 아래 기본 실행 후 zig build run -- --live 버킷 입력경로 새출력경로 로 실행하세요. 8 MiB 미만 파일을 메모리에 읽어 바이트별로 비교하고 임시 객체를 삭제합니다. 중단 시 출력한 키를 확인하세요. 버전 관리 버킷에서는 이전 버전이 남을 수 있습니다.

```sh
python3 example/new_app.py s3/file_roundtrip ../s3-demo
cd ../s3-demo
zig build run
```

### 메시지 처리 성공 후 삭제

테스트 큐에 sqs:GetQueueUrl, sqs:ReceiveMessage, sqs:DeleteMessage 권한을 부여하세요. 아래 기본 실행 후 zig build run -- --live jobs 10 으로 최대 5초씩 열 번 수신합니다. 본문이 ping이면 ID를 출력하고 삭제합니다. 나머지는 큐의 가시성 제한 시간이 지나면 재전달됩니다. handle을 중복 실행해도 안전한 처리로 교체하고 처리 시간보다 긴 제한 시간과 실패 메시지용 큐를 설정하세요. 매 수신 후 아레나를 해제합니다.

```sh
python3 example/new_app.py sqs/worker ../sqs-demo
cd ../sqs-demo
zig build run
```

### 테스트 항목 조건부 변경

문자열 파티션 키 pk만 있는 테스트 테이블에 dynamodb:PutItem, GetItem, UpdateItem, DeleteItem 권한을 부여하세요. 기본 실행 후 zig build run -- --live Example demo-42 로 실행하세요. 기존 키는 거부하고 강력한 일관성으로 읽어 앱이 변경한 항목만 삭제합니다. 중단 시 항목이 남을 수 있으므로 충돌하면 먼저 해당 키를 확인하세요.

```sh
python3 example/new_app.py dynamodb/crud ../dynamodb-demo
cd ../dynamodb-demo
zig build run
```

### 정적 프로필 로컬 확인

zig build example-credentials-shared-profile은 로컬 예제만 사용합니다. 앱에서는 aws.SharedProfile.load에 .{ .env = init.environ_map }을 전달하고 profile.config()로 Client.initConfigured를 호출하세요. 클라이언트를 먼저 해제하세요. AWS_PROFILE이 없으면 default를 선택합니다. 명시 경로, AWS_CONFIG_FILE 및 AWS_SHARED_CREDENTIALS_FILE, ~/.aws 순으로 찾습니다. 리전은 명시값, AWS_REGION, AWS_DEFAULT_REGION, 파일 순입니다. credentials 파일 키 세트를 우선하며 파일당 1 MiB 미만만 지원합니다. 외부 프로세스, 역할 및 SSO 프로필은 거부합니다.

생성된 앱에서 zig build run -- --live 는 선택한 정적 프로필을 읽고 리전만 표시합니다. 네트워크 요청은 없습니다.

```sh
python3 example/new_app.py credentials/shared_profile ../credentials-demo
cd ../credentials-demo
zig build run
```

### 디렉터리별 로그 구독 수 확인

디렉터리 목록에서 얻은 ID로 각 로그 구독을 끝까지 조회합니다. ds:DescribeDirectories와 ds:ListLogSubscriptions 권한이 필요합니다.

```sh
python3 example/new_app.py directoryservice/describe_directories ../directory-report
cd ../directory-report
zig build run
```

### KMS 암호화와 복호화

앱은 같은 문맥으로 암호화한 뒤 복호화하고 원문과 비교합니다. src/operation.zig에서 키 ARN을 같은 리전의 대칭 키로 교체하세요. kms:Encrypt와 kms:Decrypt 권한이 필요합니다. 문맥에 민감한 값을 넣지 마세요.

```sh
python3 example/new_app.py kms/encrypt ../kms-demo
cd ../kms-demo
zig build run
```

### GitHub 연결 상태 조회

선택한 리전의 GitHub 연결 이름과 상태, ARN을 조회합니다. 새 연결은 AWS 콘솔에서 공급자 인증을 완료하기 전까지 PENDING 상태일 수 있습니다.

```sh
python3 example/new_app.py codeconnections/list_connections ../connection-report
cd ../connection-report
zig build run
```

### 월별 비용 예산 확인

앱은 STS에서 현재 계정 ID를 얻은 뒤 설정된 예산 한도와 실제 지출이 있으면 표시합니다. src/operation.zig의 zig-demo를 기존 예산 이름으로 바꾸고 위의 실제 호출 안내를 확인하세요.

```sh
python3 example/new_app.py budgets/describe_budget ../budget-report
cd ../budget-report
zig build run
```

## 환경 변수로 첫 호출하기

AWS_REGION이 없을 때만 AWS_DEFAULT_REGION을 사용합니다. 둘 다 없으면 MissingRegion, 키가 누락되면 MissingCredentials가 발생합니다. AWS_ACCESS_KEY_ID와 AWS_SECRET_ACCESS_KEY를 설정하고 임시 자격 증명에는 AWS_SESSION_TOKEN도 지정하세요. 클라이언트가 환경 변수 메모리를 참조하므로 해제 전까지 변경하지 마세요. 프로필 조회와 자동 갱신은 지원하지 않습니다.

## 서비스별 예제

| 예제 | 실행 명령 |
| --- | --- |
| [bedrock/converse.zig](bedrock/converse.zig) | `zig build example-bedrock-converse` |
| [bedrock/invoke_model.zig](bedrock/invoke_model.zig) | `zig build example-bedrock-invoke-model` |
| [client/json.zig](client/json.zig) | `zig build example-client-json` |
| [client/json_at.zig](client/json_at.zig) | `zig build example-client-json-at` |
| [client/request.zig](client/request.zig) | `zig build example-client-request` |
| [client/timeouts.zig](client/timeouts.zig) | `zig build example-client-timeouts` |
| [client/retry_policy.zig](client/retry_policy.zig) | `zig build example-client-retry-policy` |
| [costexplorer/get_cost_and_usage.zig](costexplorer/get_cost_and_usage.zig) | `zig build example-costexplorer-get-cost-and-usage` |
| [credentials/shared_profile.zig](credentials/shared_profile.zig) | `zig build example-credentials-shared-profile` |
| [credentials/cache.zig](credentials/cache.zig) | `zig build example-credentials-cache` |
| [credentials/role.zig](credentials/role.zig) | `zig build example-credentials-role` |
| [credentials/container.zig](credentials/container.zig) | `zig build example-credentials-container` |
| [credentials/imds.zig](credentials/imds.zig) | `zig build example-credentials-imds` |
| [credentials/sso.zig](credentials/sso.zig) | `zig build example-credentials-sso` |
| [credentials/provider.zig](credentials/provider.zig) | `zig build example-credentials-provider` |
| [dynamodb/delete_item.zig](dynamodb/delete_item.zig) | `zig build example-dynamodb-delete-item` |
| [dynamodb/update_time_to_live.zig](dynamodb/update_time_to_live.zig) | `zig build example-dynamodb-update-time-to-live` |
| [dynamodb/describe_time_to_live.zig](dynamodb/describe_time_to_live.zig) | `zig build example-dynamodb-describe-time-to-live` |
| [dynamodb/describe_continuous_backups.zig](dynamodb/describe_continuous_backups.zig) | `zig build example-dynamodb-describe-continuous-backups` |
| [dynamodb/list_backups.zig](dynamodb/list_backups.zig) | `zig build example-dynamodb-list-backups` |
| [dynamodb/create_backup.zig](dynamodb/create_backup.zig) | `zig build example-dynamodb-create-backup` |
| [dynamodb/describe_backup.zig](dynamodb/describe_backup.zig) | `zig build example-dynamodb-describe-backup` |
| [dynamodb/batch_get_item.zig](dynamodb/batch_get_item.zig) | `zig build example-dynamodb-batch-get-item` |
| [dynamodb/crud.zig](dynamodb/crud.zig) | `zig build example-dynamodb-crud` |
| [dynamodb/map_struct.zig](dynamodb/map_struct.zig) | `zig build example-dynamodb-map-struct` |
| [dynamodb/get_item.zig](dynamodb/get_item.zig) | `zig build example-dynamodb-get-item` |
| [dynamodb/create_table.zig](dynamodb/create_table.zig) | `zig build example-dynamodb-create-table` |
| [dynamodb/describe_table.zig](dynamodb/describe_table.zig) | `zig build example-dynamodb-describe-table` |
| [dynamodb/delete_table.zig](dynamodb/delete_table.zig) | `zig build example-dynamodb-delete-table` |
| [dynamodb/list_tables.zig](dynamodb/list_tables.zig) | `zig build example-dynamodb-list-tables` |
| [dynamodb/put_item.zig](dynamodb/put_item.zig) | `zig build example-dynamodb-put-item` |
| [dynamodb/query.zig](dynamodb/query.zig) | `zig build example-dynamodb-query` |
| [dynamodb/scan.zig](dynamodb/scan.zig) | `zig build example-dynamodb-scan` |
| [dynamodb/update_item.zig](dynamodb/update_item.zig) | `zig build example-dynamodb-update-item` |
| [ec2/describe_regions.zig](ec2/describe_regions.zig) | `zig build example-ec2-describe-regions` |
| [ec2/describe_availability_zones.zig](ec2/describe_availability_zones.zig) | `zig build example-ec2-describe-availability-zones` |
| [ec2/describe_internet_gateways.zig](ec2/describe_internet_gateways.zig) | `zig build example-ec2-describe-internet-gateways` |
| [ec2/describe_route_tables.zig](ec2/describe_route_tables.zig) | `zig build example-ec2-describe-route-tables` |
| [ec2/describe_vpcs.zig](ec2/describe_vpcs.zig) | `zig build example-ec2-describe-vpcs` |
| [ec2/describe_security_groups.zig](ec2/describe_security_groups.zig) | `zig build example-ec2-describe-security-groups` |
| [ec2/describe_subnets.zig](ec2/describe_subnets.zig) | `zig build example-ec2-describe-subnets` |
| [ec2/describe_instances.zig](ec2/describe_instances.zig) | `zig build example-ec2-describe-instances` |
| [iam/elasti_cache.zig](iam/elasti_cache.zig) | `zig build example-iam-elasti-cache` |
| [iam/elasti_cache_serverless.zig](iam/elasti_cache_serverless.zig) | `zig build example-iam-elasti-cache-serverless` |
| [iam/rds.zig](iam/rds.zig) | `zig build example-iam-rds` |
| [kms/list_keys.zig](kms/list_keys.zig) | `zig build example-kms-list-keys` |
| [kms/tag_resource.zig](kms/tag_resource.zig) | `zig build example-kms-tag-resource` |
| [kms/untag_resource.zig](kms/untag_resource.zig) | `zig build example-kms-untag-resource` |
| [kms/list_resource_tags.zig](kms/list_resource_tags.zig) | `zig build example-kms-list-resource-tags` |
| [kms/get_key_rotation_status.zig](kms/get_key_rotation_status.zig) | `zig build example-kms-get-key-rotation-status` |
| [kms/describe_key.zig](kms/describe_key.zig) | `zig build example-kms-describe-key` |
| [kms/list_aliases.zig](kms/list_aliases.zig) | `zig build example-kms-list-aliases` |
| [kms/encrypt.zig](kms/encrypt.zig) | `zig build example-kms-encrypt` |
| [kms/decrypt.zig](kms/decrypt.zig) | `zig build example-kms-decrypt` |
| [s3/delete_object.zig](s3/delete_object.zig) | `zig build example-s3-delete-object` |
| [s3/list_buckets.zig](s3/list_buckets.zig) | `zig build example-s3-list-buckets` |
| [s3/get_bucket_location.zig](s3/get_bucket_location.zig) | `zig build example-s3-get-bucket-location` |
| [s3/get_bucket_tagging.zig](s3/get_bucket_tagging.zig) | `zig build example-s3-get-bucket-tagging` |
| [s3/get_object_tagging.zig](s3/get_object_tagging.zig) | `zig build example-s3-get-object-tagging` |
| [s3/get_bucket_versioning.zig](s3/get_bucket_versioning.zig) | `zig build example-s3-get-bucket-versioning` |
| [typed/dynamodb.zig](typed/dynamodb.zig) | `zig build example-typed-dynamodb` |
| [typed/sqs.zig](typed/sqs.zig) | `zig build example-typed-sqs` |
| [s3/download_file.zig](s3/download_file.zig) | `zig build example-s3-download-file` |
| [s3/get_object_to_writer.zig](s3/get_object_to_writer.zig) | `zig build example-s3-get-object-to-writer` |
| [s3/get_object.zig](s3/get_object.zig) | `zig build example-s3-get-object` |
| [s3/head_object.zig](s3/head_object.zig) | `zig build example-s3-head-object` |
| [s3/list_objects_v2.zig](s3/list_objects_v2.zig) | `zig build example-s3-list-objects-v2` |
| [s3/presign_download.zig](s3/presign_download.zig) | `zig build example-s3-presign-download` |
| [s3/presign_upload.zig](s3/presign_upload.zig) | `zig build example-s3-presign-upload` |
| [s3/file_roundtrip.zig](s3/file_roundtrip.zig) | `zig build example-s3-file-roundtrip` |
| [s3/put_bytes.zig](s3/put_bytes.zig) | `zig build example-s3-put-bytes` |
| [s3/put_object.zig](s3/put_object.zig) | `zig build example-s3-put-object` |
| [secretsmanager/list_secrets.zig](secretsmanager/list_secrets.zig) | `zig build example-secretsmanager-list-secrets` |
| [secretsmanager/tag_resource.zig](secretsmanager/tag_resource.zig) | `zig build example-secretsmanager-tag-resource` |
| [secretsmanager/untag_resource.zig](secretsmanager/untag_resource.zig) | `zig build example-secretsmanager-untag-resource` |
| [secretsmanager/describe_secret.zig](secretsmanager/describe_secret.zig) | `zig build example-secretsmanager-describe-secret` |
| [secretsmanager/list_secret_version_ids.zig](secretsmanager/list_secret_version_ids.zig) | `zig build example-secretsmanager-list-secret-version-ids` |
| [secretsmanager/get_secret_value.zig](secretsmanager/get_secret_value.zig) | `zig build example-secretsmanager-get-secret-value` |
| [sigv4/sign.zig](sigv4/sign.zig) | `zig build example-sigv4-sign` |
| [lambda/list_versions_by_function.zig](lambda/list_versions_by_function.zig) | `zig build example-lambda-list-versions-by-function` |
| [lambda/list_aliases.zig](lambda/list_aliases.zig) | `zig build example-lambda-list-aliases` |
| [lambda/get_alias.zig](lambda/get_alias.zig) | `zig build example-lambda-get-alias` |
| [lambda/list_tags.zig](lambda/list_tags.zig) | `zig build example-lambda-list-tags` |
| [lambda/tag_resource.zig](lambda/tag_resource.zig) | `zig build example-lambda-tag-resource` |
| [lambda/untag_resource.zig](lambda/untag_resource.zig) | `zig build example-lambda-untag-resource` |
| [lambda/list_event_source_mappings.zig](lambda/list_event_source_mappings.zig) | `zig build example-lambda-list-event-source-mappings` |
| [lambda/get_event_source_mapping.zig](lambda/get_event_source_mapping.zig) | `zig build example-lambda-get-event-source-mapping` |
| [lambda/list_functions.zig](lambda/list_functions.zig) | `zig build example-lambda-list-functions` |
| [lambda/get_function_configuration.zig](lambda/get_function_configuration.zig) | `zig build example-lambda-get-function-configuration` |
| [cloudwatch/put_metric_data.zig](cloudwatch/put_metric_data.zig) | `zig build example-cloudwatch-put-metric-data` |
| [cloudwatch/put_metric_alarm.zig](cloudwatch/put_metric_alarm.zig) | `zig build example-cloudwatch-put-metric-alarm` |
| [cloudwatch/enable_alarm_actions.zig](cloudwatch/enable_alarm_actions.zig) | `zig build example-cloudwatch-enable-alarm-actions` |
| [cloudwatch/disable_alarm_actions.zig](cloudwatch/disable_alarm_actions.zig) | `zig build example-cloudwatch-disable-alarm-actions` |
| [cloudwatch/describe_alarms.zig](cloudwatch/describe_alarms.zig) | `zig build example-cloudwatch-describe-alarms` |
| [cloudwatch/delete_alarms.zig](cloudwatch/delete_alarms.zig) | `zig build example-cloudwatch-delete-alarms` |
| [cloudwatch/list_dashboards.zig](cloudwatch/list_dashboards.zig) | `zig build example-cloudwatch-list-dashboards` |
| [cloudwatch/get_dashboard.zig](cloudwatch/get_dashboard.zig) | `zig build example-cloudwatch-get-dashboard` |
| [cloudwatch/put_dashboard.zig](cloudwatch/put_dashboard.zig) | `zig build example-cloudwatch-put-dashboard` |
| [cloudwatch/delete_dashboards.zig](cloudwatch/delete_dashboards.zig) | `zig build example-cloudwatch-delete-dashboards` |
| [cloudwatch/list_metrics.zig](cloudwatch/list_metrics.zig) | `zig build example-cloudwatch-list-metrics` |
| [eventbridge/put_rule.zig](eventbridge/put_rule.zig) | `zig build example-eventbridge-put-rule` |
| [eventbridge/describe_rule.zig](eventbridge/describe_rule.zig) | `zig build example-eventbridge-describe-rule` |
| [eventbridge/list_event_buses.zig](eventbridge/list_event_buses.zig) | `zig build example-eventbridge-list-event-buses` |
| [eventbridge/list_rule_names_by_target.zig](eventbridge/list_rule_names_by_target.zig) | `zig build example-eventbridge-list-rule-names-by-target` |
| [eventbridge/list_rules.zig](eventbridge/list_rules.zig) | `zig build example-eventbridge-list-rules` |
| [eventbridge/list_targets_by_rule.zig](eventbridge/list_targets_by_rule.zig) | `zig build example-eventbridge-list-targets-by-rule` |
| [eventbridge/delete_rule.zig](eventbridge/delete_rule.zig) | `zig build example-eventbridge-delete-rule` |
| [eventbridge/create_event_bus.zig](eventbridge/create_event_bus.zig) | `zig build example-eventbridge-create-event-bus` |
| [eventbridge/describe_event_bus.zig](eventbridge/describe_event_bus.zig) | `zig build example-eventbridge-describe-event-bus` |
| [eventbridge/delete_event_bus.zig](eventbridge/delete_event_bus.zig) | `zig build example-eventbridge-delete-event-bus` |
| [eventbridge/put_events.zig](eventbridge/put_events.zig) | `zig build example-eventbridge-put-events` |
| [cloudwatchlogs/put_retention_policy.zig](cloudwatchlogs/put_retention_policy.zig) | `zig build example-cloudwatchlogs-put-retention-policy` |
| [cloudwatchlogs/delete_retention_policy.zig](cloudwatchlogs/delete_retention_policy.zig) | `zig build example-cloudwatchlogs-delete-retention-policy` |
| [cloudwatchlogs/describe_metric_filters.zig](cloudwatchlogs/describe_metric_filters.zig) | `zig build example-cloudwatchlogs-describe-metric-filters` |
| [cloudwatchlogs/describe_subscription_filters.zig](cloudwatchlogs/describe_subscription_filters.zig) | `zig build example-cloudwatchlogs-describe-subscription-filters` |
| [cloudwatchlogs/test_metric_filter.zig](cloudwatchlogs/test_metric_filter.zig) | `zig build example-cloudwatchlogs-test-metric-filter` |
| [cloudwatchlogs/describe_log_groups.zig](cloudwatchlogs/describe_log_groups.zig) | `zig build example-cloudwatchlogs-describe-log-groups` |
| [cloudwatchlogs/describe_log_streams.zig](cloudwatchlogs/describe_log_streams.zig) | `zig build example-cloudwatchlogs-describe-log-streams` |
| [cloudwatchlogs/delete_log_stream.zig](cloudwatchlogs/delete_log_stream.zig) | `zig build example-cloudwatchlogs-delete-log-stream` |
| [cloudwatchlogs/create_log_group.zig](cloudwatchlogs/create_log_group.zig) | `zig build example-cloudwatchlogs-create-log-group` |
| [cloudwatchlogs/delete_log_group.zig](cloudwatchlogs/delete_log_group.zig) | `zig build example-cloudwatchlogs-delete-log-group` |
| [cloudwatchlogs/create_log_stream.zig](cloudwatchlogs/create_log_stream.zig) | `zig build example-cloudwatchlogs-create-log-stream` |
| [cloudwatchlogs/put_log_events.zig](cloudwatchlogs/put_log_events.zig) | `zig build example-cloudwatchlogs-put-log-events` |
| [cloudwatchlogs/filter_log_events.zig](cloudwatchlogs/filter_log_events.zig) | `zig build example-cloudwatchlogs-filter-log-events` |
| [cloudwatchlogs/get_log_events.zig](cloudwatchlogs/get_log_events.zig) | `zig build example-cloudwatchlogs-get-log-events` |
| [kinesis/create_stream.zig](kinesis/create_stream.zig) | `zig build example-kinesis-create-stream` |
| [kinesis/add_tags_to_stream.zig](kinesis/add_tags_to_stream.zig) | `zig build example-kinesis-add-tags-to-stream` |
| [kinesis/remove_tags_from_stream.zig](kinesis/remove_tags_from_stream.zig) | `zig build example-kinesis-remove-tags-from-stream` |
| [kinesis/list_tags_for_stream.zig](kinesis/list_tags_for_stream.zig) | `zig build example-kinesis-list-tags-for-stream` |
| [kinesis/list_streams.zig](kinesis/list_streams.zig) | `zig build example-kinesis-list-streams` |
| [kinesis/describe_stream_summary.zig](kinesis/describe_stream_summary.zig) | `zig build example-kinesis-describe-stream-summary` |
| [kinesis/register_stream_consumer.zig](kinesis/register_stream_consumer.zig) | `zig build example-kinesis-register-stream-consumer` |
| [kinesis/list_stream_consumers.zig](kinesis/list_stream_consumers.zig) | `zig build example-kinesis-list-stream-consumers` |
| [kinesis/describe_stream_consumer.zig](kinesis/describe_stream_consumer.zig) | `zig build example-kinesis-describe-stream-consumer` |
| [kinesis/deregister_stream_consumer.zig](kinesis/deregister_stream_consumer.zig) | `zig build example-kinesis-deregister-stream-consumer` |
| [kinesis/list_shards.zig](kinesis/list_shards.zig) | `zig build example-kinesis-list-shards` |
| [kinesis/describe_stream.zig](kinesis/describe_stream.zig) | `zig build example-kinesis-describe-stream` |
| [kinesis/describe_stream_page.zig](kinesis/describe_stream_page.zig) | `zig build example-kinesis-describe-stream-page` |
| [kinesis/delete_stream.zig](kinesis/delete_stream.zig) | `zig build example-kinesis-delete-stream` |
| [kinesis/put_records.zig](kinesis/put_records.zig) | `zig build example-kinesis-put-records` |
| [kinesis/put_record.zig](kinesis/put_record.zig) | `zig build example-kinesis-put-record` |
| [kinesis/get_shard_iterator.zig](kinesis/get_shard_iterator.zig) | `zig build example-kinesis-get-shard-iterator` |
| [kinesis/get_records.zig](kinesis/get_records.zig) | `zig build example-kinesis-get-records` |
| [stepfunctions/create_state_machine.zig](stepfunctions/create_state_machine.zig) | `zig build example-stepfunctions-create-state-machine` |
| [stepfunctions/list_state_machines.zig](stepfunctions/list_state_machines.zig) | `zig build example-stepfunctions-list-state-machines` |
| [stepfunctions/get_execution_history.zig](stepfunctions/get_execution_history.zig) | `zig build example-stepfunctions-get-execution-history` |
| [stepfunctions/list_executions.zig](stepfunctions/list_executions.zig) | `zig build example-stepfunctions-list-executions` |
| [stepfunctions/describe_state_machine.zig](stepfunctions/describe_state_machine.zig) | `zig build example-stepfunctions-describe-state-machine` |
| [stepfunctions/delete_state_machine.zig](stepfunctions/delete_state_machine.zig) | `zig build example-stepfunctions-delete-state-machine` |
| [stepfunctions/start_execution.zig](stepfunctions/start_execution.zig) | `zig build example-stepfunctions-start-execution` |
| [stepfunctions/describe_execution.zig](stepfunctions/describe_execution.zig) | `zig build example-stepfunctions-describe-execution` |
| [ecr/create_repository.zig](ecr/create_repository.zig) | `zig build example-ecr-create-repository` |
| [ecr/tag_resource.zig](ecr/tag_resource.zig) | `zig build example-ecr-tag-resource` |
| [ecr/untag_resource.zig](ecr/untag_resource.zig) | `zig build example-ecr-untag-resource` |
| [ecr/list_tags_for_resource.zig](ecr/list_tags_for_resource.zig) | `zig build example-ecr-list-tags-for-resource` |
| [ecr/describe_repositories.zig](ecr/describe_repositories.zig) | `zig build example-ecr-describe-repositories` |
| [ecr/delete_repository.zig](ecr/delete_repository.zig) | `zig build example-ecr-delete-repository` |
| [ecr/describe_images.zig](ecr/describe_images.zig) | `zig build example-ecr-describe-images` |
| [ecr/get_registry_scanning_configuration.zig](ecr/get_registry_scanning_configuration.zig) | `zig build example-ecr-get-registry-scanning-configuration` |
| [ecr/list_images.zig](ecr/list_images.zig) | `zig build example-ecr-list-images` |
| [codebuild/create_project.zig](codebuild/create_project.zig) | `zig build example-codebuild-create-project` |
| [codebuild/list_builds.zig](codebuild/list_builds.zig) | `zig build example-codebuild-list-builds` |
| [codebuild/list_builds_for_project.zig](codebuild/list_builds_for_project.zig) | `zig build example-codebuild-list-builds-for-project` |
| [codebuild/batch_get_builds.zig](codebuild/batch_get_builds.zig) | `zig build example-codebuild-batch-get-builds` |
| [codebuild/start_build.zig](codebuild/start_build.zig) | `zig build example-codebuild-start-build` |
| [codebuild/list_projects.zig](codebuild/list_projects.zig) | `zig build example-codebuild-list-projects` |
| [codebuild/batch_get_projects.zig](codebuild/batch_get_projects.zig) | `zig build example-codebuild-batch-get-projects` |
| [codebuild/delete_project.zig](codebuild/delete_project.zig) | `zig build example-codebuild-delete-project` |
| [cognito/create_user_pool.zig](cognito/create_user_pool.zig) | `zig build example-cognito-create-user-pool` |
| [cognito/list_user_pool_clients.zig](cognito/list_user_pool_clients.zig) | `zig build example-cognito-list-user-pool-clients` |
| [cognito/describe_user_pool_client.zig](cognito/describe_user_pool_client.zig) | `zig build example-cognito-describe-user-pool-client` |
| [cognito/list_user_pools.zig](cognito/list_user_pools.zig) | `zig build example-cognito-list-user-pools` |
| [cognito/describe_user_pool.zig](cognito/describe_user_pool.zig) | `zig build example-cognito-describe-user-pool` |
| [cognito/delete_user_pool.zig](cognito/delete_user_pool.zig) | `zig build example-cognito-delete-user-pool` |
| [ecs/create_cluster.zig](ecs/create_cluster.zig) | `zig build example-ecs-create-cluster` |
| [ecs/list_services.zig](ecs/list_services.zig) | `zig build example-ecs-list-services` |
| [ecs/describe_services.zig](ecs/describe_services.zig) | `zig build example-ecs-describe-services` |
| [ecs/list_tasks.zig](ecs/list_tasks.zig) | `zig build example-ecs-list-tasks` |
| [ecs/tag_resource.zig](ecs/tag_resource.zig) | `zig build example-ecs-tag-resource` |
| [ecs/untag_resource.zig](ecs/untag_resource.zig) | `zig build example-ecs-untag-resource` |
| [ecs/list_tags_for_resource.zig](ecs/list_tags_for_resource.zig) | `zig build example-ecs-list-tags-for-resource` |
| [ecs/list_clusters.zig](ecs/list_clusters.zig) | `zig build example-ecs-list-clusters` |
| [ecs/describe_clusters.zig](ecs/describe_clusters.zig) | `zig build example-ecs-describe-clusters` |
| [ecs/delete_cluster.zig](ecs/delete_cluster.zig) | `zig build example-ecs-delete-cluster` |
| [glue/create_database.zig](glue/create_database.zig) | `zig build example-glue-create-database` |
| [glue/get_tables.zig](glue/get_tables.zig) | `zig build example-glue-get-tables` |
| [glue/get_partitions.zig](glue/get_partitions.zig) | `zig build example-glue-get-partitions` |
| [glue/get_table_versions.zig](glue/get_table_versions.zig) | `zig build example-glue-get-table-versions` |
| [glue/get_table_version.zig](glue/get_table_version.zig) | `zig build example-glue-get-table-version` |
| [glue/get_table.zig](glue/get_table.zig) | `zig build example-glue-get-table` |
| [glue/get_database.zig](glue/get_database.zig) | `zig build example-glue-get-database` |
| [glue/get_databases.zig](glue/get_databases.zig) | `zig build example-glue-get-databases` |
| [glue/delete_database.zig](glue/delete_database.zig) | `zig build example-glue-delete-database` |
| [athena/create_work_group.zig](athena/create_work_group.zig) | `zig build example-athena-create-work-group` |
| [athena/get_work_group.zig](athena/get_work_group.zig) | `zig build example-athena-get-work-group` |
| [athena/list_named_queries.zig](athena/list_named_queries.zig) | `zig build example-athena-list-named-queries` |
| [athena/batch_get_named_query.zig](athena/batch_get_named_query.zig) | `zig build example-athena-batch-get-named-query` |
| [athena/create_named_query.zig](athena/create_named_query.zig) | `zig build example-athena-create-named-query` |
| [athena/update_named_query.zig](athena/update_named_query.zig) | `zig build example-athena-update-named-query` |
| [athena/delete_named_query.zig](athena/delete_named_query.zig) | `zig build example-athena-delete-named-query` |
| [athena/get_named_query.zig](athena/get_named_query.zig) | `zig build example-athena-get-named-query` |
| [athena/list_work_groups.zig](athena/list_work_groups.zig) | `zig build example-athena-list-work-groups` |
| [athena/delete_work_group.zig](athena/delete_work_group.zig) | `zig build example-athena-delete-work-group` |
| [acm/request_certificate.zig](acm/request_certificate.zig) | `zig build example-acm-request-certificate` |
| [acm/describe_certificate.zig](acm/describe_certificate.zig) | `zig build example-acm-describe-certificate` |
| [acm/list_tags_for_certificate.zig](acm/list_tags_for_certificate.zig) | `zig build example-acm-list-tags-for-certificate` |
| [acm/add_tags_to_certificate.zig](acm/add_tags_to_certificate.zig) | `zig build example-acm-add-tags-to-certificate` |
| [acm/remove_tags_from_certificate.zig](acm/remove_tags_from_certificate.zig) | `zig build example-acm-remove-tags-from-certificate` |
| [acm/list_certificates.zig](acm/list_certificates.zig) | `zig build example-acm-list-certificates` |
| [acm/delete_certificate.zig](acm/delete_certificate.zig) | `zig build example-acm-delete-certificate` |
| [rekognition/create_collection.zig](rekognition/create_collection.zig) | `zig build example-rekognition-create-collection` |
| [rekognition/describe_collection.zig](rekognition/describe_collection.zig) | `zig build example-rekognition-describe-collection` |
| [rekognition/list_collections.zig](rekognition/list_collections.zig) | `zig build example-rekognition-list-collections` |
| [rekognition/delete_collection.zig](rekognition/delete_collection.zig) | `zig build example-rekognition-delete-collection` |
| [transcribe/create_vocabulary.zig](transcribe/create_vocabulary.zig) | `zig build example-transcribe-create-vocabulary` |
| [transcribe/get_vocabulary.zig](transcribe/get_vocabulary.zig) | `zig build example-transcribe-get-vocabulary` |
| [transcribe/list_vocabularies.zig](transcribe/list_vocabularies.zig) | `zig build example-transcribe-list-vocabularies` |
| [transcribe/delete_vocabulary.zig](transcribe/delete_vocabulary.zig) | `zig build example-transcribe-delete-vocabulary` |
| [translate/translate_text.zig](translate/translate_text.zig) | `zig build example-translate-translate-text` |
| [translate/list_languages.zig](translate/list_languages.zig) | `zig build example-translate-list-languages` |
| [translate/list_terminologies.zig](translate/list_terminologies.zig) | `zig build example-translate-list-terminologies` |
| [comprehend/detect_dominant_language.zig](comprehend/detect_dominant_language.zig) | `zig build example-comprehend-detect-dominant-language` |
| [comprehend/detect_sentiment.zig](comprehend/detect_sentiment.zig) | `zig build example-comprehend-detect-sentiment` |
| [comprehend/detect_key_phrases.zig](comprehend/detect_key_phrases.zig) | `zig build example-comprehend-detect-key-phrases` |
| [comprehend/detect_entities.zig](comprehend/detect_entities.zig) | `zig build example-comprehend-detect-entities` |
| [cloudtrail/get_trail_status.zig](cloudtrail/get_trail_status.zig) | `zig build example-cloudtrail-get-trail-status` |
| [cloudtrail/get_event_selectors.zig](cloudtrail/get_event_selectors.zig) | `zig build example-cloudtrail-get-event-selectors` |
| [cloudtrail/list_trails.zig](cloudtrail/list_trails.zig) | `zig build example-cloudtrail-list-trails` |
| [cloudtrail/describe_trails.zig](cloudtrail/describe_trails.zig) | `zig build example-cloudtrail-describe-trails` |
| [cloudtrail/lookup_events.zig](cloudtrail/lookup_events.zig) | `zig build example-cloudtrail-lookup-events` |
| [tagging/get_resources.zig](tagging/get_resources.zig) | `zig build example-tagging-get-resources` |
| [tagging/get_tag_keys.zig](tagging/get_tag_keys.zig) | `zig build example-tagging-get-tag-keys` |
| [tagging/get_tag_values.zig](tagging/get_tag_values.zig) | `zig build example-tagging-get-tag-values` |
| [config/put_config_rule.zig](config/put_config_rule.zig) | `zig build example-config-put-config-rule` |
| [config/describe_configuration_recorders.zig](config/describe_configuration_recorders.zig) | `zig build example-config-describe-configuration-recorders` |
| [config/describe_configuration_recorder_status.zig](config/describe_configuration_recorder_status.zig) | `zig build example-config-describe-configuration-recorder-status` |
| [config/describe_delivery_channels.zig](config/describe_delivery_channels.zig) | `zig build example-config-describe-delivery-channels` |
| [config/describe_config_rules.zig](config/describe_config_rules.zig) | `zig build example-config-describe-config-rules` |
| [config/delete_config_rule.zig](config/delete_config_rule.zig) | `zig build example-config-delete-config-rule` |
| [sagemaker/create_model.zig](sagemaker/create_model.zig) | `zig build example-sagemaker-create-model` |
| [sagemaker/describe_model.zig](sagemaker/describe_model.zig) | `zig build example-sagemaker-describe-model` |
| [sagemaker/list_models.zig](sagemaker/list_models.zig) | `zig build example-sagemaker-list-models` |
| [sagemaker/delete_model.zig](sagemaker/delete_model.zig) | `zig build example-sagemaker-delete-model` |
| [firehose/create_delivery_stream.zig](firehose/create_delivery_stream.zig) | `zig build example-firehose-create-delivery-stream` |
| [firehose/describe_delivery_stream.zig](firehose/describe_delivery_stream.zig) | `zig build example-firehose-describe-delivery-stream` |
| [firehose/tag_delivery_stream.zig](firehose/tag_delivery_stream.zig) | `zig build example-firehose-tag-delivery-stream` |
| [firehose/untag_delivery_stream.zig](firehose/untag_delivery_stream.zig) | `zig build example-firehose-untag-delivery-stream` |
| [firehose/list_tags_for_delivery_stream.zig](firehose/list_tags_for_delivery_stream.zig) | `zig build example-firehose-list-tags-for-delivery-stream` |
| [firehose/list_delivery_streams.zig](firehose/list_delivery_streams.zig) | `zig build example-firehose-list-delivery-streams` |
| [firehose/put_record_batch.zig](firehose/put_record_batch.zig) | `zig build example-firehose-put-record-batch` |
| [firehose/put_record.zig](firehose/put_record.zig) | `zig build example-firehose-put-record` |
| [firehose/delete_delivery_stream.zig](firehose/delete_delivery_stream.zig) | `zig build example-firehose-delete-delivery-stream` |
| [cloudmap/create_http_namespace.zig](cloudmap/create_http_namespace.zig) | `zig build example-cloudmap-create-http-namespace` |
| [cloudmap/get_operation.zig](cloudmap/get_operation.zig) | `zig build example-cloudmap-get-operation` |
| [cloudmap/get_namespace.zig](cloudmap/get_namespace.zig) | `zig build example-cloudmap-get-namespace` |
| [cloudmap/list_services.zig](cloudmap/list_services.zig) | `zig build example-cloudmap-list-services` |
| [cloudmap/list_instances.zig](cloudmap/list_instances.zig) | `zig build example-cloudmap-list-instances` |
| [cloudmap/get_service.zig](cloudmap/get_service.zig) | `zig build example-cloudmap-get-service` |
| [cloudmap/list_namespaces.zig](cloudmap/list_namespaces.zig) | `zig build example-cloudmap-list-namespaces` |
| [cloudmap/delete_namespace.zig](cloudmap/delete_namespace.zig) | `zig build example-cloudmap-delete-namespace` |
| [codecommit/create_repository.zig](codecommit/create_repository.zig) | `zig build example-codecommit-create-repository` |
| [codecommit/batch_get_repositories.zig](codecommit/batch_get_repositories.zig) | `zig build example-codecommit-batch-get-repositories` |
| [codecommit/get_repository.zig](codecommit/get_repository.zig) | `zig build example-codecommit-get-repository` |
| [codecommit/list_branches.zig](codecommit/list_branches.zig) | `zig build example-codecommit-list-branches` |
| [codecommit/get_branch.zig](codecommit/get_branch.zig) | `zig build example-codecommit-get-branch` |
| [codecommit/get_commit.zig](codecommit/get_commit.zig) | `zig build example-codecommit-get-commit` |
| [codecommit/list_repositories.zig](codecommit/list_repositories.zig) | `zig build example-codecommit-list-repositories` |
| [codecommit/delete_repository.zig](codecommit/delete_repository.zig) | `zig build example-codecommit-delete-repository` |
| [codedeploy/create_application.zig](codedeploy/create_application.zig) | `zig build example-codedeploy-create-application` |
| [codedeploy/get_application.zig](codedeploy/get_application.zig) | `zig build example-codedeploy-get-application` |
| [codedeploy/list_applications.zig](codedeploy/list_applications.zig) | `zig build example-codedeploy-list-applications` |
| [codedeploy/delete_application.zig](codedeploy/delete_application.zig) | `zig build example-codedeploy-delete-application` |
| [codepipeline/create_custom_action_type.zig](codepipeline/create_custom_action_type.zig) | `zig build example-codepipeline-create-custom-action-type` |
| [codepipeline/list_action_types.zig](codepipeline/list_action_types.zig) | `zig build example-codepipeline-list-action-types` |
| [codepipeline/delete_custom_action_type.zig](codepipeline/delete_custom_action_type.zig) | `zig build example-codepipeline-delete-custom-action-type` |
| [codepipeline/list_pipelines.zig](codepipeline/list_pipelines.zig) | `zig build example-codepipeline-list-pipelines` |
| [servicecatalog/create_portfolio.zig](servicecatalog/create_portfolio.zig) | `zig build example-servicecatalog-create-portfolio` |
| [servicecatalog/describe_portfolio.zig](servicecatalog/describe_portfolio.zig) | `zig build example-servicecatalog-describe-portfolio` |
| [servicecatalog/list_portfolios.zig](servicecatalog/list_portfolios.zig) | `zig build example-servicecatalog-list-portfolios` |
| [servicecatalog/delete_portfolio.zig](servicecatalog/delete_portfolio.zig) | `zig build example-servicecatalog-delete-portfolio` |
| [personalize/create_dataset_group.zig](personalize/create_dataset_group.zig) | `zig build example-personalize-create-dataset-group` |
| [personalize/describe_dataset_group.zig](personalize/describe_dataset_group.zig) | `zig build example-personalize-describe-dataset-group` |
| [personalize/list_dataset_groups.zig](personalize/list_dataset_groups.zig) | `zig build example-personalize-list-dataset-groups` |
| [personalize/delete_dataset_group.zig](personalize/delete_dataset_group.zig) | `zig build example-personalize-delete-dataset-group` |
| [appstream/create_stack.zig](appstream/create_stack.zig) | `zig build example-appstream-create-stack` |
| [appstream/describe_stacks.zig](appstream/describe_stacks.zig) | `zig build example-appstream-describe-stacks` |
| [appstream/update_stack.zig](appstream/update_stack.zig) | `zig build example-appstream-update-stack` |
| [appstream/delete_stack.zig](appstream/delete_stack.zig) | `zig build example-appstream-delete-stack` |
| [route53resolver/create_resolver_rule.zig](route53resolver/create_resolver_rule.zig) | `zig build example-route53resolver-create-resolver-rule` |
| [route53resolver/get_resolver_rule.zig](route53resolver/get_resolver_rule.zig) | `zig build example-route53resolver-get-resolver-rule` |
| [route53resolver/list_resolver_rules.zig](route53resolver/list_resolver_rules.zig) | `zig build example-route53resolver-list-resolver-rules` |
| [route53resolver/delete_resolver_rule.zig](route53resolver/delete_resolver_rule.zig) | `zig build example-route53resolver-delete-resolver-rule` |
| [dax/create_parameter_group.zig](dax/create_parameter_group.zig) | `zig build example-dax-create-parameter-group` |
| [dax/describe_parameter_groups.zig](dax/describe_parameter_groups.zig) | `zig build example-dax-describe-parameter-groups` |
| [dax/describe_parameters.zig](dax/describe_parameters.zig) | `zig build example-dax-describe-parameters` |
| [dax/update_parameter_group.zig](dax/update_parameter_group.zig) | `zig build example-dax-update-parameter-group` |
| [dax/delete_parameter_group.zig](dax/delete_parameter_group.zig) | `zig build example-dax-delete-parameter-group` |
| [workspaces/create_ip_group.zig](workspaces/create_ip_group.zig) | `zig build example-workspaces-create-ip-group` |
| [workspaces/describe_ip_groups.zig](workspaces/describe_ip_groups.zig) | `zig build example-workspaces-describe-ip-groups` |
| [workspaces/update_rules_of_ip_group.zig](workspaces/update_rules_of_ip_group.zig) | `zig build example-workspaces-update-rules-of-ip-group` |
| [workspaces/delete_ip_group.zig](workspaces/delete_ip_group.zig) | `zig build example-workspaces-delete-ip-group` |
| [redshiftserverless/create_namespace.zig](redshiftserverless/create_namespace.zig) | `zig build example-redshiftserverless-create-namespace` |
| [redshiftserverless/get_namespace.zig](redshiftserverless/get_namespace.zig) | `zig build example-redshiftserverless-get-namespace` |
| [redshiftserverless/list_namespaces.zig](redshiftserverless/list_namespaces.zig) | `zig build example-redshiftserverless-list-namespaces` |
| [redshiftserverless/delete_namespace.zig](redshiftserverless/delete_namespace.zig) | `zig build example-redshiftserverless-delete-namespace` |
| [redshiftserverless/create_workgroup.zig](redshiftserverless/create_workgroup.zig) | `zig build example-redshiftserverless-create-workgroup` |
| [redshiftserverless/get_workgroup.zig](redshiftserverless/get_workgroup.zig) | `zig build example-redshiftserverless-get-workgroup` |
| [redshiftserverless/list_workgroups.zig](redshiftserverless/list_workgroups.zig) | `zig build example-redshiftserverless-list-workgroups` |
| [redshiftserverless/delete_workgroup.zig](redshiftserverless/delete_workgroup.zig) | `zig build example-redshiftserverless-delete-workgroup` |
| [redshiftdata/execute_statement.zig](redshiftdata/execute_statement.zig) | `zig build example-redshiftdata-execute-statement` |
| [redshiftdata/describe_statement.zig](redshiftdata/describe_statement.zig) | `zig build example-redshiftdata-describe-statement` |
| [redshiftdata/list_statements.zig](redshiftdata/list_statements.zig) | `zig build example-redshiftdata-list-statements` |
| [redshiftdata/get_statement_result.zig](redshiftdata/get_statement_result.zig) | `zig build example-redshiftdata-get-statement-result` |
| [applicationautoscaling/register_scalable_target.zig](applicationautoscaling/register_scalable_target.zig) | `zig build example-applicationautoscaling-register-scalable-target` |
| [applicationautoscaling/describe_scalable_targets.zig](applicationautoscaling/describe_scalable_targets.zig) | `zig build example-applicationautoscaling-describe-scalable-targets` |
| [applicationautoscaling/deregister_scalable_target.zig](applicationautoscaling/deregister_scalable_target.zig) | `zig build example-applicationautoscaling-deregister-scalable-target` |
| [cognitoidentity/create_identity_pool.zig](cognitoidentity/create_identity_pool.zig) | `zig build example-cognitoidentity-create-identity-pool` |
| [cognitoidentity/describe_identity_pool.zig](cognitoidentity/describe_identity_pool.zig) | `zig build example-cognitoidentity-describe-identity-pool` |
| [cognitoidentity/list_identity_pools.zig](cognitoidentity/list_identity_pools.zig) | `zig build example-cognitoidentity-list-identity-pools` |
| [cognitoidentity/delete_identity_pool.zig](cognitoidentity/delete_identity_pool.zig) | `zig build example-cognitoidentity-delete-identity-pool` |
| [emr/create_security_configuration.zig](emr/create_security_configuration.zig) | `zig build example-emr-create-security-configuration` |
| [emr/describe_security_configuration.zig](emr/describe_security_configuration.zig) | `zig build example-emr-describe-security-configuration` |
| [emr/list_security_configurations.zig](emr/list_security_configurations.zig) | `zig build example-emr-list-security-configurations` |
| [emr/delete_security_configuration.zig](emr/delete_security_configuration.zig) | `zig build example-emr-delete-security-configuration` |
| [ssoadmin/list_instances.zig](ssoadmin/list_instances.zig) | `zig build example-ssoadmin-list-instances` |
| [ssoadmin/create_permission_set.zig](ssoadmin/create_permission_set.zig) | `zig build example-ssoadmin-create-permission-set` |
| [ssoadmin/describe_permission_set.zig](ssoadmin/describe_permission_set.zig) | `zig build example-ssoadmin-describe-permission-set` |
| [ssoadmin/list_permission_sets.zig](ssoadmin/list_permission_sets.zig) | `zig build example-ssoadmin-list-permission-sets` |
| [ssoadmin/delete_permission_set.zig](ssoadmin/delete_permission_set.zig) | `zig build example-ssoadmin-delete-permission-set` |
| [identitystore/create_group.zig](identitystore/create_group.zig) | `zig build example-identitystore-create-group` |
| [identitystore/describe_group.zig](identitystore/describe_group.zig) | `zig build example-identitystore-describe-group` |
| [identitystore/list_groups.zig](identitystore/list_groups.zig) | `zig build example-identitystore-list-groups` |
| [identitystore/delete_group.zig](identitystore/delete_group.zig) | `zig build example-identitystore-delete-group` |
| [transfer/create_server.zig](transfer/create_server.zig) | `zig build example-transfer-create-server` |
| [transfer/describe_server.zig](transfer/describe_server.zig) | `zig build example-transfer-describe-server` |
| [transfer/list_servers.zig](transfer/list_servers.zig) | `zig build example-transfer-list-servers` |
| [transfer/delete_server.zig](transfer/delete_server.zig) | `zig build example-transfer-delete-server` |
| [dms/create_endpoint.zig](dms/create_endpoint.zig) | `zig build example-dms-create-endpoint` |
| [dms/describe_endpoints.zig](dms/describe_endpoints.zig) | `zig build example-dms-describe-endpoints` |
| [dms/delete_endpoint.zig](dms/delete_endpoint.zig) | `zig build example-dms-delete-endpoint` |
| [dms/describe_replication_instances.zig](dms/describe_replication_instances.zig) | `zig build example-dms-describe-replication-instances` |
| [dms/describe_replication_tasks.zig](dms/describe_replication_tasks.zig) | `zig build example-dms-describe-replication-tasks` |
| [servicequotas/list_services.zig](servicequotas/list_services.zig) | `zig build example-servicequotas-list-services` |
| [servicequotas/list_service_quotas.zig](servicequotas/list_service_quotas.zig) | `zig build example-servicequotas-list-service-quotas` |
| [servicequotas/list_aws_default_service_quotas.zig](servicequotas/list_aws_default_service_quotas.zig) | `zig build example-servicequotas-list-aws-default-service-quotas` |
| [servicequotas/get_service_quota.zig](servicequotas/get_service_quota.zig) | `zig build example-servicequotas-get-service-quota` |
| [servicequotas/get_aws_default_service_quota.zig](servicequotas/get_aws_default_service_quota.zig) | `zig build example-servicequotas-get-aws-default-service-quota` |
| [bcmdataexports/list_tables.zig](bcmdataexports/list_tables.zig) | `zig build example-bcmdataexports-list-tables` |
| [bcmdataexports/get_table.zig](bcmdataexports/get_table.zig) | `zig build example-bcmdataexports-get-table` |
| [pricing/describe_services.zig](pricing/describe_services.zig) | `zig build example-pricing-describe-services` |
| [pricing/get_attribute_values.zig](pricing/get_attribute_values.zig) | `zig build example-pricing-get-attribute-values` |
| [pricing/get_products.zig](pricing/get_products.zig) | `zig build example-pricing-get-products` |
| [textract/create_adapter.zig](textract/create_adapter.zig) | `zig build example-textract-create-adapter` |
| [textract/get_adapter.zig](textract/get_adapter.zig) | `zig build example-textract-get-adapter` |
| [textract/list_adapters.zig](textract/list_adapters.zig) | `zig build example-textract-list-adapters` |
| [textract/update_adapter.zig](textract/update_adapter.zig) | `zig build example-textract-update-adapter` |
| [textract/delete_adapter.zig](textract/delete_adapter.zig) | `zig build example-textract-delete-adapter` |
| [wafv2/create_ip_set.zig](wafv2/create_ip_set.zig) | `zig build example-wafv2-create-ip-set` |
| [wafv2/get_ip_set.zig](wafv2/get_ip_set.zig) | `zig build example-wafv2-get-ip-set` |
| [wafv2/list_ip_sets.zig](wafv2/list_ip_sets.zig) | `zig build example-wafv2-list-ip-sets` |
| [wafv2/update_ip_set.zig](wafv2/update_ip_set.zig) | `zig build example-wafv2-update-ip-set` |
| [wafv2/delete_ip_set.zig](wafv2/delete_ip_set.zig) | `zig build example-wafv2-delete-ip-set` |
| [networkfirewall/create_firewall_policy.zig](networkfirewall/create_firewall_policy.zig) | `zig build example-networkfirewall-create-firewall-policy` |
| [networkfirewall/describe_firewall_policy.zig](networkfirewall/describe_firewall_policy.zig) | `zig build example-networkfirewall-describe-firewall-policy` |
| [networkfirewall/list_firewall_policies.zig](networkfirewall/list_firewall_policies.zig) | `zig build example-networkfirewall-list-firewall-policies` |
| [networkfirewall/delete_firewall_policy.zig](networkfirewall/delete_firewall_policy.zig) | `zig build example-networkfirewall-delete-firewall-policy` |
| [datasync/create_location_s3.zig](datasync/create_location_s3.zig) | `zig build example-datasync-create-location-s3` |
| [datasync/describe_location_s3.zig](datasync/describe_location_s3.zig) | `zig build example-datasync-describe-location-s3` |
| [datasync/list_locations.zig](datasync/list_locations.zig) | `zig build example-datasync-list-locations` |
| [datasync/delete_location.zig](datasync/delete_location.zig) | `zig build example-datasync-delete-location` |
| [fsx/create_file_system.zig](fsx/create_file_system.zig) | `zig build example-fsx-create-file-system` |
| [fsx/describe_file_systems.zig](fsx/describe_file_systems.zig) | `zig build example-fsx-describe-file-systems` |
| [fsx/delete_file_system.zig](fsx/delete_file_system.zig) | `zig build example-fsx-delete-file-system` |
| [directconnect/create_direct_connect_gateway.zig](directconnect/create_direct_connect_gateway.zig) | `zig build example-directconnect-create-direct-connect-gateway` |
| [directconnect/describe_direct_connect_gateways.zig](directconnect/describe_direct_connect_gateways.zig) | `zig build example-directconnect-describe-direct-connect-gateways` |
| [directconnect/delete_direct_connect_gateway.zig](directconnect/delete_direct_connect_gateway.zig) | `zig build example-directconnect-delete-direct-connect-gateway` |
| [directconnect/describe_locations.zig](directconnect/describe_locations.zig) | `zig build example-directconnect-describe-locations` |
| [directconnect/describe_connections.zig](directconnect/describe_connections.zig) | `zig build example-directconnect-describe-connections` |
| [directconnect/describe_virtual_interfaces.zig](directconnect/describe_virtual_interfaces.zig) | `zig build example-directconnect-describe-virtual-interfaces` |
| [globalaccelerator/create_accelerator.zig](globalaccelerator/create_accelerator.zig) | `zig build example-globalaccelerator-create-accelerator` |
| [globalaccelerator/describe_accelerator.zig](globalaccelerator/describe_accelerator.zig) | `zig build example-globalaccelerator-describe-accelerator` |
| [globalaccelerator/list_accelerators.zig](globalaccelerator/list_accelerators.zig) | `zig build example-globalaccelerator-list-accelerators` |
| [globalaccelerator/delete_accelerator.zig](globalaccelerator/delete_accelerator.zig) | `zig build example-globalaccelerator-delete-accelerator` |
| [budgets/create_budget.zig](budgets/create_budget.zig) | `zig build example-budgets-create-budget` |
| [budgets/describe_budget.zig](budgets/describe_budget.zig) | `zig build example-budgets-describe-budget` |
| [budgets/describe_budgets.zig](budgets/describe_budgets.zig) | `zig build example-budgets-describe-budgets` |
| [budgets/delete_budget.zig](budgets/delete_budget.zig) | `zig build example-budgets-delete-budget` |
| [codeconnections/create_connection.zig](codeconnections/create_connection.zig) | `zig build example-codeconnections-create-connection` |
| [codeconnections/get_connection.zig](codeconnections/get_connection.zig) | `zig build example-codeconnections-get-connection` |
| [codeconnections/list_connections.zig](codeconnections/list_connections.zig) | `zig build example-codeconnections-list-connections` |
| [codeconnections/delete_connection.zig](codeconnections/delete_connection.zig) | `zig build example-codeconnections-delete-connection` |
| [directoryservice/describe_directories.zig](directoryservice/describe_directories.zig) | `zig build example-directoryservice-describe-directories` |
| [directoryservice/get_directory_limits.zig](directoryservice/get_directory_limits.zig) | `zig build example-directoryservice-get-directory-limits` |
| [directoryservice/list_log_subscriptions.zig](directoryservice/list_log_subscriptions.zig) | `zig build example-directoryservice-list-log-subscriptions` |
| [autoscalingplans/create_scaling_plan.zig](autoscalingplans/create_scaling_plan.zig) | `zig build example-autoscalingplans-create-scaling-plan` |
| [autoscalingplans/describe_scaling_plans.zig](autoscalingplans/describe_scaling_plans.zig) | `zig build example-autoscalingplans-describe-scaling-plans` |
| [autoscalingplans/describe_scaling_plan_resources.zig](autoscalingplans/describe_scaling_plan_resources.zig) | `zig build example-autoscalingplans-describe-scaling-plan-resources` |
| [autoscalingplans/delete_scaling_plan.zig](autoscalingplans/delete_scaling_plan.zig) | `zig build example-autoscalingplans-delete-scaling-plan` |
| [ecrpublic/create_repository.zig](ecrpublic/create_repository.zig) | `zig build example-ecrpublic-create-repository` |
| [ecrpublic/describe_repositories.zig](ecrpublic/describe_repositories.zig) | `zig build example-ecrpublic-describe-repositories` |
| [ecrpublic/describe_images.zig](ecrpublic/describe_images.zig) | `zig build example-ecrpublic-describe-images` |
| [ecrpublic/delete_repository.zig](ecrpublic/delete_repository.zig) | `zig build example-ecrpublic-delete-repository` |
| [rds/describe_db_parameter_groups.zig](rds/describe_db_parameter_groups.zig) | `zig build example-rds-describe-db-parameter-groups` |
| [rds/describe_db_parameters.zig](rds/describe_db_parameters.zig) | `zig build example-rds-describe-db-parameters` |
| [rds/describe_db_subnet_groups.zig](rds/describe_db_subnet_groups.zig) | `zig build example-rds-describe-db-subnet-groups` |
| [rds/describe_db_engine_versions.zig](rds/describe_db_engine_versions.zig) | `zig build example-rds-describe-db-engine-versions` |
| [rds/describe_db_instances.zig](rds/describe_db_instances.zig) | `zig build example-rds-describe-db-instances` |
| [rds/describe_db_clusters.zig](rds/describe_db_clusters.zig) | `zig build example-rds-describe-db-clusters` |
| [rds/describe_db_snapshots.zig](rds/describe_db_snapshots.zig) | `zig build example-rds-describe-db-snapshots` |
| [elasticache/describe_cache_parameter_groups.zig](elasticache/describe_cache_parameter_groups.zig) | `zig build example-elasticache-describe-cache-parameter-groups` |
| [elasticache/describe_cache_parameters.zig](elasticache/describe_cache_parameters.zig) | `zig build example-elasticache-describe-cache-parameters` |
| [elasticache/describe_cache_clusters.zig](elasticache/describe_cache_clusters.zig) | `zig build example-elasticache-describe-cache-clusters` |
| [elasticache/describe_replication_groups.zig](elasticache/describe_replication_groups.zig) | `zig build example-elasticache-describe-replication-groups` |
| [elasticache/describe_cache_subnet_groups.zig](elasticache/describe_cache_subnet_groups.zig) | `zig build example-elasticache-describe-cache-subnet-groups` |
| [cloudformation/list_stacks.zig](cloudformation/list_stacks.zig) | `zig build example-cloudformation-list-stacks` |
| [cloudformation/describe_stacks.zig](cloudformation/describe_stacks.zig) | `zig build example-cloudformation-describe-stacks` |
| [cloudformation/describe_stack_resource.zig](cloudformation/describe_stack_resource.zig) | `zig build example-cloudformation-describe-stack-resource` |
| [cloudformation/list_stack_resources.zig](cloudformation/list_stack_resources.zig) | `zig build example-cloudformation-list-stack-resources` |
| [cloudformation/describe_stack_events.zig](cloudformation/describe_stack_events.zig) | `zig build example-cloudformation-describe-stack-events` |
| [sns/subscribe.zig](sns/subscribe.zig) | `zig build example-sns-subscribe` |
| [sns/list_subscriptions_by_topic.zig](sns/list_subscriptions_by_topic.zig) | `zig build example-sns-list-subscriptions-by-topic` |
| [sns/unsubscribe.zig](sns/unsubscribe.zig) | `zig build example-sns-unsubscribe` |
| [elasticbeanstalk/describe_applications.zig](elasticbeanstalk/describe_applications.zig) | `zig build example-elasticbeanstalk-describe-applications` |
| [elasticbeanstalk/describe_application_versions.zig](elasticbeanstalk/describe_application_versions.zig) | `zig build example-elasticbeanstalk-describe-application-versions` |
| [elasticbeanstalk/list_available_solution_stacks.zig](elasticbeanstalk/list_available_solution_stacks.zig) | `zig build example-elasticbeanstalk-list-available-solution-stacks` |
| [elasticbeanstalk/describe_environments.zig](elasticbeanstalk/describe_environments.zig) | `zig build example-elasticbeanstalk-describe-environments` |
| [ses/create_template.zig](ses/create_template.zig) | `zig build example-ses-create-template` |
| [ses/get_template.zig](ses/get_template.zig) | `zig build example-ses-get-template` |
| [ses/list_identities.zig](ses/list_identities.zig) | `zig build example-ses-list-identities` |
| [ses/get_identity_verification_attributes.zig](ses/get_identity_verification_attributes.zig) | `zig build example-ses-get-identity-verification-attributes` |
| [ses/list_templates.zig](ses/list_templates.zig) | `zig build example-ses-list-templates` |
| [ses/delete_template.zig](ses/delete_template.zig) | `zig build example-ses-delete-template` |
| [ses/get_send_quota.zig](ses/get_send_quota.zig) | `zig build example-ses-get-send-quota` |
| [route53/list_tags_for_resource.zig](route53/list_tags_for_resource.zig) | `zig build example-route53-list-tags-for-resource` |
| [route53/list_hosted_zones.zig](route53/list_hosted_zones.zig) | `zig build example-route53-list-hosted-zones` |
| [route53/get_hosted_zone.zig](route53/get_hosted_zone.zig) | `zig build example-route53-get-hosted-zone` |
| [route53/list_resource_record_sets.zig](route53/list_resource_record_sets.zig) | `zig build example-route53-list-resource-record-sets` |
| [cloudfront/list_invalidations.zig](cloudfront/list_invalidations.zig) | `zig build example-cloudfront-list-invalidations` |
| [cloudfront/get_invalidation.zig](cloudfront/get_invalidation.zig) | `zig build example-cloudfront-get-invalidation` |
| [cloudfront/list_distributions.zig](cloudfront/list_distributions.zig) | `zig build example-cloudfront-list-distributions` |
| [cloudfront/get_distribution.zig](cloudfront/get_distribution.zig) | `zig build example-cloudfront-get-distribution` |
| [cloudfront/list_cache_policies.zig](cloudfront/list_cache_policies.zig) | `zig build example-cloudfront-list-cache-policies` |
| [cloudfront/get_cache_policy.zig](cloudfront/get_cache_policy.zig) | `zig build example-cloudfront-get-cache-policy` |
| [apigatewayv2/get_apis.zig](apigatewayv2/get_apis.zig) | `zig build example-apigatewayv2-get-apis` |
| [apigatewayv2/get_api.zig](apigatewayv2/get_api.zig) | `zig build example-apigatewayv2-get-api` |
| [apigatewayv2/get_integrations.zig](apigatewayv2/get_integrations.zig) | `zig build example-apigatewayv2-get-integrations` |
| [apigatewayv2/get_integration.zig](apigatewayv2/get_integration.zig) | `zig build example-apigatewayv2-get-integration` |
| [apigatewayv2/get_routes.zig](apigatewayv2/get_routes.zig) | `zig build example-apigatewayv2-get-routes` |
| [apigatewayv2/get_stages.zig](apigatewayv2/get_stages.zig) | `zig build example-apigatewayv2-get-stages` |
| [opensearch/list_domain_names.zig](opensearch/list_domain_names.zig) | `zig build example-opensearch-list-domain-names` |
| [opensearch/describe_domain.zig](opensearch/describe_domain.zig) | `zig build example-opensearch-describe-domain` |
| [opensearch/list_versions.zig](opensearch/list_versions.zig) | `zig build example-opensearch-list-versions` |
| [kinesisvideo/tag_stream.zig](kinesisvideo/tag_stream.zig) | `zig build example-kinesisvideo-tag-stream` |
| [kinesisvideo/untag_stream.zig](kinesisvideo/untag_stream.zig) | `zig build example-kinesisvideo-untag-stream` |
| [kinesisvideo/list_tags_for_stream.zig](kinesisvideo/list_tags_for_stream.zig) | `zig build example-kinesisvideo-list-tags-for-stream` |
| [kinesisvideo/list_streams.zig](kinesisvideo/list_streams.zig) | `zig build example-kinesisvideo-list-streams` |
| [kinesisvideo/describe_stream.zig](kinesisvideo/describe_stream.zig) | `zig build example-kinesisvideo-describe-stream` |
| [kinesisvideo/get_data_endpoint.zig](kinesisvideo/get_data_endpoint.zig) | `zig build example-kinesisvideo-get-data-endpoint` |
| [backup/list_backup_vaults.zig](backup/list_backup_vaults.zig) | `zig build example-backup-list-backup-vaults` |
| [backup/describe_backup_vault.zig](backup/describe_backup_vault.zig) | `zig build example-backup-describe-backup-vault` |
| [backup/list_recovery_points_by_backup_vault.zig](backup/list_recovery_points_by_backup_vault.zig) | `zig build example-backup-list-recovery-points-by-backup-vault` |
| [efs/describe_file_systems.zig](efs/describe_file_systems.zig) | `zig build example-efs-describe-file-systems` |
| [efs/describe_mount_targets.zig](efs/describe_mount_targets.zig) | `zig build example-efs-describe-mount-targets` |
| [efs/describe_access_points.zig](efs/describe_access_points.zig) | `zig build example-efs-describe-access-points` |
| [scheduler/list_schedule_groups.zig](scheduler/list_schedule_groups.zig) | `zig build example-scheduler-list-schedule-groups` |
| [scheduler/get_schedule_group.zig](scheduler/get_schedule_group.zig) | `zig build example-scheduler-get-schedule-group` |
| [scheduler/get_schedule.zig](scheduler/get_schedule.zig) | `zig build example-scheduler-get-schedule` |
| [scheduler/list_schedules.zig](scheduler/list_schedules.zig) | `zig build example-scheduler-list-schedules` |
| [schemas/list_registries.zig](schemas/list_registries.zig) | `zig build example-schemas-list-registries` |
| [schemas/describe_registry.zig](schemas/describe_registry.zig) | `zig build example-schemas-describe-registry` |
| [schemas/list_schema_versions.zig](schemas/list_schema_versions.zig) | `zig build example-schemas-list-schema-versions` |
| [schemas/describe_schema.zig](schemas/describe_schema.zig) | `zig build example-schemas-describe-schema` |
| [schemas/list_schemas.zig](schemas/list_schemas.zig) | `zig build example-schemas-list-schemas` |
| [iot/list_things.zig](iot/list_things.zig) | `zig build example-iot-list-things` |
| [iot/describe_thing.zig](iot/describe_thing.zig) | `zig build example-iot-describe-thing` |
| [iot/list_thing_principals.zig](iot/list_thing_principals.zig) | `zig build example-iot-list-thing-principals` |
| [xray/get_groups.zig](xray/get_groups.zig) | `zig build example-xray-get-groups` |
| [xray/get_group.zig](xray/get_group.zig) | `zig build example-xray-get-group` |
| [xray/get_sampling_rules.zig](xray/get_sampling_rules.zig) | `zig build example-xray-get-sampling-rules` |
| [resourcegroups/list_groups.zig](resourcegroups/list_groups.zig) | `zig build example-resourcegroups-list-groups` |
| [resourcegroups/get_group.zig](resourcegroups/get_group.zig) | `zig build example-resourcegroups-get-group` |
| [resourcegroups/list_group_resources.zig](resourcegroups/list_group_resources.zig) | `zig build example-resourcegroups-list-group-resources` |
| [eks/list_clusters.zig](eks/list_clusters.zig) | `zig build example-eks-list-clusters` |
| [eks/describe_cluster.zig](eks/describe_cluster.zig) | `zig build example-eks-describe-cluster` |
| [eks/list_nodegroups.zig](eks/list_nodegroups.zig) | `zig build example-eks-list-nodegroups` |
| [batch/describe_job_queues.zig](batch/describe_job_queues.zig) | `zig build example-batch-describe-job-queues` |
| [batch/describe_compute_environments.zig](batch/describe_compute_environments.zig) | `zig build example-batch-describe-compute-environments` |
| [batch/describe_job_definitions.zig](batch/describe_job_definitions.zig) | `zig build example-batch-describe-job-definitions` |
| [appconfig/list_applications.zig](appconfig/list_applications.zig) | `zig build example-appconfig-list-applications` |
| [appconfig/list_environments.zig](appconfig/list_environments.zig) | `zig build example-appconfig-list-environments` |
| [appconfig/list_configuration_profiles.zig](appconfig/list_configuration_profiles.zig) | `zig build example-appconfig-list-configuration-profiles` |
| [autoscaling/describe_auto_scaling_groups.zig](autoscaling/describe_auto_scaling_groups.zig) | `zig build example-autoscaling-describe-auto-scaling-groups` |
| [autoscaling/describe_scheduled_actions.zig](autoscaling/describe_scheduled_actions.zig) | `zig build example-autoscaling-describe-scheduled-actions` |
| [autoscaling/describe_policies.zig](autoscaling/describe_policies.zig) | `zig build example-autoscaling-describe-policies` |
| [autoscaling/describe_scaling_activities.zig](autoscaling/describe_scaling_activities.zig) | `zig build example-autoscaling-describe-scaling-activities` |
| [elbv2/describe_load_balancers.zig](elbv2/describe_load_balancers.zig) | `zig build example-elbv2-describe-load-balancers` |
| [elbv2/describe_listeners.zig](elbv2/describe_listeners.zig) | `zig build example-elbv2-describe-listeners` |
| [elbv2/describe_target_health.zig](elbv2/describe_target_health.zig) | `zig build example-elbv2-describe-target-health` |
| [elbv2/describe_target_groups.zig](elbv2/describe_target_groups.zig) | `zig build example-elbv2-describe-target-groups` |
| [redshift/describe_clusters.zig](redshift/describe_clusters.zig) | `zig build example-redshift-describe-clusters` |
| [redshift/describe_cluster_parameter_groups.zig](redshift/describe_cluster_parameter_groups.zig) | `zig build example-redshift-describe-cluster-parameter-groups` |
| [redshift/describe_cluster_subnet_groups.zig](redshift/describe_cluster_subnet_groups.zig) | `zig build example-redshift-describe-cluster-subnet-groups` |
| [apigateway/get_rest_apis.zig](apigateway/get_rest_apis.zig) | `zig build example-apigateway-get-rest-apis` |
| [apigateway/get_rest_api.zig](apigateway/get_rest_api.zig) | `zig build example-apigateway-get-rest-api` |
| [apigateway/get_resources.zig](apigateway/get_resources.zig) | `zig build example-apigateway-get-resources` |
| [codeartifact/list_domains.zig](codeartifact/list_domains.zig) | `zig build example-codeartifact-list-domains` |
| [codeartifact/list_repositories_in_domain.zig](codeartifact/list_repositories_in_domain.zig) | `zig build example-codeartifact-list-repositories-in-domain` |
| [codeartifact/describe_repository.zig](codeartifact/describe_repository.zig) | `zig build example-codeartifact-describe-repository` |
| [dynamodbstreams/list_streams.zig](dynamodbstreams/list_streams.zig) | `zig build example-dynamodbstreams-list-streams` |
| [dynamodbstreams/get_shard_iterator.zig](dynamodbstreams/get_shard_iterator.zig) | `zig build example-dynamodbstreams-get-shard-iterator` |
| [dynamodbstreams/get_records.zig](dynamodbstreams/get_records.zig) | `zig build example-dynamodbstreams-get-records` |
| [dynamodbstreams/describe_stream.zig](dynamodbstreams/describe_stream.zig) | `zig build example-dynamodbstreams-describe-stream` |
| [kafka/list_kafka_versions.zig](kafka/list_kafka_versions.zig) | `zig build example-kafka-list-kafka-versions` |
| [kafka/list_configurations.zig](kafka/list_configurations.zig) | `zig build example-kafka-list-configurations` |
| [kafka/list_configuration_revisions.zig](kafka/list_configuration_revisions.zig) | `zig build example-kafka-list-configuration-revisions` |
| [kafka/describe_configuration_revision.zig](kafka/describe_configuration_revision.zig) | `zig build example-kafka-describe-configuration-revision` |
| [kafka/describe_configuration.zig](kafka/describe_configuration.zig) | `zig build example-kafka-describe-configuration` |
| [organizations/describe_organization.zig](organizations/describe_organization.zig) | `zig build example-organizations-describe-organization` |
| [account/get_account_information.zig](account/get_account_information.zig) | `zig build example-account-get-account-information` |
| [account/get_region_opt_status.zig](account/get_region_opt_status.zig) | `zig build example-account-get-region-opt-status` |
| [account/list_regions.zig](account/list_regions.zig) | `zig build example-account-list-regions` |
| [polly/describe_voices.zig](polly/describe_voices.zig) | `zig build example-polly-describe-voices` |
| [polly/list_lexicons.zig](polly/list_lexicons.zig) | `zig build example-polly-list-lexicons` |
| [guardduty/list_detectors.zig](guardduty/list_detectors.zig) | `zig build example-guardduty-list-detectors` |
| [guardduty/get_detector.zig](guardduty/get_detector.zig) | `zig build example-guardduty-get-detector` |
| [macie2/get_macie_session.zig](macie2/get_macie_session.zig) | `zig build example-macie2-get-macie-session` |
| [macie2/get_automated_discovery_configuration.zig](macie2/get_automated_discovery_configuration.zig) | `zig build example-macie2-get-automated-discovery-configuration` |
| [securityhub/describe_hub.zig](securityhub/describe_hub.zig) | `zig build example-securityhub-describe-hub` |
| [securityhub/describe_standards.zig](securityhub/describe_standards.zig) | `zig build example-securityhub-describe-standards` |
| [securityhub/get_enabled_standards.zig](securityhub/get_enabled_standards.zig) | `zig build example-securityhub-get-enabled-standards` |
| [accessanalyzer/list_analyzers.zig](accessanalyzer/list_analyzers.zig) | `zig build example-accessanalyzer-list-analyzers` |
| [accessanalyzer/get_analyzer.zig](accessanalyzer/get_analyzer.zig) | `zig build example-accessanalyzer-get-analyzer` |
| [resourceexplorer2/list_indexes.zig](resourceexplorer2/list_indexes.zig) | `zig build example-resourceexplorer2-list-indexes` |
| [resourceexplorer2/list_views.zig](resourceexplorer2/list_views.zig) | `zig build example-resourceexplorer2-list-views` |
| [resourceexplorer2/get_index.zig](resourceexplorer2/get_index.zig) | `zig build example-resourceexplorer2-get-index` |
| [computeoptimizer/get_enrollment_status.zig](computeoptimizer/get_enrollment_status.zig) | `zig build example-computeoptimizer-get-enrollment-status` |
| [computeoptimizer/get_recommendation_summaries.zig](computeoptimizer/get_recommendation_summaries.zig) | `zig build example-computeoptimizer-get-recommendation-summaries` |
| [savingsplans/describe_savings_plans.zig](savingsplans/describe_savings_plans.zig) | `zig build example-savingsplans-describe-savings-plans` |
| [savingsplans/describe_savings_plans_offerings.zig](savingsplans/describe_savings_plans_offerings.zig) | `zig build example-savingsplans-describe-savings-plans-offerings` |
| [sns/create_topic.zig](sns/create_topic.zig) | `zig build example-sns-create-topic` |
| [sns/get_topic_attributes.zig](sns/get_topic_attributes.zig) | `zig build example-sns-get-topic-attributes` |
| [sns/get_subscription_attributes.zig](sns/get_subscription_attributes.zig) | `zig build example-sns-get-subscription-attributes` |
| [sns/list_topics.zig](sns/list_topics.zig) | `zig build example-sns-list-topics` |
| [sns/publish.zig](sns/publish.zig) | `zig build example-sns-publish` |
| [sns/delete_topic.zig](sns/delete_topic.zig) | `zig build example-sns-delete-topic` |
| [sqs/create_queue.zig](sqs/create_queue.zig) | `zig build example-sqs-create-queue` |
| [sqs/create_fifo_queue.zig](sqs/create_fifo_queue.zig) | `zig build example-sqs-create-fifo-queue` |
| [sqs/delete_queue.zig](sqs/delete_queue.zig) | `zig build example-sqs-delete-queue` |
| [sqs/get_queue_url.zig](sqs/get_queue_url.zig) | `zig build example-sqs-get-queue-url` |
| [sqs/list_queue_tags.zig](sqs/list_queue_tags.zig) | `zig build example-sqs-list-queue-tags` |
| [sqs/tag_queue.zig](sqs/tag_queue.zig) | `zig build example-sqs-tag-queue` |
| [sqs/untag_queue.zig](sqs/untag_queue.zig) | `zig build example-sqs-untag-queue` |
| [sqs/list_dead_letter_source_queues.zig](sqs/list_dead_letter_source_queues.zig) | `zig build example-sqs-list-dead-letter-source-queues` |
| [sqs/list_queues.zig](sqs/list_queues.zig) | `zig build example-sqs-list-queues` |
| [sqs/get_queue_attributes.zig](sqs/get_queue_attributes.zig) | `zig build example-sqs-get-queue-attributes` |
| [sqs/send_message_batch.zig](sqs/send_message_batch.zig) | `zig build example-sqs-send-message-batch` |
| [sqs/send_message.zig](sqs/send_message.zig) | `zig build example-sqs-send-message` |
| [sqs/worker.zig](sqs/worker.zig) | `zig build example-sqs-worker` |
| [sqs/receive_message.zig](sqs/receive_message.zig) | `zig build example-sqs-receive-message` |
| [sqs/change_message_visibility.zig](sqs/change_message_visibility.zig) | `zig build example-sqs-change-message-visibility` |
| [sqs/delete_message_batch.zig](sqs/delete_message_batch.zig) | `zig build example-sqs-delete-message-batch` |
| [sqs/delete_message.zig](sqs/delete_message.zig) | `zig build example-sqs-delete-message` |
| [ssm/put_parameter.zig](ssm/put_parameter.zig) | `zig build example-ssm-put-parameter` |
| [ssm/delete_parameter.zig](ssm/delete_parameter.zig) | `zig build example-ssm-delete-parameter` |
| [ssm/describe_parameters.zig](ssm/describe_parameters.zig) | `zig build example-ssm-describe-parameters` |
| [ssm/list_parameter_tags.zig](ssm/list_parameter_tags.zig) | `zig build example-ssm-list-parameter-tags` |
| [ssm/get_parameters.zig](ssm/get_parameters.zig) | `zig build example-ssm-get-parameters` |
| [ssm/get_parameter_history.zig](ssm/get_parameter_history.zig) | `zig build example-ssm-get-parameter-history` |
| [ssm/get_parameter.zig](ssm/get_parameter.zig) | `zig build example-ssm-get-parameter` |
| [ssm/get_parameters_by_path.zig](ssm/get_parameters_by_path.zig) | `zig build example-ssm-get-parameters-by-path` |
| [sts/assume_role.zig](sts/assume_role.zig) | `zig build example-sts-assume-role` |
| [sts/error_details.zig](sts/error_details.zig) | `zig build example-sts-error-details` |
| [sts/get_caller_identity.zig](sts/get_caller_identity.zig) | `zig build example-sts-get-caller-identity` |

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
    std.debug.print("{s}\n", .{identity.account});
}
```
