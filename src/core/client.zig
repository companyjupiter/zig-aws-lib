//! Serial, region-scoped AWS client. The caller owns each response arena.
const std = @import("std");
const sig = @import("sigv4.zig");
const S = []const u8;
const Allocator = std.mem.Allocator;
const Header = std.http.Header;
const Io = std.Io;
const fmt = std.fmt.allocPrint;
const eq = std.mem.eql;
const transport = @import("transport");
const fixture = transport.loopback;
const fixture_tls = fixture and @hasDecl(transport, "tls") and transport.tls;

pub const Provider = @import("credentials.zig").Provider;
const json_protocol = @import("../protocol/json.zig");

pub const Operation = enum {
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
    PutMetricData,
    ListMetrics,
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
    GetParameter,
    GetParametersByPath,
    GetSecretValue,
    Encrypt,
    Decrypt,
    GetObject,
    ListObjectsV2,
    HeadObject,
    PutObject,
    DeleteObject,
    GetItem,
    PutItem,
    UpdateItem,
    DeleteItem,
    ListTables,
    Query,
    Scan,
    AssumeRole,
    GetCallerIdentity,
    DescribeInstances,
    InvokeModel,
    Converse,
    GetCostAndUsage,

    fn method(op: Operation) std.http.Method {
        return switch (op) {
            .ListFunctions, .GetFunctionConfiguration, .ListObjectsV2, .GetObject => .GET,
            .HeadObject => .HEAD,
            .PutObject => .PUT,
            .DeleteObject => .DELETE,
            else => .POST,
        };
    }
    fn service(comptime op: Operation) S {
        return switch (op) {
            .CreateQueue, .DeleteQueue, .GetQueueUrl, .ListQueues, .GetQueueAttributes, .SendMessage, .ReceiveMessage, .ChangeMessageVisibility, .DeleteMessage => "sqs",
            .GetParameter, .GetParametersByPath => "ssm",
            .GetSecretValue => "secretsmanager",
            .Encrypt, .Decrypt => "kms",
            .GetItem, .PutItem, .UpdateItem, .DeleteItem, .ListTables, .Query, .Scan => "dynamodb",
            .CreateEventBus, .DescribeEventBus, .DeleteEventBus, .PutEvents => "events",
            .CreateLogGroup, .DeleteLogGroup, .CreateLogStream, .PutLogEvents, .GetLogEvents => "logs",
            .CreateStream, .DescribeStream, .DeleteStream, .PutRecord, .GetShardIterator, .GetRecords => "kinesis",
            .CreateStateMachine, .DescribeStateMachine, .DeleteStateMachine, .StartExecution, .DescribeExecution => "states",
            .CreateRepository, .DescribeRepositories, .DeleteRepository, .ListImages => "ecr",
            .CreateProject, .ListProjects, .BatchGetProjects, .DeleteProject => "codebuild",
            .CreateUserPool, .ListUserPools, .DescribeUserPool, .DeleteUserPool => "cognito-idp",
            .CreateCluster, .ListClusters, .DescribeClusters, .DeleteCluster => "ecs",
            .CreateDatabase, .GetDatabase, .GetDatabases, .DeleteDatabase => "glue",
            .CreateWorkGroup, .GetWorkGroup, .ListWorkGroups, .DeleteWorkGroup => "athena",
            .RequestCertificate, .DescribeCertificate, .ListCertificates, .DeleteCertificate => "acm",
            .CreateCollection, .DescribeCollection, .ListCollections, .DeleteCollection => "rekognition",
            .CreateVocabulary, .GetVocabulary, .ListVocabularies, .DeleteVocabulary => "transcribe",
            .TranslateText, .ListLanguages, .ListTerminologies => "translate",
            .DetectDominantLanguage, .DetectSentiment, .DetectKeyPhrases, .DetectEntities => "comprehend",
            .ListTrails, .DescribeTrails, .LookupEvents => "cloudtrail",
            .GetResources, .GetTagKeys, .GetTagValues => "tagging",
            .PutConfigRule, .DescribeConfigRules, .DeleteConfigRule => "config",
            .CreateModel, .DescribeModel, .ListModels, .DeleteModel => "sagemaker",
            .CreateDeliveryStream, .DescribeDeliveryStream, .ListDeliveryStreams, .FirehosePutRecord, .DeleteDeliveryStream => "firehose",
            .CreateHttpNamespace, .GetOperation, .GetNamespace, .ListNamespaces, .DeleteNamespace => "servicediscovery",
            .CodeCommitCreateRepository, .GetRepository, .ListRepositories, .CodeCommitDeleteRepository => "codecommit",
            .CreateApplication, .GetApplication, .ListApplications, .DeleteApplication => "codedeploy",
            .CreateCustomActionType, .ListActionTypes, .DeleteCustomActionType, .ListPipelines => "codepipeline",
            .CreatePortfolio, .DescribePortfolio, .ListPortfolios, .DeletePortfolio => "servicecatalog",
            .CreateDatasetGroup, .DescribeDatasetGroup, .ListDatasetGroups, .DeleteDatasetGroup => "personalize",
            .CreateStack, .DescribeStacks, .UpdateStack, .DeleteStack => "appstream",
            .CreateResolverRule, .GetResolverRule, .ListResolverRules, .DeleteResolverRule => "route53resolver",
            .CreateParameterGroup, .DescribeParameterGroups, .DescribeParameters, .UpdateParameterGroup, .DeleteParameterGroup => "dax",
            .CreateIpGroup, .DescribeIpGroups, .UpdateRulesOfIpGroup, .DeleteIpGroup => "workspaces",
            .RedshiftCreateNamespace, .RedshiftGetNamespace, .RedshiftListNamespaces, .RedshiftDeleteNamespace, .RedshiftCreateWorkgroup, .RedshiftGetWorkgroup, .RedshiftListWorkgroups, .RedshiftDeleteWorkgroup => "redshift-serverless",
            .ExecuteStatement, .DescribeStatement, .ListStatements, .GetStatementResult => "redshift-data",
            .RegisterScalableTarget, .DescribeScalableTargets, .DeregisterScalableTarget => "application-autoscaling",
            .CreateIdentityPool, .DescribeIdentityPool, .ListIdentityPools, .DeleteIdentityPool => "cognito-identity",
            .CreateSecurityConfiguration, .DescribeSecurityConfiguration, .ListSecurityConfigurations, .DeleteSecurityConfiguration => "elasticmapreduce",
            .ListInstances, .CreatePermissionSet, .DescribePermissionSet, .ListPermissionSets, .DeletePermissionSet => "sso",
            .CreateGroup, .DescribeGroup, .ListGroups, .DeleteGroup => "identitystore",
            .CreateServer, .DescribeServer, .ListServers, .DeleteServer => "transfer",
            .CreateEndpoint, .DescribeEndpoints, .DeleteEndpoint, .DescribeReplicationInstances, .DescribeReplicationTasks => "dms",
            .ListServices, .ListServiceQuotas, .ListAWSDefaultServiceQuotas, .GetServiceQuota, .GetAWSDefaultServiceQuota => "servicequotas",
            .DescribeServices, .GetAttributeValues, .GetProducts => "pricing",
            .CreateAdapter, .GetAdapter, .ListAdapters, .UpdateAdapter, .DeleteAdapter => "textract",
            .CreateIPSet, .GetIPSet, .ListIPSets, .UpdateIPSet, .DeleteIPSet => "wafv2",
            .CreateFirewallPolicy, .DescribeFirewallPolicy, .ListFirewallPolicies, .DeleteFirewallPolicy => "network-firewall",
            .CreateLocationS3, .DescribeLocationS3, .ListLocations, .DeleteLocation => "datasync",
            .CreateFileSystem, .DescribeFileSystems, .DeleteFileSystem => "fsx",
            .CreateDirectConnectGateway, .DescribeDirectConnectGateways, .DeleteDirectConnectGateway, .DescribeLocations, .DescribeConnections, .DescribeVirtualInterfaces => "directconnect",
            .CreateAccelerator, .DescribeAccelerator, .ListAccelerators, .DeleteAccelerator => "globalaccelerator",
            .CreateBudget, .DescribeBudget, .DescribeBudgets, .DeleteBudget => "budgets",
            .CreateConnection, .GetConnection, .ListConnections, .DeleteConnection => "codeconnections",
            .PutMetricData, .ListMetrics => "monitoring",
            .ListFunctions, .GetFunctionConfiguration => "lambda",
            .CreateTopic, .ListTopics, .Publish, .DeleteTopic => "sns",
            .GetCallerIdentity, .AssumeRole => "sts",
            .DescribeInstances => "ec2",
            .InvokeModel, .Converse => "bedrock",
            .GetCostAndUsage => "ce",
            .ListObjectsV2, .GetObject, .HeadObject, .PutObject, .DeleteObject => "s3",
        };
    }

    fn target(comptime op: Operation) ?S {
        return switch (op) {
            .CreateQueue, .DeleteQueue, .GetQueueUrl, .ListQueues, .GetQueueAttributes, .SendMessage, .ReceiveMessage, .ChangeMessageVisibility, .DeleteMessage => "AmazonSQS." ++ @tagName(op),
            .GetParameter, .GetParametersByPath => "AmazonSSM." ++ @tagName(op),
            .GetSecretValue => "secretsmanager." ++ @tagName(op),
            .Encrypt, .Decrypt => "TrentService." ++ @tagName(op),
            .GetItem, .PutItem, .UpdateItem, .DeleteItem, .ListTables, .Query, .Scan => "DynamoDB_20120810." ++ @tagName(op),
            .CreateEventBus, .DescribeEventBus, .DeleteEventBus, .PutEvents => "AWSEvents." ++ @tagName(op),
            .CreateLogGroup, .DeleteLogGroup, .CreateLogStream, .PutLogEvents, .GetLogEvents => "Logs_20140328." ++ @tagName(op),
            .CreateStream, .DescribeStream, .DeleteStream, .PutRecord, .GetShardIterator, .GetRecords => "Kinesis_20131202." ++ @tagName(op),
            .CreateStateMachine, .DescribeStateMachine, .DeleteStateMachine, .StartExecution, .DescribeExecution => "AWSStepFunctions." ++ @tagName(op),
            .CreateRepository, .DescribeRepositories, .DeleteRepository, .ListImages => "AmazonEC2ContainerRegistry_V20150921." ++ @tagName(op),
            .CreateProject, .ListProjects, .BatchGetProjects, .DeleteProject => "CodeBuild_20161006." ++ @tagName(op),
            .CreateUserPool, .ListUserPools, .DescribeUserPool, .DeleteUserPool => "AWSCognitoIdentityProviderService." ++ @tagName(op),
            .CreateCluster, .ListClusters, .DescribeClusters, .DeleteCluster => "AmazonEC2ContainerServiceV20141113." ++ @tagName(op),
            .CreateDatabase, .GetDatabase, .GetDatabases, .DeleteDatabase => "AWSGlue." ++ @tagName(op),
            .CreateWorkGroup, .GetWorkGroup, .ListWorkGroups, .DeleteWorkGroup => "AmazonAthena." ++ @tagName(op),
            .RequestCertificate, .DescribeCertificate, .ListCertificates, .DeleteCertificate => "CertificateManager." ++ @tagName(op),
            .CreateCollection, .DescribeCollection, .ListCollections, .DeleteCollection => "RekognitionService." ++ @tagName(op),
            .CreateVocabulary, .GetVocabulary, .ListVocabularies, .DeleteVocabulary => "Transcribe." ++ @tagName(op),
            .TranslateText, .ListLanguages, .ListTerminologies => "AWSShineFrontendService_20170701." ++ @tagName(op),
            .DetectDominantLanguage, .DetectSentiment, .DetectKeyPhrases, .DetectEntities => "Comprehend_20171127." ++ @tagName(op),
            .ListTrails, .DescribeTrails, .LookupEvents => "com.amazonaws.cloudtrail.v20131101.CloudTrail_20131101." ++ @tagName(op),
            .GetResources, .GetTagKeys, .GetTagValues => "ResourceGroupsTaggingAPI_20170126." ++ @tagName(op),
            .PutConfigRule, .DescribeConfigRules, .DeleteConfigRule => "StarlingDoveService." ++ @tagName(op),
            .CreateModel, .DescribeModel, .ListModels, .DeleteModel => "SageMaker." ++ @tagName(op),
            .CreateDeliveryStream, .DescribeDeliveryStream, .ListDeliveryStreams, .DeleteDeliveryStream => "Firehose_20150804." ++ @tagName(op),
            .FirehosePutRecord => "Firehose_20150804.PutRecord",
            .CreateHttpNamespace, .GetOperation, .GetNamespace, .ListNamespaces, .DeleteNamespace => "Route53AutoNaming_v20170314." ++ @tagName(op),
            .CodeCommitCreateRepository => "CodeCommit_20150413.CreateRepository",
            .CodeCommitDeleteRepository => "CodeCommit_20150413.DeleteRepository",
            .GetRepository, .ListRepositories => "CodeCommit_20150413." ++ @tagName(op),
            .CreateApplication, .GetApplication, .ListApplications, .DeleteApplication => "CodeDeploy_20141006." ++ @tagName(op),
            .CreateCustomActionType, .ListActionTypes, .DeleteCustomActionType, .ListPipelines => "CodePipeline_20150709." ++ @tagName(op),
            .CreatePortfolio, .DescribePortfolio, .ListPortfolios, .DeletePortfolio => "AWS242ServiceCatalogService." ++ @tagName(op),
            .CreateDatasetGroup, .DescribeDatasetGroup, .ListDatasetGroups, .DeleteDatasetGroup => "AmazonPersonalize." ++ @tagName(op),
            .CreateStack, .DescribeStacks, .UpdateStack, .DeleteStack => "PhotonAdminProxyService." ++ @tagName(op),
            .CreateResolverRule, .GetResolverRule, .ListResolverRules, .DeleteResolverRule => "Route53Resolver." ++ @tagName(op),
            .CreateParameterGroup, .DescribeParameterGroups, .DescribeParameters, .UpdateParameterGroup, .DeleteParameterGroup => "AmazonDAXV3." ++ @tagName(op),
            .CreateIpGroup, .DescribeIpGroups, .UpdateRulesOfIpGroup, .DeleteIpGroup => "WorkspacesService." ++ @tagName(op),
            .RedshiftCreateNamespace, .RedshiftGetNamespace, .RedshiftListNamespaces, .RedshiftDeleteNamespace, .RedshiftCreateWorkgroup, .RedshiftGetWorkgroup, .RedshiftListWorkgroups, .RedshiftDeleteWorkgroup => "RedshiftServerless." ++ @tagName(op)["Redshift".len..],
            .ExecuteStatement, .DescribeStatement, .ListStatements, .GetStatementResult => "RedshiftData." ++ @tagName(op),
            .RegisterScalableTarget, .DescribeScalableTargets, .DeregisterScalableTarget => "AnyScaleFrontendService." ++ @tagName(op),
            .CreateIdentityPool, .DescribeIdentityPool, .ListIdentityPools, .DeleteIdentityPool => "AWSCognitoIdentityService." ++ @tagName(op),
            .CreateSecurityConfiguration, .DescribeSecurityConfiguration, .ListSecurityConfigurations, .DeleteSecurityConfiguration => "ElasticMapReduce." ++ @tagName(op),
            .ListInstances, .CreatePermissionSet, .DescribePermissionSet, .ListPermissionSets, .DeletePermissionSet => "SWBExternalService." ++ @tagName(op),
            .CreateGroup, .DescribeGroup, .ListGroups, .DeleteGroup => "AWSIdentityStore." ++ @tagName(op),
            .CreateServer, .DescribeServer, .ListServers, .DeleteServer => "TransferService." ++ @tagName(op),
            .CreateEndpoint, .DescribeEndpoints, .DeleteEndpoint, .DescribeReplicationInstances, .DescribeReplicationTasks => "AmazonDMSv20160101." ++ @tagName(op),
            .ListServices, .ListServiceQuotas, .ListAWSDefaultServiceQuotas, .GetServiceQuota, .GetAWSDefaultServiceQuota => "ServiceQuotasV20190624." ++ @tagName(op),
            .DescribeServices, .GetAttributeValues, .GetProducts => "AWSPriceListService." ++ @tagName(op),
            .CreateAdapter, .GetAdapter, .ListAdapters, .UpdateAdapter, .DeleteAdapter => "Textract." ++ @tagName(op),
            .CreateIPSet, .GetIPSet, .ListIPSets, .UpdateIPSet, .DeleteIPSet => "AWSWAF_20190729." ++ @tagName(op),
            .CreateFirewallPolicy, .DescribeFirewallPolicy, .ListFirewallPolicies, .DeleteFirewallPolicy => "NetworkFirewall_20201112." ++ @tagName(op),
            .CreateLocationS3, .DescribeLocationS3, .ListLocations, .DeleteLocation => "FmrsService." ++ @tagName(op),
            .CreateFileSystem, .DescribeFileSystems, .DeleteFileSystem => "AWSSimbaAPIService_v20180301." ++ @tagName(op),
            .CreateDirectConnectGateway, .DescribeDirectConnectGateways, .DeleteDirectConnectGateway, .DescribeLocations, .DescribeConnections, .DescribeVirtualInterfaces => "OvertureService." ++ @tagName(op),
            .CreateAccelerator, .DescribeAccelerator, .ListAccelerators, .DeleteAccelerator => "GlobalAccelerator_V20180706." ++ @tagName(op),
            .CreateBudget, .DescribeBudget, .DescribeBudgets, .DeleteBudget => "AWSBudgetServiceGateway." ++ @tagName(op),
            .CreateConnection, .GetConnection, .ListConnections, .DeleteConnection => "com.amazonaws.codeconnections.CodeConnections_20231201." ++ @tagName(op),
            .PutMetricData, .ListMetrics => "GraniteServiceVersion20100801." ++ @tagName(op),
            .GetCostAndUsage => "AWSInsightsIndexService.GetCostAndUsage",
            else => null,
        };
    }

    fn contentType(comptime op: Operation) ?S {
        return switch (op) {
            .CreateStateMachine, .DescribeStateMachine, .DeleteStateMachine, .StartExecution, .DescribeExecution => "application/x-amz-json-1.0",
            .CreateConnection, .GetConnection, .ListConnections, .DeleteConnection, .CreateFirewallPolicy, .DescribeFirewallPolicy, .ListFirewallPolicies, .DeleteFirewallPolicy, .GetItem, .PutItem, .UpdateItem, .DeleteItem, .ListTables, .Query, .Scan, .CreateQueue, .DeleteQueue, .GetQueueUrl, .ListQueues, .GetQueueAttributes, .SendMessage, .ReceiveMessage, .ChangeMessageVisibility, .DeleteMessage, .PutMetricData, .ListMetrics => "application/x-amz-json-1.0",
            .GetParameter, .GetParametersByPath, .GetSecretValue, .Encrypt, .Decrypt, .CreateEventBus, .DescribeEventBus, .DeleteEventBus, .PutEvents, .CreateLogGroup, .DeleteLogGroup, .CreateLogStream, .PutLogEvents, .GetLogEvents, .CreateStream, .DescribeStream, .DeleteStream, .PutRecord, .GetShardIterator, .GetRecords, .CreateRepository, .DescribeRepositories, .DeleteRepository, .ListImages, .CreateProject, .ListProjects, .BatchGetProjects, .DeleteProject, .CreateUserPool, .ListUserPools, .DescribeUserPool, .DeleteUserPool, .CreateCluster, .ListClusters, .DescribeClusters, .DeleteCluster, .CreateDatabase, .GetDatabase, .GetDatabases, .DeleteDatabase, .CreateWorkGroup, .GetWorkGroup, .ListWorkGroups, .DeleteWorkGroup, .RequestCertificate, .DescribeCertificate, .ListCertificates, .DeleteCertificate, .CreateCollection, .DescribeCollection, .ListCollections, .DeleteCollection, .CreateVocabulary, .GetVocabulary, .ListVocabularies, .DeleteVocabulary, .TranslateText, .ListLanguages, .ListTerminologies, .DetectDominantLanguage, .DetectSentiment, .DetectKeyPhrases, .DetectEntities, .ListTrails, .DescribeTrails, .LookupEvents, .GetResources, .GetTagKeys, .GetTagValues, .PutConfigRule, .DescribeConfigRules, .DeleteConfigRule, .CreateModel, .DescribeModel, .ListModels, .DeleteModel, .CreateDeliveryStream, .DescribeDeliveryStream, .ListDeliveryStreams, .FirehosePutRecord, .DeleteDeliveryStream, .CreateHttpNamespace, .GetOperation, .GetNamespace, .ListNamespaces, .DeleteNamespace, .CodeCommitCreateRepository, .GetRepository, .ListRepositories, .CodeCommitDeleteRepository, .CreateApplication, .GetApplication, .ListApplications, .DeleteApplication, .CreateCustomActionType, .ListActionTypes, .DeleteCustomActionType, .ListPipelines, .CreatePortfolio, .DescribePortfolio, .ListPortfolios, .DeletePortfolio, .CreateDatasetGroup, .DescribeDatasetGroup, .ListDatasetGroups, .DeleteDatasetGroup, .CreateStack, .DescribeStacks, .UpdateStack, .DeleteStack, .CreateResolverRule, .GetResolverRule, .ListResolverRules, .DeleteResolverRule, .CreateParameterGroup, .DescribeParameterGroups, .DescribeParameters, .UpdateParameterGroup, .DeleteParameterGroup, .CreateIpGroup, .DescribeIpGroups, .UpdateRulesOfIpGroup, .DeleteIpGroup, .RedshiftCreateNamespace, .RedshiftGetNamespace, .RedshiftListNamespaces, .RedshiftDeleteNamespace, .RedshiftCreateWorkgroup, .RedshiftGetWorkgroup, .RedshiftListWorkgroups, .RedshiftDeleteWorkgroup, .ExecuteStatement, .DescribeStatement, .ListStatements, .GetStatementResult, .RegisterScalableTarget, .DescribeScalableTargets, .DeregisterScalableTarget, .CreateIdentityPool, .DescribeIdentityPool, .ListIdentityPools, .DeleteIdentityPool, .CreateSecurityConfiguration, .DescribeSecurityConfiguration, .ListSecurityConfigurations, .DeleteSecurityConfiguration, .ListInstances, .CreatePermissionSet, .DescribePermissionSet, .ListPermissionSets, .DeletePermissionSet, .CreateGroup, .DescribeGroup, .ListGroups, .DeleteGroup, .CreateServer, .DescribeServer, .ListServers, .DeleteServer, .CreateEndpoint, .DescribeEndpoints, .DeleteEndpoint, .DescribeReplicationInstances, .DescribeReplicationTasks, .ListServices, .ListServiceQuotas, .ListAWSDefaultServiceQuotas, .GetServiceQuota, .GetAWSDefaultServiceQuota, .DescribeServices, .GetAttributeValues, .GetProducts, .CreateAdapter, .GetAdapter, .ListAdapters, .UpdateAdapter, .DeleteAdapter, .CreateIPSet, .GetIPSet, .ListIPSets, .UpdateIPSet, .DeleteIPSet, .CreateLocationS3, .DescribeLocationS3, .ListLocations, .DeleteLocation, .CreateFileSystem, .DescribeFileSystems, .DeleteFileSystem, .CreateDirectConnectGateway, .DescribeDirectConnectGateways, .DeleteDirectConnectGateway, .DescribeLocations, .DescribeConnections, .DescribeVirtualInterfaces, .CreateAccelerator, .DescribeAccelerator, .ListAccelerators, .DeleteAccelerator, .CreateBudget, .DescribeBudget, .DescribeBudgets, .DeleteBudget, .GetCostAndUsage => "application/x-amz-json-1.1",
            .CreateTopic, .ListTopics, .Publish, .DeleteTopic, .DescribeInstances, .GetCallerIdentity, .AssumeRole => "application/x-www-form-urlencoded",
            .InvokeModel, .Converse => "application/json",
            else => null,
        };
    }

    fn region(comptime op: Operation, client_region: S) S {
        if (op.serviceIsGlobalAccelerator()) return "us-west-2";
        return if (op == .GetCostAndUsage or op.isBudgets()) "us-east-1" else client_region;
    }

    fn isBudgets(comptime op: Operation) bool {
        return switch (op) {
            .CreateBudget, .DescribeBudget, .DescribeBudgets, .DeleteBudget => true,
            else => false,
        };
    }

    fn serviceIsGlobalAccelerator(comptime op: Operation) bool {
        return switch (op) {
            .CreateAccelerator, .DescribeAccelerator, .ListAccelerators, .DeleteAccelerator => true,
            else => false,
        };
    }

    pub fn host(comptime op: Operation, a: Allocator, client_region: S) !S {
        if (op.isBudgets()) return a.dupe(u8, "budgets.amazonaws.com");
        if (op.serviceIsGlobalAccelerator()) return a.dupe(u8, "globalaccelerator.amazonaws.com");
        const prefix = switch (op) {
            .CreateStack, .DescribeStacks, .UpdateStack, .DeleteStack => "appstream2",
            .DescribeServices, .GetAttributeValues, .GetProducts => "api.pricing",
            .CreateModel, .DescribeModel, .ListModels, .DeleteModel => "api.sagemaker",
            .CreateRepository, .DescribeRepositories, .DeleteRepository, .ListImages => "api.ecr",
            else => if (op.bedrock()) "bedrock-runtime" else op.service(),
        };
        return fmt(a, "{s}.{s}.amazonaws.com", .{ prefix, op.region(client_region) });
    }

    fn bedrock(comptime op: Operation) bool {
        return op == .Converse or op == .InvokeModel;
    }

    fn attempts(comptime op: Operation) usize {
        // Only replay a read known to be safe. Billing and inference calls are single shot.
        return switch (op) {
            .GetParameter, .GetSecretValue, .GetObject, .HeadObject, .ListObjectsV2, .GetItem, .ListTables, .Query, .Scan, .GetCallerIdentity, .DescribeInstances, .GetQueueUrl, .ListQueues, .GetQueueAttributes, .ListTopics, .ListMetrics => 3,
            else => 1,
        };
    }
};

