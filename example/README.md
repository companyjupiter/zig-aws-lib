# AWS examples by operation

English · [한국어](README.ko.md)

Run any single example from the repository root with Zig 0.17.1.

```sh
zig build example-s3-put-object
zig build example-dynamodb-get-item
zig build example-s3-presign-download
zig build examples  # all examples
```

The same individual commands work inside `example/`. Run `zig build run` there for all examples. The [catalog](catalog.zig) and [build steps](../build.zig) serve both projects.

The [runner](main.zig) verifies that service calls return MissingCredentials before network access. It uses dummy credentials only for local signing. This checks neither AWS permissions nor live responses.

Each run function takes a client and an arena allocator. The S3 file example hashes build.zig in the working directory. DynamoDB examples assume a string partition key named pk.

[Application APIs and error recovery](APPS.md)

Run `zig build resilience` at the repository root for [local fault injection](../tests/integration/resilience.py). Check three attempts on 503 reads, recovery after 429, one delete attempt, cyclic S3 tokens and allocation cleanup across 32 SQS polls. The test client sets a one-second attempt limit.

Client.initConfigured(gpa, io, .{ .env = init.environ_map, .chain = &chain }) checks explicit credentials first, then the supplied environment, then an ordered aws.CredentialChain. Only MissingCredentials permits fallback. Partial keys fail before a request. Keep inputs alive and use one chain per serial client. Run zig build example-credentials-provider with dummy keys.

Share CredentialCache with a thread-safe allocator and one Binding per serial client. Keep the source alive and release clients and bindings before the cache. Resolve refreshes within 60 seconds of expiry by default. Failed refreshes propagate instead of serving stale keys. The example uses a local clock and dummy credentials. `zig build example-credentials-cache`

Use RoleProvider.init with a dedicated regional STS client and an environment map. Supports AWS_ROLE_ARN with AWS_WEB_IDENTITY_TOKEN_FILE, or config role_arn with source_profile or web_identity_token_file. Tokens reload on resolution. Keep the source alive and wrap it in CredentialCache for reuse. This example runs offline. `zig build example-credentials-role`

In the generated app set AWS_REGION and either AWS_PROFILE or the web identity variables. The --live command contacts STS and prints only the account ID.

```sh
python3 example/new_app.py credentials/role ../role-demo
cd ../role-demo
zig build run
```

ContainerProvider.init(gpa, env) accepts ECS relative paths or EKS full URIs over HTTP on 169.254.170.2, 169.254.170.23 and [fd00:ec2::23]. Token files (16 KiB) reload on refresh. No redirects, 2 s HTTP deadline, 64 KiB response. Keep env alive and use keys before refresh or deinit. Offline demo. `zig build example-credentials-container`

Opt in to EC2 with ImdsProvider.init(gpa, env). IMDSv2 only, 2 s per request, one retry on 401. Keep env alive and consume keys before refresh or deinit. The demo sets AWS_EC2_METADATA_DISABLED=true. `zig build example-credentials-imds`

SsoProvider.init(gpa, .{ .env = env }) reads AWS_PROFILE and the CLI login cache. Named sessions refresh in memory only. Legacy cache expiry or SsoLoginRequired needs a new CLI login. Retry SsoRefreshFailed later. Keep env alive, use keys before refresh or deinit. Offline demo. `zig build example-credentials-sso`

## Pin and verify a build

Use Zig 0.17.1 and review [compatibility and changes](../CHANGELOG.md). Run this at the Git checkout root. It packages the HEAD commit, excludes uncommitted edits and verifies hash rejection and a clean consumer build over localhost. It does not publish anything.

```sh
zig build release-check
```

Keep the archive under zig-out/COMMIT/ and its printed package hash. In your consumer, replace COMMIT with the full commit ID and commit both URL and hash in build.zig.zon. Repository access is required. For a local file install, repeat zig fetch with the same file on each new machine.

```sh
zig fetch --save=zig_aws_lib "git+https://github.com/companyjupiter/zig-aws-lib.git#COMMIT"
```

## Run a real application

From the repository root, build the [SQS CLI](application/src/main.zig). Its [lookup function](application/src/operation.zig) resolves the queue URL and returns the visibility timeout in seconds. Use an existing queue with `sqs:GetQueueUrl` and `sqs:GetQueueAttributes` permissions.

```sh
(cd example/application && zig build run)
```

The default run prints usage. For real requests, set `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` in your shell, plus `AWS_SESSION_TOKEN` for temporary credentials. Replace the region and jobs with your values. Keep keys out of source files.

```sh
(cd example/application && AWS_REGION=us-east-1 zig build run -- --live jobs)
```

### Turn any example into an app

Pass a path from the table without its extension and a new directory outside the checkout. Only generation requires Python 3.

```sh
python3 example/new_app.py sqs/send_message ../sender
cd ../sender
zig build run
```

**Live requests can incur costs, change resources or delete data.** Review the target and inputs in `src/operation.zig`. For the sender, replace the queue name jobs and MessageBody, then run `AWS_REGION=us-east-1 zig build run -- --live` in the queue's region to see the message ID. Update the relative library path in `build.zig.zon` if you move the app.

In an existing project, use the [build configuration](application/build.zig) to import aws and copy the chosen file to src/operation.zig. Pass an initialized client and a per-request arena to `try @import("operation.zig").run(&client, arena.allocator());`. Release the arena after consuming the response.

The sender resolves the queue name and needs sqs:GetQueueUrl and sqs:SendMessage. create_queue can return an existing queue with matching attributes. Confirm you own the test queue before running delete_queue, which also deletes remaining messages.

### Check a Parameter Store write

The app creates /zig-demo/feature-flag and verifies it without printing the value. Existing parameters are protected unless you set Overwrite to true. Use SecureString for secrets. Only run delete_parameter for a demo parameter you own.

```sh
python3 example/new_app.py ssm/put_parameter ../ssm-demo
cd ../ssm-demo
zig build run
```

### Inspect resources by scaling plan

This report passes each plan name and version to the resource query. The separate creation example assumes an ECS service named api in cluster demo tagged app=demo. Check the target and task count bounds before creating a plan. Scaling can incur costs.

```sh
python3 example/new_app.py autoscalingplans/describe_scaling_plans ../scaling-report
cd ../scaling-report
zig build run
```

### Inspect CloudWatch Logs

The report follows separate group and stream cursors. Change the zig- prefix in src/operation.zig for your application. Grant logs:DescribeLogGroups and logs:DescribeLogStreams. The report prints names only.

