# Supported services

English · [한국어](services.ko.md)

Each module is available as `aws.<module>`. Coverage is per operation, not per service: a module exposes the calls listed here, and the linked source is the exact API. For an operation that is not wrapped, see [adding an operation](../CONTRIBUTING.md#source-layout).

Runnable examples for every call are in the [example index](../example/README.md#index).

| Module | What it covers |
| --- | --- |
| [accessanalyzer](../src/services/accessanalyzer/root.zig) | Check regional IAM Access Analyzer status. |
| [account](../src/services/account/root.zig) | Review account state and region opt-in status. |
| [acm](../src/services/acm/root.zig) | Inspect and manage certificate tags. Request, describe, list and delete ACM certificates. |
| [apigateway](../src/services/apigateway/root.zig) | Inspect API Gateway REST APIs and resource paths. |
| [apigatewayv2](../src/services/apigatewayv2/root.zig) | Inspect integration settings by route. Inspect HTTP and WebSocket APIs, routes and stages. |
| [appconfig](../src/services/appconfig/root.zig) | Inspect AppConfig environments and configuration profiles. |
| [applicationautoscaling](../src/services/applicationautoscaling/root.zig) | Register, describe and deregister Application Auto Scaling targets. |
| [appstream](../src/services/appstream/root.zig) | Create, describe, update and delete AppStream stacks. |
| [athena](../src/services/athena/root.zig) | Save, update and delete named queries. Inspect saved queries by workgroup. Create, get, list and delete Athena workgroups. |
| [autoscaling](../src/services/autoscaling/root.zig) | Inspect scheduled capacity changes. Inspect EC2 Auto Scaling capacity, policies and activities. |
| [autoscalingplans](../src/services/autoscalingplans/root.zig) | Create target tracking plans using predefined metrics, list plans and resources, and delete a plan version. |
| [backup](../src/services/backup/root.zig) | Inspect AWS Backup vaults, locks and recovery points. |
| [batch](../src/services/batch/root.zig) | Review AWS Batch queues, compute environments and job definitions. |
| [bcmdataexports](../src/services/bcmdataexports/root.zig) | List Data Exports tables and inspect column schemas and table properties. Requests use the AWS global endpoint in us-east-1. |
| [bedrock](../src/services/bedrock/root.zig) | Send JSON requests with [Converse](https://docs.aws.amazon.com/bedrock/latest/APIReference/API_runtime_Converse.html) and InvokeModel, or read the answer as it is generated with [ConverseStream](https://docs.aws.amazon.com/bedrock/latest/APIReference/API_runtime_ConverseStream.html) and InvokeModelWithResponseStream. |
| [budgets](../src/services/budgets/root.zig) | Create monthly cost budgets, inspect limits and actual spend, list and delete budgets. |
| [cloudformation](../src/services/cloudformation/root.zig) | Inspect individual stack resources and status reasons. Inspect stacks, resources and deployment events with pagination. |
| [cloudfront](../src/services/cloudfront/root.zig) | Inspect invalidation history and paths. Inspect distributions, default cache behaviors and cache policies. |
| [cloudmap](../src/services/cloudmap/root.zig) | Count registered instances by service and namespace. Manage HTTP namespaces and inspect asynchronous Cloud Map operations. |
| [cloudtrail](../src/services/cloudtrail/root.zig) | Inspect trail logging and event selectors. List and describe trails and look up events with filters and pagination. |
| [cloudwatch](../src/services/cloudwatch/root.zig) | Enable and disable alarm actions. Manage dashboards and report widget counts. Create, update, inspect and delete fixed-threshold metric alarms. Publish scalar custom metrics and list metrics using NextToken. |
| [cloudwatchlogs](../src/services/cloudwatchlogs/root.zig) | Search events across log streams. Inspect log filters and test sample messages. Set or remove retention policies. List groups and streams with pagination and delete streams. Create and delete groups, create streams, write and read log events. |
| [codeartifact](../src/services/codeartifact/root.zig) | Inspect package domains, repositories and upstreams. |
| [codebuild](../src/services/codebuild/root.zig) | Summarize regional build history. Start builds and report build statuses and missing IDs. Create, list, batch read and delete build projects. |
| [codecommit](../src/services/codecommit/root.zig) | Batch repository metadata lookups. Inspect branches and their latest commits. Create, inspect, list and delete CodeCommit repositories. |
| [codeconnections](../src/services/codeconnections/root.zig) | Create, inspect, filter and delete connections to source providers. |
| [codedeploy](../src/services/codedeploy/root.zig) | Create, get, list and delete CodeDeploy applications. |
| [codepipeline](../src/services/codepipeline/root.zig) | List pipelines and manage custom action types. |
| [cognito](../src/services/cognito/root.zig) | Inspect app client settings without printing secrets. Create, list, describe and delete Cognito user pools. |
| [cognitoidentity](../src/services/cognitoidentity/root.zig) | Create, describe, list and delete Cognito identity pools with guest access disabled by default. |
| [comprehend](../src/services/comprehend/root.zig) | Detect dominant languages, sentiment, key phrases and entities in text. |
| [computeoptimizer](../src/services/computeoptimizer/root.zig) | Review Compute Optimizer enrollment and recommendations. |
| [config](../src/services/config/root.zig) | Inspect recorder status and S3 delivery channels. Put, describe and delete AWS Config managed rules. |
| [costexplorer](../src/services/costexplorer/root.zig) | Use [GetCostAndUsage](https://docs.aws.amazon.com/aws-cost-management/latest/APIReference/API_GetCostAndUsage.html) with filters, groups and pagination. Values retain their original precision and units. |
| [datasync](../src/services/datasync/root.zig) | Create, describe, list and delete DataSync S3 locations. |
| [dax](../src/services/dax/root.zig) | Manage DAX parameter groups and read or change cache settings. |
| [directconnect](../src/services/directconnect/root.zig) | Manage Direct Connect gateways and inspect locations, connections and virtual interfaces. |
| [directoryservice](../src/services/directoryservice/root.zig) | Inspect directory inventory, account limits and log subscriptions. |
| [dms](../src/services/dms/root.zig) | Create S3 target endpoints, list and delete endpoints and inspect replication instances and tasks. |
| [dynamodb](../src/services/dynamodb/root.zig) | Try [conditional CRUD](../example/dynamodb/crud.zig) by key. [Convert Zig structs](client.md#mapping-structs-to-dynamodb-items) to and from items, or use a [typed table](client.md#typed-dynamodb-tables). [Wait](client.md#waiting-for-a-state) until a table is active or deleted. Batch reads with per-table retry keys. Create and inspect on-demand backups. Manage TTL and inspect backup and recovery status. Create, describe and delete on-demand tables. Get, put, update and delete items, list tables, query and scan. |
| [dynamodbstreams](../src/services/dynamodbstreams/root.zig) | Read shard events from a checkpoint. List table change streams and inspect shard metadata. |
| [ec2](../src/services/ec2/root.zig) | Inspect default routes and internet gateways. Inspect regions and zone availability. List security groups by VPC. Inspect VPCs and available subnet IPv4 addresses. Read one page of instance IDs, states, types, owners, names and IP addresses. [Wait](client.md#waiting-for-a-state) until instances are running, stopped or terminated. |
| [ecr](../src/services/ecr/root.zig) | Manage resource tags. Report image tags and registry scanning rules. Create, describe and delete empty repositories, list image IDs. |
| [ecrpublic](../src/services/ecrpublic/root.zig) | Create and inspect public repositories, describe images and delete empty repositories. |
| [ecs](../src/services/ecs/root.zig) | Manage resource tags. Inspect service capacity and task counts. Create, list, describe and delete ECS clusters. |
| [efs](../src/services/efs/root.zig) | Inspect EFS storage usage, mount targets and access points. |
| [eks](../src/services/eks/root.zig) | Report EKS versions, status and managed node groups. |
| [elasticache](../src/services/elasticache/root.zig) | Inspect parameter groups and common settings. List cache clusters, replication groups and subnet groups by page. |
| [elasticbeanstalk](../src/services/elasticbeanstalk/root.zig) | Match environments with available solution stacks. Inspect applications, versions and deployment environments. |
| [elbv2](../src/services/elbv2/root.zig) | Check target health and failure reasons. Inspect load balancers, listeners and target groups. |
| [emr](../src/services/emr/root.zig) | Create, describe, list and delete EMR security configurations. |
| [eventbridge](../src/services/eventbridge/root.zig) | Find rules by target across event buses. Manage rules and inspect target metadata. Create, describe and delete custom buses, publish events and inspect individual failures. |
| [firehose](../src/services/firehose/root.zig) | Submit batches and inspect per-record results. Manage delivery stream tags. Manage S3 delivery streams and send binary records. |
| [fsx](../src/services/fsx/root.zig) | Create FSx for Lustre SCRATCH_2 file systems, describe and delete file systems. Supply the same ClientRequestToken when retrying a create or delete call, otherwise each call generates a fresh token. |
| [globalaccelerator](../src/services/globalaccelerator/root.zig) | Create, describe, list and delete standard accelerators. |
| [glue](../src/services/glue/root.zig) | Inspect table version history. Inspect table schemas and count partitions. Create, get, list and delete Glue Data Catalog databases. |
| [guardduty](../src/services/guardduty/root.zig) | Review detector status and finding publication frequency. |
| [iam](../src/services/iam/root.zig) | Generate 15-minute RDS and ElastiCache tokens in caller-owned buffers for provisioned or serverless caches. |
| [identitystore](../src/services/identitystore/root.zig) | Create, describe, list and delete IAM Identity Store groups. |
| [iot](../src/services/iot/root.zig) | Inspect IoT Core things and count attached principals. |
| [kafka](../src/services/kafka/root.zig) | Read broker configuration revisions. Inspect Amazon MSK Kafka versions and broker configurations. |
| [kinesis](../src/services/kinesis/root.zig) | Manage enhanced fan-out consumers. Write raw records in batches. Add, list and remove stream tags. List streams and shards and inspect retention. Create, describe and delete streams, write records and read from shard iterators. Pass the last shard ID to `describeStreamPage` as `ExclusiveStartShardId` while `HasMoreShards` is true. Set `Limit` to 1–10,000 or omit it. |
| [kinesisvideo](../src/services/kinesisvideo/root.zig) | Manage video stream tags. Inspect video stream retention and discover media endpoints. |
| [kms](../src/services/kms/root.zig) | Inspect and manage key tags. Inspect automatic key rotation. Inspect key states, usage and aliases. Encrypt and decrypt with a symmetric key and verify the returned key against a trusted ARN. |
| [lambda](../src/services/lambda/root.zig) | Invoke functions synchronously or asynchronously and tell function errors from success. Inspect event source mappings and batch settings. Manage function tags and report team ownership. List versions and aliases and inspect the primary version of an alias. List functions using NextMarker and read configuration metadata by name or ARN. |
| [macie2](../src/services/macie2/root.zig) | Check Macie session and automated discovery status. |
| [networkfirewall](../src/services/networkfirewall/root.zig) | Create, describe, list and delete Network Firewall policies. |
| [opensearch](../src/services/opensearch/root.zig) | Inspect OpenSearch domains, data nodes and engine versions. |
| [organizations](../src/services/organizations/root.zig) | Check organization membership and management account identity. |
| [personalize](../src/services/personalize/root.zig) | Create, describe, list and delete Personalize dataset groups. |
| [polly](../src/services/polly/root.zig) | Match Polly voices and pronunciation lexicons by language. |
| [pricing](../src/services/pricing/root.zig) | Query services, attribute values and filtered price list JSON using a Pricing region such as us-east-1. |
| [rds](../src/services/rds/root.zig) | Compare versions with parameter group families. Check DB subnet group membership. Inspect DB parameter groups and user overrides. Paginate DB instances, clusters and instance snapshots. |
| [redshift](../src/services/redshift/root.zig) | Inspect provisioned clusters, parameter families and subnet groups. |
| [redshiftdata](../src/services/redshiftdata/root.zig) | Run SQL, inspect and list statements and page through Redshift Data API results. |
| [redshiftserverless](../src/services/redshiftserverless/root.zig) | Create, get, list and delete Redshift Serverless namespaces and workgroups. |
| [rekognition](../src/services/rekognition/root.zig) | Create, describe, list and delete Rekognition collections. |
| [resourceexplorer2](../src/services/resourceexplorer2/root.zig) | Inspect regional index state and views. |
| [resourcegroups](../src/services/resourcegroups/root.zig) | Count resources by group and resource type. |
| [route53](../src/services/route53/root.zig) | Read hosted zone and health check tags. Read hosted zones, record sets and alias targets using compound cursors. |
| [route53resolver](../src/services/route53resolver/root.zig) | Create SYSTEM rules and get, list and delete Route 53 Resolver rules. |
| [s3](../src/services/s3/root.zig) | Try the [file round trip](../example/s3/file_roundtrip.zig) with a separate output path. Inspect bucket and object tags. List buckets and inspect location and versioning. List, read, inspect checksums, upload bytes or files, delete and presign downloads or uploads for general-purpose buckets. Upload large files in parallel parts and download them in parallel ranges. Supports SSE-S3 and SSE-KMS. |
| [sagemaker](../src/services/sagemaker/root.zig) | Create, describe, list and delete SageMaker models. |
| [savingsplans](../src/services/savingsplans/root.zig) | List Savings Plans and match active plans to offerings. |
| [scheduler](../src/services/scheduler/root.zig) | Read schedule timing and target metadata. Inspect EventBridge Scheduler groups and schedules. |
| [schemas](../src/services/schemas/root.zig) | Inspect version history and definitions. Inspect EventBridge schema registries and schema version counts. |
| [secretsmanager](../src/services/secretsmanager/root.zig) | Audit and manage secret ownership tags. Audit rotation and version stages without reading values. Read the current secret as text or binary. |
| [securityhub](../src/services/securityhub/root.zig) | Inspect Security Hub CSPM settings and standard subscriptions. |
| [servicecatalog](../src/services/servicecatalog/root.zig) | Create, describe, list and delete Service Catalog portfolios. |
| [servicequotas](../src/services/servicequotas/root.zig) | List services and inspect applied and default service quotas. |
| [ses](../src/services/ses/root.zig) | Check sender verification without sending email. Create, inspect, list and remove templates and read regional sending quotas. |
| [sns](../src/services/sns/root.zig) | Review subscription confirmation and raw delivery settings. Subscribe endpoints, list topic subscriptions and unsubscribe. Create, list and delete standard topics. Publish text without automatic retries. |
| [sqs](../src/services/sqs/root.zig) | Run the [bounded message worker](../example/sqs/worker.zig). Discover dead-letter queue sources. Delete processed messages in batches. Send batches with per-entry failures. Manage queue tags and report team ownership. Create and delete standard queues and FIFO queues ending in .fifo. Look up queue URLs, read attributes and paginate queues. Send and receive messages. Receive does not retry automatically. Change visibility or delete with the latest receipt handle. |
| [ssm](../src/services/ssm/root.zig) | Audit parameter versions. Read up to ten named parameters per request. Audit parameter metadata and tags without reading values. Create, update and delete String, StringList and SecureString parameters. Read one parameter or recursively fetch a path, with optional decryption. |
| [ssoadmin](../src/services/ssoadmin/root.zig) | List IAM Identity Center instances and manage permission sets. |
| [stepfunctions](../src/services/stepfunctions/root.zig) | Read paginated execution history without payloads. List state machines and Standard workflow executions. Create, describe and delete state machines, start and inspect executions. |
| [sts](../src/services/sts/root.zig) | Call GetCallerIdentity or AssumeRole in the client region. The caller decides when to use the returned credentials. |
| [tagging](../src/services/tagging/root.zig) | Find resources by tag and list tag keys and values. |
| [textract](../src/services/textract/root.zig) | Create, get, list, update and delete Textract query adapters. |
| [transcribe](../src/services/transcribe/root.zig) | Create, get, list and delete custom vocabularies. |
| [transfer](../src/services/transfer/root.zig) | Create SFTP servers and describe, list and delete Transfer Family servers. |
| [translate](../src/services/translate/root.zig) | Translate text and list supported languages and custom terminologies. |
| [wafv2](../src/services/wafv2/root.zig) | Manage WAF v2 IP sets with optimistic locking. |
| [workspaces](../src/services/workspaces/root.zig) | Create, inspect and delete WorkSpaces IP access control groups and replace rules. |
| [xray](../src/services/xray/root.zig) | Review X-Ray groups, insight notifications and sampling rules. |
