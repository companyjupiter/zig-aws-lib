//! Operation IDs keep their original order. The service table below binds each
//! ID exactly once to a protocol, signing scope, endpoint and request policy.
const std = @import("std");
const S = []const u8;

pub const Operation = enum {
    Subscribe,
    Unsubscribe,
    ListSubscriptionsByTopic,
    CreateTopic,
    ListTopics,
    Publish,
    DeleteTopic,
    CreateEventBus,
    DescribeEventBus,
    DeleteEventBus,
    PutEvents,
    CreateLogGroup,
    DeleteLogGroup,
    DescribeLogGroups,
    DescribeLogStreams,
    DeleteLogStream,
    CreateLogStream,
    PutLogEvents,
    GetLogEvents,
    CreateStream,
    DescribeStream,
    DeleteStream,
    PutRecord,
    GetShardIterator,
    GetRecords,
    CreateStateMachine,
    DescribeStateMachine,
    DeleteStateMachine,
    StartExecution,
    DescribeExecution,
    EcrPublicCreateRepository,
    EcrPublicDescribeRepositories,
    EcrPublicDescribeImages,
    EcrPublicDeleteRepository,
    CreateRepository,
    DescribeRepositories,
    DeleteRepository,
    ListImages,
    CreateProject,
    ListProjects,
    BatchGetProjects,
    DeleteProject,
    CreateUserPool,
    ListUserPools,
    DescribeUserPool,
    DeleteUserPool,
    CreateCluster,
    ListClusters,
    DescribeClusters,
    DeleteCluster,
    CreateDatabase,
    GetDatabase,
    GetDatabases,
    DeleteDatabase,
    CreateWorkGroup,
    GetWorkGroup,
    ListWorkGroups,
    DeleteWorkGroup,
    RequestCertificate,
    DescribeCertificate,
    ListCertificates,
    DeleteCertificate,
    CreateCollection,
    DescribeCollection,
    ListCollections,
    DeleteCollection,
    CreateVocabulary,
    GetVocabulary,
    ListVocabularies,
    DeleteVocabulary,
    TranslateText,
    ListLanguages,
    ListTerminologies,
    DetectDominantLanguage,
    DetectSentiment,
    DetectKeyPhrases,
    DetectEntities,
    ListTrails,
    DescribeTrails,
    LookupEvents,
    GetResources,
    GetTagKeys,
    GetTagValues,
    PutConfigRule,
    DescribeConfigRules,
    DeleteConfigRule,
    CreateModel,
    DescribeModel,
    ListModels,
    DeleteModel,
    CreateDeliveryStream,
    DescribeDeliveryStream,
    ListDeliveryStreams,
    FirehosePutRecord,
    DeleteDeliveryStream,
    CreateHttpNamespace,
    GetOperation,
    GetNamespace,
    ListNamespaces,
    DeleteNamespace,
    CodeCommitCreateRepository,
    GetRepository,
    ListRepositories,
    CodeCommitDeleteRepository,
    CreateApplication,
    GetApplication,
    ListApplications,
    DeleteApplication,
    CreateCustomActionType,
    ListActionTypes,
    DeleteCustomActionType,
    ListPipelines,
    CreatePortfolio,
    DescribePortfolio,
    ListPortfolios,
    DeletePortfolio,
    CreateDatasetGroup,
    DescribeDatasetGroup,
    ListDatasetGroups,
    DeleteDatasetGroup,
    CreateStack,
    DescribeStacks,
    UpdateStack,
    DeleteStack,
    CreateResolverRule,
    GetResolverRule,
    ListDistributions,
    GetDistribution,
    ListCachePolicies,
    GetCachePolicy,
    ListHostedZones,
    GetHostedZone,
    ListResourceRecordSets,
    ListResolverRules,
    DeleteResolverRule,
    CreateParameterGroup,
    DescribeParameterGroups,
    DescribeParameters,
    UpdateParameterGroup,
    DeleteParameterGroup,
    CreateIpGroup,
    DescribeIpGroups,
    UpdateRulesOfIpGroup,
    DeleteIpGroup,
    RedshiftCreateNamespace,
    RedshiftGetNamespace,
    RedshiftListNamespaces,
    RedshiftDeleteNamespace,
    RedshiftCreateWorkgroup,
    RedshiftGetWorkgroup,
    RedshiftListWorkgroups,
    RedshiftDeleteWorkgroup,
    ExecuteStatement,
    DescribeStatement,
    ListStatements,
    GetStatementResult,
    RegisterScalableTarget,
    DescribeScalableTargets,
    DeregisterScalableTarget,
    CreateIdentityPool,
    DescribeIdentityPool,
    ListIdentityPools,
    DeleteIdentityPool,
    CreateSecurityConfiguration,
    DescribeSecurityConfiguration,
    ListSecurityConfigurations,
    DeleteSecurityConfiguration,
    ListInstances,
    CreatePermissionSet,
    DescribePermissionSet,
    ListPermissionSets,
    DeletePermissionSet,
    CreateGroup,
    DescribeGroup,
    ListGroups,
    DeleteGroup,
    CreateServer,
    DescribeServer,
    ListServers,
    DeleteServer,
    CreateEndpoint,
    DescribeEndpoints,
    DeleteEndpoint,
    DescribeReplicationInstances,
    DescribeReplicationTasks,
    ListServices,
    ListServiceQuotas,
    ListAWSDefaultServiceQuotas,
    GetServiceQuota,
    GetAWSDefaultServiceQuota,
    DescribeServices,
    GetAttributeValues,
    GetProducts,
    CreateAdapter,
    GetAdapter,
    ListAdapters,
    UpdateAdapter,
    DeleteAdapter,
    CreateIPSet,
    GetIPSet,
    ListIPSets,
    UpdateIPSet,
    DeleteIPSet,
    CreateFirewallPolicy,
    DescribeFirewallPolicy,
    ListFirewallPolicies,
    DeleteFirewallPolicy,
    CreateLocationS3,
    DescribeLocationS3,
    ListLocations,
    DeleteLocation,
    CreateFileSystem,
    DescribeFileSystems,
    DeleteFileSystem,
    CreateDirectConnectGateway,
    DescribeDirectConnectGateways,
    DeleteDirectConnectGateway,
    DescribeLocations,
    DescribeConnections,
    DescribeVirtualInterfaces,
    CreateAccelerator,
    DescribeAccelerator,
    ListAccelerators,
    DeleteAccelerator,
    CreateBudget,
    DescribeBudget,
    DescribeBudgets,
    DeleteBudget,
    CreateConnection,
    GetConnection,
    ListConnections,
    DeleteConnection,
    DescribeDirectories,
    GetDirectoryLimits,
    ListLogSubscriptions,
    CreateScalingPlan,
    DescribeScalingPlans,
    DescribeScalingPlanResources,
    DeleteScalingPlan,
    PutMetricAlarm,
    DescribeAlarms,
    DeleteAlarms,
    PutMetricData,
    ListMetrics,
    ListVersionsByFunction,
    ListAliases,
    GetAlias,
    GetApis,
    GetApi,
    GetRoutes,
    GetStages,
    ListFunctions,
    GetFunctionConfiguration,
    CreateQueue,
    DeleteQueue,
    GetQueueUrl,
    ListQueues,
    GetQueueAttributes,
    SendMessage,
    ReceiveMessage,
    ChangeMessageVisibility,
    DeleteMessage,
    PutParameter,
    DeleteParameter,
    GetParameter,
    GetParametersByPath,
    GetSecretValue,
    Encrypt,
    Decrypt,
    ListBuckets,
    GetBucketLocation,
    GetBucketVersioning,
    GetObject,
    ListObjectsV2,
    HeadObject,
    PutObject,
    DeleteObject,
    CreateTable,
    DescribeTable,
    DeleteTable,
    GetItem,
    PutItem,
    UpdateItem,
    DeleteItem,
    ListTables,
    Query,
    Scan,
    AssumeRole,
    GetCallerIdentity,
    DescribeCacheClusters,
    DescribeReplicationGroups,
    DescribeCacheSubnetGroups,
    ListStacks,
    CloudFormationDescribeStacks,
    ListStackResources,
    DescribeStackEvents,
    DescribeApplications,
    DescribeApplicationVersions,
    DescribeEnvironments,
    CreateTemplate,
    GetTemplate,
    ListTemplates,
    DeleteTemplate,
    GetSendQuota,
    DescribeDBInstances,
    DescribeDBClusters,
    DescribeDBSnapshots,
    DescribeInstances,
    InvokeModel,
    Converse,
    GetCostAndUsage,

    pub fn method(comptime op: Operation) std.http.Method {
        return comptime route(op).binding.method;
    }

    pub fn service(comptime op: Operation) S {
        return comptime route(op).service.name;
    }

    /// Wire action names can differ from the unique Zig operation ID.
    pub fn action(comptime op: Operation) S {
        return comptime route(op).binding.action orelse @tagName(op);
    }

    pub fn target(comptime op: Operation) ?S {
        const entry = comptime route(op);
        return comptime switch (entry.service.protocol) {
            .json10, .json11 => |prefix| prefix ++ "." ++ op.action(),
            else => null,
        };
    }

    pub fn contentType(comptime op: Operation) ?S {
        return comptime switch (route(op).service.protocol) {
            .json10 => "application/x-amz-json-1.0",
            .json11 => "application/x-amz-json-1.1",
            .query => "application/x-www-form-urlencoded",
            .bedrock => "application/json",
            .rest => null,
        };
    }

    pub fn region(comptime op: Operation, client_region: S) S {
        return switch (comptime route(op).service.endpoint) {
            .regional => client_region,
            .global => |fixed| fixed.region,
        };
    }

    pub fn host(comptime op: Operation, a: std.mem.Allocator, client_region: S) !S {
        const svc = comptime route(op).service;
        return switch (comptime svc.endpoint) {
            .regional => |prefix| std.fmt.allocPrint(a, "{s}.{s}.amazonaws.com", .{ prefix orelse svc.name, client_region }),
            .global => |fixed| a.dupe(u8, fixed.host),
        };
    }

    pub fn bedrock(comptime op: Operation) bool {
        return comptime route(op).service.protocol == .bedrock;
    }

    pub fn attempts(comptime op: Operation) usize {
        return if (comptime route(op).binding.retry) 3 else 1;
    }
};

