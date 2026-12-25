# 지원 서비스

[English](services.md) · 한국어

각 모듈은 `aws.<모듈>`로 사용합니다. 서비스 전체가 아니라 아래에 적은 작업만 지원하며, 정확한 API는 링크한 소스에서 확인할 수 있습니다. 목록에 없는 작업이 필요하면 [작업 추가 방법](../CONTRIBUTING.ko.md#소스-구조)을 참고하세요.

모든 호출의 실행 예제는 [예제 목록](../example/README.ko.md#목록)에 있습니다.

| 모듈 | 기능 |
| --- | --- |
| [accessanalyzer](../src/services/accessanalyzer/root.zig) | 리전별 IAM Access Analyzer 상태 확인. |
| [account](../src/services/account/root.zig) | 계정 상태와 리전 활성화 여부 조회. |
| [acm](../src/services/acm/root.zig) | 인증서 태그 조회·추가·삭제. ACM 인증서 요청·상세 조회·목록 조회·삭제 |
| [apigateway](../src/services/apigateway/root.zig) | API Gateway REST API 및 리소스 경로 조회. |
| [apigatewayv2](../src/services/apigatewayv2/root.zig) | 라우트별 통합 설정 조회. HTTP·WebSocket API와 라우트·스테이지 조회 |
| [appconfig](../src/services/appconfig/root.zig) | AppConfig 애플리케이션별 환경과 구성 프로필 조회 |
| [applicationautoscaling](../src/services/applicationautoscaling/root.zig) | Application Auto Scaling 조정 대상 등록·조회·해제 |
| [appstream](../src/services/appstream/root.zig) | AppStream 스택 생성·조회·수정·삭제 |
| [athena](../src/services/athena/root.zig) | 저장 쿼리 생성·수정·삭제. 워크그룹별 저장된 쿼리 조회. Athena 워크그룹 생성·조회·목록 조회·삭제 |
| [autoscaling](../src/services/autoscaling/root.zig) | 예약된 용량 변경 조회. EC2 Auto Scaling 그룹 용량과 정책·활동 조회 |
| [autoscalingplans](../src/services/autoscalingplans/root.zig) | 사전 정의 지표로 목표 추적 플랜 생성, 플랜·리소스 조회 및 버전 삭제 |
| [backup](../src/services/backup/root.zig) | AWS Backup 저장소와 잠금 상태·복구 지점 조회 |
| [batch](../src/services/batch/root.zig) | AWS Batch 대기열·컴퓨팅 환경·작업 정의 조회 |
| [bcmdataexports](../src/services/bcmdataexports/root.zig) | Data Exports 테이블 목록과 열 스키마 및 테이블 속성을 조회합니다. AWS 전역 엔드포인트와 us-east-1 서명 리전을 사용합니다. |
| [bedrock](../src/services/bedrock/root.zig) | [Converse](https://docs.aws.amazon.com/bedrock/latest/APIReference/API_runtime_Converse.html)와 InvokeModel JSON 요청. [ConverseStream](https://docs.aws.amazon.com/bedrock/latest/APIReference/API_runtime_ConverseStream.html)과 InvokeModelWithResponseStream은 응답을 생성되는 대로 읽음 |
| [budgets](../src/services/budgets/root.zig) | 월별 비용 예산 생성, 예산 한도와 실제 지출 조회, 목록 및 삭제 |
| [cloudformation](../src/services/cloudformation/root.zig) | 스택 리소스별 상세 상태 및 사유 확인. 스택·리소스·배포 이벤트 페이지 조회 |
| [cloudfront](../src/services/cloudfront/root.zig) | 캐시 무효화 이력 및 경로 조회. 배포와 기본 캐시 동작 및 캐시 정책 조회 |
| [cloudmap](../src/services/cloudmap/root.zig) | 네임스페이스와 서비스별 등록 인스턴스 수 조회. HTTP 네임스페이스 관리 및 Cloud Map 비동기 작업 상태 조회 |
| [cloudtrail](../src/services/cloudtrail/root.zig) | 추적별 로깅 상태와 이벤트 선택기 조회. 추적 목록과 설정 조회, 필터 및 페이지 토큰을 이용한 이벤트 검색 |
| [cloudwatch](../src/services/cloudwatch/root.zig) | 경보 작업 활성화 및 비활성화. 대시보드 관리 및 위젯 수 집계. 고정 임계값 지표 경보 생성·수정·조회·삭제. 사용자 지정 지표 값을 전송하고 NextToken으로 지표 목록을 탐색합니다. |
| [cloudwatchlogs](../src/services/cloudwatchlogs/root.zig) | 여러 스트림의 이벤트 검색. 로그 필터 조회 및 예시 메시지 매칭 검사. 로그 보존 정책 설정·해제. 로그 그룹과 스트림 목록 페이지 조회 및 스트림 삭제. 로그 그룹 생성·삭제, 스트림 생성, 로그 전송·조회 |
| [codeartifact](../src/services/codeartifact/root.zig) | 패키지 도메인, 저장소 및 업스트림 조회. |
| [codebuild](../src/services/codebuild/root.zig) | 리전 전체 빌드 이력 조회. 빌드 시작 및 결과·누락 ID 조회. 빌드 프로젝트 생성·목록 조회·일괄 조회·삭제 |
| [codecommit](../src/services/codecommit/root.zig) | 저장소 메타데이터 일괄 조회. 브랜치 및 최신 커밋 조회. CodeCommit 저장소 생성·상세 조회·목록 조회·삭제 |
| [codeconnections](../src/services/codeconnections/root.zig) | 소스 공급자 연결 생성·상태 조회·필터링·삭제 |
| [codedeploy](../src/services/codedeploy/root.zig) | CodeDeploy 애플리케이션 생성·조회·목록 조회·삭제 |
| [codepipeline](../src/services/codepipeline/root.zig) | 파이프라인 목록 조회 및 사용자 지정 작업 유형 관리 |
| [cognito](../src/services/cognito/root.zig) | 비밀 값 노출 없이 앱 클라이언트 설정 조회. Cognito 사용자 풀 생성·목록 조회·상세 조회·삭제 |
| [cognitoidentity](../src/services/cognitoidentity/root.zig) | Cognito 자격 증명 풀 생성·상세 조회·목록 조회·삭제, 기본 게스트 접근 비활성화 |
| [comprehend](../src/services/comprehend/root.zig) | 텍스트의 주요 언어·감정·핵심 문구·개체 분석 |
| [computeoptimizer](../src/services/computeoptimizer/root.zig) | Compute Optimizer 등록 상태와 권장 사항 요약 조회. |
| [config](../src/services/config/root.zig) | 구성 레코더 작동 상태와 S3 전송 채널 조회. AWS Config 관리형 규칙 등록·조회·삭제 |
| [costexplorer](../src/services/costexplorer/root.zig) | [GetCostAndUsage](https://docs.aws.amazon.com/aws-cost-management/latest/APIReference/API_GetCostAndUsage.html)의 기간·지표·필터·그룹·페이지 토큰. 금액과 단위는 원문 문자열로 유지 |
| [datasync](../src/services/datasync/root.zig) | DataSync S3 위치 생성·상세 조회·목록 조회·삭제 |
| [dax](../src/services/dax/root.zig) | DAX 파라미터 그룹 관리 및 캐시 설정 조회·변경 |
| [directconnect](../src/services/directconnect/root.zig) | Direct Connect 게이트웨이 관리 및 위치·연결·가상 인터페이스 조회 |
| [directoryservice](../src/services/directoryservice/root.zig) | 디렉터리 목록과 계정 한도 및 로그 구독 조회 |
| [dms](../src/services/dms/root.zig) | S3 대상 엔드포인트 생성, 엔드포인트 조회·삭제 및 복제 인스턴스·작업 조회 |
| [dynamodb](../src/services/dynamodb/root.zig) | 키를 지정하는 [조건부 CRUD 앱](../example/dynamodb/crud.zig)을 제공합니다. [Zig 구조체와 항목을 변환](client.ko.md#구조체를-dynamodb-항목으로-변환하기)하거나 [타입 기반 테이블](client.ko.md#타입-기반-dynamodb-테이블)을 사용합니다. 테이블이 활성화되거나 삭제될 때까지 [대기](client.ko.md#상태-대기). 테이블별 미처리 키를 구분하는 일괄 조회. 온디맨드 백업 생성 및 조회. TTL 설정과 백업·시점 복구 상태 조회. 온디맨드 테이블 생성·조회·삭제. `getItem`, `putItem`, `updateItem`, `deleteItem`, `listTables`, `query`, `scan` |
| [dynamodbstreams](../src/services/dynamodbstreams/root.zig) | 체크포인트에서 샤드 이벤트 읽기. 테이블 변경 스트림 및 샤드 정보 조회. |
| [ec2](../src/services/ec2/root.zig) | 기본 경로와 인터넷 게이트웨이 조회. 리전 및 가용 영역 상태 조회. VPC별 보안 그룹 조회. VPC와 서브넷별 가용 IPv4 수 조회. `describeInstances`로 한 페이지의 인스턴스 ID·상태·타입·소유자·이름·IP 조회. 인스턴스가 실행·중지·종료될 때까지 [대기](client.ko.md#상태-대기) |
| [ecr](../src/services/ecr/root.zig) | 리소스 태그 관리. 이미지 태그 및 레지스트리 검사 규칙 조회. 저장소 생성·조회, 빈 저장소 삭제 및 이미지 ID 목록 조회 |
| [ecrpublic](../src/services/ecrpublic/root.zig) | 공개 리포지토리 생성·조회, 이미지 목록 조회 및 빈 리포지토리 삭제 |
| [ecs](../src/services/ecs/root.zig) | 리소스 태그 관리. 서비스별 태스크 실행 현황 조회. ECS 클러스터 생성·목록 조회·일괄 조회·삭제 |
| [efs](../src/services/efs/root.zig) | EFS 사용량과 마운트 대상·액세스 포인트 조회 |
| [eks](../src/services/eks/root.zig) | EKS 클러스터 버전·상태와 관리형 노드 그룹 조회 |
| [elasticache](../src/services/elasticache/root.zig) | 파라미터 그룹 및 공통 설정 조회. 캐시 클러스터·복제 그룹·서브넷 그룹 페이지 조회 |
| [elasticbeanstalk](../src/services/elasticbeanstalk/root.zig) | 환경별 사용 가능한 솔루션 스택 비교. 애플리케이션·버전·배포 환경 조회 |
| [elbv2](../src/services/elbv2/root.zig) | 대상 상태와 실패 사유 확인. 로드 밸런서별 리스너와 대상 그룹 조회 |
| [emr](../src/services/emr/root.zig) | EMR 보안 구성 생성·상세 조회·목록 조회·삭제 |
| [eventbridge](../src/services/eventbridge/root.zig) | 이벤트 버스별 대상 규칙 역조회. 규칙 관리 및 대상 메타데이터 조회. 사용자 지정 이벤트 버스 생성·조회·삭제, 이벤트 발행 및 항목별 실패 확인 |
| [firehose](../src/services/firehose/root.zig) | 레코드 일괄 전송과 항목별 결과 확인. 전송 스트림 태그 관리. S3 대상 전송 스트림 관리 및 바이너리 레코드 전송 |
| [fsx](../src/services/fsx/root.zig) | FSx for Lustre SCRATCH_2 파일 시스템 생성 및 파일 시스템 조회·삭제. 생성·삭제 재시도 시 같은 ClientRequestToken을 지정하세요. 생략하면 호출마다 새 토큰을 생성합니다. |
| [globalaccelerator](../src/services/globalaccelerator/root.zig) | 표준 액셀러레이터 생성·조회·목록·삭제 |
| [glue](../src/services/glue/root.zig) | 테이블 버전 이력 조회. 테이블 스키마와 파티션 수 조회. Glue 데이터 카탈로그 데이터베이스 생성·조회·목록 조회·삭제 |
| [guardduty](../src/services/guardduty/root.zig) | GuardDuty 탐지기 상태와 결과 게시 주기 조회. |
| [iam](../src/services/iam/root.zig) | RDS와 ElastiCache(프로비저닝·서버리스)의 15분 접속 토큰. 호출자가 제공한 버퍼에 기록 |
| [identitystore](../src/services/identitystore/root.zig) | IAM Identity Store 그룹 생성·상세 조회·목록 조회·삭제 |
| [iot](../src/services/iot/root.zig) | IoT Core 등록 기기와 연결된 인증 주체 수 조회 |
| [kafka](../src/services/kafka/root.zig) | 브로커 설정 버전 조회. Amazon MSK Kafka 버전과 브로커 구성 조회. |
| [kinesis](../src/services/kinesis/root.zig) | 향상된 팬아웃 소비자 관리. 원본 바이트 레코드 일괄 전송. 스트림 태그 추가·조회·삭제. 스트림·샤드 목록 및 보존 기간 조회. 스트림 생성·조회·삭제, 레코드 쓰기 및 샤드 반복자로 읽기. `HasMoreShards`가 참이면 마지막 샤드 ID를 `describeStreamPage`의 `ExclusiveStartShardId`에 전달해 다음 페이지를 읽습니다. `Limit`은 생략하거나 1~10,000으로 지정합니다. |
| [kinesisvideo](../src/services/kinesisvideo/root.zig) | 비디오 스트림 태그 관리. 비디오 스트림 보존 기간과 미디어 엔드포인트 조회 |
| [kms](../src/services/kms/root.zig) | 키 태그 조회 및 관리. 자동 키 교체 상태 조회. 키 상태·용도·별칭 조회. 대칭 키 암호화·복호화. 입력과 별도로 신뢰하는 키 ARN을 지정하고 반환된 키와 대조 |
| [lambda](../src/services/lambda/root.zig) | 함수를 동기 또는 비동기로 호출하고 함수 오류와 성공을 구분. 이벤트 소스 매핑과 배치 설정 조회. 함수 태그 관리와 담당 팀 조회. 함수 버전·별칭 목록과 별칭의 기본 버전 조회. NextMarker로 함수 목록을 탐색하고 이름 또는 ARN으로 설정을 조회합니다. |
| [macie2](../src/services/macie2/root.zig) | Macie 세션 및 자동 민감 데이터 검색 상태 확인. |
| [networkfirewall](../src/services/networkfirewall/root.zig) | Network Firewall 정책 생성·상세 조회·목록 조회·삭제 |
| [opensearch](../src/services/opensearch/root.zig) | OpenSearch 도메인·데이터 노드·엔진 버전 조회 |
| [organizations](../src/services/organizations/root.zig) | 조직 정보와 관리 계정 여부 확인. |
| [personalize](../src/services/personalize/root.zig) | Personalize 데이터세트 그룹 생성·상세 조회·목록 조회·삭제 |
| [polly](../src/services/polly/root.zig) | 언어별 Polly 음성 및 발음 사전 조회. |
| [pricing](../src/services/pricing/root.zig) | us-east-1 등 Pricing 지원 리전에서 서비스·속성값·필터별 가격표 JSON 조회 |
| [rds](../src/services/rds/root.zig) | 엔진 버전별 파라미터 그룹 패밀리 비교. DB 서브넷 그룹 구성 조회. DB 파라미터 그룹과 사용자 설정 조회. DB 인스턴스·클러스터·인스턴스 스냅샷 페이지 조회 |
| [redshift](../src/services/redshift/root.zig) | 프로비저닝된 클러스터, 파라미터 그룹 계열 및 서브넷 그룹 조회. |
| [redshiftdata](../src/services/redshiftdata/root.zig) | Redshift Data API SQL 실행·상태 조회·목록 조회 및 결과 페이지 조회 |
| [redshiftserverless](../src/services/redshiftserverless/root.zig) | Redshift Serverless 네임스페이스와 워크그룹 생성·조회·목록 조회·삭제 |
| [rekognition](../src/services/rekognition/root.zig) | Rekognition 컬렉션 생성·상세 조회·목록 조회·삭제 |
| [resourceexplorer2](../src/services/resourceexplorer2/root.zig) | Resource Explorer 리전별 인덱스 상태 및 뷰 조회. |
| [resourcegroups](../src/services/resourcegroups/root.zig) | 그룹별 리소스 유형과 수량 조회 |
| [route53](../src/services/route53/root.zig) | 호스팅 영역과 상태 확인 리소스의 태그 조회. 호스팅 영역·레코드·별칭 대상 조회 및 복합 커서 페이지 처리 |
| [route53resolver](../src/services/route53resolver/root.zig) | Route 53 Resolver SYSTEM 규칙 생성 및 규칙 조회·목록 조회·삭제 |
| [s3](../src/services/s3/root.zig) | [파일 왕복 예제](../example/s3/file_roundtrip.zig)로 별도 경로에 내려받아 검증합니다. 버킷·객체 태그 조회. 버킷 목록·리전·버전 관리 상태 조회. 일반 버킷의 목록·조회·체크섬·메모리·파일 단일 PUT·삭제, 임시 다운로드 및 업로드 URL, 파트를 동시에 보내는 멀티파트 업로드, 여러 범위를 동시에 받는 다운로드, SSE-S3와 SSE-KMS |
| [sagemaker](../src/services/sagemaker/root.zig) | SageMaker 모델 생성·상세 조회·목록 조회·삭제 |
| [savingsplans](../src/services/savingsplans/root.zig) | Savings Plans 계약 목록 및 상품별 활성 계약 조회. |
| [scheduler](../src/services/scheduler/root.zig) | 일정별 실행 시간과 대상 조회. EventBridge Scheduler 그룹과 일정 상태 조회 |
| [schemas](../src/services/schemas/root.zig) | 스키마 버전 및 정의 조회. EventBridge 스키마 레지스트리와 버전 수 조회 |
| [secretsmanager](../src/services/secretsmanager/root.zig) | 시크릿 소유자 태그 조회 및 관리. 값을 읽지 않고 자동 교체와 버전 단계 조회. 현재 버전의 문자열 또는 바이너리 비밀값 조회 |
| [securityhub](../src/services/securityhub/root.zig) | Security Hub CSPM 설정 및 표준 구독 상태 확인. |
| [servicecatalog](../src/services/servicecatalog/root.zig) | Service Catalog 포트폴리오 생성·상세 조회·목록 조회·삭제 |
| [servicequotas](../src/services/servicequotas/root.zig) | 서비스 목록 및 적용 할당량·기본 할당량 목록과 상세 조회 |
| [ses](../src/services/ses/root.zig) | 이메일 발송 없이 발신자 인증 상태 확인. 템플릿 생성·조회·목록·삭제와 리전별 전송 한도 조회 |
| [sns](../src/services/sns/root.zig) | 구독 확인 상태와 원본 메시지 전달 설정 조회. 구독 생성·토픽별 목록 조회·구독 해제. 표준 주제 생성·목록 조회·발행·삭제. 발행은 자동 재시도하지 않습니다. |
| [sqs](../src/services/sqs/root.zig) | [메시지 처리 워커](../example/sqs/worker.zig)를 실행할 수 있습니다. 데드 레터 큐의 원본 큐 조회. 처리한 메시지 일괄 삭제. 메시지 일괄 전송 및 항목별 실패 처리. 대기열 태그 관리와 담당 팀 확인. 표준 큐와 .fifo로 끝나는 FIFO 큐 생성·삭제. 큐 URL·속성 조회와 큐 목록 페이지 처리. 메시지 전송·수신을 지원하며 수신은 자동 재시도하지 않습니다. 최신 수신 핸들로 가시성 제한 시간을 바꾸거나 메시지를 삭제합니다. |
| [ssm](../src/services/ssm/root.zig) | 파라미터 변경 이력 조회. 파라미터 최대 10개 일괄 조회. 파라미터 값을 읽지 않고 메타데이터와 태그 조회. String, StringList, SecureString 설정 생성·수정·삭제. Parameter Store의 단일 값과 재귀 경로 조회, 복호화 선택 |
| [ssoadmin](../src/services/ssoadmin/root.zig) | IAM Identity Center 인스턴스 조회 및 권한 세트 관리 |
| [stepfunctions](../src/services/stepfunctions/root.zig) | 입출력 데이터 없이 실행 기록 페이지 조회. 상태 머신과 Standard 워크플로 실행 목록 조회. 상태 머신 생성·조회·삭제 및 실행 시작·조회 |
| [sts](../src/services/sts/root.zig) | 리전별 `getCallerIdentity`와 `assumeRole`. 임시 자격 증명은 호출자에게 반환하며 기존 클라이언트의 인증 상태를 바꾸지 않음 |
| [tagging](../src/services/tagging/root.zig) | 태그로 리소스 검색 및 태그 키·값 목록 조회 |
| [textract](../src/services/textract/root.zig) | Textract 쿼리 어댑터 생성·조회·목록 조회·수정·삭제 |
| [transcribe](../src/services/transcribe/root.zig) | 사용자 지정 어휘 생성·조회·목록 조회·삭제 |
| [transfer](../src/services/transfer/root.zig) | SFTP 서버 생성 및 Transfer Family 서버 상세 조회·목록 조회·삭제 |
| [translate](../src/services/translate/root.zig) | 텍스트 번역, 지원 언어 및 사용자 지정 용어 목록 조회 |
| [wafv2](../src/services/wafv2/root.zig) | 잠금 토큰을 이용한 WAF v2 IP 세트 생성·상세 조회·목록 조회·수정·삭제 |
| [workspaces](../src/services/workspaces/root.zig) | WorkSpaces IP 액세스 제어 그룹 생성·조회·삭제 및 규칙 교체 |
| [xray](../src/services/xray/root.zig) | X-Ray 그룹별 인사이트 알림과 샘플링 규칙 조회 |
