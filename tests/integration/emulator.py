"""Run only against a disposable AWS Emulator or LocalStack container on a random loopback port."""
from pathlib import Path
import zipfile
import configparser
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time

HERE = Path(__file__).resolve().parent


def docker(*args):
    return subprocess.check_output(["docker", *args], text=True, timeout=90).strip()


def exercise(tmp, port, mutation, env):
    name = "mutant" if mutation else "jobs"
    (tmp / "options.zig").write_text(
        f'pub const loopback = true; pub const tls = {str(official).lower()}; pub const port: u16 = {port}; pub const queue = "{name}";')
    shutil.copytree(HERE.parents[1] / "src", tmp / "src")
    app = tmp / "operation.zig"
    shutil.copyfile(HERE.parents[1] / "example/application/src/operation.zig", app)
    if mutation == "app":
        app.write_text(app.read_text().replace("seconds, 10", "seconds, 16"))
    elif mutation == "flush":
        path = tmp / "src/core/client.zig"
        source = path.read_text()
        target = "if (method.requestHasBody()) try req.connection.?.flush();"
        if source.count(target) != 1:
            sys.exit("Stale TLS flush mutation")
        path.write_text(source.replace(target, ""))
    elif mutation == "visibility":
        path = tmp / "src/services/sqs/root.zig"
        source = path.read_text()
        target = ".VisibilityTimeout = seconds"
        if source.count(target) != 1:
            sys.exit("Stale visibility mutation")
        path.write_text(source.replace(target, ".VisibilityTimeout = @max(seconds, 30)"))
    result = subprocess.run([
        sys.argv[1], "run", "--cache-dir", ".zig-cache", "--dep", "aws", "--dep", "transport",
        "--dep", "app", f"-Mroot={HERE / 'emulator.zig'}", "--dep", "transport", "-Maws=src/root.zig",
        "-Mtransport=options.zig", "--dep", "aws", "-Mapp=operation.zig",
    ], cwd=tmp, env=env, capture_output=True, text=True, timeout=180)
    if mutation:
        # Without the flush nothing reaches the emulator, so it closes the idle connection.
        # AwsTimeout means that the attempt's time limit ended first.
        expected = {"flush": ("HttpConnectionClosing", "AwsTimeout"), "visibility": ("NotRedelivered",), "app": ("BadAppTimeout",)}[mutation]
        if result.returncode == 0 or not any(f"error: {name}\n" in result.stderr for name in expected):
            sys.exit(f"Expected {' or '.join(expected)} for {mutation} mutation\n" + result.stderr)
        print(f"Detected {mutation} mutation")
    elif result.returncode:
        sys.exit(result.stderr)
    else:
        print("Standard queue delivery, visibility, redelivery, deletion and FIFO deduplication passed")


def setup_aws(container, port, directory, env):
    for name in ("ca.pem", "emulator_credentials"):
        docker("cp", f"{container}:/home/emulator/.aws/emulator/9297/{name}", str(directory / name))
    profile = configparser.ConfigParser(interpolation=None)
    profile.read(directory / "emulator_credentials")
    keys = profile["default"]
    env.update(AWS_ACCESS_KEY_ID=keys["aws_access_key_id"], AWS_SECRET_ACCESS_KEY=keys["aws_secret_access_key"],
               AWS_EC2_METADATA_DISABLED="true", AWS_CONFIG_FILE=os.devnull, AWS_SHARED_CREDENTIALS_FILE=os.devnull,
               NO_PROXY="localhost,127.0.0.1")
    return ["aws", "--endpoint-url", f"https://127.0.0.1:{port}", "--ca-bundle", str(directory / "ca.pem"),
            "--region", "us-east-1", "--no-cli-pager"]