pub const Input = struct {
    host: S,
    path: S = "/",
    query: S = "",
    body: S = "",
    file: ?Io.File = null,
    hash: ?S = null,
    extra: []const Header = &.{},
};

pub const Reply = struct {
    status: u16,
    body: S = "",
    error_type: ?S = null,
    checksum: ?S = null,
    checksum_type: ?S = null,
};

pub const Client = struct {
    pub const test_transport = fixture;
    region: S,
    http: std.http.Client,
    provider: ?Provider = null,
    credentials: ?sig.Credentials = null,
    last_error: S = "",
    test_port: if (fixture) u16 else void = if (fixture) 0 else {},

    pub fn init(gpa: Allocator, io: Io, region: S) !Client {
        if (region.len < 3 or region.len > 63 or !std.ascii.isLower(region[0]) or !std.ascii.isDigit(region[region.len - 1]))
            return error.InvalidRegion;
        for (region) |ch| if (!std.ascii.isLower(ch) and !std.ascii.isDigit(ch) and ch != '-') return error.InvalidRegion;
        return .{ .region = region, .http = .{ .allocator = gpa, .io = io } };
    }

    pub fn deinit(c: *Client) void {
        c.http.deinit();
        c.* = undefined;
    }

    pub fn resolve(c: *Client, now: i64) !sig.Credentials {
        const credentials = c.credentials orelse blk: {
            const p = c.provider orelse return error.MissingCredentials;
            break :blk try p.resolve(p.context, c.http.io, now);
        };
        if (credentials.expiration_unix != 0 and credentials.expiration_unix <= now) return error.ExpiredCredentials;
        return credentials;
    }

    pub fn json(c: *Client, a: Allocator, comptime op: Operation, input: anytype, comptime Output: type) !Output {
        if (comptime op.target() == null) @compileError("Expected an AWS JSON operation");
        return c.jsonAt(a, op, "/", input, Output);
    }

    pub fn jsonAt(c: *Client, a: Allocator, comptime op: Operation, path: S, input: anytype, comptime Output: type) !Output {
        if (comptime op.target() == null and !op.bedrock()) @compileError("Expected a JSON operation");
        const body = try json_protocol.encode(a, input);
        const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = path, .body = body });
        // SQS DeleteMessage and ChangeMessageVisibility can return HTTP 200 without a body.
        if (Output == void) return;
        return json_protocol.decode(Output, a, reply.body);
    }

    pub fn request(c: *Client, a: Allocator, comptime op: Operation, input: Input) !Reply {
        c.last_error = "RequestFailed";
        const service = comptime op.service();
        const content_type = comptime op.contentType();
        const base = try op.host(a, c.region);
        const s3 = comptime eq(u8, service, "s3");
        if (!eq(u8, input.host, base) and (!s3 or !std.mem.endsWith(u8, input.host, try std.mem.concat(a, u8, &.{ ".", base })))) return error.InvalidEndpoint;
        for (input.host) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '.' and ch != '-') return error.InvalidEndpoint;
        if (!std.mem.startsWith(u8, input.path, "/") or std.mem.indexOfAny(u8, input.path, "?#\r\n") != null or std.mem.indexOfAny(u8, input.query, "#\r\n") != null) return error.InvalidTarget;
        const now = Io.Timestamp.now(c.http.io, .real).toSeconds();
        const creds = try c.resolve(now);
        const date = try sig.timestamp(now);
        var digest: [64]u8 = undefined;
        const hash = input.hash orelse blk: {
            digest = sig.sha256(input.body);
            break :blk &digest;
        };
        var headers: std.ArrayList(Header) = .empty;
        try headers.appendSlice(a, &.{
            .{ .name = "host", .value = input.host },
            .{ .name = "x-amz-date", .value = &date },
            .{ .name = "x-amz-content-sha256", .value = hash },
        });
        if (creds.session_token.len != 0) try headers.append(a, .{ .name = "x-amz-security-token", .value = creds.session_token });
        if (content_type) |value| try headers.append(a, .{ .name = "content-type", .value = value });
        if (comptime op.target()) |target| try headers.append(a, .{ .name = "x-amz-target", .value = target });
        try headers.appendSlice(a, input.extra);
        // Bedrock signs the already escaped URI. S3 signs its exact wire path.
        const canonical = if (comptime op.bedrock() or op == .GetFunctionConfiguration) try sig.escape(a, input.path, true) else input.path;
        const auth = try sig.authorization(a, op.method(), canonical, input.query, headers.items, hash, &date, op.region(c.region), service, creds);
        var extra: std.ArrayList(Header) = .empty;
        for (headers.items) |h| {
            if (!eq(u8, h.name, "host") and !eq(u8, h.name, "content-type")) try extra.append(a, h);
        }
        const origin = if (fixture)
            try fmt(a, if (fixture_tls) "https://localhost:{d}" else "http://127.0.0.1:{d}", .{c.test_port})
        else
            try fmt(a, "https://{s}", .{input.host});
        const url = try fmt(a, "{s}{s}{s}{s}", .{ origin, input.path, if (input.query.len > 0) @as(S, "?") else "", input.query });
        const options: std.http.Client.RequestOptions = .{
            .headers = .{ .host = .{ .override = input.host }, .authorization = .{ .override = auth }, .content_type = if (content_type) |value| .{ .override = value } else .omit, .accept_encoding = .omit },
            .extra_headers = extra.items,
            .redirect_behavior = .not_allowed,
        };
        // No automatic replay of a write whose response may have been lost.
        const attempts = comptime op.attempts();
        for (0..attempts) |attempt| {
            const reply = try c.bounded(a, op.method(), try std.Uri.parse(url), options, input, if (s3 or op.bedrock()) 130 else 30);
            const expected: u16 = if (op == .DeleteObject) 204 else 200;
            if (reply.status == expected) return reply;
            c.last_error = try errorCode(a, reply);
            if (c.credentials == null and (eq(u8, c.last_error, "ExpiredToken") or eq(u8, c.last_error, "ExpiredTokenException"))) {
                if (c.provider) |p| if (p.invalidate) |invalidate| invalidate(p.context);
                break;
            }
            if (attempt + 1 == attempts or !(reply.status == 429 or reply.status >= 500 or eq(u8, c.last_error, "ThrottlingException"))) break;
            try c.http.io.sleep(.fromMilliseconds(@intCast(200 * (attempt + 1))), .awake);
        }
        return error.Aws;
    }

    fn bounded(c: *Client, a: Allocator, method: std.http.Method, uri: std.Uri, opts: std.http.Client.RequestOptions, input: Input, seconds: i64) !Reply {
        const Race = union(enum) { result: anyerror!Reply, deadline: void };
        var buf: [2]Race = undefined;
        var race = Io.Select(Race).init(c.http.io, &buf);
        defer race.cancelDiscard();
        try race.concurrent(.result, exchange, .{ c, a, method, uri, opts, input });
        try race.concurrent(.deadline, deadline, .{ c.http.io, seconds });
        return switch (try race.await()) {
            .result => |value| value,
            .deadline => error.AwsTimeout,
        };
    }

    fn deadline(io: Io, seconds: i64) void {
        io.sleep(.fromSeconds(seconds), .awake) catch {};
    }

    fn exchange(c: *Client, a: Allocator, method: std.http.Method, uri: std.Uri, opts: std.http.Client.RequestOptions, input: Input) anyerror!Reply {
        var req = try c.http.request(method, uri, opts);
        defer req.deinit();
        if (input.file) |file| {
            const length = (try file.stat(c.http.io)).size;
            req.transfer_encoding = .{ .content_length = length };
            var buffer: [65536]u8 = undefined;
            var body = try req.sendBody(&.{});
            var offset: u64 = 0;
            while (offset < length) {
                const chunk = buffer[0..@min(length - offset, buffer.len)];
                if (try file.readPositionalAll(c.http.io, chunk, offset) != chunk.len) return error.FileChanged;
                try body.writer.writeAll(chunk);
                offset += chunk.len;
            }
            try body.end();
            if ((try file.stat(c.http.io)).size != length) return error.FileChanged;
        } else if (method.requestHasBody()) {
            req.transfer_encoding = .{ .content_length = input.body.len };
            var body = try req.sendBody(&.{});
            try body.writer.writeAll(input.body);
            try body.end();
        } else try req.sendBodiless();
        // BodyWriter.end flushes the TLS writer but can leave encrypted bytes
        // buffered in the underlying stream. Flush before awaiting the reply.
        if (method.requestHasBody()) try req.connection.?.flush();
        var response = try req.receiveHead(&.{});
        var reply: Reply = .{ .status = @backingInt(response.head.status) };
        if (reply.status >= 400) {
            var it = response.head.iterateHeaders();
            while (it.next()) |h| {
                if (std.ascii.eqlIgnoreCase(h.name, "x-amzn-errortype")) {
                    reply.error_type = try a.dupe(u8, h.value);
                    break;
                }
            }
        }
        if (method == .HEAD) {
            var it = response.head.iterateHeaders();
            while (it.next()) |h| {
                if (std.ascii.eqlIgnoreCase(h.name, "x-amz-checksum-sha256")) reply.checksum = try a.dupe(u8, h.value);
                if (std.ascii.eqlIgnoreCase(h.name, "x-amz-checksum-type")) reply.checksum_type = try a.dupe(u8, h.value);
            }
        } else if (response.head.status == .no_content or response.head.status == .not_modified or response.head.status.class() == .informational) {
            // Zig 0.17.1 otherwise drains until EOF in Request.deinit when
            // S3 returns 204 without Content-Length on a persistent connection.
            req.response_content_length = 0;
            req.response_transfer_encoding = .none;
        } else {
            var buf: [8192]u8 = undefined;
            reply.body = try response.reader(&buf).allocRemaining(a, .limited(8 * 1024 * 1024));
        }
        return reply;
    }
};