```sh
python3 example/new_app.py cloudwatchlogs/describe_log_groups ../cloudwatchlogs-demo
cd ../cloudwatchlogs-demo
zig build run
```

### Inspect ECR Public images

Use us-east-1 for this example. The report passes each repository name and registry ID to DescribeImages and prints digests and tag counts. Grant ecr-public:DescribeRepositories and ecr-public:DescribeImages. Anyone can pull images pushed to public repositories.

```sh
python3 example/new_app.py ecrpublic/describe_repositories ../public-images
cd ../public-images
zig build run
```

### Store an order in DynamoDB

The app creates zig-order-demo with a string partition key and numeric sort key. It waits for ACTIVE, conditionally writes an order and reads it back consistently. The table remains after the run and can incur charges. Clean up with dynamodb/delete_table only after verifying the table is yours.

```sh
python3 example/new_app.py dynamodb/create_table ../dynamodb-demo
cd ../dynamodb-demo
zig build run
```

### Count snapshots by RDS instance

The app pages through snapshots for each instance ID. Counts exclude cluster snapshots. Grant rds:DescribeDBInstances and rds:DescribeDBSnapshots.

```sh
python3 example/new_app.py rds/describe_db_instances ../snapshot-report
cd ../snapshot-report
zig build run
```

### Inspect ElastiCache status

The report indexes replication groups by ID and shows their status alongside each cluster. It also lists standalone clusters. Grant elasticache:DescribeCacheClusters and elasticache:DescribeReplicationGroups.

```sh
python3 example/new_app.py elasticache/describe_cache_clusters ../elasticache-report
cd ../elasticache-report
zig build run
```

### Check CloudFormation deployments

Replace zig-demo in src/operation.zig with a stack name. The report uses the returned stack ID to load each resource page. Grant cloudformation:DescribeStacks and cloudformation:ListStackResources.

```sh
python3 example/new_app.py cloudformation/describe_stacks ../cloudformation-report
cd ../cloudformation-report
zig build run
```

### Connect SNS to an SQS queue

Replace the topic ARN and queue name in src/operation.zig. The app resolves QueueArn before subscribing. For delivery, allow sns.amazonaws.com to perform sqs:SendMessage on this queue with aws:SourceArn restricted to the topic. This app leaves the queue policy unchanged. Use sns/list_subscriptions_by_topic to inspect subscriptions without printing endpoints.

```sh
python3 example/new_app.py sns/subscribe ../sns-demo
cd ../sns-demo
zig build run
```

### Inspect Elastic Beanstalk deployments

The report matches deployed version labels within each application. Grant elasticbeanstalk:DescribeApplications, elasticbeanstalk:DescribeApplicationVersions and elasticbeanstalk:DescribeEnvironments.

```sh
python3 example/new_app.py elasticbeanstalk/describe_applications ../elasticbeanstalk-report
cd ../elasticbeanstalk-report
zig build run
```

### Check a CloudWatch metric alarm

The app monitors the maximum of Demo/Jobs over one minute and reads back the state. Actions are disabled. Choose an unused name before running live because PutMetricAlarm overwrites existing settings. Alarms can incur charges. Remove your demo alarm with cloudwatch/delete_alarms.

```sh
python3 example/new_app.py cloudwatch/put_metric_alarm ../cloudwatch-demo
cd ../cloudwatch-demo
zig build run
```

### Verify an SES template

The app creates zig-demo-welcome, then reads back its subject, text and HTML. It sends no email. Grant ses:CreateTemplate and ses:GetTemplate. Use ses/delete_template to remove the test template after checking its name.

```sh
python3 example/new_app.py ses/create_template ../ses-report
cd ../ses-report
zig build run
```

### Inspect Lambda deployments

Set the function name in src/operation.zig. The report joins version runtimes to aliases using lambda:ListVersionsByFunction and lambda:ListAliases. It shows each primary version and omits weighted traffic splits.

```sh
python3 example/new_app.py lambda/list_aliases ../lambda-demo
cd ../lambda-demo
zig build run
```

### Review Route 53 records

The report lists record names and types in each hosted zone. Grant route53:ListHostedZones and route53:ListResourceRecordSets. Output can contain internal host names.

```sh
python3 example/new_app.py route53/list_hosted_zones ../dns-report
cd ../dns-report
zig build run
```

### Check S3 bucket versioning

The app lists general-purpose buckets in AWS_REGION and checks versioning for each one. Grant s3:ListAllMyBuckets and s3:GetBucketVersioning. The report distinguishes never-enabled buckets from suspended ones.

```sh
python3 example/new_app.py s3/list_buckets ../s3-demo
cd ../s3-demo
zig build run
```

### Inspect CloudFront default cache policies

The report resolves each default cache policy ID once and skips path-specific behaviors. Grant cloudfront:ListDistributions and cloudfront:GetCachePolicy.

```sh
python3 example/new_app.py cloudfront/list_distributions ../cdn-report
cd ../cdn-report
zig build run
```

### Review API Gateway v2 deployments

For each regional API, the report reads routes and stages by API ID. Current routes can differ from the version deployed to a stage. Grant apigateway:GET on /apis and its child resources.

```sh
python3 example/new_app.py apigatewayv2/get_apis ../gateway-report
cd ../gateway-report
zig build run
```

### Review EventBridge rule targets

The report lists rules starting with zig-demo- on the default bus and counts targets without printing their payloads. Grant events:ListRules and events:ListTargetsByRule. The separate put_rule example writes a disabled rule and replaces settings if the name exists.

```sh
python3 example/new_app.py eventbridge/list_rules ../eventbridge-demo
cd ../eventbridge-demo
zig build run
```

### Inspect OpenSearch domains

Grant es:ListDomainNames and es:DescribeDomain to report the engine version, data node count and instance type for each regional domain.

```sh
python3 example/new_app.py opensearch/list_domain_names ../search-report
cd ../search-report
zig build run
```

### Check DynamoDB retention

Replace Example with your table name. Grant DescribeTable, DescribeTimeToLive and DescribeContinuousBackups. The report is read-only. The separate update_time_to_live example enables automatic deletion based on expiresAt (numeric Unix seconds). Use a disposable table.

```sh
python3 example/new_app.py dynamodb/describe_continuous_backups ../dynamodb-demo
cd ../dynamodb-demo
zig build run
```

### Audit Kinesis retention

Grant kinesis:ListStreams and kinesis:DescribeStreamSummary to report open shards and retention hours across all pages without reading records.

