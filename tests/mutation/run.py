"""Run one targeted production mutation per named Zig test, outside the checkout."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2] / "src"
# Unique test prefix, source module, original expression, replacement.
CASES = [
    ("Cognito app client cursors", "services/cognito/root", "token.len == 0", "token.len == 1"),
    ("CodeCommit metadata batches", "services/codecommit/root", "names.len > 25", "names.len >= 25"),
    ("CodeCommit listing", "services/codecommit/root", "token.len == 0", "token.len == 1"),
    ("Cloud Map service cursors", "services/cloudmap/root", "token.len == 0", "token.len == 1"),
    ("CloudWatch Logs event search", "services/cloudwatchlogs/root", "n == 0 or n > 10000", "n == 0 or n >= 10000"),
    ("CloudWatch Logs filter samples", "services/cloudwatchlogs/root", "count > 50", "count >= 50"),
    ("ACM tag lists", "services/acm/root", "tags.len > 50", "tags.len >= 50"),
    ("ELB target health", "services/elbv2/root", '"Reason"', '"State"'),
    ("ELB listeners", "services/elbv2/root", 'q.text(a, item, "Port")', 'q.text(a, item, "MissingPort")'),
    ("Auto Scaling schedules", "services/autoscaling/root", 'capacity(a, item, "DesiredCapacity")', 'capacity(a, item, "MinSize")'),
    ("Auto Scaling activities", "services/autoscaling/root", '"StatusCode"', '"ActivityId"'),
    ("AppConfig application IDs", "services/appconfig/root", "id.len < 4", "id.len < 3"),
    ("AppConfig uses escaped", "services/appconfig/root", "sig.escape(a, next, false)", "sig.escape(a, next, true)"),
    ("Glue version identifiers", "services/glue/root", "chars > 255", "chars >= 255"),
    ("Glue partition pages", "services/glue/root", "limit > 1000", "limit >= 1000"),
    ("Glue catalog tokens", "services/glue/root", "token.len == 0", "token.len == 1"),
    ("Athena saved query tokens", "services/athena/root", "token.len < 32", "token.len <= 32"),
    ("Athena named query batches", "services/athena/root", "ids.len > 50", "ids.len >= 50"),
    ("Athena list tokens", "services/athena/root", "token.len == 0", "token.len == 1"),
    ("SNS attribute maps", "services/sns/root", "return error.DuplicateAttribute", "return error.MissingField"),
    ("Config recorder and channel", "services/config/root", "length > 256", "length >= 256"),
    ("CloudTrail status", "services/cloudtrail/root", "id.len < 3", "id.len <= 3"),
    ("Batch inventory", "services/batch/root", "limit > 100", "limit >= 100"),
    ("Batch cursors", "services/batch/root", "token.len == 0", "token.len == 1"),
    ("S3 tags preserve", "services/s3/inventory", 'xml.text(a, entry.element, "Value")', 'xml.text(a, entry.element, "Key")'),
    ("RDS parameter metadata", "services/rds/root", '"ApplyType"', '"ApplyMethod"'),
    ("EC2 security groups", "services/ec2/root", '"groupName"', '"groupId"'),
    ("EC2 subnet availability", "services/ec2/root", '"availableIpAddressCount"', '"ipAddressCount"'),
    ("EKS cluster names", "services/eks/root", "!std.ascii.isAlphanumeric(name[0])", "std.ascii.isAlphanumeric(name[0])"),
    ("EKS pagination", "services/eks/root", "sig.escape(a, next, false)", "sig.escape(a, next, true)"),
    ("ECS tag keys", "services/ecs/root", '"aws:"', '"aws-"'),
    ("ECS service batches", "services/ecs/root", "names.len > 10", "names.len >= 10"),
    ("ECS cursors", "services/ecs/root", "token.len == 0", "token.len == 1"),
    ("DynamoDB Streams checkpoints", "services/dynamodbstreams/root", "seq.len == 0", "seq.len == 1"),
    ("DynamoDB Streams record limit", "services/dynamodbstreams/root", "n > 1000", "n >= 1000"),
    ("DynamoDB Streams cursors", "services/dynamodbstreams/root", "value.len == 0", "value.len == 1"),
    ("DynamoDB Streams uses", "core/operations", '"streams.dynamodb"', '"dynamodb.streams"'),
    ("DynamoDB batch reads", "services/dynamodb/root", "UnprocessedKeys.map.count() != 0", "UnprocessedKeys.map.count() == 0"),
    ("DynamoDB snapshot names", "services/dynamodb/root", "name.len < 3 or name.len > 255", "name.len < 2 or name.len > 255"),
    ("DynamoDB snapshot pages", "services/dynamodb/root", "limit > 100) return error.InvalidBackupLimit", "limit >= 100) return error.InvalidBackupLimit"),
    ("Lambda mapping paths", "services/lambda/root", "id.len != 36", "id.len != 35"),
    ("Lambda tag queries", "services/lambda/root", "sig.escape(a, key, false)", "sig.escape(a, key, true)"),
    ("CloudWatch dashboard names", "services/cloudwatch/root", "name.len > 255", "name.len >= 255"),
    ("Resource Groups page size", "services/resourcegroups/root", "options.MaxResults > 50", "options.MaxResults >= 50"),
    ("Resource Groups pagination", "services/resourcegroups/root", "token.len == 0", "token.len == 1"),
    ("X-Ray group names", "services/xray/root", "count > 32", "count >= 32"),
    ("X-Ray cursors", "services/xray/root", "token.len == 0", "token.len == 1"),
    ("CodeBuild account listing", "services/codebuild/root", "= .DESCENDING", "= .ASCENDING"),
    ("CodeBuild listing", "services/codebuild/root", "token.len == 0", "token.len == 1"),
    ("Step Functions history", "services/stepfunctions/root", ".includeExecutionData = false", ".includeExecutionData = true"),
    ("Step Functions page size", "services/stepfunctions/root", "size > 1000", "size >= 1000"),
    ("Step Functions listing", "services/stepfunctions/root", "token.len == 0", "token.len == 1"),
    ("SQS batch deletion", "services/sqs/root", "checkReceipt(url, entry.ReceiptHandle)", "checkReceipt(url, entry.Id)"),
    ("SQS batch IDs", "services/sqs/root", "return error.DuplicateBatchId", "return error.InvalidBatchId"),
    ("SQS tags keep", "services/sqs/root", "return error.DuplicateTagKey", "return error.EmptyTags"),
    ("SSM batch", "services/ssm/root", "names.len > 10", "names.len >= 10"),
    ("SSM metadata page", "services/ssm/root", "size > 50", "size >= 50"),
    ("KMS rotation", "services/kms/root", '":alias/"', '":aliases/"'),
    ("KMS inventory page", "services/kms/root", "limit > 1000", "limit >= 1000"),
    ("KMS truncated pages", "services/kms/root", "if (!truncated) return;", "if (truncated) return;"),
    ("Secrets Manager metadata", "services/secretsmanager/root", "options.MaxResults > 100", "options.MaxResults >= 100"),
    ("Secrets Manager cursors", "services/secretsmanager/root", "value.len == 0", "value.len == 1"),
    ("ECR tag keys", "services/ecr/root", '"aws:"', '"aws-"'),
    ("ECR private image pages", "services/ecr/root", "limit > 1000", "limit >= 1000"),
    ("IoT device paths", "services/iot/root", '"_:-"', '"_:-/"'),
    ("IoT pagination", "services/iot/root", "sig.escape(a, next, false)", "sig.escape(a, next, true)"),
    ("EventBridge version paths", "services/schemas/root", "sig.escape(a, name, false)", "sig.escape(a, name, true)"),
    ("EventBridge registry paths", "services/schemas/root", '"_.-"', '"_.-/"'),
    ("EventBridge schema pagination", "services/schemas/root", "sig.escape(a, next, false)", "sig.escape(a, next, true)"),
    ("Scheduler detail", "services/scheduler/root", '"groupName={s}"', '"ScheduleGroup={s}"'),
    ("Scheduler group names", "services/scheduler/root", '"_.-"', '"_.-/"'),
    ("Scheduler tokens", "services/scheduler/root", "sig.escape(a, next, false)", "sig.escape(a, next, true)"),
    ("CloudWatch Logs retention", "services/cloudwatchlogs/root", "3288, 3653", "3288, 3652"),
    ("EFS marker", "services/efs/root", "sig.escape(a, next, false)", "sig.escape(a, next, true)"),
    ("EFS pagination", "services/efs/root", "value.len == 0", "value.len == 1"),
    ("Backup vault paths", "services/backup/root", "name.len < 2", "name.len < 1"),
    ("Backup page queries", "services/backup/root", "sig.escape(a, next, false)", "sig.escape(a, next, true)"),
    ("MSK revision paths", "services/kafka/root", "revision == 0", "revision == 1"),
    ("KMS tag keys", "services/kms/root", 'startsWithIgnoreCase(key, "aws:")', 'startsWithIgnoreCase(key, "sys:")'),
    ("RDS subnet groups", "services/rds/root", '"SubnetIdentifier"', '"SubnetId"'),
    ("EC2 route table", "services/ec2/root", '"destinationIpv6CidrBlock"', '"destinationCidrBlock"'),
    ("RDS engine versions", "services/rds/root", 'node, "EngineVersion"', 'node, "Engine"'),
    ("Organizations compares", "services/organizations/root", "self.MasterAccountId, account", "account, self.Id"),
    ("Account region pages", "services/account/root", "size > 50", "size >= 50"),
    ("Polly signs", "services/polly/root", '"&NextToken="', '"NextToken="'),
    ("GuardDuty caps", "services/guardduty/root", "options.maxResults > 50", "options.maxResults >= 50"),
    ("GuardDuty detector IDs", "services/guardduty/root", "id.len == 0", "id.len == 301"),
    ("Macie discovery", "services/macie2/root", "and std.mem.eql", "or std.mem.eql"),
    ("Security Hub page sizes", "services/securityhub/root", "size > 100", "size >= 100"),
    ("Security Hub rejects", "services/securityhub/root", "pos.len == 0", "pos.len == 2"),
    ("Access Analyzer names", "services/accessanalyzer/root", "name.len > 255", "name.len >= 255"),
    ("Resource Explorer page limits", "services/resourceexplorer2/root", "size > max", "size >= max"),
    ("Resource Explorer rejects", "services/resourceexplorer2/root", "pos.len == 0", "pos.len == 2"),
    ("Compute Optimizer accepts", "services/computeoptimizer/root", "size > 1000", "size >= 1000"),
    ("EC2 geography", "services/ec2/root", '"zoneId"', '"zoneName"'),
    ("Secret tag requests", "services/secretsmanager/root", "count > 50", "count >= 50"),
    ("SSM history binds", "services/ssm/root", "row.Version < 1", "row.Version < 0"),
    ("Kinesis Video tag count", "services/kinesisvideo/root", "count > 50", "count >= 50"),
    ("Kinesis Video names", "services/kinesisvideo/root", '"_.-"', '"_.-/"'),
    ("Kinesis batch size", "services/kinesis/root", "count > 500", "count >= 500"),
    ("Kinesis partial results", "services/kinesis/root", "count != failed", "count == failed"),
    ("Kinesis consumer names", "services/kinesis/root", "name.len > 128", "name.len >= 128"),
    ("Kinesis tag pages", "services/kinesis/root", "if (!page.HasMoreTags) return;", "if (page.HasMoreTags) return;"),
    ("Kinesis stream pages", "services/kinesis/root", "if (!page.HasMoreStreams) return;", "if (page.HasMoreStreams) return;"),
    ("DynamoDB TTL attribute", "services/dynamodb/root", "length > 255", "length >= 255"),
    ("OpenSearch domain paths", "services/opensearch/root", 'name.len < 3', 'name.len < 2'),
    ("OpenSearch version queries", "services/opensearch/root", 'sig.escape(a, next, false)', 'sig.escape(a, next, true)'),
    ("EventBridge reverse lookup", "services/eventbridge/root", '"arn:"', '"arn:awsx:"'),
    ("EventBridge rule names", "services/eventbridge/root", "name.len > 64", "name.len >= 64"),
    ("EventBridge rule and target", "services/eventbridge/root", "size > 100", "size >= 100"),
    ("API Gateway integration paths", "services/apigatewayv2/root", '"/integrations/"', '"/integration/"'),
    ("CodeArtifact page limits", "services/codeartifact/root", "n > 1000", "n >= 1000"),
    ("CodeArtifact domain owner", "services/codeartifact/root", "domain-owner=", "owner="),
    ("MSK configuration ARNs", "services/kafka/root", "sig.escape(a, arn, false)", "sig.escape(a, arn, true)"),
    ("MSK pagination", "services/kafka/root", "maxResults > 100", "maxResults >= 100"),
    ("REST API identifiers", "services/apigateway/root", 'base = "/restapis"', 'base = "/apis"'),
    ("REST API pagination", "services/apigateway/root", "options.limit > 500", "options.limit >= 500"),
    ("API Gateway IDs", "services/apigatewayv2/root", 'base = "/v2/apis"', 'base = "/apis"'),
    ("API Gateway continuation", "services/apigatewayv2/root", 'sig.escape(a, next, false)', 'sig.escape(a, next, true)'),
    ("CloudFront signs", "core/operations", '.host = "cloudfront.amazonaws.com", .region = "us-east-1"', '.host = "cloudfront.amazonaws.com", .region = "us-west-2"'),
    ("CloudFront invalidation", "services/cloudfront/root", "count != items.items.len", "count == items.items.len"),
    ("CloudFront pagination", "services/cloudfront/root", '"&Type={s}"', '"&Kind={s}"'),
    ("CloudFront legacy", "services/cloudfront/root", 'xml.text(a, behavior, "CachePolicyId")', 'xml.text(a, behavior, "TargetOriginId")'),
    ("S3 inventory", "services/s3/inventory", "options.max_buckets > 10000", "options.max_buckets >= 10000"),
    ("S3 bucket location", "services/s3/inventory", 'return "eu-west-1"', 'return "eu-west-2"'),
    ("S3 bucket versioning", "services/s3/inventory", 'status, "Suspended"', 'status, "Paused"'),
    ("Route 53 global", "core/operations", '.host = "route53.amazonaws.com", .region = "us-east-1"', '.host = "route53.amazonaws.com", .region = "us-west-2"'),
    ("Route 53 tag paths", "services/route53/root", '"/2013-04-01/tags/{s}/{s}"', '"/2013-04-01/tag/{s}/{s}"'),
    ("Route 53 zone", "services/route53/root", 'prefix = "/hostedzone/"', 'prefix = "/zone/"'),
    ("Route 53 record", "services/route53/root", '"identifier={s}&"', '"key={s}&"'),
    ("Route 53 aliases", "services/route53/root", 'xml.optional(node, "AliasTarget")', 'xml.optional(node, "Other")'),
    ("MSK signs", "core/client", 'eq(u8, op.service(), "kafka") or', "op == .ListConfigurations or"),
    ("Lambda ARN paths", "core/client", 'eq(u8, op.service(), "lambda")', 'op == .GetFunctionConfiguration'),
    ("Lambda aliases", "services/lambda/root", "alias.len > 128", "alias.len >= 128"),
    ("Lambda alias pagination", "services/lambda/root", "FunctionVersion={s}&{s}", "Version={s}&{s}"),
    ("SES uses", "core/operations", '.regional = "email"', '.regional = "ses"'),
    ("SES verification", "services/ses/root", "count > 100", "count >= 100"),
    ('SES template bodies', 'services/ses/root', 'input.text == null and input.html == null', 'input.text == null or input.html == null'),
    ('SES template pages', 'services/ses/root', 'size > 100', 'size >= 100'),
    ("CloudWatch action targets", "services/cloudwatch/root", "targets.len > 100", "targets.len >= 100"),
    ("CloudWatch alarm periods", "services/cloudwatch/root", "self.Period != 20", "self.Period != 21"),
    ("CloudWatch alarm requests", "services/cloudwatch/root", "names.len > 100) return error.InvalidAlarmCount", "names.len >= 100) return error.InvalidAlarmCount"),
    ("Beanstalk solution stack", "services/elasticbeanstalk/root", '"PermittedFileTypes"', '"FileTypes"'),
    ('Beanstalk page', 'services/elasticbeanstalk/root', 'n > 1000', 'n >= 1000'),
    ('Beanstalk environment', 'services/elasticbeanstalk/root', 'q.text(a, node, "VersionLabel")', 'q.text(a, node, "EnvironmentName")'),
    ("SNS subscriptions", "services/sns/root", '!std.mem.startsWith(u8, endpoint, "arn:")', 'std.mem.startsWith(u8, endpoint, "arn:")'),
    ("CloudFormation and AppStream", "core/operations", '.CloudFormationDescribeStacks, .action = "DescribeStacks"', '.CloudFormationDescribeStacks, .action = "ListStacks"'),
    ("CloudFormation resource detail", "services/cloudformation/root", '"ResourceStatusReason"', '"ResourceStatus"'),
    ('CloudFormation pending', 'services/cloudformation/root', 'q.text(a, node, "PhysicalResourceId")', 'q.text(a, node, "LogicalResourceId")'),
    ("ElastiCache parameter metadata", "services/elasticache/root", '"IsModifiable"', '"IsMutable"'),
    ('ElastiCache page', 'services/elasticache/root', 'n > 100', 'n >= 100'),
    ('ElastiCache standalone', 'services/elasticache/root', 'q.text(a, node, "ReplicationGroupId")', 'q.text(a, node, "CacheClusterId")'),
    ("Redshift page sizes", "services/redshift/root", "n < 20", "n <= 20"),
    ("Redshift markers", "services/redshift/root", "token.len == 0", "token.len == 1"),
    ("RDS page limits", "services/rds/root", "n < 20", "n <= 20"),
    ("RDS pagination", "services/rds/root", 'previous orelse ""', 'previous orelse token'),

    ("DynamoDB on-demand", "services/dynamodb/root", "input.name.len < 3", "input.name.len <= 3"),
    ("DynamoDB sort", "services/dynamodb/root", "if (std.mem.eql(u8, key.name, input.partition_key.name))", "if (!std.mem.eql(u8, key.name, input.partition_key.name))"),
    ("ECR Public signing", "core/operations", '"api.ecr-public"', '"api.ecr"'),
    ("ECR Public page", "services/ecrpublic/root", "size > 1000", "size >= 1000"),
    ("ECR Public filters", "services/ecrpublic/root", "filtered and", "filtered or"),
    ("Log inventory page", "services/cloudwatchlogs/root", "size > 50", "size >= 50"),
    ("Log inventory cursors", "services/cloudwatchlogs/root", "token.len == 0 or", "token.len == 0 and"),
    ("Scaling plan next", "services/autoscalingplans/root", "token.len == 0 or std.mem.eql", "token.len == 0 and std.mem.eql"),
    ('Scaling plan instructions', 'services/autoscalingplans/root', 'item.MinCapacity > item.MaxCapacity', 'item.MinCapacity >= item.MaxCapacity'),
    ("SSM writes", "services/ssm/root", "input.Type != .SecureString", "input.Type == .SecureString"),
    ("Directory Service cursors", "services/directoryservice/root", "value.len == 0 or std.mem.eql", "value.len == 0 and std.mem.eql"),
    ('Directory Service identifiers', 'services/directoryservice/root', 'id.len != 12', 'id.len != 13'),
    ("symmetric encrypt", "services/kms/root", "plaintext.len > 4096", "plaintext.len >= 4096"),
    ("KMS ciphertext", "services/kms/root", "!std.mem.eql(u8, expected, r.KeyId)", "std.mem.eql(u8, expected, r.KeyId)"),
    ("CodeConnections page", "services/codeconnections/root", "n > 100", "n >= 100"),
    ("CodeConnections names", "services/codeconnections/root", "length > 32", "length >= 32"),
    ("SQS creation", "services/sqs/root", "name.len > 80", "name.len >= 80"),
    ("Budgets endpoint", "core/operations", '.host = "budgets.amazonaws.com", .region = "us-east-1"', '.host = "budgets.amazonaws.com", .region = "us-west-2"'),
    ('Budgets page', 'services/budgets/root', 'size > 1000', 'size >= 1000'),
    ("Global Accelerator endpoint", "core/operations", '.host = "globalaccelerator.amazonaws.com", .region = "us-west-2"', '.host = "globalaccelerator.amazonaws.com", .region = "us-east-1"'),
    ('Global Accelerator page', 'services/globalaccelerator/root', 'n > 100', 'n >= 100'),
    ("Direct Connect location", "services/directconnect/root", "const location_request = struct {}{};", "const location_request = [_]u8{};"),
    ('Direct Connect private', 'services/directconnect/root', 'asn <= 65534', 'asn < 65534'),
    ("FSx request token", "services/fsx/root", "if (provided) |token| return token;", "if (provided) |token| return token[1..];"),
    ('FSx ID filter', 'services/fsx/root', 'ids.len > 50', 'ids.len >= 50'),
    ('DataSync location', 'services/datasync/root', 'size > 100', 'size >= 100'),
    ('Network Firewall selector', 'services/networkfirewall/root', '(self.FirewallPolicyName == null) == (self.FirewallPolicyArn == null)', '(self.FirewallPolicyName == null) != (self.FirewallPolicyArn == null)'),
    ('WAF lock token', 'services/wafv2/root', 'token.len != 36', 'token.len != 35'),
    ('Textract adapter', 'services/textract/root', 'name.len > 128', 'name.len >= 128'),
    ('Pricing page', 'services/pricing/root', 'size > maximum', 'size >= maximum'),
    ('Service Quotas page', 'services/servicequotas/root', 'size > 100', 'size >= 100'),
    ('DMS filters', 'services/dms/root', 'filter.Values.len == 0', 'filter.Values.len == 1'),
    ('Transfer server', 'services/transfer/root', 'id.len != 19', 'id.len != 18'),
    ('Identity Store page', 'services/identitystore/root', 'size > 100', 'size >= 100'),
    ('Identity Center permission', 'services/ssoadmin/root', 'name.len > 32', 'name.len >= 32'),
    ('EMR configuration', 'services/emr/root', "trimmed[0] != '{'", "trimmed[0] == '{'"),
    ("Cognito Identity list", "services/cognitoidentity/root", "self.MaxResults > 60", "self.MaxResults >= 60"),
    ('Cognito Identity guest', 'services/cognitoidentity/root', 'AllowUnauthenticatedIdentities: bool = false', 'AllowUnauthenticatedIdentities: bool = true'),
    ('Application Auto Scaling capacity', 'services/applicationautoscaling/root', 'self.MinCapacity > self.MaxCapacity', 'self.MinCapacity >= self.MaxCapacity'),
    ('Redshift Data requires', 'services/redshiftdata/root', '(self.ClusterIdentifier == null) == (self.WorkgroupName == null)', '(self.ClusterIdentifier == null) != (self.WorkgroupName == null)'),
    ('Redshift Serverless names', 'services/redshiftserverless/root', 'name.len < 3', 'name.len <= 3'),
    ('WorkSpaces page', 'services/workspaces/root', 'size > 25', 'size >= 25'),
    ('DAX changes', 'services/dax/root', 'change.ParameterName.len == 0', 'change.ParameterName.len == 1'),
    ('Route 53 Resolver page', 'services/route53resolver/root', 'size > 100', 'size >= 100'),
    ("AppStream endpoint", "core/operations", '"appstream2"', '"appstream"'),
    ('AppStream stack', 'services/appstream/root', 'name.len > 101', 'name.len >= 101'),
    ('Personalize group', 'services/personalize/root', 'name.len > 63', 'name.len >= 63'),
    ('Service Catalog token', 'services/servicecatalog/root', 'token.len > 128', 'token.len >= 128'),
    ('CodePipeline artifact', 'services/codepipeline/root', 'self.minimumCount > self.maximumCount', 'self.minimumCount >= self.maximumCount'),
    ('CodeDeploy application', 'services/codedeploy/root', 'name.len > 100', 'name.len >= 100'),
    ("CodeCommit and ECR", "core/operations", '.CodeCommitCreateRepository, .action = "CreateRepository"', '.CodeCommitCreateRepository, .action = "DeleteRepository"'),
    ('CodeCommit names', 'services/codecommit/root', 'name.len > 100', 'name.len >= 100'),
    ('Cloud Map page', 'services/cloudmap/root', 'size > 100', 'size >= 100'),
    ("Firehose batch accepts", "services/firehose/root", "records.len > 500", "records.len >= 500"),
    ("Firehose partial batch", "services/firehose/root", "failures != result.FailedPutCount", "failures == result.FailedPutCount"),
    ("Firehose tag pages", "services/firehose/root", "if (!page.HasMoreTags) return;", "if (page.HasMoreTags) return;"),
    ('Firehose record', 'services/firehose/root', 'data.len > 1024000', 'data.len > 1024001'),
    ('SageMaker model', 'services/sagemaker/root', 'name.len > 63', 'name.len >= 63'),
    ('Config rule', 'services/config/root', 'names.len > 25', 'names.len > 26'),
    ('Tagging resource', 'services/tagging/root', 'size > 100', 'size >= 100'),
    ('CloudTrail lookup', 'services/cloudtrail/root', 'attrs.len > 1', 'attrs.len > 2'),
    ('Comprehend rejects', 'services/comprehend/root', 'text.len == 0', 'text.len == 1'),
    ('Translate UTF', 'services/translate/root', 'self.Text.len > 10000', 'self.Text.len >= 10000'),
    ('Transcribe vocabulary', 'services/transcribe/root', '(self.Phrases == null) == (self.VocabularyFileUri == null)', '(self.Phrases == null) != (self.VocabularyFileUri == null)'),
    ('Rekognition collection', 'services/rekognition/root', 'id.len > 255', 'id.len >= 255'),
    ('ACM certificate', 'services/acm/root', 'size > 1000', 'size >= 1000'),
    ('Athena workgroup', 'services/athena/root', 'size > 50', 'size >= 50'),
    ('Glue database', 'services/glue/root', 'size > 100', 'size >= 100'),
    ('ECS batch', 'services/ecs/root', 'clusters.len > 100', 'clusters.len > 101'),
    ("Cognito page", "services/cognito/root", "limit > 60", "limit >= 60"),
    ("CodeBuild project", "services/codebuild/root", "names.len > 100", "names.len > 101"),
    ("ECR endpoint", "core/operations", '"api.ecr"', '"ecr"'),
    ("Step Functions signs", "core/operations", '.json10 = "AWSStepFunctions"', '.json11 = "AWSStepFunctions"'),
    ("Step Functions input", "services/stepfunctions/root", "input.len > 262144", "input.len >= 262144"),
    ("Kinesis DescribeStream", "services/kinesis/root", "if (options.Limit) |limit| if (limit == 0 or limit > 10000)", "if (options.Limit) |limit| if (limit == 0 or limit >= 10000)"),
    ("Kinesis shard pages", "services/kinesis/root", "std.mem.eql(u8, shard.ShardId, id)", "!std.mem.eql(u8, shard.ShardId, id)"),
    ("Kinesis binary", "services/kinesis/root", "std.base64.standard.Encoder", "std.base64.url_safe.Encoder"),
    ("Log events reject", "services/cloudwatchlogs/root", "event.timestamp < previous", "event.timestamp <= previous"),
    ("EventBridge detects", "services/eventbridge/root", "entry.ErrorCode != null", "entry.ErrorCode == null"),
    ("CloudWatch rejects", "services/cloudwatch/root", "@abs(datum.Value) > 0x1p360", "@abs(datum.Value) >= 0x1p360"),
    ("Lambda metadata", "services/lambda/root", "MaxItems > 10000", "MaxItems > 10001"),
    ("SNS standard", "services/sns/root", "name.len > 256", "name.len > 257"),
    ("SQS receipts", "services/sqs/root", "seconds > 43200", "seconds > 43201"),
    ("SQS transport", "core/operations", '"AmazonSQS"', '"SQS"'),
    ("SQS send", "services/sqs/root", "delay > 900", "delay > 901"),
    ("SQS FIFO", "services/sqs/root", "id.len > 128", "id.len > 129"),
    ("SQS receive", "services/sqs/root", "wait > 20", "wait > 21"),
    ("SQS dead-letter source", "services/sqs/root", "QueueUrls = page.queueUrls", "QueueUrls = &.{}"),
    ("SQS queue discovery", "services/sqs/root", "limit > 1000", "limit > 1001"),
    ("SSM parameter", "services/ssm/root", "std.mem.eql(u8, requested, received)", "std.mem.startsWith(u8, received, requested)"),
    ("region and endpoint", "services/s3/bucket", "key.len == 0 or key.len > 1024", "key.len > 1024"),
    ("S3 GET", "core/sigv4", "0123456789ABCDEF", "0123456789abcdef"),
    ("raw key reduction", "core/sigv4", "secret.len > seed.len", "secret.len >= seed.len"),
    ("prepared headers", "core/sigv4", "access_key, scope, names, digest", "access_key, scope, digest, names"),
    ("service-specific", "services/iam/root", '"DBUser"', '"User"'),
    ("serverless resource", "services/iam/root", "ResourceType=ServerlessCache&User", "User"),
    ("symmetric decrypt", "services/kms/root", "!std.mem.eql(u8, key_arn, r.KeyId)", "std.mem.eql(u8, key_arn, r.KeyId)"),
    ("secret responses", "services/secretsmanager/root", "== (r.SecretBinary", "!= (r.SecretBinary"),
    ("service errors", "core/client", "ModelErrorException,", "ModelException,"),
    ("a complete URL", "services/s3/bucket", 'tag(xml, "NextContinuationToken")', 'tag(xml, "ContinuationToken")'),
    ("AWS S3 query", "services/s3/bucket", "ttl > 604800", "ttl > 604801"),
    ("STS validates", "services/sts/root", "hour > 23", "hour > 24"),
    ("query response", "protocol/query", "found != null", "found == null"),
    ("XML 기본", "protocol/xml", "return a.value;", "return a.local;"),
    ("XML 네임스페이스", "protocol/xml", ".ns_uri = el_ns,", ".ns_uri = qn.prefix,"),
    ("XML 미접두", "protocol/xml", "a.ns_uri, ns)", "a.ns_uri, ns) or ns.len != 0"),
    ("XML 엔티티", "protocol/xml", "append(self.arena, '>')", "append(self.arena, '<')"),
    ("XML 보안: DOCTYPE", "protocol/xml", "return Error.DoctypeForbidden;", "return Error.MalformedXml;"),
    ("XML 보안: 미정의", "protocol/xml", "return Error.UnknownEntity;", "return Error.MalformedXml;"),
    ("XML 견고", "protocol/xml", "return Error.NoRoot;", "return Error.MalformedXml;"),
    ("XML XML선언", "protocol/xml", "self.pos += 9;", "self.pos += 8;"),
    ("XML 깊이", "protocol/xml", "return Error.DepthExceeded;", "return Error.XmlLimitExceeded;"),
    ("EC2 reads", "services/ec2/root", '"nextToken"', '"NextToken"'),
    ("DynamoDB request", "services/dynamodb/root", "options.Limit > 100", "options.Limit > 101"),
    ("model ID", "services/bedrock/root", "model_id, false", "model_id, true"),
    ("exclusive calendar", "services/costexplorer/root", "day <= std.time", "day < std.time"),
]


def run(sources):
    with tempfile.TemporaryDirectory() as directory:
        for name, source in sources.items():
            (Path(directory) / name).parent.mkdir(parents=True, exist_ok=True)
            (Path(directory) / name).write_text(source, encoding="utf-8")
        return subprocess.run(
            [sys.argv[1] if len(sys.argv) > 1 else "zig", "test", "--cache-dir", ".zig-cache", "--dep", "transport",
             "-Mroot=root.zig", "-Mtransport=options.zig"],
            cwd=directory, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            encoding="utf-8", timeout=180,
        )


def main():
    sources = {p.relative_to(ROOT).as_posix(): p.read_text(encoding="utf-8") for p in ROOT.rglob("*.zig")}
    sources["options.zig"] = "pub const loopback = false;"
    baseline = run(sources)
    if baseline.returncode:
        sys.exit(baseline.stdout)
    names = re.findall(r"^\d+/\d+ (.+?\.test\..+?)\.\.\.OK$", baseline.stdout, re.M)
    if f"All {len(names)} tests passed." not in baseline.stdout:
        sys.exit("Unexpected test output or skipped test: " + baseline.stdout)
    pending = set(names)
    jobs = []
    for prefix, module, old, new in CASES:
        matches = [n for n in names if ".test." + prefix in n]
        if len(matches) != 1 or matches[0] not in pending:
            sys.exit("Missing, ambiguous or duplicate test: " + prefix)
        name = matches[0]
        pending.remove(name)
        file = module + ".zig"
        code, separator, tests = sources[file].partition('\ntest "')
        if code.count(old) != 1 or old == new:
            sys.exit("Stale mutation: " + name)
        jobs.append((name, {**sources, file: code.replace(old, new) + separator + tests}))
    if pending:
        sys.exit("Missing mutations: " + str(sorted(pending)))

    def check(job):
        name, mutant = job
        result = run(mutant)
        # Zig may print assertion diagnostics between the test name and FAIL.
        sections = re.split(r"(?m)^\d+/\d+ ", result.stdout)
        detected = any(part.startswith(name + "...") and "FAIL (" in part for part in sections)
        if result.returncode != 1 or not detected or not re.search(r"\d+ passed; 0 skipped; [1-9]\d* failed\.", result.stdout):
            return f"Mutation not detected by {name} or invalid run:\n{result.stdout}"
        print("Detected:", name, flush=True)

    with ThreadPoolExecutor(max_workers=3) as pool:
        errors = list(filter(None, pool.map(check, jobs)))
    if errors:
        sys.exit("\n".join(errors))
    print(f"{len(jobs)}/{len(jobs)} targeted mutations detected")


if __name__ == "__main__":
    main()