// Only named, replay-safe reads opt in to retries. Writes, inference and
// billing operations stay single shot unless their contract changes.
const Binding = struct {
    id: Operation,
    method: std.http.Method = .POST,
    action: ?S = null,
    retry: bool = false,
};

const Service = struct {
    name: S,
    protocol: union(enum) { json10: S, json11: S, query, bedrock, rest },
    endpoint: union(enum) {
        regional: ?S,
        global: struct { host: S, region: S },
    } = .{ .regional = null },
    operations: []const Binding,
};

const Route = struct { service: *const Service, binding: Binding };

fn route(comptime op: Operation) Route {
    return comptime routes[@backingInt(op)].?;
}

// Preserve the existing enum order. Construct one lookup per operation during
// compilation, including for operations the application never calls.
const routes = blk: {
    @setEvalBranchQuota(20000);
    const names = @typeInfo(Operation).@"enum".field_names;
    var table: [names.len]?Route = @splat(null);
    for (&services) |*svc| {
        for (svc.operations) |binding| {
            const slot = &table[@backingInt(binding.id)];
            if (slot.* != null) @compileError("Duplicate AWS operation: " ++ @tagName(binding.id));
            slot.* = .{ .service = svc, .binding = binding };
        }
    }
    for (table, names) |entry, name| {
        if (entry == null) @compileError("Missing AWS operation: " ++ name);
    }
    break :blk table;
};