def services(base, port, cli, env):
    env.pop("TEST_MUTANT", None)
    def call(service, operation, *args):
        result = subprocess.run([*cli, service, operation, *args, "--output", "json"], env=env,
                                text=True, capture_output=True, timeout=45)
        if result.returncode:
            sys.exit(f"Emulator setup failed: {service} {operation}\n{result.stderr.strip()}")
        return json.loads(result.stdout or "{}")

    call("organizations", "create-organization")
    # All database resources live inside this disposable emulator.
    credentials = ["--master-username", "zigadmin", "--master-user-password", "EmulatorOnly-12345"]
    call("ses", "verify-email-identity", "--email-address", "demo@example.com")
    call("redshift", "create-cluster", "--cluster-identifier", "zig-demo", "--node-type", "dc2.large",
         "--cluster-type", "single-node", "--cluster-subnet-group-name", "default", *credentials)
    call("rds", "create-db-instance", "--db-instance-identifier", "zig-demo", "--db-instance-class",
         "db.t3.micro", "--engine", "postgres", "--allocated-storage", "20", *credentials)
    call("rds", "create-db-cluster", "--db-cluster-identifier", "zig-cluster", "--engine", "aurora-postgresql", *credentials)
    call("rds", "create-db-snapshot", "--db-instance-identifier", "zig-demo", "--db-snapshot-identifier", "zig-snapshot")
    env.pop("ACCOUNT_INSTANCE_ARN", None)
    instance = call("sso-admin", "list-instances")["Instances"][0]["InstanceArn"]
    probe = subprocess.run([*cli, "sso-admin", "list-permission-sets", "--instance-arn", instance],
                           env=env, text=True, capture_output=True, timeout=45)
    if probe.returncode:
        if "not supported for account instances of IAM Identity Center" not in probe.stderr:
            sys.exit("Unexpected Identity Center capability check failure")
        env["ACCOUNT_INSTANCE_ARN"] = instance
    subnets = call("ec2", "describe-subnets")["Subnets"]
    first = subnets[0]
    env["FSX_SUBNET"] = first["SubnetId"]
    second = next(s for s in subnets if s["VpcId"] == first["VpcId"] and s["AvailabilityZone"] != first["AvailabilityZone"])
    network = {"VpcId": first["VpcId"], "SubnetIds": [first["SubnetId"], second["SubnetId"]]}
    call("elasticache", "create-cache-parameter-group", "--cache-parameter-group-name", "zig-params",
         "--cache-parameter-group-family", "redis7", "--description", "Demo")
    call("elasticache", "create-cache-subnet-group", "--cache-subnet-group-name", "zig-subnets",
         "--cache-subnet-group-description", "Demo subnets", "--subnet-ids", *network["SubnetIds"])
    call("elasticache", "create-replication-group", "--replication-group-id", "zig-demo",
         "--replication-group-description", "Demo", "--cache-node-type", "cache.t3.micro",
         "--engine", "redis", "--num-cache-clusters", "1")
    template = {"Resources": {"Jobs": {"Type": "AWS::SQS::Queue"}}}
    call("cloudformation", "create-stack", "--stack-name", "zig-demo", "--template-body", json.dumps(template))
    call("elasticbeanstalk", "create-application", "--application-name", "zig-demo")
    call("elasticbeanstalk", "create-application-version", "--application-name", "zig-demo", "--version-label", "v1")
    platform = call("elasticbeanstalk", "list-available-solution-stacks")["SolutionStacks"][0]
    call("elasticbeanstalk", "create-environment", "--application-name", "zig-demo", "--environment-name",
         "zig-test", "--version-label", "v1", "--solution-stack-name", platform)
    distribution = {
        "CallerReference": "zig-demo", "Comment": "Demo", "Enabled": False,
        "Origins": {"Quantity": 1, "Items": [{"Id": "demo", "DomainName": "examplebucket.s3.amazonaws.com",
                                              "S3OriginConfig": {"OriginAccessIdentity": ""}}]},
        "DefaultCacheBehavior": {"TargetOriginId": "demo", "ViewerProtocolPolicy": "redirect-to-https",
                                 "TrustedSigners": {"Enabled": False, "Quantity": 0},
                                 "CachePolicyId": "658327ea-f89d-4fab-a63d-7e88639e58f6"},
    }
    env["TEST_DISTRIBUTION"] = call("cloudfront", "create-distribution", "--distribution-config",
                                    json.dumps(distribution))["Distribution"]["Id"]
    call("cloudfront", "create-invalidation", "--distribution-id", env["TEST_DISTRIBUTION"],
         "--paths", "/index.html", "/assets/*")
    call("codeartifact", "create-domain", "--domain", "zig-demo")
    call("codeartifact", "create-repository", "--domain", "zig-demo", "--repository", "shared")
    call("codeartifact", "create-repository", "--domain", "zig-demo", "--repository", "packages",
         "--upstreams", "repositoryName=shared")
    call("macie2", "enable-macie")
    call("securityhub", "enable-security-hub")
    call("accessanalyzer", "create-analyzer", "--analyzer-name", "zig-demo", "--type", "ACCOUNT")
    call("resource-explorer-2", "create-index")
    call("compute-optimizer", "update-enrollment-status", "--status", "Active")
    call("guardduty", "create-detector", "--enable")
    call("kafka", "create-configuration", "--name", "zig-demo", "--kafka-versions", "3.6.0",
         "--server-properties", "YXV0by5jcmVhdGUudG9waWNzLmVuYWJsZT1mYWxzZQ==")
    rest = call("apigateway", "create-rest-api", "--name", "zig-rest")
    call("apigateway", "create-resource", "--rest-api-id", rest["id"], "--parent-id",
         rest["rootResourceId"], "--path-part", "orders")
    api_id = call("apigatewayv2", "create-api", "--name", "zig-demo", "--protocol-type", "HTTP")["ApiId"]
    integration_id = call("apigatewayv2", "create-integration", "--api-id", api_id, "--integration-type",
                          "HTTP_PROXY", "--integration-method", "GET", "--integration-uri",
                          "https://example.invalid/jobs", "--payload-format-version", "1.0")["IntegrationId"]
    call("apigatewayv2", "create-route", "--api-id", api_id, "--route-key", "GET /jobs",
         "--target", f"integrations/{integration_id}")
    call("apigatewayv2", "create-stage", "--api-id", api_id, "--stage-name", "demo")
    call("opensearch", "create-domain", "--domain-name", "zig-demo", "--engine-version", "OpenSearch_2.11", "--cluster-config", "InstanceType=t3.small.search,InstanceCount=1", "--ebs-options", "EBSEnabled=true,VolumeSize=10,VolumeType=gp3")
    call("kinesisvideo", "create-stream", "--stream-name", "zig-demo", "--data-retention-in-hours", "24")
    call("backup", "create-backup-vault", "--backup-vault-name", "zig-demo")
    fs_id = call("efs", "create-file-system", "--creation-token", "zig-demo")["FileSystemId"]
    for _ in range(30):
        systems = call("efs", "describe-file-systems", "--file-system-id", fs_id)["FileSystems"]
        if systems and systems[0]["LifeCycleState"] == "available":
            break
        time.sleep(0.25)
    else:
        sys.exit("EFS fixture did not become available")
    call("efs", "create-access-point", "--file-system-id", fs_id, "--client-token", "zig-demo")
    call("schemas", "create-registry", "--registry-name", "zig-demo")
    call("schemas", "create-schema", "--registry-name", "zig-demo", "--schema-name", "Order",
         "--type", "JSONSchemaDraft4", "--content", '{"type":"object"}')
    call("iot", "create-thing", "--thing-name", "zig-demo")
    call("ecr", "create-repository", "--repository-name", "zig-image")
    call("ecr", "put-image", "--repository-name", "zig-image", "--image-tag", "demo",
         "--image-manifest", json.dumps({"schemaVersion": 2, "mediaType": "application/vnd.oci.image.manifest.v1+json", "layers": []}))
    call("xray", "create-group", "--group-name", "zig-demo", "--filter-expression", "responsetime > 1")
    query = {"ResourceTypeFilters": ["AWS::AllSupported"], "TagFilters": [{"Key": "team", "Values": ["zig-inventory"]}]}
    call("resource-groups", "create-group", "--name", "zig-demo", "--resource-query",
         json.dumps({"Type": "TAG_FILTERS_1_0", "Query": json.dumps(query)}))
    call("ecs", "create-cluster", "--cluster-name", "zig-app")
    call("ecs", "register-task-definition", "--family", "zig-app", "--container-definitions", "name=app,image=demo,memory=64")
    call("ecs", "create-service", "--cluster", "zig-app", "--service-name", "api", "--task-definition", "zig-app", "--desired-count", "0")
    call("rds", "create-db-parameter-group", "--db-parameter-group-name", "zig-demo",
         "--db-parameter-group-family", "postgres16", "--description", "Demo")
    call("rds", "modify-db-parameter-group", "--db-parameter-group-name", "zig-demo",
         "--parameters", "ParameterName=log_statement,ParameterValue=all,ApplyMethod=immediate")
    call("athena", "create-named-query", "--name", "zig-demo", "--database", "default",
         "--work-group", "primary", "--query-string", "SELECT 1")
    call("glue", "create-database", "--database-input", "Name=zig_catalog")
    call("glue", "create-table", "--database-name", "zig_catalog", "--table-input",
         "Name=orders,StorageDescriptor={Columns=[{Name=id,Type=string}]},PartitionKeys=[{Name=day,Type=string}]")
    call("glue", "create-partition", "--database-name", "zig_catalog", "--table-name", "orders",
         "--partition-input", "Values=[2026-01-01],StorageDescriptor={Columns=[{Name=id,Type=string}]}")
    app_id = call("appconfig", "create-application", "--name", "zig-demo")["Id"]
    call("appconfig", "create-environment", "--application-id", app_id, "--name", "staging")
    call("appconfig", "create-configuration-profile", "--application-id", app_id, "--name", "settings",
         "--location-uri", "hosted", "--type", "AWS.Freeform")
    # Auto Scaling rejects a launch template whose image does not exist.
    image_id = call("ec2", "describe-images")["Images"][0]["ImageId"]
    call("ec2", "create-launch-template", "--launch-template-name", "zig-demo",
         "--launch-template-data", f"ImageId={image_id},InstanceType=t3.micro")
    call("autoscaling", "create-auto-scaling-group", "--auto-scaling-group-name", "zig-demo",
         "--launch-template", "LaunchTemplateName=zig-demo,Version=1", "--min-size", "0", "--max-size", "2",
         "--availability-zones", "us-east-1a")
    call("autoscaling", "put-scheduled-update-group-action", "--auto-scaling-group-name", "zig-demo",
         "--scheduled-action-name", "morning", "--recurrence", "0 9 * * 1-5", "--desired-capacity", "1",
         "--start-time", "2099-01-01T00:00:00Z")
    call("autoscaling", "put-scaling-policy", "--auto-scaling-group-name", "zig-demo", "--policy-name", "grow",
         "--adjustment-type", "ChangeInCapacity", "--scaling-adjustment", "1")
    lb_arn = call("elbv2", "create-load-balancer", "--name", "zig-demo", "--subnets", *network["SubnetIds"])["LoadBalancers"][0]["LoadBalancerArn"]
    target_arn = call("elbv2", "create-target-group", "--name", "zig-demo", "--protocol", "HTTP",
                      "--target-type", "ip", "--port", "8080", "--vpc-id", network["VpcId"])["TargetGroups"][0]["TargetGroupArn"]
    import ipaddress
    address = ipaddress.ip_network(first["CidrBlock"])[10]
    call("elbv2", "register-targets", "--target-group-arn", target_arn, "--targets", f"Id={address},Port=8080")
    call("elbv2", "create-listener", "--load-balancer-arn", lb_arn, "--protocol", "HTTP", "--port", "80",
         "--default-actions", f"Type=forward,TargetGroupArn={target_arn}")
    call("logs", "create-log-group", "--log-group-name", "filter-report")
    call("logs", "put-metric-filter", "--log-group-name", "filter-report", "--filter-name", "errors",
         "--filter-pattern", "ERROR", "--metric-transformations", "metricName=Errors,metricNamespace=Demo,metricValue=1")
    def wait_map(op_id):
        for _ in range(30):
            op = call("servicediscovery", "get-operation", "--operation-id", op_id)["Operation"]
            if op["Status"] == "SUCCESS":
                return op
            if op["Status"] == "FAIL":
                sys.exit("Cloud Map fixture failed")
            time.sleep(0.25)
        sys.exit("Cloud Map fixture timed out")

    ns_op = call("servicediscovery", "create-http-namespace", "--name", "zig-map")
    ns_id = wait_map(ns_op["OperationId"])["Targets"]["NAMESPACE"]
    service_id = call("servicediscovery", "create-service", "--namespace-id", ns_id, "--name", "api")["Service"]["Id"]
    wait_map(call("servicediscovery", "register-instance", "--service-id", service_id, "--instance-id", "worker",
                  "--attributes", "stage=test")["OperationId"])
    env["TEST_MAP_NS"] = ns_id
    call("codecommit", "create-repository", "--repository-name", "zig-source")
    call("codecommit", "put-file", "--repository-name", "zig-source", "--branch-name", "main",
         "--file-path", "demo.txt", "--file-content", "ZGVtbw==")
    pool_id = call("cognito-idp", "create-user-pool", "--pool-name", "zig-clients")["UserPool"]["Id"]
    call("cognito-idp", "create-user-pool-client", "--user-pool-id", pool_id, "--client-name", "zig-web",
         "--enable-token-revocation", "--no-generate-secret")
    env["TEST_APP_POOL"] = pool_id
    env["TEST_ZONE_ID"] = call("route53", "create-hosted-zone", "--name", "zig.example.com",
                               "--caller-reference", "zig-route53-demo")["HostedZone"]["Id"]
    call("route53", "change-tags-for-resource", "--resource-type", "hostedzone", "--resource-id",
         env["TEST_ZONE_ID"].split("/")[-1], "--add-tags", "Key=owner,Value=network")
    env["TEST_DIRECTORY"] = call("ds", "create-directory", "--name", "zig.example.com", "--size", "Small",
                                 "--password", "Emulator-12345!", "--vpc-settings", json.dumps(network))["DirectoryId"]
    call("s3api", "create-bucket", "--bucket", "examplebucket")
    call("s3api", "create-bucket", "--bucket", "examplebucket-versions")
    call("s3api", "put-bucket-versioning", "--bucket", "examplebucket-versions",
         "--versioning-configuration", "Status=Enabled")
    (base / "build.zig").write_text("// example payload\n")
    call("s3api", "put-bucket-tagging", "--bucket", "examplebucket", "--tagging", "TagSet=[{Key=team,Value=demo}]")
    call("s3api", "put-object", "--bucket", "examplebucket", "--key", "demo/report.txt", "--tagging", "team=demo", "--body", str(base / "build.zig"))
    call("s3api", "put-object", "--bucket", "examplebucket", "--key", "hello.txt", "--body", str(base / "build.zig"))
    call("dynamodb", "create-table", "--table-name", "Example",
         "--stream-specification", "StreamEnabled=true,StreamViewType=KEYS_ONLY", "--attribute-definitions",
         "AttributeName=pk,AttributeType=S", "--key-schema", "AttributeName=pk,KeyType=HASH", "--billing-mode", "PAY_PER_REQUEST")
    call("dynamodb", "create-table", "--table-name", "ScalingDemo", "--attribute-definitions",
         "AttributeName=pk,AttributeType=S", "--key-schema", "AttributeName=pk,KeyType=HASH",
         "--billing-mode", "PROVISIONED", "--provisioned-throughput", "ReadCapacityUnits=1,WriteCapacityUnits=1")
    call("ssm", "put-parameter", "--name", "/app/region", "--type", "String", "--value", "us-east-1", "--tags", "Key=team,Value=demo")
    call("secretsmanager", "create-secret", "--name", "app/database", "--secret-string", "fixture")
    call("kms", "create-key", "--description", "second page")
    key = call("kms", "create-key").get("KeyMetadata", {}).get("Arn")
    if key:
        call("kms", "create-alias", "--alias-name", "alias/zig-demo", "--target-key-id", key)
        env["TEST_KEY"] = key
        result = call("kms", "encrypt", "--key-id", key, "--plaintext", "Zml4dHVyZQ==", "--encryption-context", "app=demo")
        if "CiphertextBlob" in result:
            env["TEST_CIPHER"] = result["CiphertextBlob"]
    account = call("sts", "get-caller-identity")["Account"]
    call("s3api", "create-bucket", "--bucket", "zig-demo-trails")
    principal = {"Service": "cloudtrail.amazonaws.com"}
    trail_policy = {"Version": "2012-10-17", "Statement": [
        {"Effect": "Allow", "Principal": principal, "Action": "s3:GetBucketAcl", "Resource": "arn:aws:s3:::zig-demo-trails"},
        {"Effect": "Allow", "Principal": principal, "Action": "s3:PutObject",
         "Resource": f"arn:aws:s3:::zig-demo-trails/AWSLogs/{account}/*",
         "Condition": {"StringEquals": {"s3:x-amz-acl": "bucket-owner-full-control"}}}]}
    call("s3api", "put-bucket-policy", "--bucket", "zig-demo-trails", "--policy", json.dumps(trail_policy))
    call("cloudtrail", "create-trail", "--name", "zig-demo", "--s3-bucket-name", "zig-demo-trails")
    dlq = call("sqs", "create-queue", "--queue-name", "zig-dlq")["QueueUrl"]
    dlq_arn = call("sqs", "get-queue-attributes", "--queue-url", dlq, "--attribute-names", "QueueArn")["Attributes"]["QueueArn"]
    redrive = json.dumps({"deadLetterTargetArn": dlq_arn, "maxReceiveCount": 3})
    call("sqs", "create-queue", "--queue-name", "zig-source", "--attributes", json.dumps({"RedrivePolicy": redrive}))
    queue = call("sqs", "create-queue", "--queue-name", "zig-subscriptions")["QueueUrl"]
    queue_arn = call("sqs", "get-queue-attributes", "--queue-url", queue, "--attribute-names", "QueueArn")["Attributes"]["QueueArn"]
    call("events", "put-rule", "--name", "zig-demo-target", "--event-pattern", json.dumps({"source": ["zig.demo"]}),
         "--state", "DISABLED")
    call("events", "put-targets", "--rule", "zig-demo-target", "--targets", json.dumps([{"Id": "jobs", "Arn": queue_arn}]))
    policy = {"Version": "2012-10-17", "Statement": [{"Effect": "Allow", "Principal": {"Service": "sns.amazonaws.com"},
              "Action": "sqs:SendMessage", "Resource": queue_arn,
              "Condition": {"ArnEquals": {"aws:SourceArn": f"arn:aws:sns:us-east-1:{account}:zig-demo"}}}]}
    call("sqs", "set-queue-attributes", "--queue-url", queue, "--attributes", json.dumps({"Policy": json.dumps(policy)}))
    trust = {"Version": "2012-10-17", "Statement": [{"Effect": "Allow", "Action": "sts:AssumeRole",
             "Principal": {"Service": "lambda.amazonaws.com", "AWS": f"arn:aws:iam::{account}:root"}}]}
    role = call("iam", "create-role", "--role-name", "Reader", "--assume-role-policy-document", json.dumps(trust))
    if "Role" in role:
        env["TEST_ROLE"] = role["Role"]["Arn"]
    scheduler_trust = {"Version": "2012-10-17", "Statement": [{"Effect": "Allow", "Action": "sts:AssumeRole",
                       "Principal": {"Service": "scheduler.amazonaws.com"}}]}
    scheduler_role = call("iam", "create-role", "--role-name", "SchedulerDemo",
                          "--assume-role-policy-document", json.dumps(scheduler_trust))
    call("scheduler", "create-schedule-group", "--name", "zig-demo")
    call("scheduler", "create-schedule", "--group-name", "zig-demo", "--name", "daily",
         "--schedule-expression", "rate(1 day)", "--state", "DISABLED", "--flexible-time-window", "Mode=OFF",
         "--target", json.dumps({"Arn": queue_arn, "RoleArn": scheduler_role["Role"]["Arn"]}))
    firehose_trust = {"Version": "2012-10-17", "Statement": [{"Effect": "Allow", "Action": "sts:AssumeRole",
                      "Principal": {"Service": "firehose.amazonaws.com"}}]}
    delivery_role = call("iam", "create-role", "--role-name", "FirehoseDelivery",
                         "--assume-role-policy-document", json.dumps(firehose_trust))
    env["FIREHOSE_ROLE"] = delivery_role["Role"]["Arn"]
    dms_trust = {"Version": "2012-10-17", "Statement": [{"Effect": "Allow", "Action": "sts:AssumeRole",
                 "Principal": {"Service": "dms.amazonaws.com"}}]}
    dms_role = call("iam", "create-role", "--role-name", "DmsDemo",
                    "--assume-role-policy-document", json.dumps(dms_trust))
    env["DMS_ROLE"] = dms_role["Role"]["Arn"]
    sync_trust = {"Version": "2012-10-17", "Statement": [{"Effect": "Allow", "Action": "sts:AssumeRole",
                  "Principal": {"Service": "datasync.amazonaws.com"}}]}
    sync_role = call("iam", "create-role", "--role-name", "DataSync",
                     "--assume-role-policy-document", json.dumps(sync_trust))
    env["DATASYNC_ROLE"] = sync_role["Role"]["Arn"]
    sync_policy = {"Version": "2012-10-17", "Statement": [{"Effect": "Allow", "Action": "s3:ListBucket",
                   "Resource": "arn:aws:s3:::examplebucket"}]}
    call("iam", "put-role-policy", "--role-name", "DataSync", "--policy-name", "ListBucket",
         "--policy-document", json.dumps(sync_policy))
    call("configservice", "put-configuration-recorder", "--configuration-recorder",
         json.dumps({"name": "default", "roleARN": f"arn:aws:iam::{account}:role/aws-service-role/config.amazonaws.com/AWSServiceRoleForConfig"}))
    with zipfile.ZipFile(base / "function.zip", "w") as archive:
        archive.writestr("demo.py", "def handler(event, context):\n    if event == 'fail': raise ValueError('boom')\n    return event")
    for name in ("zig-demo", "zig-extra"):
        call("lambda", "create-function", "--function-name", name, "--runtime", "python3.12",
             "--role", env["TEST_ROLE"], "--handler", "demo.handler", "--zip-file", "fileb://" + str(base / "function.zip"))
    call("eks", "create-cluster", "--name", "zig-demo", "--role-arn", env["TEST_ROLE"],
         "--resources-vpc-config", json.dumps({"subnetIds": network["SubnetIds"]}))
    call("batch", "register-job-definition", "--job-definition-name", "zig-demo", "--type", "container",
         "--container-properties", "image=demo,vcpus=1,memory=128")
    call("batch", "create-compute-environment", "--compute-environment-name", "zig-env", "--type", "UNMANAGED",
         "--service-role", env["TEST_ROLE"])
    call("batch", "create-job-queue", "--job-queue-name", "zig-queue", "--priority", "1",
         "--compute-environment-order", "order=1,computeEnvironment=zig-env")
    call("iam", "put-role-policy", "--role-name", "Reader", "--policy-name", "DemoQueue",
         "--policy-document", json.dumps({"Version": "2012-10-17", "Statement": [{"Effect": "Allow",
         "Resource": queue_arn, "Action": ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]}]}))
    call("lambda", "create-event-source-mapping", "--function-name", "zig-demo", "--event-source-arn",
         queue_arn, "--batch-size", "5", "--no-enabled")
    version = call("lambda", "publish-version", "--function-name", "zig-demo")["Version"]
    call("lambda", "create-alias", "--function-name", "zig-demo", "--name", "live", "--function-version", version)
    (base / "options.zig").write_text(f"pub const loopback = true; pub const tls = true; pub const port: u16 = {port};")
    command = [sys.argv[1], "run", "--cache-dir", ".zig-cache", "--dep", "aws", "--dep", "transport",
                    "--dep", "catalog", f"-Mroot={HERE / 'services.zig'}", "--dep", "transport",
                    "-Maws=src/root.zig", "-Mtransport=options.zig",
                    "--dep", "aws", f"-Mcatalog={HERE.parents[1] / 'example/catalog.zig'}"]
    shutil.copytree(HERE.parents[1] / "src", base / "src")
    subprocess.run(command, cwd=base, env=env, check=True, timeout=300)
    path = base / "src/services/ssm/root.zig"
    code = path.read_text()
    if code.count(".Name = name, .WithDecryption = decrypt") != 1:
        sys.exit("Stale SSM mutation")
    path.write_text(code.replace(".Name = name, .WithDecryption = decrypt", '.Name = "/app/missing", .WithDecryption = decrypt'))
    result = subprocess.run(command, cwd=base, env={**env, "TEST_MUTANT": "ssm"},
                            capture_output=True, text=True, timeout=150)
    if result.returncode == 0 or "FAIL ssm-get-parameter Aws ParameterNotFound" not in result.stderr:
        sys.exit("SSM mutation not detected: " + result.stderr)
    print("Detected SSM name mutation")