fn errorCode(a: Allocator, reply: Reply) !S {
    // last_error also serves as a map key after the per-request arena is gone.
    const fallback: S = switch (reply.status) {
        403 => "Forbidden",
        404 => "NotFound",
        412 => "PreconditionFailed",
        429 => "TooManyRequests",
        500...599 => "ServiceFailure",
        else => "RequestRejected",
    };
    const code = blk: {
        if (reply.error_type) |kind| break :blk kind;
        if (std.mem.indexOf(u8, reply.body, "<Code>")) |i| {
            const tail = reply.body[i + 6 ..];
            break :blk tail[0 .. std.mem.indexOf(u8, tail, "</Code>") orelse return fallback];
        }
        const e = json_protocol.decode(struct { __type: S }, a, reply.body) catch return fallback;
        break :blk e.__type;
    };
    // Only known codes may reach the process logs. Never echo messages or request data.
    const Known = enum {
        AccessDenied,
        AccessDeniedException,
        NotImplemented,
        QueueDoesNotExist,
        ReceiptHandleIsInvalid,
        InvalidMessageContents,
        MessageNotInflight,
        RequestThrottled,
        InvalidKeyId,
        ExpiredToken,
        ExpiredTokenException,
        ParameterNotFound,
        InvalidNextToken,
        InternalServerError,
        PreconditionFailed,
        BadDigest,
        InternalError,
        ThrottlingException,
        SlowDown,
        NoSuchKey,
        SignatureDoesNotMatch,
        ProvisionedThroughputExceededException,
        ConditionalCheckFailedException,
        ResourceNotFoundException,
        InvalidClientTokenId,
        ValidationException,
        ModelErrorException,
        ModelTimeoutException,
        RequestChangedException,
        InvalidNextTokenException,
        ServiceUnavailableException,
    };
    var fields = std.mem.splitScalar(u8, code, ':');
    var parts = std.mem.splitBackwardsScalar(u8, fields.first(), '#');
    return @tagName(std.meta.stringToEnum(Known, parts.first()) orelse return fallback);
}