```sh
python3 example/new_app.py kinesis/list_streams ../kinesis-demo
cd ../kinesis-demo
zig build run
```

### Check video retention

Grant kinesisvideo:ListStreams and kinesisvideo:GetDataEndpoint to report retention and GET_MEDIA endpoints for active streams. No media is downloaded.

```sh
python3 example/new_app.py kinesisvideo/list_streams ../video-report
cd ../video-report
zig build run
```

### Inspect AWS Backup vaults

Grant backup:ListBackupVaults and backup:DescribeBackupVault to report lock status and recovery point counts. A null value means the field was absent.

```sh
python3 example/new_app.py backup/list_backup_vaults ../vault-report
cd ../vault-report
zig build run
```

### Check EFS storage usage

Grant DescribeFileSystems, DescribeMountTargets and DescribeAccessPoints on elasticfilesystem to report storage usage and connection details by file system ID.

```sh
python3 example/new_app.py efs/describe_file_systems ../efs-report
cd ../efs-report
zig build run
```

### Audit CloudWatch Logs retention

The read-only report shows retention and streams for groups starting with zig-. Grant logs:DescribeLogGroups and logs:DescribeLogStreams. Test the separate write examples on a disposable zig-demo group. The seven-day policy can delete older events. Removing it allows indefinite storage.

```sh
python3 example/new_app.py cloudwatchlogs/describe_log_groups ../cloudwatchlogs-demo
cd ../cloudwatchlogs-demo
zig build run
```

### Review schedules by group

Grant scheduler:ListScheduleGroups and scheduler:ListSchedules to list each group and check which schedules are enabled.

```sh
python3 example/new_app.py scheduler/list_schedule_groups ../schedule-report
cd ../schedule-report
zig build run
```

### Review schema version counts

Grant schemas:ListRegistries and schemas:ListSchemas to list schema names and version counts for each registry.

```sh
python3 example/new_app.py schemas/list_registries ../schema-report
cd ../schema-report
zig build run
```

### Review IoT device registrations

Grant iot:ListThings and iot:ListThingPrincipals to report registry versions and attached principal counts per device.

```sh
python3 example/new_app.py iot/list_things ../iot-report
cd ../iot-report
zig build run
```

### Review ECR image tags and scanning rules

Grant ecr:GetRegistryScanningConfiguration, ecr:DescribeRepositories and ecr:DescribeImages. The report lists registry rules and image tags. It does not start a scan or report vulnerability findings.

```sh
python3 example/new_app.py ecr/get_registry_scanning_configuration ../ecr-demo
cd ../ecr-demo
zig build run
```

### Check rotation without reading secrets

Grant secretsmanager:ListSecrets, secretsmanager:DescribeSecret and secretsmanager:ListSecretVersionIds. The report prints aggregate counts only. It needs no GetSecretValue permission.

```sh
python3 example/new_app.py secretsmanager/list_secrets ../secretsmanager-demo
cd ../secretsmanager-demo
zig build run
```

### Review KMS keys and aliases

Grant kms:ListKeys, kms:DescribeKey and kms:ListAliases to report each regional key and its aliases. The report reads metadata only. Replace alias/zig-demo in the single-key example.

```sh
python3 example/new_app.py kms/list_keys ../kms-demo
cd ../kms-demo
zig build run
```

### Find Parameter Store entries without a team

Grant ssm:DescribeParameters and ssm:ListTagsForResource. The report counts parameters missing a nonempty team tag across all pages. It prints no parameter names or tag values.

```sh
python3 example/new_app.py ssm/describe_parameters ../ssm-demo
cd ../ssm-demo
zig build run
```

### Review queue ownership

Grant sqs:ListQueues and sqs:ListQueueTags to report the team tag across all pages. The separate tag_queue and untag_queue examples overwrite or remove team on zig-demo. Use a test queue.

```sh
python3 example/new_app.py sqs/list_queue_tags ../sqs-demo
cd ../sqs-demo
zig build run
```

### Count failed Standard workflow executions

Grant states:ListStateMachines and states:ListExecutions. The report counts FAILED statuses across all available pages per Standard workflow. It skips Express workflows and does not fetch execution payloads.

```sh
python3 example/new_app.py stepfunctions/list_state_machines ../stepfunctions-demo
cd ../stepfunctions-demo
zig build run
```

### Review CodeBuild results

Grant codebuild:ListProjects, codebuild:ListBuildsForProject and codebuild:BatchGetBuilds for the read-only report. The separate start_build example runs the configured zig-demo build and may incur charges.

```sh
python3 example/new_app.py codebuild/list_builds_for_project ../codebuild-demo
cd ../codebuild-demo
zig build run
```

### Review X-Ray insight settings

Grant xray:GetGroups and xray:GetGroup to check insight and notification settings for every group.

```sh
python3 example/new_app.py xray/get_groups ../xray-report
cd ../xray-report
zig build run
```

### Count resources by group

Grant resource-groups:ListGroups and resource-groups:ListGroupResources to count resources by type in each group. Query errors stop the report.

```sh
python3 example/new_app.py resourcegroups/list_groups ../group-report
cd ../group-report
zig build run
```

### Count dashboard widgets

Grant cloudwatch:ListDashboards and cloudwatch:GetDashboard for this read-only report. Use a disposable dashboard for put_dashboard and delete_dashboards. They replace or delete zig-demo across the account.

```sh
python3 example/new_app.py cloudwatch/list_dashboards ../cloudwatch-demo
cd ../cloudwatch-demo
zig build run
```

### Review Lambda ownership

Grant lambda:ListFunctions and lambda:ListTags to report the team tag across all pages. The separate write examples overwrite or remove team on zig-demo. Use a test function.

```sh
python3 example/new_app.py lambda/list_tags ../lambda-demo
cd ../lambda-demo
zig build run
```

### Review DynamoDB snapshots

Replace Example with a table name. Grant dynamodb:ListBackups and dynamodb:DescribeBackup to report status and size. The separate create_backup example starts an asynchronous backup and can incur ongoing storage charges.

```sh
python3 example/new_app.py dynamodb/list_backups ../dynamodb-demo
cd ../dynamodb-demo
zig build run
```

### Check ECS service capacity

Grant ecs:ListClusters, ecs:ListServices, ecs:DescribeServices and ecs:ListTasks. The report compares running and desired counts per service. The cluster total includes standalone tasks with desired status RUNNING.

```sh
python3 example/new_app.py ecs/list_services ../ecs-demo
cd ../ecs-demo
zig build run
```

