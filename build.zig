const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const config = b.addOptions();
    config.addOption(bool, "loopback", false);
    const aws = b.addModule("aws", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    aws.addOptions("transport", config);
    const tests = b.addRunArtifact(b.addTest(.{ .root_module = aws }));
    const example = b.addExecutable(.{
        .name = "example",
        .root_module = b.createModule(.{
            .root_source_file = b.path("example/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "aws", .module = aws }},
        }),
    });
    const mutations = b.addSystemCommand(&.{"python3"});
    mutations.addFileArg(b.path("tests/mutation/run.py"));
    mutations.addArg(b.graph.zig_exe);
    b.step("mutation", "Check one targeted mutation per Zig test").dependOn(&mutations.step);
    b.step("unit", "Run only Zig unit tests").dependOn(&tests.step);
    const integration = b.addSystemCommand(&.{"python3"});
    integration.addFileArg(b.path("tests/integration/package.py"));
    integration.addArg(b.graph.zig_exe);
    const loopback = b.addSystemCommand(&.{"python3"});
    loopback.addFileArg(b.path("tests/integration/loopback.py"));
    loopback.addArg(b.graph.zig_exe);
    const integration_step = b.step("integration", "Check package installation and local HTTP contracts");
    integration_step.dependOn(&integration.step);
    integration_step.dependOn(&loopback.step);
    const all_services = b.step("services", "Run all API examples with AWS Emulator and local checks");
    all_services.dependOn(integration_step);
    for ([_][]const u8{ "emulator", "localstack", "service-examples" }) |name| {
        const runner = b.addSystemCommand(&.{"python3"});
        runner.addFileArg(b.path("tests/integration/emulator.py"));
        runner.addArg(b.graph.zig_exe);
        runner.addArg(name);
        if (!std.mem.eql(u8, name, "localstack")) all_services.dependOn(&runner.step);
        if (!std.mem.eql(u8, name, "service-examples"))
            b.step(name, b.fmt("Exercise SQS with {s} in Docker", .{name})).dependOn(&runner.step);
    }
    const check = b.step("test", "Run unit, mutation, package and example checks");
    check.dependOn(integration_step);
    check.dependOn(&mutations.step);
    check.dependOn(&tests.step);
    addExampleSteps(b, example);
    const run_examples = b.addRunArtifact(example);
    b.step("examples", "Run all examples offline").dependOn(&run_examples.step);
    check.dependOn(&run_examples.step);
    b.default_step.dependOn(check);
}

pub fn addExampleSteps(b: *std.Build, exe: *std.Build.Step.Compile) void {
    const operations = [_][]const u8{
        "bedrock-converse",
        "bedrock-invoke-model",
        "client-json",
        "client-json-at",
        "client-request",
        "costexplorer-get-cost-and-usage",
        "credentials-provider",
        "dynamodb-delete-item",
        "dynamodb-get-item",
        "dynamodb-list-tables",
        "dynamodb-put-item",
        "dynamodb-query",
        "dynamodb-scan",
        "dynamodb-update-item",
        "ec2-describe-instances",
        "iam-elasti-cache",
        "iam-elasti-cache-serverless",
        "iam-rds",
        "kms-decrypt",
        "s3-delete-object",
        "s3-get-object",
        "s3-head-object",
        "s3-list-objects-v2",
        "s3-presign-download",
        "s3-presign-upload",
        "s3-put-bytes",
        "s3-put-object",
        "secretsmanager-get-secret-value",
        "sigv4-sign",
        "lambda-list-functions",
        "lambda-get-function-configuration",
        "cloudwatch-put-metric-data",
        "cloudwatch-list-metrics",
        "eventbridge-create-event-bus",
        "eventbridge-describe-event-bus",
        "eventbridge-delete-event-bus",
        "eventbridge-put-events",
        "cloudwatchlogs-create-log-group",
        "cloudwatchlogs-delete-log-group",
        "cloudwatchlogs-create-log-stream",
        "cloudwatchlogs-put-log-events",
        "cloudwatchlogs-get-log-events",
        "kinesis-create-stream",
        "kinesis-describe-stream",
        "kinesis-delete-stream",
        "kinesis-put-record",
        "kinesis-get-shard-iterator",
        "kinesis-get-records",
        "stepfunctions-create-state-machine",
        "stepfunctions-describe-state-machine",
        "stepfunctions-delete-state-machine",
        "stepfunctions-start-execution",
        "stepfunctions-describe-execution",
        "ecr-create-repository",
        "ecr-describe-repositories",
        "ecr-delete-repository",
        "ecr-list-images",
        "codebuild-create-project",
        "codebuild-list-projects",
        "codebuild-batch-get-projects",
        "codebuild-delete-project",
        "cognito-create-user-pool",
        "cognito-list-user-pools",
        "cognito-describe-user-pool",
        "cognito-delete-user-pool",
        "ecs-create-cluster",
        "ecs-list-clusters",
        "ecs-describe-clusters",
        "ecs-delete-cluster",
        "glue-create-database",
        "glue-get-database",
        "glue-get-databases",
        "glue-delete-database",
        "athena-create-work-group",
        "athena-get-work-group",
        "athena-list-work-groups",
        "athena-delete-work-group",
        "acm-request-certificate",
        "acm-describe-certificate",
        "acm-list-certificates",
        "acm-delete-certificate",
        "rekognition-create-collection",
        "rekognition-describe-collection",
        "rekognition-list-collections",
        "rekognition-delete-collection",
        "transcribe-create-vocabulary",
        "transcribe-get-vocabulary",
        "transcribe-list-vocabularies",
        "transcribe-delete-vocabulary",
        "translate-translate-text",
        "translate-list-languages",
        "translate-list-terminologies",
        "comprehend-detect-dominant-language",
        "comprehend-detect-sentiment",
        "comprehend-detect-key-phrases",
        "comprehend-detect-entities",
        "cloudtrail-list-trails",
        "cloudtrail-describe-trails",
        "cloudtrail-lookup-events",
        "tagging-get-resources",
        "tagging-get-tag-keys",
        "tagging-get-tag-values",
        "config-put-config-rule",
        "config-describe-config-rules",
        "config-delete-config-rule",
        "sagemaker-create-model",
        "sagemaker-describe-model",
        "sagemaker-list-models",
        "sagemaker-delete-model",
        "firehose-create-delivery-stream",
        "firehose-describe-delivery-stream",
        "firehose-list-delivery-streams",
        "firehose-put-record",
        "firehose-delete-delivery-stream",
        "cloudmap-create-http-namespace",
        "cloudmap-get-operation",
        "cloudmap-get-namespace",
        "cloudmap-list-namespaces",
        "cloudmap-delete-namespace",
        "codecommit-create-repository",
        "codecommit-get-repository",
        "codecommit-list-repositories",
        "codecommit-delete-repository",
        "codedeploy-create-application",
        "codedeploy-get-application",
        "codedeploy-list-applications",
        "codedeploy-delete-application",
        "codepipeline-create-custom-action-type",
        "codepipeline-list-action-types",
        "codepipeline-delete-custom-action-type",
        "codepipeline-list-pipelines",
        "servicecatalog-create-portfolio",
        "servicecatalog-describe-portfolio",
        "servicecatalog-list-portfolios",
        "servicecatalog-delete-portfolio",
        "personalize-create-dataset-group",
        "personalize-describe-dataset-group",
        "personalize-list-dataset-groups",
        "personalize-delete-dataset-group",
        "appstream-create-stack",
        "appstream-describe-stacks",
        "appstream-update-stack",
        "appstream-delete-stack",
        "route53resolver-create-resolver-rule",
        "route53resolver-get-resolver-rule",
        "route53resolver-list-resolver-rules",
        "route53resolver-delete-resolver-rule",
        "dax-create-parameter-group",
        "dax-describe-parameter-groups",
        "dax-describe-parameters",
        "dax-update-parameter-group",
        "dax-delete-parameter-group",
        "workspaces-create-ip-group",
        "workspaces-describe-ip-groups",
        "workspaces-update-rules-of-ip-group",
        "workspaces-delete-ip-group",
        "redshiftserverless-create-namespace",
        "redshiftserverless-get-namespace",
        "redshiftserverless-list-namespaces",
        "redshiftserverless-delete-namespace",
        "redshiftserverless-create-workgroup",
        "redshiftserverless-get-workgroup",
        "redshiftserverless-list-workgroups",
        "redshiftserverless-delete-workgroup",
        "redshiftdata-execute-statement",
        "redshiftdata-describe-statement",
        "redshiftdata-list-statements",
        "redshiftdata-get-statement-result",
        "applicationautoscaling-register-scalable-target",
        "applicationautoscaling-describe-scalable-targets",
        "applicationautoscaling-deregister-scalable-target",
        "cognitoidentity-create-identity-pool",
        "cognitoidentity-describe-identity-pool",
        "cognitoidentity-list-identity-pools",
        "cognitoidentity-delete-identity-pool",
        "emr-create-security-configuration",
        "emr-describe-security-configuration",
        "emr-list-security-configurations",
        "emr-delete-security-configuration",
        "ssoadmin-list-instances",
        "ssoadmin-create-permission-set",
        "ssoadmin-describe-permission-set",
        "ssoadmin-list-permission-sets",
        "ssoadmin-delete-permission-set",
        "identitystore-create-group",
        "identitystore-describe-group",
        "identitystore-list-groups",
        "identitystore-delete-group",
        "transfer-create-server",
        "transfer-describe-server",
        "transfer-list-servers",
        "transfer-delete-server",
        "dms-create-endpoint",
        "dms-describe-endpoints",
        "dms-delete-endpoint",
        "dms-describe-replication-instances",
        "dms-describe-replication-tasks",
        "servicequotas-list-services",
        "servicequotas-list-service-quotas",
        "servicequotas-list-aws-default-service-quotas",
        "servicequotas-get-service-quota",
        "servicequotas-get-aws-default-service-quota",
        "pricing-describe-services",
        "pricing-get-attribute-values",
        "pricing-get-products",
        "textract-create-adapter",
        "textract-get-adapter",
        "textract-list-adapters",
        "textract-update-adapter",
        "textract-delete-adapter",
        "wafv2-create-ip-set",
        "wafv2-get-ip-set",
        "wafv2-list-ip-sets",
        "wafv2-update-ip-set",
        "wafv2-delete-ip-set",
        "sns-create-topic",
        "sns-list-topics",
        "sns-publish",
        "sns-delete-topic",
        "sqs-get-queue-url",
        "sqs-list-queues",
        "sqs-get-queue-attributes",
        "sqs-send-message",
        "sqs-receive-message",
        "sqs-change-message-visibility",
        "sqs-delete-message",
        "ssm-get-parameter",
        "ssm-get-parameters-by-path",
        "sts-assume-role",
        "sts-get-caller-identity",
    };
    for (operations) |name| {
        const run = b.addRunArtifact(exe);
        run.addArg(name);
        b.step(b.fmt("example-{s}", .{name}), b.fmt("Run {s} offline", .{name})).dependOn(&run.step);
    }
}
