# Recipes

English · [한국어](RECIPES.ko.md)

Each recipe generates a small standalone app from one example. Run the command shown from the repository root, then build the app in its new directory:

```sh
cd ../<app>
zig build run
```

That prints usage and sends nothing. `zig build run -- --live` sends real requests, which can incur costs, change resources or delete data. Review `src/operation.zig` first, and see [running against AWS](README.md#run-against-aws) for credentials.

**Services:** [accessanalyzer](#accessanalyzer) · [account](#account) · [acm](#acm) · [apigateway](#apigateway) · [apigatewayv2](#apigatewayv2) · [appconfig](#appconfig) · [athena](#athena) · [autoscaling](#autoscaling) · [autoscalingplans](#autoscalingplans) · [backup](#backup) · [batch](#batch) · [budgets](#budgets) · [cloudformation](#cloudformation) · [cloudfront](#cloudfront) · [cloudmap](#cloudmap) · [cloudtrail](#cloudtrail) · [cloudwatch](#cloudwatch) · [cloudwatchlogs](#cloudwatchlogs) · [codeartifact](#codeartifact) · [codebuild](#codebuild) · [codecommit](#codecommit) · [codeconnections](#codeconnections) · [cognito](#cognito) · [computeoptimizer](#computeoptimizer) · [config](#config) · [credentials](#credentials) · [directoryservice](#directoryservice) · [dynamodb](#dynamodb) · [dynamodbstreams](#dynamodbstreams) · [ec2](#ec2) · [ecr](#ecr) · [ecrpublic](#ecrpublic) · [ecs](#ecs) · [efs](#efs) · [eks](#eks) · [elasticache](#elasticache) · [elasticbeanstalk](#elasticbeanstalk) · [elbv2](#elbv2) · [eventbridge](#eventbridge) · [firehose](#firehose) · [glue](#glue) · [guardduty](#guardduty) · [iot](#iot) · [kafka](#kafka) · [kinesis](#kinesis) · [kinesisvideo](#kinesisvideo) · [kms](#kms) · [lambda](#lambda) · [macie2](#macie2) · [opensearch](#opensearch) · [organizations](#organizations) · [polly](#polly) · [rds](#rds) · [redshift](#redshift) · [resourceexplorer2](#resourceexplorer2) · [resourcegroups](#resourcegroups) · [route53](#route53) · [s3](#s3) · [savingsplans](#savingsplans) · [scheduler](#scheduler) · [schemas](#schemas) · [secretsmanager](#secretsmanager) · [securityhub](#securityhub) · [ses](#ses) · [sns](#sns) · [sqs](#sqs) · [ssm](#ssm) · [stepfunctions](#stepfunctions) · [xray](#xray)

## accessanalyzer

### Check IAM Access Analyzer status

Grant access-analyzer:ListAnalyzers and access-analyzer:GetAnalyzer. Set AWS_REGION to the region to check. The app looks up each analyzer by name and verifies its ARN before reporting type and status. ACTIVE describes the analyzer and does not imply zero findings.

```sh
python3 example/new_app.py accessanalyzer/get_analyzer ../analyzer-demo
```

## account

### Review enabled regions for the current account

Grant account:GetAccountInformation and account:ListRegions. The app prints account state and counts enabled regions across all pages, excluding pending changes. Use account:GetRegionOptStatus for the separate single-region example. Commercial partition only.

```sh
python3 example/new_app.py account/list_regions ../account-demo
```

## acm

### Review ACM certificate ownership

Grant acm:ListCertificates and acm:ListTagsForCertificate. The report uses the default certificate filters. Replace the placeholder ARN with a test certificate in the write examples, which set or remove team=demo.

```sh
python3 example/new_app.py acm/list_tags_for_certificate ../acm-demo
```

## apigateway

### Inventory REST API paths

Grant apigateway:GET for REST APIs and resources. The app pages through API IDs and lists their resource paths without invoking endpoints.

```sh
python3 example/new_app.py apigateway/get_resources ../rest-demo
```

## apigatewayv2

### Review API Gateway v2 deployments

For each regional API, the report reads routes and stages by API ID. Current routes can differ from the version deployed to a stage. Grant apigateway:GET on /apis and its child resources.

```sh
python3 example/new_app.py apigatewayv2/get_apis ../gateway-report
```

### Trace API Gateway routes to integrations

Grant apigateway:GET on the relevant APIs, routes and integrations. The report resolves each route target and prints the integration type and method without calling the backend or printing its URI.

```sh
python3 example/new_app.py apigatewayv2/get_integration ../apigatewayv2-demo
```

## appconfig

### Review AppConfig environments and profiles

Grant appconfig:ListApplications, appconfig:ListEnvironments and appconfig:ListConfigurationProfiles to inspect environments and profiles by application. Replace abc1234 with an application ID in the individual examples.

```sh
python3 example/new_app.py appconfig/list_applications ../appconfig-report
```

## athena

### Inventory saved Athena queries

Grant athena:ListWorkGroups, athena:ListNamedQueries and athena:BatchGetNamedQuery. The report prints database and query names and flags unprocessed IDs. It never runs queries or prints SQL.

```sh
python3 example/new_app.py athena/list_named_queries ../athena-demo
```

### Edit an Athena query without running SQL

The update app creates a query in primary, edits it, checks the stored SQL and removes it. Grant athena:CreateNamedQuery, athena:UpdateNamedQuery, athena:GetNamedQuery and athena:DeleteNamedQuery. The separate create example keeps the query and prints its ID.

```sh
python3 example/new_app.py athena/update_named_query ../athena-demo
```

## autoscaling

### Check EC2 Auto Scaling capacity

Grant autoscaling:DescribeAutoScalingGroups, autoscaling:DescribePolicies and autoscaling:DescribeScalingActivities. The report follows each group name to retrieve policies and scaling activity history.

```sh
python3 example/new_app.py autoscaling/describe_auto_scaling_groups ../autoscaling-report
```

### Review Auto Scaling schedules

Compare current desired capacity with scheduled changes for each group. Only configured limits are printed. Grant autoscaling:DescribeAutoScalingGroups and autoscaling:DescribeScheduledActions.

```sh
python3 example/new_app.py autoscaling/describe_scheduled_actions ../autoscaling-demo
```

## autoscalingplans

### Inspect resources by scaling plan

This report passes each plan name and version to the resource query. The separate creation example assumes an ECS service named api in cluster demo tagged app=demo. Check the target and task count bounds before creating a plan. Scaling can incur costs.

```sh
python3 example/new_app.py autoscalingplans/describe_scaling_plans ../scaling-report
```

## backup

### Inspect AWS Backup vaults

Grant backup:ListBackupVaults and backup:DescribeBackupVault to report lock status and recovery point counts. A null value means the field was absent.

```sh
python3 example/new_app.py backup/list_backup_vaults ../vault-report
```

## batch

### Review Batch queues

Grant batch:DescribeJobQueues and batch:DescribeComputeEnvironments to review compute environment order and status by queue.

```sh
python3 example/new_app.py batch/describe_job_queues ../batch-report
```

## budgets

### Inspect a monthly budget

The app resolves the current account with STS, then prints the budget limit and actual spend when available. Replace zig-demo with an existing budget in src/operation.zig. Review the live request instructions above before running.

```sh
python3 example/new_app.py budgets/describe_budget ../budget-report
```

## cloudformation

### Check CloudFormation deployments

Replace zig-demo in src/operation.zig with a stack name. The report uses the returned stack ID to load each resource page. Grant cloudformation:DescribeStacks and cloudformation:ListStackResources.

```sh
python3 example/new_app.py cloudformation/describe_stacks ../cloudformation-report
```

### Trace logical IDs to deployed resources

Set stack in src/operation.zig to a stack name or ID. The report shows physical IDs, update times and status reasons. Grant cloudformation:ListStackResources and cloudformation:DescribeStackResource.

```sh
python3 example/new_app.py cloudformation/describe_stack_resource ../cloudformation-demo
```

## cloudfront

### Inspect CloudFront default cache policies

The report resolves each default cache policy ID once and skips path-specific behaviors. Grant cloudfront:ListDistributions and cloudfront:GetCachePolicy.

```sh
python3 example/new_app.py cloudfront/list_distributions ../cdn-report
```

### Review recent CloudFront invalidations

The app reads the most recent invalidation for each distribution and prints status and path count. Grant cloudfront:ListDistributions, cloudfront:ListInvalidations and cloudfront:GetInvalidation.

```sh
python3 example/new_app.py cloudfront/get_invalidation ../cloudfront-demo
```

## cloudmap

### Review Cloud Map registrations

Grant servicediscovery:ListNamespaces, servicediscovery:ListServices and servicediscovery:ListInstances to count registrations, including unhealthy instances. Replace the example service ID for individual lookups.

```sh
python3 example/new_app.py cloudmap/list_services ../cloudmap-demo
```

## cloudtrail

### Review CloudTrail logging

Grant cloudtrail:DescribeTrails, cloudtrail:GetTrailStatus and cloudtrail:GetEventSelectors. The report uses home-region trails and summarizes logging, delivery errors and selector counts without printing event contents.

```sh
python3 example/new_app.py cloudtrail/get_trail_status ../cloudtrail-demo
```

## cloudwatch

### Check a CloudWatch metric alarm

The app monitors the maximum of Demo/Jobs over one minute and reads back the state. Actions are disabled. Choose an unused name before running live because PutMetricAlarm overwrites existing settings. Alarms can incur charges. Remove your demo alarm with cloudwatch/delete_alarms.

```sh
python3 example/new_app.py cloudwatch/put_metric_alarm ../cloudwatch-demo
```

### Count dashboard widgets

Grant cloudwatch:ListDashboards and cloudwatch:GetDashboard for this read-only report. Use a disposable dashboard for put_dashboard and delete_dashboards. They replace or delete zig-demo across the account.

```sh
python3 example/new_app.py cloudwatch/list_dashboards ../cloudwatch-demo
```

### Pause and resume alarm actions

Use only a disposable zig-demo-high-jobs metric alarm. The app checks ActionsEnabled before and after disabling actions. This can suppress notifications. Run enable_alarm_actions after maintenance if actions were previously enabled. Grant cloudwatch:DescribeAlarms and the corresponding cloudwatch:DisableAlarmActions or cloudwatch:EnableAlarmActions permission.

```sh
python3 example/new_app.py cloudwatch/disable_alarm_actions ../cloudwatch-demo
```

## cloudwatchlogs

### Inspect CloudWatch Logs

The report follows separate group and stream cursors. Change the zig- prefix in src/operation.zig for your application. Grant logs:DescribeLogGroups and logs:DescribeLogStreams. The report prints names only.

```sh
python3 example/new_app.py cloudwatchlogs/describe_log_groups ../cloudwatchlogs-demo
```

### Audit CloudWatch Logs retention

The read-only report shows retention and streams for groups starting with zig-. Grant logs:DescribeLogGroups and logs:DescribeLogStreams. Test the separate write examples on a disposable zig-demo group. The seven-day policy can delete older events. Removing it allows indefinite storage.

```sh
python3 example/new_app.py cloudwatchlogs/describe_log_groups ../cloudwatchlogs-demo
```

### Review log filters

Grant logs:DescribeLogGroups, logs:DescribeMetricFilters and logs:DescribeSubscriptionFilters to report metrics and subscription destinations. The separate TestMetricFilter example sends synthetic messages only.

```sh
python3 example/new_app.py cloudwatchlogs/describe_metric_filters ../cloudwatchlogs-demo
```

### Count errors across log streams

Set logGroupName and filterPattern in src/operation.zig. The app counts ERROR matches across zig-demo without logging messages. Set startTime and endTime in Unix milliseconds to narrow the search. Requires logs:FilterLogEvents.

```sh
python3 example/new_app.py cloudwatchlogs/filter_log_events ../cloudwatchlogs-demo
```

## codeartifact

### Trace CodeArtifact upstream repositories

The app follows domain ownership and repository names to list upstreams. Grant codeartifact:ListDomains, codeartifact:ListRepositoriesInDomain and codeartifact:DescribeRepository.

```sh
python3 example/new_app.py codeartifact/describe_repository ../artifact-demo
```

## codebuild

### Review CodeBuild results

Grant codebuild:ListProjects, codebuild:ListBuildsForProject and codebuild:BatchGetBuilds for the read-only report. The separate start_build example runs the configured zig-demo build and may incur charges.

```sh
python3 example/new_app.py codebuild/list_builds_for_project ../codebuild-demo
```

### Count build results by project

Grant codebuild:ListBuilds and codebuild:BatchGetBuilds. The report follows every page and groups build statuses by project, counting missing IDs separately.

```sh
python3 example/new_app.py codebuild/list_builds ../codebuild-demo
```

## codecommit

### Inspect CodeCommit branch heads

Grant codecommit:ListRepositories, codecommit:ListBranches, codecommit:GetBranch and codecommit:GetCommit. The report shows commit IDs and parent counts without printing messages. Replace zig-source and main for individual examples.

```sh
python3 example/new_app.py codecommit/list_branches ../codecommit-demo
```

### Audit default branches in CodeCommit

Grant codecommit:ListRepositories and codecommit:BatchGetRepositories. The app groups names in batches of 25, reports missing repositories and lookup errors, and exits with IncompleteInventory if any lookup failed.

```sh
python3 example/new_app.py codecommit/batch_get_repositories ../codecommit-demo
```

## codeconnections

### Check GitHub connection status

List GitHub connections in the configured region with their names, status and ARNs. A newly created connection may be PENDING until you authorize the provider in the AWS console.

```sh
python3 example/new_app.py codeconnections/list_connections ../connection-report
```

## cognito

### Review Cognito app clients

Grant cognito-idp:ListUserPools, cognito-idp:ListUserPoolClients and cognito-idp:DescribeUserPoolClient. The report omits client secrets. A null flag means the response omitted the setting. Replace the pool and client IDs in the individual example.

```sh
python3 example/new_app.py cognito/list_user_pool_clients ../cognito-demo
```

## computeoptimizer

### Review Compute Optimizer findings

Grant compute-optimizer:GetEnrollmentStatus and compute-optimizer:GetRecommendationSummaries. For active enrollment the report prints account IDs and finding counts by resource type across all pages. The app never changes enrollment.

```sh
python3 example/new_app.py computeoptimizer/get_recommendation_summaries ../computeoptimizer-demo
```

## config

### Check AWS Config recording

Grant config:DescribeConfigurationRecorders, config:DescribeConfigurationRecorderStatus and config:DescribeDeliveryChannels. The report matches status by recorder name and lists regional delivery destinations separately.

```sh
python3 example/new_app.py config/describe_configuration_recorders ../config-demo
```

## credentials

### Load a static profile offline

Use zig build example-credentials-shared-profile for a local fixture. In your application pass .{ .env = init.environ_map } to aws.SharedProfile.load and pass profile.config() to Client.initConfigured. Deinit the client before the profile. AWS_PROFILE selects the profile, default otherwise. Explicit paths override AWS_CONFIG_FILE and AWS_SHARED_CREDENTIALS_FILE, then ~/.aws applies. Explicit region overrides AWS_REGION, AWS_DEFAULT_REGION and file values in order. Credentials files take precedence as a complete set. Each file must be under 1 MiB. External credential processes, role and SSO profiles are rejected.

In the generated app, zig build run -- --live loads the selected static profile and prints only the region without making network requests.

```sh
python3 example/new_app.py credentials/shared_profile ../credentials-demo
```

## directoryservice

### Inspect directory logging

The app pages through directories and counts the log subscriptions for each ID. Grant ds:DescribeDirectories and ds:ListLogSubscriptions.

```sh
python3 example/new_app.py directoryservice/describe_directories ../directory-report
```

## dynamodb

### Store an order in DynamoDB

The app creates zig-order-demo with a string partition key and numeric sort key. It waits for ACTIVE, conditionally writes an order and reads it back consistently. The table remains after the run and can incur charges. Clean up with dynamodb/delete_table only after verifying the table is yours.

```sh
python3 example/new_app.py dynamodb/create_table ../dynamodb-demo
```

### Check DynamoDB retention

Replace Example with your table name. Grant DescribeTable, DescribeTimeToLive and DescribeContinuousBackups. The report is read-only. The separate update_time_to_live example enables automatic deletion based on expiresAt (numeric Unix seconds). Use a disposable table.

```sh
python3 example/new_app.py dynamodb/describe_continuous_backups ../dynamodb-demo
```

### Review DynamoDB snapshots

Replace Example with a table name. Grant dynamodb:ListBackups and dynamodb:DescribeBackup to report status and size. The separate create_backup example starts an asynchronous backup and can incur ongoing storage charges.

```sh
python3 example/new_app.py dynamodb/list_backups ../dynamodb-demo
```

### Read order lines and retry pending keys

Use the zig-order-demo table from create_table or edit the table and keys in src/operation.zig. Grant dynamodb:BatchGetItem. The app retries pending keys after 100, 200 and 400 ms before reporting missing lines.

```sh
python3 example/new_app.py dynamodb/batch_get_item ../dynamodb-demo
```

### Edit one disposable item safely

Use a test table with only a string partition key pk. Grant dynamodb:PutItem, GetItem, UpdateItem and DeleteItem on it. After the offline run below, run zig build run -- --live Example demo-42. The app rejects existing keys, reads consistently and deletes only its own updated item. On conflict, inspect the item before retrying. An interrupted run can leave a test item.

```sh
python3 example/new_app.py dynamodb/crud ../dynamodb-demo
```

## dynamodbstreams

### Count DynamoDB stream shards

The app follows both stream and shard pages and prints table, status and view type without reading records. Grant dynamodb:ListStreams and dynamodb:DescribeStream.

```sh
python3 example/new_app.py dynamodbstreams/describe_stream ../streams-demo
```

### Sample DynamoDB changes

Set the table name in src/operation.zig. Read up to three pages per shard and print counts without item data. Save the sequence number per stream and shard after processing, then resume with AFTER_SEQUENCE_NUMBER. Grant dynamodb:ListStreams, dynamodb:DescribeStream, dynamodb:GetShardIterator and dynamodb:GetRecords.

```sh
python3 example/new_app.py dynamodbstreams/get_records ../dynamodbstreams-demo
```

## ec2

### Review subnet capacity

Grant ec2:DescribeVpcs and ec2:DescribeSubnets. Totals cover available IPv4 addresses in existing subnets only. Unallocated VPC ranges are excluded.

```sh
python3 example/new_app.py ec2/describe_vpcs ../ec2-demo
```

### Count security groups by VPC

Grant ec2:DescribeVpcs and ec2:DescribeSecurityGroups. The app uses each VPC ID as a filter, prints group names and IDs, and counts all pages.

```sh
python3 example/new_app.py ec2/describe_security_groups ../ec2-demo
```

### Check zone availability in the configured region

Grant ec2:DescribeRegions and ec2:DescribeAvailabilityZones. The report matches AWS_REGION to the enabled region list and prints zone names, IDs and states. Compare IDs across accounts.

```sh
python3 example/new_app.py ec2/describe_availability_zones ../ec2-demo
```

### Match default routes to internet gateways

Grant ec2:DescribeRouteTables and ec2:DescribeInternetGateways. The report matches IPv4 and IPv6 default routes to attached gateways by ID and VPC. NAT routes can also be valid. This check alone cannot establish public reachability.

```sh
python3 example/new_app.py ec2/describe_route_tables ../ec2-demo
```

## ecr

### Review ECR image tags and scanning rules

Grant ecr:GetRegistryScanningConfiguration, ecr:DescribeRepositories and ecr:DescribeImages. The report lists registry rules and image tags. It does not start a scan or report vulnerability findings.

```sh
python3 example/new_app.py ecr/get_registry_scanning_configuration ../ecr-demo
```

### Find ECR repositories without owners

The audit prints ARNs missing a nonempty owner tag. Grant ecr:DescribeRepositories and ecr:ListTagsForResource. The separate write examples overwrite or remove owner on zig-demo. Use a disposable resource.

```sh
python3 example/new_app.py ecr/list_tags_for_resource ../ecr-demo
```

## ecrpublic

### Inspect ECR Public images

Use us-east-1 for this example. The report passes each repository name and registry ID to DescribeImages and prints digests and tag counts. Grant ecr-public:DescribeRepositories and ecr-public:DescribeImages. Anyone can pull images pushed to public repositories.

```sh
python3 example/new_app.py ecrpublic/describe_repositories ../public-images
```

## ecs

### Check ECS service capacity

Grant ecs:ListClusters, ecs:ListServices, ecs:DescribeServices and ecs:ListTasks. The report compares running and desired counts per service. The cluster total includes standalone tasks with desired status RUNNING.

```sh
python3 example/new_app.py ecs/list_services ../ecs-demo
```

### Find ECS clusters without owners

The audit prints ARNs missing a nonempty owner tag. Grant ecs:ListClusters and ecs:ListTagsForResource. The separate write examples overwrite or remove owner on zig-demo. Use a disposable resource.

```sh
python3 example/new_app.py ecs/list_tags_for_resource ../ecs-demo
```

## efs

### Check EFS storage usage

Grant DescribeFileSystems, DescribeMountTargets and DescribeAccessPoints on elasticfilesystem to report storage usage and connection details by file system ID.

```sh
python3 example/new_app.py efs/describe_file_systems ../efs-report
```

## eks

### Review EKS managed node groups

Grant eks:ListClusters, eks:DescribeCluster and eks:ListNodegroups to report the Kubernetes version and managed node groups for each cluster.

```sh
python3 example/new_app.py eks/list_clusters ../eks-report
```

## elasticache

### Inspect ElastiCache status

The report indexes replication groups by ID and shows their status alongside each cluster. It also lists standalone clusters. Grant elasticache:DescribeCacheClusters and elasticache:DescribeReplicationGroups.

```sh
python3 example/new_app.py elasticache/describe_cache_clusters ../elasticache-report
```

### Count editable ElastiCache settings

Count modifiable parameters per group, excluding node-type-specific settings. Grant elasticache:DescribeCacheParameterGroups and elasticache:DescribeCacheParameters.

```sh
python3 example/new_app.py elasticache/describe_cache_parameters ../elasticache-demo
```

## elasticbeanstalk

### Inspect Elastic Beanstalk deployments

The report matches deployed version labels within each application. Grant elasticbeanstalk:DescribeApplications, elasticbeanstalk:DescribeApplicationVersions and elasticbeanstalk:DescribeEnvironments.

```sh
python3 example/new_app.py elasticbeanstalk/describe_applications ../elasticbeanstalk-report
```

### Check deployment package formats

The app matches environment stack names against the regional catalog and prints permitted package types. Grant elasticbeanstalk:ListAvailableSolutionStacks and elasticbeanstalk:DescribeEnvironments.

```sh
python3 example/new_app.py elasticbeanstalk/list_available_solution_stacks ../elasticbeanstalk-demo
```

## elbv2

### Review load balancer configuration

Grant elasticloadbalancing:DescribeLoadBalancers, elasticloadbalancing:DescribeListeners and elasticloadbalancing:DescribeTargetGroups. The report lists ports and target groups per balancer without inferring routing rules.

```sh
python3 example/new_app.py elbv2/describe_load_balancers ../elbv2-report
```

### Review target health by group

Grant elasticloadbalancing:DescribeTargetGroups and elasticloadbalancing:DescribeTargetHealth. The app counts healthy targets and prints the state and reason for other targets.

```sh
python3 example/new_app.py elbv2/describe_target_health ../elbv2-demo
```

## eventbridge

### Review EventBridge rule targets

The report lists rules starting with zig-demo- on the default bus and counts targets without printing their payloads. Grant events:ListRules and events:ListTargetsByRule. The separate put_rule example writes a disabled rule and replaces settings if the name exists.

```sh
python3 example/new_app.py eventbridge/list_rules ../eventbridge-demo
```

### Find rules targeting an SQS queue

Set the queue name in src/operation.zig. The report resolves the queue ARN and checks every event bus, including disabled rules. Grant sqs:GetQueueUrl, sqs:GetQueueAttributes, events:ListEventBuses and events:ListRuleNamesByTarget.

```sh
python3 example/new_app.py eventbridge/list_rule_names_by_target ../eventbridge-demo
```

## firehose

### Find Firehose streams without owners

The report lists delivery streams missing a nonempty owner tag. Grant firehose:ListDeliveryStreams and firehose:ListTagsForDeliveryStream. The separate write examples overwrite or delete owner on zig-demo. Use a disposable stream.

```sh
python3 example/new_app.py firehose/list_tags_for_delivery_stream ../firehose-demo
```

### Send checkout events to Firehose

Live execution sends two newline-delimited JSON records to the zig-demo test stream with firehose:PutRecordBatch. Match responses by index and retry only transient failures. Acceptance does not confirm delivery to the destination.

```sh
python3 example/new_app.py firehose/put_record_batch ../firehose-demo
```

## glue

### Review Glue catalog tables

Grant glue:GetDatabases, glue:GetTables and glue:GetPartitions. The report counts data columns separately from partition keys and walks all partition pages without printing values.

```sh
python3 example/new_app.py glue/get_tables ../glue-demo
```

### Review Glue table schema history

Set db in src/operation.zig. The app prints column and partition key counts for every revision, including older table definitions. Grant glue:GetTables and glue:GetTableVersions.

```sh
python3 example/new_app.py glue/get_table_versions ../glue-demo
```

## guardduty

### Check GuardDuty in the selected region

Grant guardduty:ListDetectors and guardduty:GetDetector. Set AWS_REGION to the region to check. The app looks up each detector and reports status and publishing frequency. An empty list is reported separately from a disabled detector.

```sh
python3 example/new_app.py guardduty/get_detector ../guard-demo
```

## iot

### Review IoT device registrations

Grant iot:ListThings and iot:ListThingPrincipals to report registry versions and attached principal counts per device.

```sh
python3 example/new_app.py iot/list_things ../iot-report
```

## kafka

### Review Amazon MSK configurations

The app resolves configuration ARNs and prints the latest revision and associated Kafka versions. Grant kafka:ListConfigurations and kafka:DescribeConfiguration.

```sh
python3 example/new_app.py kafka/describe_configuration ../msk-demo
```

### Inspect broker configuration sizes

Grant kafka:ListConfigurations and kafka:DescribeConfigurationRevision. The app uses each latest revision to report decoded size without logging server properties. For full history run list_configuration_revisions with kafka:ListConfigurationRevisions as well.

```sh
python3 example/new_app.py kafka/describe_configuration_revision ../kafka-demo
```

## kinesis

### Audit Kinesis retention

Grant kinesis:ListStreams and kinesis:DescribeStreamSummary to report open shards and retention hours across all pages without reading records.

```sh
python3 example/new_app.py kinesis/list_streams ../kinesis-demo
```

### Audit Kinesis stream tags

The report pages through streams and counts tags without printing values. Live use requires kinesis:ListStreams and kinesis:ListTagsForStream. The separate write examples overwrite or remove demo-owner on zig-demo. Use a disposable stream.

```sh
python3 example/new_app.py kinesis/list_tags_for_stream ../kinesis-demo
```

### Stream sensor readings in batches

Live execution writes two readings to the zig-demo test stream with kinesis:PutRecords. Pass raw bytes. Match results by index and retry only transient failures.

```sh
python3 example/new_app.py kinesis/put_records ../kinesis-demo
```

### Inspect Kinesis stream consumers

The report resolves zig-demo to its ARN and checks each consumer. Grant kinesis:DescribeStreamSummary, kinesis:ListStreamConsumers and kinesis:DescribeStreamConsumer. Registration may incur charges. Only use the write examples on a disposable stream with a dedicated zig-worker consumer. Deregistration interrupts its reads.

```sh
python3 example/new_app.py kinesis/describe_stream_consumer ../kinesis-demo
```

## kinesisvideo

### Check video retention

Grant kinesisvideo:ListStreams and kinesisvideo:GetDataEndpoint to report retention and GET_MEDIA endpoints for active streams. No media is downloaded.

```sh
python3 example/new_app.py kinesisvideo/list_streams ../video-report
```

### Review retention on video streams without owners

Grant kinesisvideo:ListStreams and kinesisvideo:ListTagsForStream. The report shows retention for streams without a nonempty owner tag. The write examples replace or delete owner on zig-demo. Use a disposable stream.

```sh
python3 example/new_app.py kinesisvideo/list_tags_for_stream ../kinesisvideo-demo
```

## kms

### Review KMS keys and aliases

Grant kms:ListKeys, kms:DescribeKey and kms:ListAliases to report each regional key and its aliases. The report reads metadata only. Replace alias/zig-demo in the single-key example.

```sh
python3 example/new_app.py kms/list_keys ../kms-demo
```

### Check key rotation by alias

Set alias in src/operation.zig to an alias for a symmetric KMS key. The report resolves it to a key ARN and reads the rotation schedule without changing it. Grant kms:DescribeKey and kms:GetKeyRotationStatus.

```sh
python3 example/new_app.py kms/get_key_rotation_status ../kms-demo
```

### Check key ownership and rotation

Point alias/zig-demo at a disposable customer-managed symmetric encryption key. Grant kms:DescribeKey, kms:ListResourceTags and kms:GetKeyRotationStatus for the report. The write examples overwrite or delete demo-owner using kms:TagResource or kms:UntagResource. Tags may change access.

```sh
python3 example/new_app.py kms/list_resource_tags ../kms-demo
```

### KMS round trip

The app encrypts, decrypts with the same context and checks the result without printing plaintext. In src/operation.zig set a symmetric key ARN in your region. Grant kms:Encrypt and kms:Decrypt. Keep sensitive values out of the context.

```sh
python3 example/new_app.py kms/encrypt ../kms-demo
```

## lambda

### Inspect Lambda deployments

Set the function name in src/operation.zig. The report joins version runtimes to aliases using lambda:ListVersionsByFunction and lambda:ListAliases. It shows each primary version and omits weighted traffic splits.

```sh
python3 example/new_app.py lambda/list_aliases ../lambda-demo
```

### Review Lambda ownership

Grant lambda:ListFunctions and lambda:ListTags to report the team tag across all pages. The separate write examples overwrite or remove team on zig-demo. Use a test function.

```sh
python3 example/new_app.py lambda/list_tags ../lambda-demo
```

### Review Lambda event sources

Grant lambda:ListEventSourceMappings and lambda:GetEventSourceMapping. The report resolves mapping IDs to source and function ARNs, status and batch settings without invoking functions.

```sh
python3 example/new_app.py lambda/get_event_source_mapping ../lambda-demo
```

## macie2

### Check automated sensitive data discovery

Choose a region with Macie enabled. Grant macie2:GetMacieSession and macie2:GetAutomatedDiscoveryConfiguration. The app reports session and discovery settings separately from the organization member policy. It cannot establish coverage for individual buckets.

```sh
python3 example/new_app.py macie2/get_automated_discovery_configuration ../macie-demo
```

## opensearch

### Inspect OpenSearch domains

Grant es:ListDomainNames and es:DescribeDomain to report the engine version, data node count and instance type for each regional domain.

```sh
python3 example/new_app.py opensearch/list_domain_names ../search-report
```

## organizations

### Check the caller’s organization role

Grant organizations:DescribeOrganization. The app compares the STS caller account with the organization’s management account without printing account IDs or email addresses. Use commercial AWS credentials for an organization member or management account. This comparison does not establish administrator permissions.

```sh
python3 example/new_app.py organizations/describe_organization ../org-demo
```

## polly

### Find Korean Polly voices and lexicons

Grant polly:DescribeVoices and polly:ListLexicons. Edit language in src/operation.zig to list voice IDs, engines and lexicons for another language. The app makes no synthesis requests.

```sh
python3 example/new_app.py polly/describe_voices ../polly-demo
```

## rds

### Count snapshots by RDS instance

The app pages through snapshots for each instance ID. Counts exclude cluster snapshots. Grant rds:DescribeDBInstances and rds:DescribeDBSnapshots.

```sh
python3 example/new_app.py rds/describe_db_instances ../snapshot-report
```

### Review RDS parameter overrides

Grant rds:DescribeDBParameterGroups and rds:DescribeDBParameters to list user-defined parameter names and apply types by group. Values are omitted from the output.

```sh
python3 example/new_app.py rds/describe_db_parameter_groups ../rds-demo
```

### Review database network capacity

Grant rds:DescribeDBSubnetGroups and ec2:DescribeSubnets. The report lists each group’s VPC subnets with zone and available IPv4 count. Only rows marked listed member=true match IDs returned by RDS.

```sh
python3 example/new_app.py rds/describe_db_subnet_groups ../rds-demo
```

### Find parameter groups for PostgreSQL releases

Grant rds:DescribeDBEngineVersions and rds:DescribeDBParameterGroups. Set engine in src/operation.zig. The report counts existing groups in each release’s family across all pages. A family match does not verify individual settings or an upgrade path.

```sh
python3 example/new_app.py rds/describe_db_engine_versions ../rds-demo
```

## redshift

### Map Redshift clusters to VPCs

The app follows each cluster’s subnet group to print its VPC, node type and status. Grant redshift:DescribeClusters and redshift:DescribeClusterSubnetGroups.

```sh
python3 example/new_app.py redshift/describe_clusters ../redshift-demo
```

## resourceexplorer2

### Check a regional Resource Explorer index

Grant resource-explorer-2:ListIndexes, resource-explorer-2:GetIndex and resource-explorer-2:ListViews. The app finds AWS_REGION in the index list, checks the ARN and lists view ARNs only for an active index.

```sh
python3 example/new_app.py resourceexplorer2/get_index ../explorer-demo
```

## resourcegroups

### Count resources by group

Grant resource-groups:ListGroups and resource-groups:ListGroupResources to count resources by type in each group. Query errors stop the report.

```sh
python3 example/new_app.py resourcegroups/list_groups ../group-report
```

## route53

### Review Route 53 records

The report lists record names and types in each hosted zone. Grant route53:ListHostedZones and route53:ListResourceRecordSets. Output can contain internal host names.

```sh
python3 example/new_app.py route53/list_hosted_zones ../dns-report
```

### Check hosted zone ownership

Grant route53:ListHostedZones and route53:ListTagsForResource. The report lists zones with a missing or empty owner tag without printing tag values.

```sh
python3 example/new_app.py route53/list_tags_for_resource ../route53-demo
```

## s3

### Check S3 bucket versioning

The app lists general-purpose buckets in AWS_REGION and checks versioning for each one. Grant s3:ListAllMyBuckets and s3:GetBucketVersioning. The report distinguishes never-enabled buckets from suspended ones.

```sh
python3 example/new_app.py s3/list_buckets ../s3-demo
```

### Check S3 tag coverage

Replace examplebucket and demo/ with a bucket and a small prefix. Grant s3:GetBucketTagging, s3:ListBucket and s3:GetObjectTagging. The report makes one tag request per listed object and prints counts only.

```sh
python3 example/new_app.py s3/get_bucket_tagging ../s3-demo
```

### Verify an S3 file round trip

Use an unversioned test bucket in AWS_REGION. Grant s3:PutObject, s3:GetObject and s3:DeleteObject on zig-roundtrip/* only. After the offline run below, use zig build run -- --live BUCKET INPUT OUTPUT with a new output path. Files under 8 MiB are buffered and checked byte for byte. The app deletes its random object. Check the printed key if interrupted. Versioned buckets may retain prior versions.

```sh
python3 example/new_app.py s3/file_roundtrip ../s3-demo
```

## savingsplans

### Match active Savings Plans to offerings

Grant savingsplans:DescribeSavingsPlans and savingsplans:DescribeSavingsPlansOfferings. The app matches active contracts by offering ID and counts unmatched plans separately. It uses the commercial global endpoint and makes no purchases.

```sh
python3 example/new_app.py savingsplans/describe_savings_plans_offerings ../savingsplans-demo
```

## scheduler

### Review schedules by group

Grant scheduler:ListScheduleGroups and scheduler:ListSchedules to list each group and check which schedules are enabled.

```sh
python3 example/new_app.py scheduler/list_schedule_groups ../schedule-report
```

### Check schedules and delivery targets

Grant scheduler:ListScheduleGroups, scheduler:ListSchedules and scheduler:GetSchedule. The report shows timing, state and target ARN without printing the target payload.

```sh
python3 example/new_app.py scheduler/get_schedule ../scheduler-demo
```

## schemas

### Review schema version counts

Grant schemas:ListRegistries and schemas:ListSchemas to list schema names and version counts for each registry.

```sh
python3 example/new_app.py schemas/list_registries ../schema-report
```

### Review EventBridge schema revisions

Set registry in src/operation.zig. The app requests each version and prints its format and byte length without printing schema content. Grant schemas:ListSchemas, schemas:ListSchemaVersions and schemas:DescribeSchema.

```sh
python3 example/new_app.py schemas/describe_schema ../schemas-demo
```

## secretsmanager

### Check rotation without reading secrets

Grant secretsmanager:ListSecrets, secretsmanager:DescribeSecret and secretsmanager:ListSecretVersionIds. The report prints aggregate counts only. It needs no GetSecretValue permission.

```sh
python3 example/new_app.py secretsmanager/list_secrets ../secretsmanager-demo
```

### Find secrets without owners

Grant secretsmanager:DescribeSecret on app/database. The app checks owner and rotation without reading secret values. Use tag_resource and untag_resource only on a disposable secret with TagResource or UntagResource permission. Tags can affect access. Checks and writes are separate requests.

```sh
python3 example/new_app.py secretsmanager/describe_secret ../secretsmanager-demo
```

## securityhub

### Review Security Hub subscriptions

Choose a region with Security Hub CSPM enabled. Grant securityhub:DescribeStandards and securityhub:GetEnabledStandards. The report looks up standard names by ARN across all pages. READY means the subscription is ready and says nothing about individual control findings.

```sh
python3 example/new_app.py securityhub/get_enabled_standards ../hub-demo
```

## ses

### Verify an SES template

The app creates zig-demo-welcome, then reads back its subject, text and HTML. It sends no email. Grant ses:CreateTemplate and ses:GetTemplate. Use ses/delete_template to remove the test template after checking its name.

```sh
python3 example/new_app.py ses/create_template ../ses-report
```

### Audit SES identities

Grant ses:ListIdentities and ses:GetIdentityVerificationAttributes. The app reports counts per region without printing addresses or verification tokens.

```sh
python3 example/new_app.py ses/get_identity_verification_attributes ../ses-demo
```

## sns

### Connect SNS to an SQS queue

Replace the topic ARN and queue name in src/operation.zig. The app resolves QueueArn before subscribing. For delivery, allow sns.amazonaws.com to perform sqs:SendMessage on this queue with aws:SourceArn restricted to the topic. This app leaves the queue policy unchanged. Use sns/list_subscriptions_by_topic to inspect subscriptions without printing endpoints.

```sh
python3 example/new_app.py sns/subscribe ../sns-demo
```

### Review SNS subscriptions

Grant sns:ListTopics, sns:GetTopicAttributes, sns:ListSubscriptionsByTopic and sns:GetSubscriptionAttributes. The report skips attribute requests for pending subscriptions without an ARN and omits endpoint addresses.

```sh
python3 example/new_app.py sns/get_topic_attributes ../sns-demo
```

## sqs

### Review queue ownership

Grant sqs:ListQueues and sqs:ListQueueTags to report the team tag across all pages. The separate tag_queue and untag_queue examples overwrite or remove team on zig-demo. Use a test queue.

```sh
python3 example/new_app.py sqs/list_queue_tags ../sqs-demo
```

### Submit invoice jobs in one request

Use a disposable standard queue named zig-batch with sqs:GetQueueUrl and sqs:SendMessage permissions. Live execution sends two jobs. Match failures by Id and retry only transient failures to avoid resending successful jobs.

```sh
python3 example/new_app.py sqs/send_message_batch ../sqs-demo
```

### Acknowledge processed export jobs

Use an empty zig-batch test queue without other consumers. The app sends two jobs and deletes only matching message IDs using their receipt handles. Other messages may become temporarily invisible. Grant sqs:GetQueueUrl, sqs:SendMessage, sqs:ReceiveMessage and sqs:DeleteMessage.

```sh
python3 example/new_app.py sqs/delete_message_batch ../sqs-demo
```

### Trace queues feeding a dead-letter queue

Replace zig-dlq in src/operation.zig with the dead-letter queue name. Grant sqs:GetQueueUrl and sqs:ListDeadLetterSourceQueues. The report follows all pages without receiving messages.

```sh
python3 example/new_app.py sqs/list_dead_letter_source_queues ../sqs-demo
```

### Process jobs and acknowledge success

Use a disposable queue and grant sqs:GetQueueUrl, sqs:ReceiveMessage and sqs:DeleteMessage. After the offline run, use zig build run -- --live jobs 10 for ten polls of up to five seconds each. The sample accepts ping, prints its ID and deletes it. Other bodies remain for retry after the queue visibility timeout. Replace handle with idempotent work. Set the timeout longer than processing and configure a dead-letter queue. Each poll frees its own arena.

```sh
python3 example/new_app.py sqs/worker ../sqs-demo
```

## ssm

### Check a Parameter Store write

The app creates /zig-demo/feature-flag and verifies it without printing the value. Existing parameters are protected unless you set Overwrite to true. Use SecureString for secrets. Only run delete_parameter for a demo parameter you own.

```sh
python3 example/new_app.py ssm/put_parameter ../ssm-demo
```

### Find Parameter Store entries without a team

Grant ssm:DescribeParameters and ssm:ListTagsForResource. The report counts parameters missing a nonempty team tag across all pages. It prints no parameter names or tag values.

```sh
python3 example/new_app.py ssm/describe_parameters ../ssm-demo
```

### Check required application settings

Edit names in src/operation.zig and grant ssm:GetParameters. The app checks two settings without decryption, prints names and types only, and exits with IncompleteConfiguration for missing settings.

```sh
python3 example/new_app.py ssm/get_parameters ../ssm-demo
```

### Audit a feature flag

Set name in src/operation.zig to an existing parameter. Grant ssm:GetParameterHistory only on that parameter. This permission exposes historical and current values. The report requests no decryption and prints only metadata across all pages.

```sh
python3 example/new_app.py ssm/get_parameter_history ../ssm-demo
```

## stepfunctions

### Count failed Standard workflow executions

Grant states:ListStateMachines and states:ListExecutions. The report counts FAILED statuses across all available pages per Standard workflow. It skips Express workflows and does not fetch execution payloads.

```sh
python3 example/new_app.py stepfunctions/list_state_machines ../stepfunctions-demo
```

### Trace the latest Standard workflow run

For each Standard workflow, print the latest run’s events newest first, without requesting input or output. Grant states:ListStateMachines, states:ListExecutions and states:GetExecutionHistory.

```sh
python3 example/new_app.py stepfunctions/get_execution_history ../stepfunctions-demo
```

## xray

### Review X-Ray insight settings

Grant xray:GetGroups and xray:GetGroup to check insight and notification settings for every group.

```sh
python3 example/new_app.py xray/get_groups ../xray-report
```