### Review EKS managed node groups

Grant eks:ListClusters, eks:DescribeCluster and eks:ListNodegroups to report the Kubernetes version and managed node groups for each cluster.

```sh
python3 example/new_app.py eks/list_clusters ../eks-report
cd ../eks-report
zig build run
```

### Review subnet capacity

Grant ec2:DescribeVpcs and ec2:DescribeSubnets. Totals cover available IPv4 addresses in existing subnets only. Unallocated VPC ranges are excluded.

```sh
python3 example/new_app.py ec2/describe_vpcs ../ec2-demo
cd ../ec2-demo
zig build run
```

### Review RDS parameter overrides

Grant rds:DescribeDBParameterGroups and rds:DescribeDBParameters to list user-defined parameter names and apply types by group. Values are omitted from the output.

```sh
python3 example/new_app.py rds/describe_db_parameter_groups ../rds-demo
cd ../rds-demo
zig build run
```

### Check S3 tag coverage

Replace examplebucket and demo/ with a bucket and a small prefix. Grant s3:GetBucketTagging, s3:ListBucket and s3:GetObjectTagging. The report makes one tag request per listed object and prints counts only.

```sh
python3 example/new_app.py s3/get_bucket_tagging ../s3-demo
cd ../s3-demo
zig build run
```

### Review Batch queues

Grant batch:DescribeJobQueues and batch:DescribeComputeEnvironments to review compute environment order and status by queue.

```sh
python3 example/new_app.py batch/describe_job_queues ../batch-report
cd ../batch-report
zig build run
```

### Review CloudTrail logging

Grant cloudtrail:DescribeTrails, cloudtrail:GetTrailStatus and cloudtrail:GetEventSelectors. The report uses home-region trails and summarizes logging, delivery errors and selector counts without printing event contents.

```sh
python3 example/new_app.py cloudtrail/get_trail_status ../cloudtrail-demo
cd ../cloudtrail-demo
zig build run
```

### Check AWS Config recording

Grant config:DescribeConfigurationRecorders, config:DescribeConfigurationRecorderStatus and config:DescribeDeliveryChannels. The report matches status by recorder name and lists regional delivery destinations separately.

```sh
python3 example/new_app.py config/describe_configuration_recorders ../config-demo
cd ../config-demo
zig build run
```

### Review SNS subscriptions

Grant sns:ListTopics, sns:GetTopicAttributes, sns:ListSubscriptionsByTopic and sns:GetSubscriptionAttributes. The report skips attribute requests for pending subscriptions without an ARN and omits endpoint addresses.

```sh
python3 example/new_app.py sns/get_topic_attributes ../sns-demo
cd ../sns-demo
zig build run
```

### Inventory saved Athena queries

Grant athena:ListWorkGroups, athena:ListNamedQueries and athena:BatchGetNamedQuery. The report prints database and query names and flags unprocessed IDs. It never runs queries or prints SQL.

```sh
python3 example/new_app.py athena/list_named_queries ../athena-demo
cd ../athena-demo
zig build run
```

### Review Glue catalog tables

Grant glue:GetDatabases, glue:GetTables and glue:GetPartitions. The report counts data columns separately from partition keys and walks all partition pages without printing values.

```sh
python3 example/new_app.py glue/get_tables ../glue-demo
cd ../glue-demo
zig build run
```

### Review AppConfig environments and profiles

Grant appconfig:ListApplications, appconfig:ListEnvironments and appconfig:ListConfigurationProfiles to inspect environments and profiles by application. Replace abc1234 with an application ID in the individual examples.

```sh
python3 example/new_app.py appconfig/list_applications ../appconfig-report
cd ../appconfig-report
zig build run
```

### Check EC2 Auto Scaling capacity

Grant autoscaling:DescribeAutoScalingGroups, autoscaling:DescribePolicies and autoscaling:DescribeScalingActivities. The report follows each group name to retrieve policies and scaling activity history.

~~~sh
python3 example/new_app.py autoscaling/describe_auto_scaling_groups ../autoscaling-report
cd ../autoscaling-report
zig build run
~~~

### Review load balancer configuration

Grant elasticloadbalancing:DescribeLoadBalancers, elasticloadbalancing:DescribeListeners and elasticloadbalancing:DescribeTargetGroups. The report lists ports and target groups per balancer without inferring routing rules.

~~~sh
python3 example/new_app.py elbv2/describe_load_balancers ../elbv2-report
cd ../elbv2-report
zig build run
~~~

### Review ACM certificate ownership

Grant acm:ListCertificates and acm:ListTagsForCertificate. The report uses the default certificate filters. Replace the placeholder ARN with a test certificate in the write examples, which set or remove team=demo.

```sh
python3 example/new_app.py acm/list_tags_for_certificate ../acm-demo
cd ../acm-demo
zig build run
```

### Review log filters

Grant logs:DescribeLogGroups, logs:DescribeMetricFilters and logs:DescribeSubscriptionFilters to report metrics and subscription destinations. The separate TestMetricFilter example sends synthetic messages only.

```sh
python3 example/new_app.py cloudwatchlogs/describe_metric_filters ../cloudwatchlogs-demo
cd ../cloudwatchlogs-demo
zig build run
```

### Review Cloud Map registrations

Grant servicediscovery:ListNamespaces, servicediscovery:ListServices and servicediscovery:ListInstances to count registrations, including unhealthy instances. Replace the example service ID for individual lookups.

```sh
python3 example/new_app.py cloudmap/list_services ../cloudmap-demo
cd ../cloudmap-demo
zig build run
```

### Inspect CodeCommit branch heads

Grant codecommit:ListRepositories, codecommit:ListBranches, codecommit:GetBranch and codecommit:GetCommit. The report shows commit IDs and parent counts without printing messages. Replace zig-source and main for individual examples.

```sh
python3 example/new_app.py codecommit/list_branches ../codecommit-demo
cd ../codecommit-demo
zig build run
```

### Review Cognito app clients

Grant cognito-idp:ListUserPools, cognito-idp:ListUserPoolClients and cognito-idp:DescribeUserPoolClient. The report omits client secrets. A null flag means the response omitted the setting. Replace the pool and client IDs in the individual example.

```sh
python3 example/new_app.py cognito/list_user_pool_clients ../cognito-demo
cd ../cognito-demo
zig build run
```

### Audit Kinesis stream tags

The report pages through streams and counts tags without printing values. Live use requires kinesis:ListStreams and kinesis:ListTagsForStream. The separate write examples overwrite or remove demo-owner on zig-demo. Use a disposable stream.

