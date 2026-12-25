# 작업별 안내

[English](RECIPES.md) · 한국어

각 안내는 예제 하나로 작은 독립 앱을 만듭니다. 저장소 루트에서 표시된 명령을 실행한 뒤 새 디렉터리에서 앱을 빌드하세요.

```sh
cd ../<앱>
zig build run
```

기본 실행은 사용법만 출력하고 요청을 보내지 않습니다. `zig build run -- --live`는 실제 요청을 보내므로 비용이 들거나 리소스가 변경·삭제될 수 있습니다. 먼저 `src/operation.zig`를 확인하고, 자격 증명 설정은 [AWS에 연결하기](README.ko.md#aws에-연결하기)를 참고하세요.

**서비스:** [accessanalyzer](#accessanalyzer) · [account](#account) · [acm](#acm) · [apigateway](#apigateway) · [apigatewayv2](#apigatewayv2) · [appconfig](#appconfig) · [athena](#athena) · [autoscaling](#autoscaling) · [autoscalingplans](#autoscalingplans) · [backup](#backup) · [batch](#batch) · [budgets](#budgets) · [cloudformation](#cloudformation) · [cloudfront](#cloudfront) · [cloudmap](#cloudmap) · [cloudtrail](#cloudtrail) · [cloudwatch](#cloudwatch) · [cloudwatchlogs](#cloudwatchlogs) · [codeartifact](#codeartifact) · [codebuild](#codebuild) · [codecommit](#codecommit) · [codeconnections](#codeconnections) · [cognito](#cognito) · [computeoptimizer](#computeoptimizer) · [config](#config) · [credentials](#credentials) · [directoryservice](#directoryservice) · [dynamodb](#dynamodb) · [dynamodbstreams](#dynamodbstreams) · [ec2](#ec2) · [ecr](#ecr) · [ecrpublic](#ecrpublic) · [ecs](#ecs) · [efs](#efs) · [eks](#eks) · [elasticache](#elasticache) · [elasticbeanstalk](#elasticbeanstalk) · [elbv2](#elbv2) · [eventbridge](#eventbridge) · [firehose](#firehose) · [glue](#glue) · [guardduty](#guardduty) · [iot](#iot) · [kafka](#kafka) · [kinesis](#kinesis) · [kinesisvideo](#kinesisvideo) · [kms](#kms) · [lambda](#lambda) · [macie2](#macie2) · [opensearch](#opensearch) · [organizations](#organizations) · [polly](#polly) · [rds](#rds) · [redshift](#redshift) · [resourceexplorer2](#resourceexplorer2) · [resourcegroups](#resourcegroups) · [route53](#route53) · [s3](#s3) · [savingsplans](#savingsplans) · [scheduler](#scheduler) · [schemas](#schemas) · [secretsmanager](#secretsmanager) · [securityhub](#securityhub) · [ses](#ses) · [sns](#sns) · [sqs](#sqs) · [ssm](#ssm) · [stepfunctions](#stepfunctions) · [xray](#xray)

## accessanalyzer

### IAM Access Analyzer 상태 확인

access-analyzer:ListAnalyzers와 access-analyzer:GetAnalyzer 권한을 부여하고 AWS_REGION을 지정하세요. 각 분석기를 이름으로 조회하고 ARN이 일치하면 유형과 상태를 출력합니다. ACTIVE는 분석기가 활성 상태라는 뜻이며 발견 항목 수는 별도로 확인해야 합니다.

```sh
python3 example/new_app.py accessanalyzer/get_analyzer ../analyzer-demo
```

## account

### 현재 계정의 활성 리전 확인

상용 AWS 계정에서 account:GetAccountInformation과 account:ListRegions 권한을 부여하세요. 계정 상태와 전체 페이지의 활성 리전 수를 출력하며 변경 진행 중인 리전은 집계에서 제외합니다. 단일 리전 예제에는 account:GetRegionOptStatus 권한이 필요합니다.

```sh
python3 example/new_app.py account/list_regions ../account-demo
```

## acm

### ACM 인증서 담당 팀 확인

acm:ListCertificates와 acm:ListTagsForCertificate 권한으로 기본 필터에 해당하는 인증서의 담당 팀을 조회합니다. team=demo를 설정하거나 삭제하는 예제에서는 ARN을 테스트 인증서의 값으로 교체하세요.

```sh
python3 example/new_app.py acm/list_tags_for_certificate ../acm-demo
```

## apigateway

### REST API 경로 목록 확인

REST API 및 리소스에 apigateway:GET 권한이 필요합니다. 엔드포인트 호출 없이 API별 리소스 경로와 개수를 표시합니다.

```sh
python3 example/new_app.py apigateway/get_resources ../rest-demo
```

## apigatewayv2

### API Gateway v2 배포 확인

리전의 API ID로 라우트와 스테이지를 각각 조회합니다. 라우트 목록은 현재 설정이며 각 스테이지에 배포된 버전과 다를 수 있습니다. /apis 및 하위 리소스에 apigateway:GET 권한이 필요합니다.

```sh
python3 example/new_app.py apigatewayv2/get_apis ../gateway-report
```

### API Gateway 라우트별 통합 대상 확인

API, 라우트, 통합 리소스에 apigateway:GET 권한이 필요합니다. 라우트 대상에서 통합 ID를 추출해 유형과 메서드를 표시합니다. 백엔드를 호출하거나 URI를 출력하지 않습니다.

```sh
python3 example/new_app.py apigatewayv2/get_integration ../apigatewayv2-demo
```

## appconfig

### AppConfig 환경과 프로필 확인

appconfig:ListApplications, appconfig:ListEnvironments, appconfig:ListConfigurationProfiles 권한으로 앱별 환경과 프로필을 조회합니다. 개별 예제에서는 abc1234를 앱 ID로 바꾸세요.

```sh
python3 example/new_app.py appconfig/list_applications ../appconfig-report
```

## athena

### Athena 저장 쿼리 확인

athena:ListWorkGroups, athena:ListNamedQueries, athena:BatchGetNamedQuery 권한으로 데이터베이스와 저장된 쿼리 이름, 미처리 ID를 확인합니다. 쿼리를 실행하거나 SQL을 출력하지 않습니다.

```sh
python3 example/new_app.py athena/list_named_queries ../athena-demo
```

### SQL 실행 없이 Athena 저장 쿼리 편집

수정 앱은 primary에 쿼리를 저장한 뒤 내용을 수정하고 SQL을 확인한 후 삭제합니다. athena:CreateNamedQuery, athena:UpdateNamedQuery, athena:GetNamedQuery, athena:DeleteNamedQuery 권한이 필요합니다. 별도 생성 예제는 쿼리를 남기고 ID를 출력합니다.

```sh
python3 example/new_app.py athena/update_named_query ../athena-demo
```

## autoscaling

### EC2 Auto Scaling 그룹 용량 확인

autoscaling:DescribeAutoScalingGroups, autoscaling:DescribePolicies, autoscaling:DescribeScalingActivities 권한으로 그룹별 목표 용량과 정책 및 활동 내역을 조회합니다.

```sh
python3 example/new_app.py autoscaling/describe_auto_scaling_groups ../autoscaling-report
```

### Auto Scaling 예약 작업 검토

그룹별 현재 희망 용량과 예약된 변경을 비교합니다. 지정된 용량만 출력합니다. autoscaling:DescribeAutoScalingGroups 및 autoscaling:DescribeScheduledActions 권한이 필요합니다.

```sh
python3 example/new_app.py autoscaling/describe_scheduled_actions ../autoscaling-demo
```

## autoscalingplans

### 플랜별 리소스 확인

조회 앱은 각 플랜의 이름과 버전을 사용해 리소스 상태를 조회합니다. 별도 생성 예제는 app=demo 태그와 ECS 클러스터 demo의 api 서비스를 가정합니다. 실제 생성 전 대상과 최소·최대 작업 수를 확인하세요. 용량 변경에 비용이 발생할 수 있습니다.

```sh
python3 example/new_app.py autoscalingplans/describe_scaling_plans ../scaling-report
```

## backup

### AWS Backup 저장소 확인

backup:ListBackupVaults와 backup:DescribeBackupVault 권한으로 저장소별 잠금 여부와 복구 지점 수를 확인합니다. null은 응답에 값이 없다는 뜻입니다.

```sh
python3 example/new_app.py backup/list_backup_vaults ../vault-report
```

## batch

### Batch 대기열별 컴퓨팅 환경 확인

batch:DescribeJobQueues와 batch:DescribeComputeEnvironments 권한으로 대기열별 컴퓨팅 환경 순서와 상태를 확인합니다.

```sh
python3 example/new_app.py batch/describe_job_queues ../batch-report
```

## budgets

### 월별 비용 예산 확인

앱은 STS에서 현재 계정 ID를 얻은 뒤 설정된 예산 한도와 실제 지출이 있으면 표시합니다. src/operation.zig의 zig-demo를 기존 예산 이름으로 바꾸고 위의 실제 호출 안내를 확인하세요.

```sh
python3 example/new_app.py budgets/describe_budget ../budget-report
```

## cloudformation

### CloudFormation 배포 상태 확인

src/operation.zig에서 zig-demo를 스택 이름으로 바꾸세요. 조회된 스택 ID로 리소스 상태를 끝까지 읽습니다. cloudformation:DescribeStacks와 cloudformation:ListStackResources 권한이 필요합니다.

```sh
python3 example/new_app.py cloudformation/describe_stacks ../cloudformation-report
```

### 스택 논리 ID로 배포 리소스 확인

src/operation.zig의 stack에 스택 이름 또는 ID를 지정하세요. 물리 ID, 갱신 시각과 상태 사유를 표시합니다. cloudformation:ListStackResources 및 cloudformation:DescribeStackResource 권한이 필요합니다.

```sh
python3 example/new_app.py cloudformation/describe_stack_resource ../cloudformation-demo
```

## cloudfront

### CloudFront 기본 캐시 정책 확인

배포의 기본 캐시 동작에서 정책 ID를 읽고 같은 ID는 한 번만 조회합니다. 경로별 캐시 동작은 제외됩니다. cloudfront:ListDistributions와 cloudfront:GetCachePolicy 권한이 필요합니다.

```sh
python3 example/new_app.py cloudfront/list_distributions ../cdn-report
```

### CloudFront 최근 캐시 무효화 확인

배포별 최근 캐시 무효화의 상태와 경로 개수를 표시합니다. cloudfront:ListDistributions, cloudfront:ListInvalidations, cloudfront:GetInvalidation 권한이 필요합니다.

```sh
python3 example/new_app.py cloudfront/get_invalidation ../cloudfront-demo
```

## cloudmap

### Cloud Map 등록 현황 확인

servicediscovery:ListNamespaces, servicediscovery:ListServices, servicediscovery:ListInstances 권한으로 상태와 무관하게 등록된 인스턴스 수를 집계합니다. 개별 예제에서는 서비스 ID를 교체하세요.

```sh
python3 example/new_app.py cloudmap/list_services ../cloudmap-demo
```

## cloudtrail

### CloudTrail 로깅 확인

cloudtrail:DescribeTrails, cloudtrail:GetTrailStatus, cloudtrail:GetEventSelectors 권한으로 현재 리전에서 생성한 추적의 로깅 상태와 전달 오류 여부, 선택기 수를 확인합니다. 이벤트 본문은 출력하지 않습니다.

```sh
python3 example/new_app.py cloudtrail/get_trail_status ../cloudtrail-demo
```

## cloudwatch

### CloudWatch 지표 경보 확인

Demo/Jobs 지표의 1분 최댓값을 감시하는 경보를 만들고 상태를 조회합니다. 경보 동작은 비활성화합니다. 같은 이름의 설정을 덮어쓰므로 실행 전 사용하지 않는 이름을 지정하세요. 경보에는 비용이 발생할 수 있습니다. 직접 만든 경보는 cloudwatch/delete_alarms로 정리하세요.

```sh
python3 example/new_app.py cloudwatch/put_metric_alarm ../cloudwatch-demo
```

### 대시보드별 위젯 수 확인

읽기 전용 보고서에 cloudwatch:ListDashboards와 cloudwatch:GetDashboard 권한이 필요합니다. put_dashboard와 delete_dashboards는 계정의 zig-demo 대시보드 전체를 덮어쓰거나 삭제하므로 테스트용 이름을 사용하세요.

```sh
python3 example/new_app.py cloudwatch/list_dashboards ../cloudwatch-demo
```

### 경보 작업 일시 중지 및 재개

테스트 전용 zig-demo-high-jobs 지표 경보를 사용하세요. 앱은 작업 중지 전후에 ActionsEnabled를 확인합니다. 알림이 중단될 수 있습니다. 원래 활성 상태였다면 점검 후 enable_alarm_actions로 재개하세요. cloudwatch:DescribeAlarms와 해당 작업의 cloudwatch:DisableAlarmActions 또는 cloudwatch:EnableAlarmActions 권한이 필요합니다.

```sh
python3 example/new_app.py cloudwatch/disable_alarm_actions ../cloudwatch-demo
```

## cloudwatchlogs

### CloudWatch Logs 목록 조회

그룹과 스트림의 다음 페이지를 각각 조회하며 이름만 출력합니다. src/operation.zig의 zig- 접두사를 앱에 맞게 바꾸세요. logs:DescribeLogGroups와 logs:DescribeLogStreams 권한이 필요합니다.

```sh
python3 example/new_app.py cloudwatchlogs/describe_log_groups ../cloudwatchlogs-demo
```

### CloudWatch Logs 보존 기간 확인

읽기 전용 앱은 zig-로 시작하는 그룹의 보존 기간과 스트림을 표시합니다. logs:DescribeLogGroups와 logs:DescribeLogStreams 권한이 필요합니다. 별도 쓰기 예제는 테스트 그룹 zig-demo에서 실행하세요. 7일이 지난 이벤트는 삭제될 수 있으며 정책을 해제하면 무기한 보관됩니다.

```sh
python3 example/new_app.py cloudwatchlogs/describe_log_groups ../cloudwatchlogs-demo
```

### 로그 그룹별 필터 확인

logs:DescribeLogGroups, logs:DescribeMetricFilters, logs:DescribeSubscriptionFilters 권한으로 그룹별 지표와 구독 대상을 확인합니다. 별도 TestMetricFilter 예제는 가상 메시지만 전송합니다.

```sh
python3 example/new_app.py cloudwatchlogs/describe_metric_filters ../cloudwatchlogs-demo
```

### 로그 스트림 전체 오류 집계

src/operation.zig에서 logGroupName과 filterPattern을 설정하세요. 기본값은 zig-demo 전체의 ERROR 건수이며 메시지는 출력하지 않습니다. startTime과 endTime을 Unix 밀리초로 지정해 범위를 좁힐 수 있습니다. logs:FilterLogEvents 권한이 필요합니다.

```sh
python3 example/new_app.py cloudwatchlogs/filter_log_events ../cloudwatchlogs-demo
```

## codeartifact

### CodeArtifact 업스트림 저장소 확인

도메인 소유자와 저장소 이름을 이용해 업스트림을 조회합니다. codeartifact:ListDomains, codeartifact:ListRepositoriesInDomain, codeartifact:DescribeRepository 권한이 필요합니다.

```sh
python3 example/new_app.py codeartifact/describe_repository ../artifact-demo
```

## codebuild

### CodeBuild 결과 확인

읽기 전용 보고서에 codebuild:ListProjects, codebuild:ListBuildsForProject, codebuild:BatchGetBuilds 권한이 필요합니다. 별도 start_build 예제는 zig-demo 빌드를 실행하며 비용이 발생할 수 있습니다.

```sh
python3 example/new_app.py codebuild/list_builds_for_project ../codebuild-demo
```

### 프로젝트별 빌드 결과 집계

codebuild:ListBuilds와 codebuild:BatchGetBuilds 권한이 필요합니다. 전체 페이지에서 프로젝트 및 상태별 빌드 건수를 집계하고 누락 ID 수를 따로 표시합니다.

```sh
python3 example/new_app.py codebuild/list_builds ../codebuild-demo
```

## codecommit

### CodeCommit 브랜치별 최신 커밋 확인

codecommit:ListRepositories, codecommit:ListBranches, codecommit:GetBranch, codecommit:GetCommit 권한으로 저장소별 브랜치의 최신 커밋 ID와 부모 수를 조회합니다. 개별 예제에서는 zig-source와 main을 교체하세요.

```sh
python3 example/new_app.py codecommit/list_branches ../codecommit-demo
```

### CodeCommit 기본 브랜치 점검

codecommit:ListRepositories와 codecommit:BatchGetRepositories 권한이 필요합니다. 저장소를 25개씩 조회해 기본 브랜치와 누락된 이름, 개별 오류를 표시합니다. 조회 실패 시 IncompleteInventory로 종료합니다.

```sh
python3 example/new_app.py codecommit/batch_get_repositories ../codecommit-demo
```

## codeconnections

### GitHub 연결 상태 조회

선택한 리전의 GitHub 연결 이름과 상태, ARN을 조회합니다. 새 연결은 AWS 콘솔에서 공급자 인증을 완료하기 전까지 PENDING 상태일 수 있습니다.

```sh
python3 example/new_app.py codeconnections/list_connections ../connection-report
```

## cognito

### Cognito 앱 클라이언트 확인

cognito-idp:ListUserPools, cognito-idp:ListUserPoolClients, cognito-idp:DescribeUserPoolClient 권한으로 앱 설정을 조회합니다. 비밀 값은 출력하지 않으며 null은 응답에 설정이 없다는 뜻입니다. 개별 예제에서는 풀과 클라이언트 ID를 교체하세요.

```sh
python3 example/new_app.py cognito/list_user_pool_clients ../cognito-demo
```

## computeoptimizer

### Compute Optimizer 권장 사항 확인

compute-optimizer:GetEnrollmentStatus와 compute-optimizer:GetRecommendationSummaries 권한이 필요합니다. 등록 상태가 Active인 경우 전체 페이지의 계정 ID와 리소스 유형별 권장 사항 수를 출력합니다. 등록 설정은 변경하지 않습니다.

```sh
python3 example/new_app.py computeoptimizer/get_recommendation_summaries ../computeoptimizer-demo
```

## config

### AWS Config 기록 상태 확인

config:DescribeConfigurationRecorders, config:DescribeConfigurationRecorderStatus, config:DescribeDeliveryChannels 권한으로 레코더 이름별 작동 상태를 확인하고 리전의 전송 대상을 별도로 표시합니다.

```sh
python3 example/new_app.py config/describe_configuration_recorders ../config-demo
```

## credentials

### 정적 프로필 로컬 확인

zig build example-credentials-shared-profile은 로컬 예제만 사용합니다. 앱에서는 aws.SharedProfile.load에 .{ .env = init.environ_map }을 전달하고 profile.config()로 Client.initConfigured를 호출하세요. 클라이언트를 먼저 해제하세요. AWS_PROFILE이 없으면 default를 선택합니다. 명시 경로, AWS_CONFIG_FILE 및 AWS_SHARED_CREDENTIALS_FILE, ~/.aws 순으로 찾습니다. 리전은 명시값, AWS_REGION, AWS_DEFAULT_REGION, 파일 순입니다. credentials 파일 키 세트를 우선하며 파일당 1 MiB 미만만 지원합니다. 외부 프로세스, 역할 및 SSO 프로필은 거부합니다.

생성된 앱에서 zig build run -- --live 는 선택한 정적 프로필을 읽고 리전만 표시합니다. 네트워크 요청은 없습니다.

```sh
python3 example/new_app.py credentials/shared_profile ../credentials-demo
```

## directoryservice

### 디렉터리별 로그 구독 수 확인

디렉터리 목록에서 얻은 ID로 각 로그 구독을 끝까지 조회합니다. ds:DescribeDirectories와 ds:ListLogSubscriptions 권한이 필요합니다.

```sh
python3 example/new_app.py directoryservice/describe_directories ../directory-report
```

## dynamodb

### DynamoDB 주문 저장

문자열 파티션 키와 숫자 정렬 키로 zig-order-demo를 생성합니다. ACTIVE 상태를 기다려 주문을 조건부로 저장하고 강력한 일관성으로 읽어 확인합니다. 실행 후에도 테이블이 남아 비용이 발생할 수 있습니다. 직접 만든 테이블인지 확인한 뒤 dynamodb/delete_table로 정리하세요.

```sh
python3 example/new_app.py dynamodb/create_table ../dynamodb-demo
```

### DynamoDB 보존 정책 확인

Example을 대상 테이블명으로 바꾸고 DescribeTable, DescribeTimeToLive, DescribeContinuousBackups 권한을 부여하세요. 보고서는 읽기 전용입니다. 별도 update_time_to_live 예제는 expiresAt(숫자형 Unix 초)에 따라 항목을 자동 삭제하므로 테스트 테이블에서만 실행하세요.

```sh
python3 example/new_app.py dynamodb/describe_continuous_backups ../dynamodb-demo
```

### DynamoDB 백업 확인

Example을 테이블명으로 교체하고 dynamodb:ListBackups와 dynamodb:DescribeBackup 권한으로 상태와 용량을 조회하세요. 별도 create_backup 예제는 비동기 백업을 시작하며 보관 비용이 발생할 수 있습니다.

```sh
python3 example/new_app.py dynamodb/list_backups ../dynamodb-demo
```

### 주문 항목 일괄 조회 및 미처리 키 재시도

create_table 예제의 zig-order-demo 테이블을 사용하거나 src/operation.zig의 테이블과 키를 바꾸세요. dynamodb:BatchGetItem 권한이 필요합니다. 미처리 키만 100, 200, 400ms 간격으로 재시도하고 처리가 끝나면 누락 건수를 표시합니다.

```sh
python3 example/new_app.py dynamodb/batch_get_item ../dynamodb-demo
```

### 테스트 항목 조건부 변경

문자열 파티션 키 pk만 있는 테스트 테이블에 dynamodb:PutItem, GetItem, UpdateItem, DeleteItem 권한을 부여하세요. 기본 실행 후 zig build run -- --live Example demo-42 로 실행하세요. 기존 키는 거부하고 강력한 일관성으로 읽어 앱이 변경한 항목만 삭제합니다. 중단 시 항목이 남을 수 있으므로 충돌하면 먼저 해당 키를 확인하세요.

```sh
python3 example/new_app.py dynamodb/crud ../dynamodb-demo
```

## dynamodbstreams

### DynamoDB 스트림별 샤드 집계

스트림과 샤드를 끝까지 조회해 레코드를 읽지 않고 테이블, 상태, 뷰 유형, 샤드 수를 표시합니다. dynamodb:ListStreams와 dynamodb:DescribeStream 권한이 필요합니다.

```sh
python3 example/new_app.py dynamodbstreams/describe_stream ../streams-demo
```

### DynamoDB 변경 이벤트 집계

src/operation.zig에서 테이블 이름을 지정하세요. 샤드당 최대 세 페이지를 읽고 항목 내용 없이 건수를 표시합니다. 처리 후 스트림과 샤드별 시퀀스 번호를 저장하고 AFTER_SEQUENCE_NUMBER로 재개하세요. dynamodb:ListStreams, dynamodb:DescribeStream, dynamodb:GetShardIterator, dynamodb:GetRecords 권한이 필요합니다.

```sh
python3 example/new_app.py dynamodbstreams/get_records ../dynamodbstreams-demo
```

## ec2

### 서브넷별 가용 주소 확인

ec2:DescribeVpcs와 ec2:DescribeSubnets 권한으로 VPC별 서브넷의 가용 IPv4 주소 수를 합산합니다. 서브넷에 할당되지 않은 VPC 주소 범위는 제외합니다.

```sh
python3 example/new_app.py ec2/describe_vpcs ../ec2-demo
```

### VPC별 보안 그룹 집계

ec2:DescribeVpcs와 ec2:DescribeSecurityGroups 권한이 필요합니다. 각 VPC ID로 필터링하여 보안 그룹 이름과 ID를 표시하고 전체 페이지의 그룹 수를 집계합니다.

```sh
python3 example/new_app.py ec2/describe_security_groups ../ec2-demo
```

### 설정한 리전의 가용 영역 상태 확인

ec2:DescribeRegions와 ec2:DescribeAvailabilityZones 권한이 필요합니다. 활성 리전 목록에서 AWS_REGION을 찾고 가용 영역 이름과 ID, 상태를 출력합니다. 계정 간 비교에는 ID를 사용하세요.

```sh
python3 example/new_app.py ec2/describe_availability_zones ../ec2-demo
```

### 기본 경로와 인터넷 게이트웨이 연결 확인

ec2:DescribeRouteTables와 ec2:DescribeInternetGateways 권한이 필요합니다. IPv4와 IPv6 기본 경로를 게이트웨이 ID와 VPC로 대조합니다. NAT 경로도 유효할 수 있으며 이 결과만으로 외부 접근 가능 여부를 판단할 수 없습니다.

```sh
python3 example/new_app.py ec2/describe_route_tables ../ec2-demo
```

## ecr

### ECR 이미지 태그와 검사 규칙 확인

ecr:GetRegistryScanningConfiguration, ecr:DescribeRepositories, ecr:DescribeImages 권한으로 검사 규칙과 이미지 태그를 조회합니다. 취약점 검사를 시작하거나 검사 결과를 조회하지 않습니다.

```sh
python3 example/new_app.py ecr/get_registry_scanning_configuration ../ecr-demo
```

### ECR 저장소 소유자 태그 점검

저장소에서 owner 태그가 없거나 비어 있는 ARN을 표시합니다. ecr:DescribeRepositories 및 ecr:ListTagsForResource 권한이 필요합니다. 쓰기 예제는 zig-demo의 owner를 변경하거나 삭제하므로 테스트 리소스에서 실행하세요.

```sh
python3 example/new_app.py ecr/list_tags_for_resource ../ecr-demo
```

## ecrpublic

### ECR Public 이미지 조회

리전은 us-east-1로 설정하세요. 조회 앱은 공개 리포지토리의 이름과 레지스트리 ID로 이미지 다이제스트와 태그 수를 조회합니다. ecr-public:DescribeRepositories와 ecr-public:DescribeImages 권한이 필요합니다. 공개 리포지토리에 올린 이미지는 누구나 받을 수 있습니다.

```sh
python3 example/new_app.py ecrpublic/describe_repositories ../public-images
```

## ecs

### ECS 서비스별 태스크 확인

ecs:ListClusters, ecs:ListServices, ecs:DescribeServices, ecs:ListTasks 권한으로 서비스별 실행 수와 목표 수를 비교합니다. 클러스터 합계에는 목표 상태가 RUNNING인 독립 태스크도 포함됩니다.

```sh
python3 example/new_app.py ecs/list_services ../ecs-demo
```

### ECS 클러스터 소유자 태그 점검

클러스터에서 owner 태그가 없거나 비어 있는 ARN을 표시합니다. ecs:ListClusters 및 ecs:ListTagsForResource 권한이 필요합니다. 쓰기 예제는 zig-demo의 owner를 변경하거나 삭제하므로 테스트 리소스에서 실행하세요.

```sh
python3 example/new_app.py ecs/list_tags_for_resource ../ecs-demo
```

## efs

### EFS 사용량 확인

elasticfilesystem 서비스의 DescribeFileSystems, DescribeMountTargets, DescribeAccessPoints 권한으로 파일 시스템별 사용량과 연결 구성을 확인합니다.

```sh
python3 example/new_app.py efs/describe_file_systems ../efs-report
```

## eks

### EKS 관리형 노드 그룹 확인

eks:ListClusters, eks:DescribeCluster, eks:ListNodegroups 권한으로 클러스터별 Kubernetes 버전과 관리형 노드 그룹을 조회합니다.

```sh
python3 example/new_app.py eks/list_clusters ../eks-report
```

## elasticache

### ElastiCache 상태 확인

복제 그룹을 ID로 찾아 클러스터와 그룹 상태를 함께 표시합니다. 단독 클러스터도 조회합니다. elasticache:DescribeCacheClusters와 elasticache:DescribeReplicationGroups 권한이 필요합니다.

```sh
python3 example/new_app.py elasticache/describe_cache_clusters ../elasticache-report
```

### ElastiCache 수정 가능 설정 집계

노드 유형별 설정을 제외하고 그룹별로 수정 가능한 공통 파라미터 수를 표시합니다. elasticache:DescribeCacheParameterGroups 및 elasticache:DescribeCacheParameters 권한이 필요합니다.

```sh
python3 example/new_app.py elasticache/describe_cache_parameters ../elasticache-demo
```

## elasticbeanstalk

### Elastic Beanstalk 배포 확인

애플리케이션별로 버전 레이블을 대조해 환경과 버전 상태를 표시합니다. elasticbeanstalk:DescribeApplications, elasticbeanstalk:DescribeApplicationVersions, elasticbeanstalk:DescribeEnvironments 권한이 필요합니다.

```sh
python3 example/new_app.py elasticbeanstalk/describe_applications ../elasticbeanstalk-report
```

### 환경별 배포 파일 형식 확인

환경별 솔루션 스택 이름을 리전 목록과 비교해 허용되는 배포 파일 형식을 표시합니다. elasticbeanstalk:ListAvailableSolutionStacks와 elasticbeanstalk:DescribeEnvironments 권한이 필요합니다.

```sh
python3 example/new_app.py elasticbeanstalk/list_available_solution_stacks ../elasticbeanstalk-demo
```

## elbv2

### 로드 밸런서 설정 확인

elasticloadbalancing:DescribeLoadBalancers, elasticloadbalancing:DescribeListeners, elasticloadbalancing:DescribeTargetGroups 권한으로 로드 밸런서별 리스너 포트와 대상 그룹을 조회합니다.

```sh
python3 example/new_app.py elbv2/describe_load_balancers ../elbv2-report
```

### 대상 그룹별 상태 확인

elasticloadbalancing:DescribeTargetGroups와 elasticloadbalancing:DescribeTargetHealth 권한이 필요합니다. 그룹별 정상 대상 수와 나머지 대상의 상태 및 사유를 표시합니다.

```sh
python3 example/new_app.py elbv2/describe_target_health ../elbv2-demo
```

## eventbridge

### EventBridge 규칙별 대상 확인

기본 버스에서 zig-demo-로 시작하는 규칙을 조회하고 입력 내용을 출력하지 않고 대상 수만 집계합니다. events:ListRules와 events:ListTargetsByRule 권한이 필요합니다. 별도 put_rule 예제는 비활성 규칙을 만들며 이름이 같으면 설정을 덮어씁니다.

```sh
python3 example/new_app.py eventbridge/list_rules ../eventbridge-demo
```

### SQS 큐를 대상으로 하는 규칙 검색

src/operation.zig에서 큐 이름을 지정하세요. 큐 ARN으로 모든 버스에서 비활성 규칙까지 검색합니다. sqs:GetQueueUrl, sqs:GetQueueAttributes, events:ListEventBuses, events:ListRuleNamesByTarget 권한이 필요합니다.

```sh
python3 example/new_app.py eventbridge/list_rule_names_by_target ../eventbridge-demo
```

## firehose

### Firehose 소유자 누락 확인

owner 태그가 없거나 비어 있는 전송 스트림을 표시합니다. firehose:ListDeliveryStreams와 firehose:ListTagsForDeliveryStream 권한이 필요합니다. 쓰기 예제는 zig-demo의 owner를 변경하거나 삭제하므로 테스트용 스트림을 사용하세요.

```sh
python3 example/new_app.py firehose/list_tags_for_delivery_stream ../firehose-demo
```

### 결제 이벤트 일괄 전송

firehose:PutRecordBatch 권한으로 테스트 스트림 zig-demo에 줄바꿈으로 구분된 JSON 두 건을 전송합니다. 응답 인덱스로 입력을 찾아 일시적으로 실패한 항목만 재시도하세요. 수락 후 최종 목적지 도착 여부는 별도로 확인하세요.

```sh
python3 example/new_app.py firehose/put_record_batch ../firehose-demo
```

## glue

### Glue 카탈로그 테이블 확인

glue:GetDatabases, glue:GetTables, glue:GetPartitions 권한으로 파티션 키를 제외한 데이터 열 수와 전체 파티션 수를 조회합니다. 파티션 값은 출력하지 않습니다.

```sh
python3 example/new_app.py glue/get_tables ../glue-demo
```

### Glue 테이블 스키마 이력 확인

src/operation.zig에서 db를 지정하세요. 각 테이블의 과거 버전까지 조회해 열과 파티션 키 개수를 표시합니다. glue:GetTables와 glue:GetTableVersions 권한이 필요합니다.

```sh
python3 example/new_app.py glue/get_table_versions ../glue-demo
```

## guardduty

### 선택한 리전의 GuardDuty 상태 확인

guardduty:ListDetectors와 guardduty:GetDetector 권한을 부여하고 AWS_REGION을 지정하세요. 조회한 각 탐지기의 상태와 결과 게시 주기를 출력하며 탐지기가 없는 경우와 비활성 상태를 구분합니다.

```sh
python3 example/new_app.py guardduty/get_detector ../guard-demo
```

## iot

### IoT 기기별 연결 현황 확인

iot:ListThings와 iot:ListThingPrincipals 권한으로 기기별 버전과 인증 주체 수를 조회합니다.

```sh
python3 example/new_app.py iot/list_things ../iot-report
```

## kafka

### Amazon MSK 구성 확인

구성 ARN으로 최신 리비전과 연결된 Kafka 버전을 조회합니다. kafka:ListConfigurations와 kafka:DescribeConfiguration 권한이 필요합니다.

```sh
python3 example/new_app.py kafka/describe_configuration ../msk-demo
```

### 브로커 설정 크기 확인

kafka:ListConfigurations와 kafka:DescribeConfigurationRevision 권한으로 각 최신 버전의 설정 내용을 출력하지 않고 디코딩 후 크기를 표시합니다. 전체 이력은 kafka:ListConfigurationRevisions 권한을 추가하고 list_configuration_revisions를 실행하세요.

```sh
python3 example/new_app.py kafka/describe_configuration_revision ../kafka-demo
```

## kinesis

### Kinesis 보존 기간 확인

kinesis:ListStreams와 kinesis:DescribeStreamSummary 권한으로 모든 페이지를 순회하며 레코드를 읽지 않고 스트림별 열린 샤드 수와 보존 시간을 확인합니다.

```sh
python3 example/new_app.py kinesis/list_streams ../kinesis-demo
```

### Kinesis 스트림별 태그 수 확인

스트림과 태그를 끝까지 조회해 값은 출력하지 않고 개수만 표시합니다. 실행 권한은 kinesis:ListStreams와 kinesis:ListTagsForStream입니다. 별도 쓰기 예제는 zig-demo의 demo-owner를 덮어쓰거나 삭제하므로 테스트용 스트림을 사용하세요.

```sh
python3 example/new_app.py kinesis/list_tags_for_stream ../kinesis-demo
```

### 센서 측정값 일괄 전송

실행 시 kinesis:PutRecords 권한으로 테스트 스트림 zig-demo에 측정값 두 개를 씁니다. 원본 바이트를 전달하고 응답 순서로 입력과 연결해 일시적으로 실패한 항목만 재시도하세요.

```sh
python3 example/new_app.py kinesis/put_records ../kinesis-demo
```

### Kinesis 스트림 소비자 확인

zig-demo의 ARN을 조회하고 각 소비자의 상태를 확인합니다. kinesis:DescribeStreamSummary, kinesis:ListStreamConsumers, kinesis:DescribeStreamConsumer 권한이 필요합니다. 등록 시 비용이 발생할 수 있고 해제하면 읽기가 중단됩니다. 쓰기 예제는 테스트 전용 스트림과 zig-worker 소비자에서만 사용하세요.

```sh
python3 example/new_app.py kinesis/describe_stream_consumer ../kinesis-demo
```

## kinesisvideo

### 비디오 스트림 보존 시간 확인

kinesisvideo:ListStreams와 kinesisvideo:GetDataEndpoint 권한으로 보존 시간과 활성 스트림의 GET_MEDIA 주소를 확인합니다. 영상은 다운로드하지 않습니다.

```sh
python3 example/new_app.py kinesisvideo/list_streams ../video-report
```

### 소유자 없는 비디오 스트림 보존 기간 점검

kinesisvideo:ListStreams와 kinesisvideo:ListTagsForStream 권한이 필요합니다. owner 태그가 없거나 비어 있는 스트림의 보존 시간을 표시합니다. 쓰기 예제는 zig-demo의 owner를 덮어쓰거나 삭제하므로 테스트 스트림을 사용하세요.

```sh
python3 example/new_app.py kinesisvideo/list_tags_for_stream ../kinesisvideo-demo
```

## kms

### KMS 키와 별칭 확인

kms:ListKeys, kms:DescribeKey, kms:ListAliases 권한으로 리전별 키 상태와 용도, 별칭을 조회합니다. 단일 키 예제에서는 alias/zig-demo를 실제 별칭으로 바꾸세요.

```sh
python3 example/new_app.py kms/list_keys ../kms-demo
```

### 별칭으로 키 자동 교체 확인

src/operation.zig에 대칭 KMS 키의 별칭을 지정하세요. 키 ARN을 조회한 뒤 설정 변경 없이 자동 교체 여부와 일정을 표시합니다. kms:DescribeKey와 kms:GetKeyRotationStatus 권한이 필요합니다.

```sh
python3 example/new_app.py kms/get_key_rotation_status ../kms-demo
```

### 키 소유자와 자동 교체 확인

alias/zig-demo에 고객 관리형 대칭 암호화 테스트 키를 연결하세요. 조회 앱에는 kms:DescribeKey, kms:ListResourceTags, kms:GetKeyRotationStatus 권한이 필요합니다. 쓰기 예제는 kms:TagResource 또는 kms:UntagResource로 demo-owner를 덮어쓰거나 삭제합니다. 태그 변경은 접근 권한에 영향을 줄 수 있습니다.

```sh
python3 example/new_app.py kms/list_resource_tags ../kms-demo
```

### KMS 암호화와 복호화

앱은 같은 문맥으로 암호화한 뒤 복호화하고 원문과 비교합니다. src/operation.zig에서 키 ARN을 같은 리전의 대칭 키로 교체하세요. kms:Encrypt와 kms:Decrypt 권한이 필요합니다. 문맥에 민감한 값을 넣지 마세요.

```sh
python3 example/new_app.py kms/encrypt ../kms-demo
```

## lambda

### Lambda 배포 확인

src/operation.zig에서 함수 이름을 바꾸세요. lambda:ListVersionsByFunction과 lambda:ListAliases 권한으로 버전별 런타임을 별칭에 연결합니다. 기본 버전만 표시하며 가중치 기반 트래픽 비율은 제외합니다.

```sh
python3 example/new_app.py lambda/list_aliases ../lambda-demo
```

### Lambda 함수 담당 팀 확인

lambda:ListFunctions와 lambda:ListTags 권한으로 모든 함수의 team 태그를 확인합니다. 별도 쓰기 예제는 zig-demo의 team 값을 덮어쓰거나 삭제하므로 테스트 함수에서 실행하세요.

```sh
python3 example/new_app.py lambda/list_tags ../lambda-demo
```

### Lambda 이벤트 소스 점검

lambda:ListEventSourceMappings와 lambda:GetEventSourceMapping 권한이 필요합니다. 함수를 호출하지 않고 매핑 ID로 이벤트 소스와 함수 ARN, 상태, 배치 설정을 조회합니다.

```sh
python3 example/new_app.py lambda/get_event_source_mapping ../lambda-demo
```

## macie2

### 자동 민감 데이터 검색 설정 확인

Macie를 사용하는 리전을 선택하고 macie2:GetMacieSession과 macie2:GetAutomatedDiscoveryConfiguration 권한을 부여하세요. 세션과 자동 검색 설정을 조직 구성원 정책과 구분해 출력합니다. 개별 버킷의 검사 여부는 별도로 확인하세요.

```sh
python3 example/new_app.py macie2/get_automated_discovery_configuration ../macie-demo
```

## opensearch

### OpenSearch 도메인 현황 확인

es:ListDomainNames와 es:DescribeDomain 권한으로 리전 내 각 도메인의 엔진 버전과 데이터 노드 수, 유형을 조회합니다.

```sh
python3 example/new_app.py opensearch/list_domain_names ../search-report
```

## organizations

### 조직 관리 계정 여부 확인

상용 AWS 파티션의 조직 소속 계정에 organizations:DescribeOrganization 권한이 필요합니다. 앱은 STS 호출자와 관리 계정을 비교하고 계정 번호와 이메일은 출력하지 않습니다. 결과는 관리자 권한 보유 여부를 의미하지 않습니다.

```sh
python3 example/new_app.py organizations/describe_organization ../org-demo
```

## polly

### Polly 한국어 음성과 발음 사전 찾기

polly:DescribeVoices와 polly:ListLexicons 권한이 필요합니다. src/operation.zig의 language를 바꾸면 다른 언어의 음성 ID와 지원 엔진, 발음 사전도 확인할 수 있습니다. 음성 합성 요청은 보내지 않습니다.

```sh
python3 example/new_app.py polly/describe_voices ../polly-demo
```

## rds

### RDS 인스턴스별 스냅샷 수 조회

각 인스턴스 ID로 스냅샷을 끝까지 조회합니다. 클러스터 스냅샷은 집계에서 제외됩니다. rds:DescribeDBInstances와 rds:DescribeDBSnapshots 권한이 필요합니다.

```sh
python3 example/new_app.py rds/describe_db_instances ../snapshot-report
```

### RDS 사용자 설정 확인

rds:DescribeDBParameterGroups와 rds:DescribeDBParameters 권한으로 그룹별 사용자 설정 이름과 적용 유형을 확인합니다. 설정값은 출력하지 않습니다.

```sh
python3 example/new_app.py rds/describe_db_parameter_groups ../rds-demo
```

### 데이터베이스 네트워크 여유 확인

rds:DescribeDBSubnetGroups와 ec2:DescribeSubnets 권한을 부여하세요. 그룹별 VPC의 서브넷과 가용 영역, 남은 IPv4 주소 수를 출력합니다. listed member=true인 행만 RDS에서 반환한 그룹 구성원 ID와 일치합니다.

```sh
python3 example/new_app.py rds/describe_db_subnet_groups ../rds-demo
```

### PostgreSQL 버전별 파라미터 그룹 찾기

rds:DescribeDBEngineVersions와 rds:DescribeDBParameterGroups 권한이 필요합니다. src/operation.zig에서 engine을 지정하면 모든 페이지에서 버전별 패밀리와 일치하는 기존 그룹 수를 집계합니다. 개별 설정이나 업그레이드 가능 여부는 별도 확인이 필요합니다.

```sh
python3 example/new_app.py rds/describe_db_engine_versions ../rds-demo
```

## redshift

### Redshift 클러스터별 VPC 확인

클러스터의 서브넷 그룹으로 VPC를 조회해 노드 유형, 상태와 함께 출력합니다. redshift:DescribeClusters와 redshift:DescribeClusterSubnetGroups 권한이 필요합니다.

```sh
python3 example/new_app.py redshift/describe_clusters ../redshift-demo
```

## resourceexplorer2

### Resource Explorer 리전별 인덱스 확인

resource-explorer-2:ListIndexes, resource-explorer-2:GetIndex, resource-explorer-2:ListViews 권한이 필요합니다. 앱은 AWS_REGION에 해당하는 인덱스의 ARN을 대조하고 활성 상태일 때만 뷰 ARN을 조회합니다.

```sh
python3 example/new_app.py resourceexplorer2/get_index ../explorer-demo
```

## resourcegroups

### 그룹별 리소스 집계

resource-groups:ListGroups와 resource-groups:ListGroupResources 권한으로 그룹별 리소스 수를 유형별로 집계합니다. 쿼리 오류가 있으면 집계를 중단합니다.

```sh
python3 example/new_app.py resourcegroups/list_groups ../group-report
```

## route53

### Route 53 레코드 확인

각 호스팅 영역의 레코드 이름과 유형을 출력합니다. route53:ListHostedZones와 route53:ListResourceRecordSets 권한이 필요합니다. 레코드 이름에 내부 호스트 이름이 포함될 수 있으니 출력 공유에 주의하세요.

```sh
python3 example/new_app.py route53/list_hosted_zones ../dns-report
```

### 호스팅 영역 소유자 점검

route53:ListHostedZones와 route53:ListTagsForResource 권한이 필요합니다. 태그 값은 출력하지 않고 owner 태그가 없거나 비어 있는 영역을 표시합니다.

```sh
python3 example/new_app.py route53/list_tags_for_resource ../route53-demo
```

## s3

### S3 버킷 버전 관리 확인

AWS_REGION의 일반 버킷을 조회하고 각 버킷의 버전 관리 상태를 표시합니다. s3:ListAllMyBuckets와 s3:GetBucketVersioning 권한이 필요합니다. 버전 관리를 사용한 적 없는 버킷과 일시 중지한 버킷을 구분합니다.

```sh
python3 example/new_app.py s3/list_buckets ../s3-demo
```

### S3 태그 지정 현황 확인

examplebucket과 demo/를 대상 버킷과 작은 접두사로 교체하세요. s3:GetBucketTagging, s3:ListBucket, s3:GetObjectTagging 권한이 필요합니다. 객체마다 태그 요청을 한 번 보내고 개수만 출력합니다.

```sh
python3 example/new_app.py s3/get_bucket_tagging ../s3-demo
```

### S3 파일 왕복 검증

AWS_REGION의 버전 관리가 없는 테스트 버킷에서 zig-roundtrip/*에 s3:PutObject, s3:GetObject, s3:DeleteObject를 허용하세요. 아래 기본 실행 후 zig build run -- --live 버킷 입력경로 새출력경로 로 실행하세요. 8 MiB 미만 파일을 메모리에 읽어 바이트별로 비교하고 임시 객체를 삭제합니다. 중단 시 출력한 키를 확인하세요. 버전 관리 버킷에서는 이전 버전이 남을 수 있습니다.

```sh
python3 example/new_app.py s3/file_roundtrip ../s3-demo
```

## savingsplans

### Savings Plans 상품별 활성 계약 확인

savingsplans:DescribeSavingsPlans와 savingsplans:DescribeSavingsPlansOfferings 권한이 필요합니다. 앱은 상품 ID별 활성 계약 수와 목록에서 찾지 못한 계약 수를 출력합니다. 상용 글로벌 엔드포인트에서 조회만 수행합니다.

```sh
python3 example/new_app.py savingsplans/describe_savings_plans_offerings ../savingsplans-demo
```

## scheduler

### 그룹별 일정 확인

scheduler:ListScheduleGroups와 scheduler:ListSchedules 권한으로 그룹별 일정과 활성화 상태를 조회합니다.

```sh
python3 example/new_app.py scheduler/list_schedule_groups ../schedule-report
```

### 그룹별 일정과 전송 대상 확인

scheduler:ListScheduleGroups, scheduler:ListSchedules, scheduler:GetSchedule 권한이 필요합니다. 대상에 전달되는 데이터는 출력하지 않고 실행 일정, 상태와 대상 ARN만 표시합니다.

```sh
python3 example/new_app.py scheduler/get_schedule ../scheduler-demo
```

## schemas

### 스키마별 버전 수 확인

schemas:ListRegistries와 schemas:ListSchemas 권한으로 레지스트리별 스키마 이름과 버전 수를 조회합니다.

```sh
python3 example/new_app.py schemas/list_registries ../schema-report
```

### EventBridge 스키마 버전 확인

src/operation.zig에서 registry를 지정하세요. 버전별 정의를 조회하고 본문을 제외한 형식과 바이트 수를 표시합니다. schemas:ListSchemas, schemas:ListSchemaVersions, schemas:DescribeSchema 권한이 필요합니다.

```sh
python3 example/new_app.py schemas/describe_schema ../schemas-demo
```

## secretsmanager

### 비밀 값 없이 자동 교체 상태 확인

secretsmanager:ListSecrets, secretsmanager:DescribeSecret, secretsmanager:ListSecretVersionIds 권한으로 자동 교체 설정과 AWSCURRENT 누락 건수를 집계합니다. GetSecretValue 권한은 필요하지 않습니다.

```sh
python3 example/new_app.py secretsmanager/list_secrets ../secretsmanager-demo
```

### 소유자가 없는 시크릿 찾기

app/database에 secretsmanager:DescribeSecret 권한을 부여하세요. 앱은 시크릿 값을 읽지 않고 owner 태그와 교체 설정을 확인합니다. 태그가 접근 권한에 영향을 줄 수 있고 확인과 변경이 별도 요청이므로 tag_resource와 untag_resource는 테스트 시크릿에서만 각각 TagResource와 UntagResource 권한으로 실행하세요.

```sh
python3 example/new_app.py secretsmanager/describe_secret ../secretsmanager-demo
```

## securityhub

### Security Hub 표준 구독 확인

Security Hub CSPM이 활성화된 리전에서 securityhub:DescribeStandards와 securityhub:GetEnabledStandards 권한을 부여하세요. 앱은 전체 페이지에서 ARN으로 표준 이름을 찾아 구독 상태와 함께 출력합니다. READY는 구독 준비 상태를 뜻하며 개별 통제 항목의 준수 여부는 별도 확인이 필요합니다.

```sh
python3 example/new_app.py securityhub/get_enabled_standards ../hub-demo
```

## ses

### SES 템플릿 확인

zig-demo-welcome을 생성하고 제목과 일반 텍스트, HTML이 일치하는지 확인합니다. 이메일은 보내지 않습니다. ses:CreateTemplate과 ses:GetTemplate 권한이 필요합니다. 이름을 확인하고 ses/delete_template로 테스트 템플릿을 정리하세요.

```sh
python3 example/new_app.py ses/create_template ../ses-report
```

### SES 발신자 인증 점검

ses:ListIdentities와 ses:GetIdentityVerificationAttributes 권한이 필요합니다. 이메일 주소와 인증 토큰은 출력하지 않고 설정한 리전의 인증 현황을 집계합니다.

```sh
python3 example/new_app.py ses/get_identity_verification_attributes ../ses-demo
```

## sns

### SNS와 SQS 연결

src/operation.zig의 토픽 ARN과 큐 이름을 바꾸세요. 앱은 QueueArn을 조회해 구독을 생성합니다. 메시지를 받으려면 큐 정책에서 sns.amazonaws.com에 sqs:SendMessage를 허용하고 aws:SourceArn을 해당 토픽으로 제한하세요. 앱은 큐 정책을 변경하지 않습니다. sns/list_subscriptions_by_topic은 엔드포인트를 출력하지 않고 구독 상태를 보여줍니다.

```sh
python3 example/new_app.py sns/subscribe ../sns-demo
```

### SNS 구독 상태 확인

sns:ListTopics, sns:GetTopicAttributes, sns:ListSubscriptionsByTopic, sns:GetSubscriptionAttributes 권한으로 주제별 구독 상태를 조회합니다. ARN이 없는 구독은 속성 조회를 건너뛰며 엔드포인트 주소는 출력하지 않습니다.

```sh
python3 example/new_app.py sns/get_topic_attributes ../sns-demo
```

## sqs

### 대기열 담당 팀 확인

sqs:ListQueues와 sqs:ListQueueTags 권한으로 모든 대기열의 team 태그를 확인합니다. 별도 tag_queue와 untag_queue 예제는 zig-demo의 team 값을 덮어쓰거나 삭제하므로 테스트 대기열에서 실행하세요.

```sh
python3 example/new_app.py sqs/list_queue_tags ../sqs-demo
```

### 청구서 작업 일괄 전송

테스트용 표준 큐 zig-batch와 sqs:GetQueueUrl, sqs:SendMessage 권한이 필요합니다. 실제 실행 시 두 작업을 전송합니다. 성공한 작업의 중복 전송을 피하려면 Id로 실패 항목을 찾아 일시적 오류만 재시도하세요.

```sh
python3 example/new_app.py sqs/send_message_batch ../sqs-demo
```

### 처리된 내보내기 작업 일괄 삭제

다른 소비자가 없는 빈 테스트 큐 zig-batch를 사용하세요. 두 작업을 전송하고 메시지 ID가 일치하는 항목만 수신 핸들로 삭제합니다. 다른 메시지도 일시적으로 숨겨질 수 있습니다. sqs:GetQueueUrl, sqs:SendMessage, sqs:ReceiveMessage, sqs:DeleteMessage 권한이 필요합니다.

```sh
python3 example/new_app.py sqs/delete_message_batch ../sqs-demo
```

### 데드 레터 큐로 연결된 원본 큐 확인

src/operation.zig의 zig-dlq를 데드 레터 큐 이름으로 바꾸세요. sqs:GetQueueUrl 및 sqs:ListDeadLetterSourceQueues 권한이 필요합니다. 메시지 수신 없이 모든 페이지의 원본 큐를 조회합니다.

```sh
python3 example/new_app.py sqs/list_dead_letter_source_queues ../sqs-demo
```

### 메시지 처리 성공 후 삭제

테스트 큐에 sqs:GetQueueUrl, sqs:ReceiveMessage, sqs:DeleteMessage 권한을 부여하세요. 아래 기본 실행 후 zig build run -- --live jobs 10 으로 최대 5초씩 열 번 수신합니다. 본문이 ping이면 ID를 출력하고 삭제합니다. 나머지는 큐의 가시성 제한 시간이 지나면 재전달됩니다. handle을 중복 실행해도 안전한 처리로 교체하고 처리 시간보다 긴 제한 시간과 실패 메시지용 큐를 설정하세요. 매 수신 후 아레나를 해제합니다.

```sh
python3 example/new_app.py sqs/worker ../sqs-demo
```

## ssm

### Parameter Store 저장 결과 확인

앱은 /zig-demo/feature-flag를 만든 뒤 값을 출력하지 않고 확인합니다. 기존 설정을 변경하려면 Overwrite를 true로 지정하세요. 비밀 값에는 SecureString을 사용하고 delete_parameter는 직접 만든 테스트 설정에만 실행하세요.

```sh
python3 example/new_app.py ssm/put_parameter ../ssm-demo
```

### Parameter Store 담당 팀 누락 확인

ssm:DescribeParameters와 ssm:ListTagsForResource 권한으로 모든 페이지를 순회하며 team 태그가 없거나 비어 있는 파라미터 수를 집계합니다. 이름과 태그 값은 출력하지 않습니다.

```sh
python3 example/new_app.py ssm/describe_parameters ../ssm-demo
```

### 앱 필수 설정 확인

src/operation.zig에서 names를 수정하고 ssm:GetParameters 권한을 부여하세요. 복호화 없이 두 설정의 이름과 유형만 출력하며 누락 시 IncompleteConfiguration 오류로 종료합니다.

```sh
python3 example/new_app.py ssm/get_parameters ../ssm-demo
```

### 기능 플래그 변경 이력 확인

src/operation.zig의 name에 기존 파라미터 이름을 지정하세요. ssm:GetParameterHistory 권한으로 현재 값과 이전 값까지 조회할 수 있으므로 해당 파라미터에만 허용하세요. 앱은 복호화를 요청하지 않고 모든 페이지의 메타데이터만 출력합니다.

```sh
python3 example/new_app.py ssm/get_parameter_history ../ssm-demo
```

## stepfunctions

### Standard 워크플로 실행 실패 집계

states:ListStateMachines와 states:ListExecutions 권한으로 Standard 워크플로별 전체 조회 결과에서 FAILED 상태를 집계합니다. Express 워크플로는 건너뛰며 실행 입력과 출력은 조회하지 않습니다.

```sh
python3 example/new_app.py stepfunctions/list_state_machines ../stepfunctions-demo
```

### Standard 워크플로 최신 실행 추적

각 Standard 워크플로에서 가장 최근 실행의 이벤트를 최신순으로 표시합니다. 입출력 데이터는 요청하지 않습니다. states:ListStateMachines, states:ListExecutions, states:GetExecutionHistory 권한이 필요합니다.

```sh
python3 example/new_app.py stepfunctions/get_execution_history ../stepfunctions-demo
```

## xray

### X-Ray 그룹별 인사이트 확인

xray:GetGroups와 xray:GetGroup 권한으로 그룹별 인사이트 및 알림 설정을 확인합니다.

```sh
python3 example/new_app.py xray/get_groups ../xray-report
```