comptime {
    _ = routes;
}

const services = [_]Service{
    .{
        .name = "autoscaling-plans",
        .protocol = .{ .json11 = "AnyScaleScalingPlannerFrontendService" },
        .operations = &.{
            .{ .id = .CreateScalingPlan },
            .{ .id = .DescribeScalingPlans },
            .{ .id = .DescribeScalingPlanResources },
            .{ .id = .DeleteScalingPlan },
        },
    },
    .{
        .name = "ds",
        .protocol = .{ .json11 = "DirectoryService_20150416" },
        .operations = &.{
            .{ .id = .DescribeDirectories },
            .{ .id = .GetDirectoryLimits },
            .{ .id = .ListLogSubscriptions },
        },
    },
    .{
        .name = "sns",
        .protocol = .query,
        .operations = &.{
            .{ .id = .Subscribe },
            .{ .id = .Unsubscribe },
            .{ .id = .ListSubscriptionsByTopic, .retry = true },
            .{ .id = .CreateTopic },
            .{ .id = .ListTopics, .retry = true },
            .{ .id = .Publish },
            .{ .id = .DeleteTopic },
        },
    },
    .{
        .name = "events",
        .protocol = .{ .json11 = "AWSEvents" },
        .operations = &.{
            .{ .id = .CreateEventBus },
            .{ .id = .DescribeEventBus },
            .{ .id = .DeleteEventBus },
            .{ .id = .PutEvents },
        },
    },
    .{
        .name = "logs",
        .protocol = .{ .json11 = "Logs_20140328" },
        .operations = &.{
            .{ .id = .CreateLogGroup },
            .{ .id = .DeleteLogGroup },
            .{ .id = .DescribeLogGroups, .retry = true },
            .{ .id = .DescribeLogStreams, .retry = true },
            .{ .id = .DeleteLogStream },
            .{ .id = .CreateLogStream },
            .{ .id = .PutLogEvents },
            .{ .id = .GetLogEvents },
        },
    },
    .{
        .name = "kinesis",
        .protocol = .{ .json11 = "Kinesis_20131202" },
        .operations = &.{
            .{ .id = .CreateStream },
            .{ .id = .DescribeStream },
            .{ .id = .DeleteStream },
            .{ .id = .PutRecord },
            .{ .id = .GetShardIterator },
            .{ .id = .GetRecords },
        },
    },
    .{
        .name = "states",
        .protocol = .{ .json10 = "AWSStepFunctions" },
        .operations = &.{
            .{ .id = .CreateStateMachine },
            .{ .id = .DescribeStateMachine },
            .{ .id = .DeleteStateMachine },
            .{ .id = .StartExecution },
            .{ .id = .DescribeExecution },
        },
    },
    .{
        .name = "ecr-public",
        .protocol = .{ .json11 = "SpencerFrontendService" },
        .endpoint = .{ .regional = "api.ecr-public" },
        .operations = &.{
            .{ .id = .EcrPublicCreateRepository, .action = "CreateRepository" },
            .{ .id = .EcrPublicDescribeRepositories, .action = "DescribeRepositories", .retry = true },
            .{ .id = .EcrPublicDescribeImages, .action = "DescribeImages", .retry = true },
            .{ .id = .EcrPublicDeleteRepository, .action = "DeleteRepository" },
        },
    },
    .{
        .name = "ecr",
        .protocol = .{ .json11 = "AmazonEC2ContainerRegistry_V20150921" },
        .endpoint = .{ .regional = "api.ecr" },
        .operations = &.{
            .{ .id = .CreateRepository },
            .{ .id = .DescribeRepositories },
            .{ .id = .DeleteRepository },
            .{ .id = .ListImages },
        },
    },
    .{
        .name = "codebuild",
        .protocol = .{ .json11 = "CodeBuild_20161006" },
        .operations = &.{
            .{ .id = .CreateProject },
            .{ .id = .ListProjects },
            .{ .id = .BatchGetProjects },
            .{ .id = .DeleteProject },
        },
    },
    .{
        .name = "cognito-idp",
        .protocol = .{ .json11 = "AWSCognitoIdentityProviderService" },
        .operations = &.{
            .{ .id = .CreateUserPool },
            .{ .id = .ListUserPools },
            .{ .id = .DescribeUserPool },
            .{ .id = .DeleteUserPool },
        },
    },
    .{
        .name = "ecs",
        .protocol = .{ .json11 = "AmazonEC2ContainerServiceV20141113" },
        .operations = &.{
            .{ .id = .CreateCluster },
            .{ .id = .ListClusters },
            .{ .id = .DescribeClusters },
            .{ .id = .DeleteCluster },
        },
    },
    .{
        .name = "glue",
        .protocol = .{ .json11 = "AWSGlue" },
        .operations = &.{
            .{ .id = .CreateDatabase },
            .{ .id = .GetDatabase },
            .{ .id = .GetDatabases },
            .{ .id = .DeleteDatabase },
        },
    },
    .{
        .name = "athena",
        .protocol = .{ .json11 = "AmazonAthena" },
        .operations = &.{
            .{ .id = .CreateWorkGroup },
            .{ .id = .GetWorkGroup },
            .{ .id = .ListWorkGroups },
            .{ .id = .DeleteWorkGroup },
        },
    },
    .{
        .name = "acm",
        .protocol = .{ .json11 = "CertificateManager" },
        .operations = &.{
            .{ .id = .RequestCertificate },
            .{ .id = .DescribeCertificate },
            .{ .id = .ListCertificates },
            .{ .id = .DeleteCertificate },
        },
    },
    .{
        .name = "rekognition",
        .protocol = .{ .json11 = "RekognitionService" },
        .operations = &.{
            .{ .id = .CreateCollection },
            .{ .id = .DescribeCollection },
            .{ .id = .ListCollections },
            .{ .id = .DeleteCollection },
        },
    },
    .{
        .name = "transcribe",
        .protocol = .{ .json11 = "Transcribe" },
        .operations = &.{
            .{ .id = .CreateVocabulary },
            .{ .id = .GetVocabulary },
            .{ .id = .ListVocabularies },
            .{ .id = .DeleteVocabulary },
        },
    },
    .{
        .name = "translate",
        .protocol = .{ .json11 = "AWSShineFrontendService_20170701" },
        .operations = &.{
            .{ .id = .TranslateText },
            .{ .id = .ListLanguages },
            .{ .id = .ListTerminologies },
        },
    },
    .{
        .name = "comprehend",
        .protocol = .{ .json11 = "Comprehend_20171127" },
        .operations = &.{
            .{ .id = .DetectDominantLanguage },
            .{ .id = .DetectSentiment },
            .{ .id = .DetectKeyPhrases },
            .{ .id = .DetectEntities },
        },
    },
    .{
        .name = "cloudtrail",
        .protocol = .{ .json11 = "com.amazonaws.cloudtrail.v20131101.CloudTrail_20131101" },
        .operations = &.{
            .{ .id = .ListTrails },
            .{ .id = .DescribeTrails },
            .{ .id = .LookupEvents },
        },
    },
    .{
        .name = "tagging",
        .protocol = .{ .json11 = "ResourceGroupsTaggingAPI_20170126" },
        .operations = &.{
            .{ .id = .GetResources },
            .{ .id = .GetTagKeys },
            .{ .id = .GetTagValues },
        },
    },
    .{
        .name = "config",
        .protocol = .{ .json11 = "StarlingDoveService" },
        .operations = &.{
            .{ .id = .PutConfigRule },
            .{ .id = .DescribeConfigRules },
            .{ .id = .DeleteConfigRule },
        },
    },
    .{
        .name = "sagemaker",
        .protocol = .{ .json11 = "SageMaker" },
        .endpoint = .{ .regional = "api.sagemaker" },
        .operations = &.{
            .{ .id = .CreateModel },
            .{ .id = .DescribeModel },
            .{ .id = .ListModels },
            .{ .id = .DeleteModel },
        },
    },
    .{
        .name = "firehose",
        .protocol = .{ .json11 = "Firehose_20150804" },
        .operations = &.{
            .{ .id = .CreateDeliveryStream },
            .{ .id = .DescribeDeliveryStream },
            .{ .id = .ListDeliveryStreams },
            .{ .id = .FirehosePutRecord, .action = "PutRecord" },
            .{ .id = .DeleteDeliveryStream },
        },
    },
    .{
        .name = "servicediscovery",
        .protocol = .{ .json11 = "Route53AutoNaming_v20170314" },
        .operations = &.{
            .{ .id = .CreateHttpNamespace },
            .{ .id = .GetOperation },
            .{ .id = .GetNamespace },
            .{ .id = .ListNamespaces },
            .{ .id = .DeleteNamespace },
        },
    },
    .{
        .name = "codecommit",
        .protocol = .{ .json11 = "CodeCommit_20150413" },
        .operations = &.{
            .{ .id = .CodeCommitCreateRepository, .action = "CreateRepository" },
            .{ .id = .GetRepository },
            .{ .id = .ListRepositories },
            .{ .id = .CodeCommitDeleteRepository, .action = "DeleteRepository" },
        },
    },
    .{
        .name = "codedeploy",
        .protocol = .{ .json11 = "CodeDeploy_20141006" },
        .operations = &.{
            .{ .id = .CreateApplication },
            .{ .id = .GetApplication },
            .{ .id = .ListApplications },
            .{ .id = .DeleteApplication },
        },
    },
    .{
        .name = "codepipeline",
        .protocol = .{ .json11 = "CodePipeline_20150709" },
        .operations = &.{
            .{ .id = .CreateCustomActionType },
            .{ .id = .ListActionTypes },
            .{ .id = .DeleteCustomActionType },
            .{ .id = .ListPipelines },
        },
    },
    .{
        .name = "servicecatalog",
        .protocol = .{ .json11 = "AWS242ServiceCatalogService" },
        .operations = &.{
            .{ .id = .CreatePortfolio },
            .{ .id = .DescribePortfolio },
            .{ .id = .ListPortfolios },
            .{ .id = .DeletePortfolio },
        },
    },
    .{
        .name = "personalize",
        .protocol = .{ .json11 = "AmazonPersonalize" },
        .operations = &.{
            .{ .id = .CreateDatasetGroup },
            .{ .id = .DescribeDatasetGroup },
            .{ .id = .ListDatasetGroups },
            .{ .id = .DeleteDatasetGroup },
        },
    },
    .{
        .name = "appstream",
        .protocol = .{ .json11 = "PhotonAdminProxyService" },
        .endpoint = .{ .regional = "appstream2" },
        .operations = &.{
            .{ .id = .CreateStack },
            .{ .id = .DescribeStacks },
            .{ .id = .UpdateStack },
            .{ .id = .DeleteStack },
        },
    },
    .{
        .name = "cloudfront",
        .protocol = .rest,
        .endpoint = .{ .global = .{ .host = "cloudfront.amazonaws.com", .region = "us-east-1" } },
        .operations = &.{
            .{ .id = .ListDistributions, .method = .GET, .retry = true },
            .{ .id = .GetDistribution, .method = .GET, .retry = true },
            .{ .id = .ListCachePolicies, .method = .GET, .retry = true },
            .{ .id = .GetCachePolicy, .method = .GET, .retry = true },
        },
    },
    .{
        .name = "route53",
        .protocol = .rest,
        .endpoint = .{ .global = .{ .host = "route53.amazonaws.com", .region = "us-east-1" } },
        .operations = &.{
            .{ .id = .ListHostedZones, .method = .GET, .retry = true },
            .{ .id = .GetHostedZone, .method = .GET, .retry = true },
            .{ .id = .ListResourceRecordSets, .method = .GET, .retry = true },
        },
    },
    .{
        .name = "route53resolver",
        .protocol = .{ .json11 = "Route53Resolver" },
        .operations = &.{
            .{ .id = .CreateResolverRule },
            .{ .id = .GetResolverRule },
            .{ .id = .ListResolverRules },
            .{ .id = .DeleteResolverRule },
        },
    },
    .{
        .name = "dax",
        .protocol = .{ .json11 = "AmazonDAXV3" },
        .operations = &.{
            .{ .id = .CreateParameterGroup },
            .{ .id = .DescribeParameterGroups },
            .{ .id = .DescribeParameters },
            .{ .id = .UpdateParameterGroup },
            .{ .id = .DeleteParameterGroup },
        },
    },
    .{
        .name = "workspaces",
        .protocol = .{ .json11 = "WorkspacesService" },
        .operations = &.{
            .{ .id = .CreateIpGroup },
            .{ .id = .DescribeIpGroups },
            .{ .id = .UpdateRulesOfIpGroup },
            .{ .id = .DeleteIpGroup },
        },
    },
    .{
        .name = "redshift-serverless",
        .protocol = .{ .json11 = "RedshiftServerless" },
        .operations = &.{
            .{ .id = .RedshiftCreateNamespace, .action = "CreateNamespace" },
            .{ .id = .RedshiftGetNamespace, .action = "GetNamespace" },
            .{ .id = .RedshiftListNamespaces, .action = "ListNamespaces" },
            .{ .id = .RedshiftDeleteNamespace, .action = "DeleteNamespace" },
            .{ .id = .RedshiftCreateWorkgroup, .action = "CreateWorkgroup" },
            .{ .id = .RedshiftGetWorkgroup, .action = "GetWorkgroup" },
            .{ .id = .RedshiftListWorkgroups, .action = "ListWorkgroups" },
            .{ .id = .RedshiftDeleteWorkgroup, .action = "DeleteWorkgroup" },
        },
    },
    .{
        .name = "redshift-data",
        .protocol = .{ .json11 = "RedshiftData" },
        .operations = &.{
            .{ .id = .ExecuteStatement },
            .{ .id = .DescribeStatement },
            .{ .id = .ListStatements },
            .{ .id = .GetStatementResult },
        },
    },
    .{
        .name = "application-autoscaling",
        .protocol = .{ .json11 = "AnyScaleFrontendService" },
        .operations = &.{
            .{ .id = .RegisterScalableTarget },
            .{ .id = .DescribeScalableTargets },
            .{ .id = .DeregisterScalableTarget },
        },
    },
    .{
        .name = "cognito-identity",
        .protocol = .{ .json11 = "AWSCognitoIdentityService" },
        .operations = &.{
            .{ .id = .CreateIdentityPool },
            .{ .id = .DescribeIdentityPool },
            .{ .id = .ListIdentityPools },
            .{ .id = .DeleteIdentityPool },
        },
    },
    .{
        .name = "elasticmapreduce",
        .protocol = .{ .json11 = "ElasticMapReduce" },
        .operations = &.{
            .{ .id = .CreateSecurityConfiguration },
            .{ .id = .DescribeSecurityConfiguration },
            .{ .id = .ListSecurityConfigurations },
            .{ .id = .DeleteSecurityConfiguration },
        },
    },
    .{
        .name = "sso",
        .protocol = .{ .json11 = "SWBExternalService" },
        .operations = &.{
            .{ .id = .ListInstances },
            .{ .id = .CreatePermissionSet },
            .{ .id = .DescribePermissionSet },
            .{ .id = .ListPermissionSets },
            .{ .id = .DeletePermissionSet },
        },
    },
    .{
        .name = "identitystore",
        .protocol = .{ .json11 = "AWSIdentityStore" },
        .operations = &.{
            .{ .id = .CreateGroup },
            .{ .id = .DescribeGroup },
            .{ .id = .ListGroups },
            .{ .id = .DeleteGroup },
        },
    },
    .{
        .name = "transfer",
        .protocol = .{ .json11 = "TransferService" },
        .operations = &.{
            .{ .id = .CreateServer },
            .{ .id = .DescribeServer },
            .{ .id = .ListServers },
            .{ .id = .DeleteServer },
        },
    },
    .{
        .name = "dms",
        .protocol = .{ .json11 = "AmazonDMSv20160101" },
        .operations = &.{
            .{ .id = .CreateEndpoint },
            .{ .id = .DescribeEndpoints },
            .{ .id = .DeleteEndpoint },
            .{ .id = .DescribeReplicationInstances },
            .{ .id = .DescribeReplicationTasks },
        },
    },
    .{
        .name = "servicequotas",
        .protocol = .{ .json11 = "ServiceQuotasV20190624" },
        .operations = &.{
            .{ .id = .ListServices },
            .{ .id = .ListServiceQuotas },
            .{ .id = .ListAWSDefaultServiceQuotas },
            .{ .id = .GetServiceQuota },
            .{ .id = .GetAWSDefaultServiceQuota },
        },
    },
    .{
        .name = "pricing",
        .protocol = .{ .json11 = "AWSPriceListService" },
        .endpoint = .{ .regional = "api.pricing" },
        .operations = &.{
            .{ .id = .DescribeServices },
            .{ .id = .GetAttributeValues },
            .{ .id = .GetProducts },
        },
    },
    .{
        .name = "textract",
        .protocol = .{ .json11 = "Textract" },
        .operations = &.{
            .{ .id = .CreateAdapter },
            .{ .id = .GetAdapter },
            .{ .id = .ListAdapters },
            .{ .id = .UpdateAdapter },
            .{ .id = .DeleteAdapter },
        },
    },
    .{
        .name = "wafv2",
        .protocol = .{ .json11 = "AWSWAF_20190729" },
        .operations = &.{
            .{ .id = .CreateIPSet },
            .{ .id = .GetIPSet },
            .{ .id = .ListIPSets },
            .{ .id = .UpdateIPSet },
            .{ .id = .DeleteIPSet },
        },
    },
    .{
        .name = "network-firewall",
        .protocol = .{ .json10 = "NetworkFirewall_20201112" },
        .operations = &.{
            .{ .id = .CreateFirewallPolicy },
            .{ .id = .DescribeFirewallPolicy },
            .{ .id = .ListFirewallPolicies },
            .{ .id = .DeleteFirewallPolicy },
        },
    },
    .{
        .name = "datasync",
        .protocol = .{ .json11 = "FmrsService" },
        .operations = &.{
            .{ .id = .CreateLocationS3 },
            .{ .id = .DescribeLocationS3 },
            .{ .id = .ListLocations },
            .{ .id = .DeleteLocation },
        },
    },
    .{
        .name = "fsx",
        .protocol = .{ .json11 = "AWSSimbaAPIService_v20180301" },
        .operations = &.{
            .{ .id = .CreateFileSystem },
            .{ .id = .DescribeFileSystems },
            .{ .id = .DeleteFileSystem },
        },
    },
    .{
        .name = "directconnect",
        .protocol = .{ .json11 = "OvertureService" },
        .operations = &.{
            .{ .id = .CreateDirectConnectGateway },
            .{ .id = .DescribeDirectConnectGateways },
            .{ .id = .DeleteDirectConnectGateway },
            .{ .id = .DescribeLocations },
            .{ .id = .DescribeConnections },
            .{ .id = .DescribeVirtualInterfaces },
        },
    },
    .{
        .name = "globalaccelerator",
        .protocol = .{ .json11 = "GlobalAccelerator_V20180706" },
        .endpoint = .{ .global = .{ .host = "globalaccelerator.amazonaws.com", .region = "us-west-2" } },
        .operations = &.{
            .{ .id = .CreateAccelerator },
            .{ .id = .DescribeAccelerator },
            .{ .id = .ListAccelerators },
            .{ .id = .DeleteAccelerator },
        },
    },
    .{
        .name = "budgets",
        .protocol = .{ .json11 = "AWSBudgetServiceGateway" },
        .endpoint = .{ .global = .{ .host = "budgets.amazonaws.com", .region = "us-east-1" } },
        .operations = &.{
            .{ .id = .CreateBudget },
            .{ .id = .DescribeBudget },
            .{ .id = .DescribeBudgets },
            .{ .id = .DeleteBudget },
        },
    },
    .{
        .name = "codeconnections",
        .protocol = .{ .json10 = "com.amazonaws.codeconnections.CodeConnections_20231201" },
        .operations = &.{
            .{ .id = .CreateConnection },
            .{ .id = .GetConnection },
            .{ .id = .ListConnections },
            .{ .id = .DeleteConnection },
        },
    },
    .{
        .name = "monitoring",
        .protocol = .{ .json10 = "GraniteServiceVersion20100801" },
        .operations = &.{
            .{ .id = .PutMetricAlarm },
            .{ .id = .DescribeAlarms, .retry = true },
            .{ .id = .DeleteAlarms },
            .{ .id = .PutMetricData },
            .{ .id = .ListMetrics, .retry = true },
        },
    },
    .{
        .name = "apigateway",
        .protocol = .rest,
        .operations = &.{
            .{ .id = .GetApis, .method = .GET, .retry = true },
            .{ .id = .GetApi, .method = .GET, .retry = true },
            .{ .id = .GetRoutes, .method = .GET, .retry = true },
            .{ .id = .GetStages, .method = .GET, .retry = true },
        },
    },
    .{
        .name = "lambda",
        .protocol = .rest,
        .operations = &.{
            .{ .id = .ListVersionsByFunction, .method = .GET, .retry = true },
            .{ .id = .ListAliases, .method = .GET, .retry = true },
            .{ .id = .GetAlias, .method = .GET, .retry = true },
            .{ .id = .ListFunctions, .method = .GET },
            .{ .id = .GetFunctionConfiguration, .method = .GET },
        },
    },
    .{
        .name = "sqs",
        .protocol = .{ .json10 = "AmazonSQS" },
        .operations = &.{
            .{ .id = .CreateQueue },
            .{ .id = .DeleteQueue },
            .{ .id = .GetQueueUrl, .retry = true },
            .{ .id = .ListQueues, .retry = true },
            .{ .id = .GetQueueAttributes, .retry = true },
            .{ .id = .SendMessage },
            .{ .id = .ReceiveMessage },
            .{ .id = .ChangeMessageVisibility },
            .{ .id = .DeleteMessage },
        },
    },
    .{
        .name = "ssm",
        .protocol = .{ .json11 = "AmazonSSM" },
        .operations = &.{
            .{ .id = .PutParameter },
            .{ .id = .DeleteParameter },
            .{ .id = .GetParameter, .retry = true },
            .{ .id = .GetParametersByPath },
        },
    },
    .{
        .name = "secretsmanager",
        .protocol = .{ .json11 = "secretsmanager" },
        .operations = &.{
            .{ .id = .GetSecretValue, .retry = true },
        },
    },
    .{
        .name = "kms",
        .protocol = .{ .json11 = "TrentService" },
        .operations = &.{
            .{ .id = .Encrypt },
            .{ .id = .Decrypt },
        },
    },
    .{
        .name = "s3",
        .protocol = .rest,
        .operations = &.{
            .{ .id = .ListBuckets, .method = .GET, .retry = true },
            .{ .id = .GetBucketLocation, .method = .GET, .retry = true },
            .{ .id = .GetBucketVersioning, .method = .GET, .retry = true },
            .{ .id = .GetObject, .method = .GET, .retry = true },
            .{ .id = .ListObjectsV2, .method = .GET, .retry = true },
            .{ .id = .HeadObject, .method = .HEAD, .retry = true },
            .{ .id = .PutObject, .method = .PUT },
            .{ .id = .DeleteObject, .method = .DELETE },
        },
    },
    .{
        .name = "dynamodb",
        .protocol = .{ .json10 = "DynamoDB_20120810" },
        .operations = &.{
            .{ .id = .CreateTable },
            .{ .id = .DescribeTable, .retry = true },
            .{ .id = .DeleteTable },
            .{ .id = .GetItem, .retry = true },
            .{ .id = .PutItem },
            .{ .id = .UpdateItem },
            .{ .id = .DeleteItem },
            .{ .id = .ListTables, .retry = true },
            .{ .id = .Query, .retry = true },
            .{ .id = .Scan, .retry = true },
        },
    },
    .{
        .name = "sts",
        .protocol = .query,
        .operations = &.{
            .{ .id = .AssumeRole },
            .{ .id = .GetCallerIdentity, .retry = true },
        },
    },
    .{
        .name = "elasticache",
        .protocol = .query,
        .operations = &.{
            .{ .id = .DescribeCacheClusters, .retry = true },
            .{ .id = .DescribeReplicationGroups, .retry = true },
            .{ .id = .DescribeCacheSubnetGroups, .retry = true },
        },
    },
    .{
        .name = "cloudformation",
        .protocol = .query,
        .operations = &.{
            .{ .id = .ListStacks, .retry = true },
            .{ .id = .CloudFormationDescribeStacks, .action = "DescribeStacks", .retry = true },
            .{ .id = .ListStackResources, .retry = true },
            .{ .id = .DescribeStackEvents, .retry = true },
        },
    },
    .{
        .name = "elasticbeanstalk",
        .protocol = .query,
        .operations = &.{
            .{ .id = .DescribeApplications, .retry = true },
            .{ .id = .DescribeApplicationVersions, .retry = true },
            .{ .id = .DescribeEnvironments, .retry = true },
        },
    },
    .{
        .name = "ses",
        .endpoint = .{ .regional = "email" },
        .protocol = .query,
        .operations = &.{
            .{ .id = .CreateTemplate },
            .{ .id = .GetTemplate, .retry = true },
            .{ .id = .ListTemplates, .retry = true },
            .{ .id = .DeleteTemplate },
            .{ .id = .GetSendQuota, .retry = true },
        },
    },
    .{
        .name = "rds",
        .protocol = .query,
        .operations = &.{
            .{ .id = .DescribeDBInstances, .retry = true },
            .{ .id = .DescribeDBClusters, .retry = true },
            .{ .id = .DescribeDBSnapshots, .retry = true },
        },
    },
    .{
        .name = "ec2",
        .protocol = .query,
        .operations = &.{
            .{ .id = .DescribeInstances, .retry = true },
        },
    },
    .{
        .name = "bedrock",
        .protocol = .bedrock,
        .endpoint = .{ .regional = "bedrock-runtime" },
        .operations = &.{
            .{ .id = .InvokeModel },
            .{ .id = .Converse },
        },
    },
    .{
        .name = "ce",
        .protocol = .{ .json11 = "AWSInsightsIndexService" },
        .endpoint = .{ .global = .{ .host = "ce.us-east-1.amazonaws.com", .region = "us-east-1" } },
        .operations = &.{
            .{ .id = .GetCostAndUsage },
        },
    },
};