```sh
python3 example/new_app.py kinesis/list_tags_for_stream ../kinesis-demo
cd ../kinesis-demo
zig build run
```

### Find Firehose streams without owners

The report lists delivery streams missing a nonempty owner tag. Grant firehose:ListDeliveryStreams and firehose:ListTagsForDeliveryStream. The separate write examples overwrite or delete owner on zig-demo. Use a disposable stream.

```sh
python3 example/new_app.py firehose/list_tags_for_delivery_stream ../firehose-demo
cd ../firehose-demo
zig build run
```

### Trace the latest Standard workflow run

For each Standard workflow, print the latest run’s events newest first, without requesting input or output. Grant states:ListStateMachines, states:ListExecutions and states:GetExecutionHistory.

```sh
python3 example/new_app.py stepfunctions/get_execution_history ../stepfunctions-demo
cd ../stepfunctions-demo
zig build run
```

### Count errors across log streams

Set logGroupName and filterPattern in src/operation.zig. The app counts ERROR matches across zig-demo without logging messages. Set startTime and endTime in Unix milliseconds to narrow the search. Requires logs:FilterLogEvents.

```sh
python3 example/new_app.py cloudwatchlogs/filter_log_events ../cloudwatchlogs-demo
cd ../cloudwatchlogs-demo
zig build run
```

### Pause and resume alarm actions

Use only a disposable zig-demo-high-jobs metric alarm. The app checks ActionsEnabled before and after disabling actions. This can suppress notifications. Run enable_alarm_actions after maintenance if actions were previously enabled. Grant cloudwatch:DescribeAlarms and the corresponding cloudwatch:DisableAlarmActions or cloudwatch:EnableAlarmActions permission.

```sh
python3 example/new_app.py cloudwatch/disable_alarm_actions ../cloudwatch-demo
cd ../cloudwatch-demo
zig build run
```

### Check required application settings

Edit names in src/operation.zig and grant ssm:GetParameters. The app checks two settings without decryption, prints names and types only, and exits with IncompleteConfiguration for missing settings.

```sh
python3 example/new_app.py ssm/get_parameters ../ssm-demo
cd ../ssm-demo
zig build run
```

### Check key rotation by alias

Set alias in src/operation.zig to an alias for a symmetric KMS key. The report resolves it to a key ARN and reads the rotation schedule without changing it. Grant kms:DescribeKey and kms:GetKeyRotationStatus.

```sh
python3 example/new_app.py kms/get_key_rotation_status ../kms-demo
cd ../kms-demo
zig build run
```

### Find ECR repositories without owners

The audit prints ARNs missing a nonempty owner tag. Grant ecr:DescribeRepositories and ecr:ListTagsForResource. The separate write examples overwrite or remove owner on zig-demo. Use a disposable resource.

```sh
python3 example/new_app.py ecr/list_tags_for_resource ../ecr-demo
cd ../ecr-demo
zig build run
```

### Find ECS clusters without owners

The audit prints ARNs missing a nonempty owner tag. Grant ecs:ListClusters and ecs:ListTagsForResource. The separate write examples overwrite or remove owner on zig-demo. Use a disposable resource.

```sh
python3 example/new_app.py ecs/list_tags_for_resource ../ecs-demo
cd ../ecs-demo
zig build run
```

### Submit invoice jobs in one request

Use a disposable standard queue named zig-batch with sqs:GetQueueUrl and sqs:SendMessage permissions. Live execution sends two jobs. Match failures by Id and retry only transient failures to avoid resending successful jobs.

```sh
python3 example/new_app.py sqs/send_message_batch ../sqs-demo
cd ../sqs-demo
zig build run
```

### Stream sensor readings in batches

Live execution writes two readings to the zig-demo test stream with kinesis:PutRecords. Pass raw bytes. Match results by index and retry only transient failures.

```sh
python3 example/new_app.py kinesis/put_records ../kinesis-demo
cd ../kinesis-demo
zig build run
```

### Send checkout events to Firehose

Live execution sends two newline-delimited JSON records to the zig-demo test stream with firehose:PutRecordBatch. Match responses by index and retry only transient failures. Acceptance does not confirm delivery to the destination.

```sh
python3 example/new_app.py firehose/put_record_batch ../firehose-demo
cd ../firehose-demo
zig build run
```

### Acknowledge processed export jobs

Use an empty zig-batch test queue without other consumers. The app sends two jobs and deletes only matching message IDs using their receipt handles. Other messages may become temporarily invisible. Grant sqs:GetQueueUrl, sqs:SendMessage, sqs:ReceiveMessage and sqs:DeleteMessage.

```sh
python3 example/new_app.py sqs/delete_message_batch ../sqs-demo
cd ../sqs-demo
zig build run
```

### Audit default branches in CodeCommit

Grant codecommit:ListRepositories and codecommit:BatchGetRepositories. The app groups names in batches of 25, reports missing repositories and lookup errors, and exits with IncompleteInventory if any lookup failed.

```sh
python3 example/new_app.py codecommit/batch_get_repositories ../codecommit-demo
cd ../codecommit-demo
zig build run
```

### Edit an Athena query without running SQL

The update app creates a query in primary, edits it, checks the stored SQL and removes it. Grant athena:CreateNamedQuery, athena:UpdateNamedQuery, athena:GetNamedQuery and athena:DeleteNamedQuery. The separate create example keeps the query and prints its ID.

```sh
python3 example/new_app.py athena/update_named_query ../athena-demo
cd ../athena-demo
zig build run
```

### Map Redshift clusters to VPCs

The app follows each cluster’s subnet group to print its VPC, node type and status. Grant redshift:DescribeClusters and redshift:DescribeClusterSubnetGroups.

```sh
python3 example/new_app.py redshift/describe_clusters ../redshift-demo
cd ../redshift-demo
zig build run
```

### Count editable ElastiCache settings

Count modifiable parameters per group, excluding node-type-specific settings. Grant elasticache:DescribeCacheParameterGroups and elasticache:DescribeCacheParameters.

```sh
python3 example/new_app.py elasticache/describe_cache_parameters ../elasticache-demo
cd ../elasticache-demo
zig build run
```

### Count security groups by VPC

Grant ec2:DescribeVpcs and ec2:DescribeSecurityGroups. The app uses each VPC ID as a filter, prints group names and IDs, and counts all pages.