test "service errors expose static codes without the message or header detail" {
    try std.testing.expectEqualStrings("ModelErrorException", try errorCode(std.testing.allocator, .{
        .status = 424,
        .error_type = "example#ModelErrorException:private",
    }));
    try std.testing.expectEqualStrings("RequestRejected", try errorCode(std.testing.allocator, .{
        .status = 400,
        .error_type = "private",
        .body = "<Code>also-private</Code>",
    }));
}

test "Step Functions signs all state machine and execution requests as AWS JSON 1.0" {
    inline for ([_]Operation{ .CreateStateMachine, .DescribeStateMachine, .StartExecution, .DescribeExecution, .DeleteStateMachine }) |op| {
        try std.testing.expectEqualStrings("application/x-amz-json-1.0", op.contentType().?);
        try std.testing.expectEqualStrings("states", op.service());
        try std.testing.expectEqualStrings("AWSStepFunctions." ++ @tagName(op), op.target().?);
    }
}

test "SQS transport uses regional JSON targets and avoids replaying message operations" {
    inline for (.{ Operation.CreateQueue, Operation.DeleteQueue, Operation.GetQueueUrl, Operation.ListQueues, Operation.GetQueueAttributes, Operation.SendMessage, Operation.ReceiveMessage, Operation.ChangeMessageVisibility, Operation.DeleteMessage }) |op| {
        try std.testing.expectEqualStrings("AmazonSQS." ++ @tagName(op), op.target().?);
        try std.testing.expectEqualStrings("sqs", op.service());
        try std.testing.expectEqualStrings("application/x-amz-json-1.0", op.contentType().?);
        try std.testing.expectEqual(std.http.Method.POST, op.method());
    }
    inline for (.{ Operation.SendMessage, Operation.ReceiveMessage, Operation.ChangeMessageVisibility, Operation.DeleteMessage }) |op| {
        try std.testing.expectEqual(1, op.attempts());
    }
}