official = sys.argv[2] != "localstack"
if official:
    image = os.environ.get("AWS_EMULATOR_IMAGE", "aws-emulator:latest")
    internal = "9297"
    args = ["--pull=never", "--memory=2g", "-e", "HOME=/home/emulator", "-e", "EMULATOR_BIND_ADDRESS=0.0.0.0",
            image, "--telemetry", "off", "--auth", "on"]
else:
    internal = "4566"
    args = ["-e", "SERVICES=sqs", "-e", "AWS_DEFAULT_REGION=us-east-1", "-e", "DISABLE_EVENTS=1", "localstack/localstack:3"]

container = docker("run", "--rm", "-d", "-p", f"127.0.0.1::{internal}", *args)
try:
    # Docker Desktop may report the mapping after detached startup returns.
    for _ in range(50):
        mapping = docker("port", container, internal + "/tcp")
        if mapping.startswith("127.0.0.1:"):
            port = int(mapping.split(":")[1])
            break
        time.sleep(0.1)
    else:
        sys.exit("Emulator loopback port was not published")
    for _ in range(30):
        if official:
            if subprocess.run(["docker", "exec", container, "sh", "-c",
                               "test -s /home/emulator/.aws/emulator/9297/emulator_credentials && test -s /home/emulator/.aws/emulator/9297/ca.pem"]).returncode == 0:
                break
        elif "Ready." in docker("logs", container):
            break
        time.sleep(1)
    else:
        sys.exit("Emulator did not become ready")
    with tempfile.TemporaryDirectory() as directory:
        base = Path(directory)
        env = {k: v for k, v in os.environ.items() if not k.startswith("AWS_")}
        cli = setup_aws(container, port, base, env) if official else ["docker", "exec", container, "awslocal"]
        if sys.argv[2] == "service-examples":
            services(base, port, cli, env)
            sys.exit(0)
        for queue in ("jobs", "mutant", "orders.fifo"):
            options = ["--attributes", "FifoQueue=true"] if queue.endswith(".fifo") else []
            subprocess.run([*cli, "sqs", "create-queue", "--queue-name", queue, *options],
                           env=env, stdout=subprocess.DEVNULL, check=True, timeout=30)
        mutations = [None, "app", "visibility"]
        if official:
            mutations.append("flush")
        for mutation in mutations:
            tmp = base / (mutation or "baseline")
            tmp.mkdir()
            if official:
                shutil.copyfile(base / "ca.pem", tmp / "ca.pem")
            exercise(tmp, port, mutation, env)
finally:
    docker("rm", "-f", container)