```sh
python3 example/new_app.py ec2/describe_security_groups ../ec2-demo
cd ../ec2-demo
zig build run
```

### Review Auto Scaling schedules

Compare current desired capacity with scheduled changes for each group. Only configured limits are printed. Grant autoscaling:DescribeAutoScalingGroups and autoscaling:DescribeScheduledActions.

```sh
python3 example/new_app.py autoscaling/describe_scheduled_actions ../autoscaling-demo
cd ../autoscaling-demo
zig build run
```

### Review target health by group

Grant elasticloadbalancing:DescribeTargetGroups and elasticloadbalancing:DescribeTargetHealth. The app counts healthy targets and prints the state and reason for other targets.

```sh
python3 example/new_app.py elbv2/describe_target_health ../elbv2-demo
cd ../elbv2-demo
zig build run
```

### Trace logical IDs to deployed resources

Set stack in src/operation.zig to a stack name or ID. The report shows physical IDs, update times and status reasons. Grant cloudformation:ListStackResources and cloudformation:DescribeStackResource.

```sh
python3 example/new_app.py cloudformation/describe_stack_resource ../cloudformation-demo
cd ../cloudformation-demo
zig build run
```

### Audit SES identities

Grant ses:ListIdentities and ses:GetIdentityVerificationAttributes. The app reports counts per region without printing addresses or verification tokens.

```sh
python3 example/new_app.py ses/get_identity_verification_attributes ../ses-demo
cd ../ses-demo
zig build run
```

### Check deployment package formats

The app matches environment stack names against the regional catalog and prints permitted package types. Grant elasticbeanstalk:ListAvailableSolutionStacks and elasticbeanstalk:DescribeEnvironments.

```sh
python3 example/new_app.py elasticbeanstalk/list_available_solution_stacks ../elasticbeanstalk-demo
cd ../elasticbeanstalk-demo
zig build run
```

### Check hosted zone ownership

Grant route53:ListHostedZones and route53:ListTagsForResource. The report lists zones with a missing or empty owner tag without printing tag values.

```sh
python3 example/new_app.py route53/list_tags_for_resource ../route53-demo
cd ../route53-demo
zig build run
```

### Review recent CloudFront invalidations

The app reads the most recent invalidation for each distribution and prints status and path count. Grant cloudfront:ListDistributions, cloudfront:ListInvalidations and cloudfront:GetInvalidation.

```sh
python3 example/new_app.py cloudfront/get_invalidation ../cloudfront-demo
cd ../cloudfront-demo
zig build run
```

### Trace API Gateway routes to integrations

Grant apigateway:GET on the relevant APIs, routes and integrations. The report resolves each route target and prints the integration type and method without calling the backend or printing its URI.

```sh
python3 example/new_app.py apigatewayv2/get_integration ../apigatewayv2-demo
cd ../apigatewayv2-demo
zig build run
```

### Inventory REST API paths

Grant apigateway:GET for REST APIs and resources. The app pages through API IDs and lists their resource paths without invoking endpoints.

```sh
python3 example/new_app.py apigateway/get_resources ../rest-demo
cd ../rest-demo
zig build run
```

### Review Lambda event sources

Grant lambda:ListEventSourceMappings and lambda:GetEventSourceMapping. The report resolves mapping IDs to source and function ARNs, status and batch settings without invoking functions.

```sh
python3 example/new_app.py lambda/get_event_source_mapping ../lambda-demo
cd ../lambda-demo
zig build run
```

### Trace queues feeding a dead-letter queue

Replace zig-dlq in src/operation.zig with the dead-letter queue name. Grant sqs:GetQueueUrl and sqs:ListDeadLetterSourceQueues. The report follows all pages without receiving messages.

```sh
python3 example/new_app.py sqs/list_dead_letter_source_queues ../sqs-demo
cd ../sqs-demo
zig build run
```

### Find rules targeting an SQS queue

Set the queue name in src/operation.zig. The report resolves the queue ARN and checks every event bus, including disabled rules. Grant sqs:GetQueueUrl, sqs:GetQueueAttributes, events:ListEventBuses and events:ListRuleNamesByTarget.

```sh
python3 example/new_app.py eventbridge/list_rule_names_by_target ../eventbridge-demo
cd ../eventbridge-demo
zig build run
```

### Check schedules and delivery targets

Grant scheduler:ListScheduleGroups, scheduler:ListSchedules and scheduler:GetSchedule. The report shows timing, state and target ARN without printing the target payload.

```sh
python3 example/new_app.py scheduler/get_schedule ../scheduler-demo
cd ../scheduler-demo
zig build run
```

### Review EventBridge schema revisions

Set registry in src/operation.zig. The app requests each version and prints its format and byte length without printing schema content. Grant schemas:ListSchemas, schemas:ListSchemaVersions and schemas:DescribeSchema.

```sh
python3 example/new_app.py schemas/describe_schema ../schemas-demo
cd ../schemas-demo
zig build run
```

### Trace CodeArtifact upstream repositories

The app follows domain ownership and repository names to list upstreams. Grant codeartifact:ListDomains, codeartifact:ListRepositoriesInDomain and codeartifact:DescribeRepository.

```sh
python3 example/new_app.py codeartifact/describe_repository ../artifact-demo
cd ../artifact-demo
zig build run
```

### Count build results by project

Grant codebuild:ListBuilds and codebuild:BatchGetBuilds. The report follows every page and groups build statuses by project, counting missing IDs separately.

```sh
python3 example/new_app.py codebuild/list_builds ../codebuild-demo
cd ../codebuild-demo
zig build run
```

### Review Glue table schema history

Set db in src/operation.zig. The app prints column and partition key counts for every revision, including older table definitions. Grant glue:GetTables and glue:GetTableVersions.

```sh
python3 example/new_app.py glue/get_table_versions ../glue-demo
cd ../glue-demo
zig build run
```

### Read order lines and retry pending keys

Use the zig-order-demo table from create_table or edit the table and keys in src/operation.zig. Grant dynamodb:BatchGetItem. The app retries pending keys after 100, 200 and 400 ms before reporting missing lines.

```sh
python3 example/new_app.py dynamodb/batch_get_item ../dynamodb-demo
cd ../dynamodb-demo
zig build run
```

### Count DynamoDB stream shards

The app follows both stream and shard pages and prints table, status and view type without reading records. Grant dynamodb:ListStreams and dynamodb:DescribeStream.

```sh
python3 example/new_app.py dynamodbstreams/describe_stream ../streams-demo
cd ../streams-demo
zig build run
```