test "ECR endpoint uses api prefix with ecr signing name" {
    inline for ([_]Operation{ .CreateRepository, .DescribeRepositories, .DeleteRepository, .ListImages }) |op| {
        const host_name = try op.host(std.testing.allocator, "us-west-2");
        defer std.testing.allocator.free(host_name);
        try std.testing.expectEqualStrings("api.ecr.us-west-2.amazonaws.com", host_name);
        try std.testing.expectEqualStrings("ecr", op.service());
    }
}

test "CodeCommit and ECR use distinct targets for repository operations" {
    try std.testing.expectEqualStrings("CodeCommit_20150413.CreateRepository", Operation.CodeCommitCreateRepository.target().?);
    try std.testing.expectEqualStrings("CodeCommit_20150413.DeleteRepository", Operation.CodeCommitDeleteRepository.target().?);
    try std.testing.expectEqualStrings("AmazonEC2ContainerRegistry_V20150921.CreateRepository", Operation.CreateRepository.target().?);
    try std.testing.expectEqualStrings("AmazonEC2ContainerRegistry_V20150921.DeleteRepository", Operation.DeleteRepository.target().?);
}

test "AppStream endpoint and signing name are distinct" {
    inline for ([_]Operation{ .CreateStack, .DescribeStacks, .UpdateStack, .DeleteStack }) |op| {
        const host_name = try op.host(std.testing.allocator, "us-west-2");
        defer std.testing.allocator.free(host_name);
        try std.testing.expectEqualStrings("appstream2.us-west-2.amazonaws.com", host_name);
        try std.testing.expectEqualStrings("appstream", op.service());
    }
}

test "Global Accelerator endpoint and Oregon signing region" {
    inline for ([_]Operation{ .CreateAccelerator, .DescribeAccelerator, .ListAccelerators, .DeleteAccelerator }) |op| {
        const host_name = try op.host(std.testing.allocator, "ap-northeast-2");
        defer std.testing.allocator.free(host_name);
        try std.testing.expectEqualStrings("globalaccelerator.amazonaws.com", host_name);
        try std.testing.expectEqualStrings("us-west-2", op.region("ap-northeast-2"));
    }
}

test "Budgets endpoint signs in Virginia" {
    inline for ([_]Operation{ .CreateBudget, .DescribeBudget, .DescribeBudgets, .DeleteBudget }) |op| {
        const host_name = try op.host(std.testing.allocator, "ap-northeast-2");
        defer std.testing.allocator.free(host_name);
        try std.testing.expectEqualStrings("budgets.amazonaws.com", host_name);
        try std.testing.expectEqualStrings("us-east-1", op.region("ap-northeast-2"));
    }
}