### Sample DynamoDB changes

Set the table name in src/operation.zig. Read up to three pages per shard and print counts without item data. Save the sequence number per stream and shard after processing, then resume with AFTER_SEQUENCE_NUMBER. Grant dynamodb:ListStreams, dynamodb:DescribeStream, dynamodb:GetShardIterator and dynamodb:GetRecords.

```sh
python3 example/new_app.py dynamodbstreams/get_records ../dynamodbstreams-demo
cd ../dynamodbstreams-demo
zig build run
```

### Inspect Kinesis stream consumers

The report resolves zig-demo to its ARN and checks each consumer. Grant kinesis:DescribeStreamSummary, kinesis:ListStreamConsumers and kinesis:DescribeStreamConsumer. Registration may incur charges. Only use the write examples on a disposable stream with a dedicated zig-worker consumer. Deregistration interrupts its reads.

```sh
python3 example/new_app.py kinesis/describe_stream_consumer ../kinesis-demo
cd ../kinesis-demo
zig build run
```

### Review Amazon MSK configurations

The app resolves configuration ARNs and prints the latest revision and associated Kafka versions. Grant kafka:ListConfigurations and kafka:DescribeConfiguration.

```sh
python3 example/new_app.py kafka/describe_configuration ../msk-demo
cd ../msk-demo
zig build run
```

### Review retention on video streams without owners

Grant kinesisvideo:ListStreams and kinesisvideo:ListTagsForStream. The report shows retention for streams without a nonempty owner tag. The write examples replace or delete owner on zig-demo. Use a disposable stream.

```sh
python3 example/new_app.py kinesisvideo/list_tags_for_stream ../kinesisvideo-demo
cd ../kinesisvideo-demo
zig build run
```

### Audit a feature flag

Set name in src/operation.zig to an existing parameter. Grant ssm:GetParameterHistory only on that parameter. This permission exposes historical and current values. The report requests no decryption and prints only metadata across all pages.

```sh
python3 example/new_app.py ssm/get_parameter_history ../ssm-demo
cd ../ssm-demo
zig build run
```

### Inspect broker configuration sizes

Grant kafka:ListConfigurations and kafka:DescribeConfigurationRevision. The app uses each latest revision to report decoded size without logging server properties. For full history run list_configuration_revisions with kafka:ListConfigurationRevisions as well.

```sh
python3 example/new_app.py kafka/describe_configuration_revision ../kafka-demo
cd ../kafka-demo
zig build run
```

### Find secrets without owners

Grant secretsmanager:DescribeSecret on app/database. The app checks owner and rotation without reading secret values. Use tag_resource and untag_resource only on a disposable secret with TagResource or UntagResource permission. Tags can affect access. Checks and writes are separate requests.

```sh
python3 example/new_app.py secretsmanager/describe_secret ../secretsmanager-demo
cd ../secretsmanager-demo
zig build run
```

### Check key ownership and rotation

Point alias/zig-demo at a disposable customer-managed symmetric encryption key. Grant kms:DescribeKey, kms:ListResourceTags and kms:GetKeyRotationStatus for the report. The write examples overwrite or delete demo-owner using kms:TagResource or kms:UntagResource. Tags may change access.

```sh
python3 example/new_app.py kms/list_resource_tags ../kms-demo
cd ../kms-demo
zig build run
```

### Check zone availability in the configured region

Grant ec2:DescribeRegions and ec2:DescribeAvailabilityZones. The report matches AWS_REGION to the enabled region list and prints zone names, IDs and states. Compare IDs across accounts.

```sh
python3 example/new_app.py ec2/describe_availability_zones ../ec2-demo
cd ../ec2-demo
zig build run
```

### Review database network capacity

Grant rds:DescribeDBSubnetGroups and ec2:DescribeSubnets. The report lists each group’s VPC subnets with zone and available IPv4 count. Only rows marked listed member=true match IDs returned by RDS.

```sh
python3 example/new_app.py rds/describe_db_subnet_groups ../rds-demo
cd ../rds-demo
zig build run
```

### Match default routes to internet gateways

Grant ec2:DescribeRouteTables and ec2:DescribeInternetGateways. The report matches IPv4 and IPv6 default routes to attached gateways by ID and VPC. NAT routes can also be valid. This check alone cannot establish public reachability.

```sh
python3 example/new_app.py ec2/describe_route_tables ../ec2-demo
cd ../ec2-demo
zig build run
```

### Find parameter groups for PostgreSQL releases

Grant rds:DescribeDBEngineVersions and rds:DescribeDBParameterGroups. Set engine in src/operation.zig. The report counts existing groups in each release’s family across all pages. A family match does not verify individual settings or an upgrade path.

```sh
python3 example/new_app.py rds/describe_db_engine_versions ../rds-demo
cd ../rds-demo
zig build run
```

### Check the caller’s organization role

Grant organizations:DescribeOrganization. The app compares the STS caller account with the organization’s management account without printing account IDs or email addresses. Use commercial AWS credentials for an organization member or management account. This comparison does not establish administrator permissions.

```sh
python3 example/new_app.py organizations/describe_organization ../org-demo
cd ../org-demo
zig build run
```

### Review enabled regions for the current account

Grant account:GetAccountInformation and account:ListRegions. The app prints account state and counts enabled regions across all pages, excluding pending changes. Use account:GetRegionOptStatus for the separate single-region example. Commercial partition only.

```sh
python3 example/new_app.py account/list_regions ../account-demo
cd ../account-demo
zig build run
```

### Find Korean Polly voices and lexicons

Grant polly:DescribeVoices and polly:ListLexicons. Edit language in src/operation.zig to list voice IDs, engines and lexicons for another language. The app makes no synthesis requests.

```sh
python3 example/new_app.py polly/describe_voices ../polly-demo
cd ../polly-demo
zig build run
```

### Check GuardDuty in the selected region

Grant guardduty:ListDetectors and guardduty:GetDetector. Set AWS_REGION to the region to check. The app looks up each detector and reports status and publishing frequency. An empty list is reported separately from a disabled detector.

```sh
python3 example/new_app.py guardduty/get_detector ../guard-demo
cd ../guard-demo
zig build run
```

### Check automated sensitive data discovery

Choose a region with Macie enabled. Grant macie2:GetMacieSession and macie2:GetAutomatedDiscoveryConfiguration. The app reports session and discovery settings separately from the organization member policy. It cannot establish coverage for individual buckets.

```sh
python3 example/new_app.py macie2/get_automated_discovery_configuration ../macie-demo
cd ../macie-demo
zig build run
```

### Review Security Hub subscriptions

Choose a region with Security Hub CSPM enabled. Grant securityhub:DescribeStandards and securityhub:GetEnabledStandards. The report looks up standard names by ARN across all pages. READY means the subscription is ready and says nothing about individual control findings.

```sh
python3 example/new_app.py securityhub/get_enabled_standards ../hub-demo
cd ../hub-demo
zig build run
```

### Check IAM Access Analyzer status

Grant access-analyzer:ListAnalyzers and access-analyzer:GetAnalyzer. Set AWS_REGION to the region to check. The app looks up each analyzer by name and verifies its ARN before reporting type and status. ACTIVE describes the analyzer and does not imply zero findings.

```sh
python3 example/new_app.py accessanalyzer/get_analyzer ../analyzer-demo
cd ../analyzer-demo
zig build run
```

### Check a regional Resource Explorer index

Grant resource-explorer-2:ListIndexes, resource-explorer-2:GetIndex and resource-explorer-2:ListViews. The app finds AWS_REGION in the index list, checks the ARN and lists view ARNs only for an active index.

```sh
python3 example/new_app.py resourceexplorer2/get_index ../explorer-demo
cd ../explorer-demo
zig build run
```

### Review Compute Optimizer findings

Grant compute-optimizer:GetEnrollmentStatus and compute-optimizer:GetRecommendationSummaries. For active enrollment the report prints account IDs and finding counts by resource type across all pages. The app never changes enrollment.

```sh
python3 example/new_app.py computeoptimizer/get_recommendation_summaries ../computeoptimizer-demo
cd ../computeoptimizer-demo
zig build run
```

### Match active Savings Plans to offerings

Grant savingsplans:DescribeSavingsPlans and savingsplans:DescribeSavingsPlansOfferings. The app matches active contracts by offering ID and counts unmatched plans separately. It uses the commercial global endpoint and makes no purchases.

```sh
python3 example/new_app.py savingsplans/describe_savings_plans_offerings ../savingsplans-demo
cd ../savingsplans-demo
zig build run
```

### Verify an S3 file round trip

Use an unversioned test bucket in AWS_REGION. Grant s3:PutObject, s3:GetObject and s3:DeleteObject on zig-roundtrip/* only. After the offline run below, use zig build run -- --live BUCKET INPUT OUTPUT with a new output path. Files under 8 MiB are buffered and checked byte for byte. The app deletes its random object. Check the printed key if interrupted. Versioned buckets may retain prior versions.

```sh
python3 example/new_app.py s3/file_roundtrip ../s3-demo
cd ../s3-demo
zig build run
```

### Process jobs and acknowledge success

Use a disposable queue and grant sqs:GetQueueUrl, sqs:ReceiveMessage and sqs:DeleteMessage. After the offline run, use zig build run -- --live jobs 10 for ten polls of up to five seconds each. The sample accepts ping, prints its ID and deletes it. Other bodies remain for retry after the queue visibility timeout. Replace handle with idempotent work. Set the timeout longer than processing and configure a dead-letter queue. Each poll frees its own arena.

```sh
python3 example/new_app.py sqs/worker ../sqs-demo
cd ../sqs-demo
zig build run
```

### Edit one disposable item safely

Use a test table with only a string partition key pk. Grant dynamodb:PutItem, GetItem, UpdateItem and DeleteItem on it. After the offline run below, run zig build run -- --live Example demo-42. The app rejects existing keys, reads consistently and deletes only its own updated item. On conflict, inspect the item before retrying. An interrupted run can leave a test item.

```sh
python3 example/new_app.py dynamodb/crud ../dynamodb-demo
cd ../dynamodb-demo
zig build run
```

### Load a static profile offline

Use zig build example-credentials-shared-profile for a local fixture. In your application pass .{ .env = init.environ_map } to aws.SharedProfile.load and pass profile.config() to Client.initConfigured. Deinit the client before the profile. AWS_PROFILE selects the profile, default otherwise. Explicit paths override AWS_CONFIG_FILE and AWS_SHARED_CREDENTIALS_FILE, then ~/.aws applies. Explicit region overrides AWS_REGION, AWS_DEFAULT_REGION and file values in order. Credentials files take precedence as a complete set. Each file must be under 1 MiB. External credential processes, role and SSO profiles are rejected.

In the generated app, zig build run -- --live loads the selected static profile and prints only the region without making network requests.

```sh
python3 example/new_app.py credentials/shared_profile ../credentials-demo
cd ../credentials-demo
zig build run
```

### Inspect directory logging

The app pages through directories and counts the log subscriptions for each ID. Grant ds:DescribeDirectories and ds:ListLogSubscriptions.

```sh
python3 example/new_app.py directoryservice/describe_directories ../directory-report
cd ../directory-report
zig build run
```

### KMS round trip

The app encrypts, decrypts with the same context and checks the result without printing plaintext. In src/operation.zig set a symmetric key ARN in your region. Grant kms:Encrypt and kms:Decrypt. Keep sensitive values out of the context.

```sh
python3 example/new_app.py kms/encrypt ../kms-demo
cd ../kms-demo
zig build run
```

### Check GitHub connection status

List GitHub connections in the configured region with their names, status and ARNs. A newly created connection may be PENDING until you authorize the provider in the AWS console.

```sh
python3 example/new_app.py codeconnections/list_connections ../connection-report
cd ../connection-report
zig build run
```

### Inspect a monthly budget

The app resolves the current account with STS, then prints the budget limit and actual spend when available. Replace zig-demo with an existing budget in src/operation.zig. Review the live request instructions above before running.

```sh
python3 example/new_app.py budgets/describe_budget ../budget-report
cd ../budget-report
zig build run
```

## Make a first request from environment settings

AWS_REGION takes precedence over AWS_DEFAULT_REGION. Missing both returns MissingRegion. Set AWS_ACCESS_KEY_ID and AWS_SECRET_ACCESS_KEY to avoid MissingCredentials. Include AWS_SESSION_TOKEN for temporary credentials. The client borrows these environment entries until deinit. Keep them unchanged. This initializer does not load profiles or refresh credentials.

## Service examples

| Source | Command |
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

## Use a single operation in an application

Connect the aws module using the [build script](build.zig) and [manifest](build.zig.zon). Copy only the operation you need. Keep real credentials out of the example runner. Writes and deletes change resources, and inference or cost queries may incur charges.

This function reads the account ID using caller-supplied credentials.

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
