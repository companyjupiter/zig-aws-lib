"""Adapt docs/ to the documentation site and generate its API reference from src/ and example/."""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REPO = "https://github.com/companyjupiter/zig-aws-lib/blob/main/"
SWITCH = re.compile(r"(?m)^(English · \[한국어\]|\[English\])\([^)]*\)( · 한국어)?\n")

# Category -> module -> service name. The build fails when a module is missing here.
CATALOG = {
    "Compute": {"ec2": "EC2", "lambda": "Lambda", "batch": "Batch", "autoscaling": "EC2 Auto Scaling",
                "autoscalingplans": "Auto Scaling plans", "applicationautoscaling": "Application Auto Scaling",
                "elasticbeanstalk": "Elastic Beanstalk"},
    "Containers": {"ecs": "ECS", "eks": "EKS", "ecr": "ECR", "ecrpublic": "ECR Public"},
    "Storage": {"s3": "S3", "efs": "EFS", "fsx": "FSx", "backup": "Backup", "datasync": "DataSync",
                "transfer": "Transfer Family"},
    "Databases": {"dynamodb": "DynamoDB", "dynamodbstreams": "DynamoDB Streams", "dax": "DynamoDB Accelerator",
                  "rds": "RDS", "elasticache": "ElastiCache", "redshift": "Redshift",
                  "redshiftdata": "Redshift Data API", "redshiftserverless": "Redshift Serverless",
                  "dms": "Database Migration Service"},
    "Messaging and workflows": {"sqs": "SQS", "sns": "SNS", "ses": "SES", "eventbridge": "EventBridge",
                                "scheduler": "EventBridge Scheduler", "schemas": "EventBridge Schemas",
                                "stepfunctions": "Step Functions"},
    "Streaming and analytics": {"kinesis": "Kinesis Data Streams", "kinesisvideo": "Kinesis Video Streams",
                                "firehose": "Data Firehose", "kafka": "Managed Streaming for Apache Kafka",
                                "athena": "Athena", "glue": "Glue", "emr": "EMR", "opensearch": "OpenSearch Service"},
    "AI and machine learning": {"bedrock": "Bedrock", "sagemaker": "SageMaker", "comprehend": "Comprehend",
                                "personalize": "Personalize", "polly": "Polly", "rekognition": "Rekognition",
                                "textract": "Textract", "transcribe": "Transcribe", "translate": "Translate"},
    "Security and identity": {"iam": "IAM", "sts": "STS", "kms": "KMS", "secretsmanager": "Secrets Manager",
                              "acm": "Certificate Manager", "accessanalyzer": "IAM Access Analyzer",
                              "cognito": "Cognito user pools", "cognitoidentity": "Cognito identity pools",
                              "directoryservice": "Directory Service", "guardduty": "GuardDuty",
                              "identitystore": "Identity Store", "macie2": "Macie",
                              "networkfirewall": "Network Firewall", "securityhub": "Security Hub",
                              "ssoadmin": "IAM Identity Center", "wafv2": "WAF"},
    "Networking": {"apigateway": "API Gateway REST APIs", "apigatewayv2": "API Gateway HTTP and WebSocket APIs",
                   "cloudfront": "CloudFront", "cloudmap": "Cloud Map", "directconnect": "Direct Connect",
                   "elbv2": "Elastic Load Balancing", "globalaccelerator": "Global Accelerator",
                   "route53": "Route 53", "route53resolver": "Route 53 Resolver"},
    "Monitoring and management": {"cloudwatch": "CloudWatch", "cloudwatchlogs": "CloudWatch Logs",
                                  "cloudformation": "CloudFormation", "cloudtrail": "CloudTrail",
                                  "ssm": "Systems Manager", "account": "Account Management",
                                  "appconfig": "AppConfig", "config": "Config", "organizations": "Organizations",
                                  "resourceexplorer2": "Resource Explorer", "resourcegroups": "Resource Groups",
                                  "servicecatalog": "Service Catalog", "servicequotas": "Service Quotas",
                                  "tagging": "Resource Groups Tagging API"},
    "Developer tools": {"codebuild": "CodeBuild", "codepipeline": "CodePipeline", "codedeploy": "CodeDeploy",
                        "codecommit": "CodeCommit", "codeartifact": "CodeArtifact",
                        "codeconnections": "CodeConnections", "xray": "X-Ray"},
    "Cost management": {"costexplorer": "Cost Explorer", "budgets": "Budgets", "pricing": "Price List",
                        "savingsplans": "Savings Plans", "computeoptimizer": "Compute Optimizer",
                        "bcmdataexports": "Data Exports"},
    "Desktops and IoT": {"workspaces": "WorkSpaces", "appstream": "AppStream 2.0", "iot": "IoT Core"},
}
# Heading -> names in src/root.zig for the page about src/core. The build fails when a name is missing here.
SHARED = {"Client": ["Client"], "Credentials": ["Provider", "CredentialChain", "CredentialCache", "SharedProfile", "RoleProvider",
                                                "ContainerProvider", "ImdsProvider", "SsoProvider"],
          "Pages and waiting": ["Pages", "wait"], "Typed requests": ["typed"], "Request signing": ["sigv4"]}
# Types without a name of their own in src/root.zig: apps use them as fields, parameters and results of the first type.
RELATED = {"Client": ("client", ["RetryPolicy", "TimeoutPolicy", "AwsError", "Input", "ContentRange", "Reply", "EventStream"]),
           "Provider": ("credentials", ["Credentials", "Config"]), "SharedProfile": ("profile", ["Options"])}
# Fields of the client that it manages itself.
INTERNAL = "error_arena|test_port|test_transport|owner|in_flight|key_lock|current_keys|signed_keys"
TEXT = {
    "en": {"ops": "Functions", "helpers": "Helpers", "types": "Types", "example": "Example", "source": "Source",
           "count": "{} functions", "one": "1 function",
           "stats": "{} services · {} API functions · {} runnable examples",
           "shared": "What every service module shares: the client, credentials, pages, typed requests and signing. "
                     "The [client guide](../client.md) explains how to use it, and [memory and errors](../memory-and-errors.md) who frees what."},
    "ko": {"ops": "함수", "helpers": "보조 함수", "types": "타입", "example": "예제", "source": "소스",
           "count": "함수 {}개", "one": "함수 1개",
           "stats": "서비스 {}개 · API 함수 {}개 · 실행 가능한 예제 {}개",
           "shared": "모든 서비스 모듈이 함께 쓰는 클라이언트, 자격 증명, 페이지 처리, 타입 지정 요청, 서명입니다. "
                     "사용법은 [클라이언트 안내](../client.md)에, 메모리를 해제하는 주체는 [메모리와 오류](../memory-and-errors.md)에 있습니다."},
}


def declarations(path, indent=""):
    """Yield (kind, name, lines, line number, doc comment) for each public declaration.

    Relies on zig fmt: a block ends at the first closing line with the same indentation.
    """
    lines = path.read_text().split("\n")
    doc, i = [], 0
    while i < len(lines):
        line = lines[i]
        if line.startswith(indent + "///"):
            doc.append(line.strip()[3:].strip())
        else:
            match = re.match(indent + r"pub (?:inline )?(fn|const) (\w+)", line)
            start = i
            if match and not re.search(r"[;}]\s*(//.*)?$", line):
                while not re.match(indent + r"[})]+;?$", lines[i]):
                    i += 1
            if match:
                yield match[1], match[2], lines[start:i + 1], start + 1, " ".join(doc)
            doc = []
        i += 1


def spell_out(code, path):
    """Replace a file's private aliases, such as S, with the types they stand for."""
    source = path.read_text()
    aliases = dict(re.findall(r"(?m)^const (\w+) = (\[\]const u8|std\.[\w.]+);", source))
    for name, value in aliases.items():
        code = re.sub(r"((?::|\)) ?|[?!\](*]|const )" + name + r"\b(?![\w:.]| =>)", lambda m: m[1] + value, code)
    return re.sub(r"\*(api\.)?Client\b", "*aws.Client", code)


def signature(lines):
    text = "\n".join(lines)
    end = re.search(r"\{\s*(\n|$)", text)
    if not end:  # A one-line body.
        end = re.search(r" \{ .*\}$", text)
    return text[:end.start()].strip()


def wrap(sig, width=72):
    """Put each parameter on its own line, as zig fmt does, when a signature is too wide to read."""
    if len(sig) <= width or "\n" in sig:
        return sig
    start = sig.index("(") + 1
    params, depth, last = [], 0, start
    for i in range(start, len(sig)):
        if sig[i] in "([{":
            depth += 1
        elif sig[i] in ")]}":
            if depth == 0:
                break
            depth -= 1
        elif sig[i] == "," and depth == 0:
            params.append(sig[last:i].strip())
            last = i + 1
    params.append(sig[last:i].strip())
    return sig[:start] + "".join(f"\n    {p}," for p in params) + "\n" + sig[i:]


def outline(lines):
    """Drop private functions and the bodies of public ones from a type."""
    out, i = [], 0
    while i < len(lines):
        match = re.match(r"( *)(pub )?(inline )?fn ", lines[i])
        if not match:
            out.append(lines[i])
        else:
            start = i
            if not lines[i].rstrip().endswith("}"):
                while lines[i] != match[1] + "}":
                    i += 1
            if match[2]:
                out.append(match[1] + signature(lines[start:i + 1]) + ";")
            else:
                while out and out[-1].strip().startswith("///"):
                    out.pop()
        i += 1
    return re.sub(r"\n\n+", "\n\n", "\n".join(out)).replace("\n\n}", "\n}")


def read_module(module):
    folder = ROOT / "src/services" / module
    root = folder / "root.zig"
    imports = dict(re.findall(r'(?m)^(?:pub )?const (\w+) = @import\("(\w+\.zig)"\);', root.read_text()))
    found = []
    for kind, name, lines, number, doc in declarations(root):
        target = re.match(r"pub const \w+ = (?:(\w+)\.(\w+)|@import\(\"(\w+\.zig)\"\));", lines[0])
        if target and target[3]:  # A public submodule.
            path = folder / target[3]
            found += [(k, f"{name}.{n}", l, no, d, path) for k, n, l, no, d in declarations(path)]
        elif target and target[1] in imports:  # A re-export.
            path = folder / imports[target[1]]
            found += [(k, n, l, no, d, path) for k, n, l, no, d in declarations(path) if n == target[2]]
        else:
            found.append((kind, name, lines, number, doc, root))
    ops, helpers, types = [], [], []
    for kind, name, lines, number, doc, path in found:
        code = "\n".join(lines)
        if kind == "const" or re.search(r"\) type \{", code):
            types.append((name, outline(lines) if kind == "const" else code, path))
            if "    pub fn init(c: *api.Client" in code:  # A handle, such as s3.Bucket.
                inner = {no: item for item in declarations(path, "    ") for no in [item[3]]}
                for no, (k, n, l, _, d) in inner.items():
                    if k == "fn" and number < no < number + len(lines):
                        ops.append((f"{name}.{n}", n, signature(l), d, no, path))
        else:
            item = (name, name, signature(lines), doc, number, path)
            (ops if re.search(r"\*(api\.)?Client\b", item[2]) else helpers).append(item)
    if not ops:  # iam only signs tokens, without a client.
        ops, helpers = helpers, []
    return {"ops": ops, "helpers": helpers, "types": types,
            "about": " ".join(re.findall(r"(?m)^//! ?(.*)$", root.read_text()))}


def example_for(module, name):
    snake = re.sub(r"(?<=[a-z0-9])(?=[A-Z])", "_", name).lower()
    direct = ROOT / "example" / module / f"{snake}.zig"
    if direct.exists():
        return direct
    call = re.compile(rf"\.{name}\(")
    return next((p for p in sorted(direct.parent.glob("*.zig")) if call.search(p.read_text())), None)


def descriptions(lang):
    page = ROOT / "docs" / ("services.ko.md" if lang == "ko" else "services.md")
    return dict(re.findall(r"(?m)^\| \[(\w+)\]\([^)]*\) \| (.*) \|$", page.read_text()))


def count(lang, n):
    return TEXT[lang]["one"] if n == 1 else TEXT[lang]["count"].format(n)


def service_page(module, name, lang):
    t, data = TEXT[lang], MODULES[module]
    about = descriptions(lang)[module].replace("](client", "](../client")
    out = [f"# {name}", f"`aws.{module}` · {count(lang, len(data['ops']))} · "
           f"[{t['source']}]({REPO}src/services/{module}/root.zig)", about]
    if data["about"]:
        out.append(f"> {data['about']}")
    for group in ("ops", "helpers"):
        if data[group]:
            out.append(f"## {t[group]} {{ #{group} }}")
        for title, fn, sig, doc, number, path in data[group]:
            rel = path.relative_to(ROOT)
            out += [f"### {title} {{ #{title} }}", f"```zig\n{wrap(spell_out(sig, path))}\n```"]
            if doc:
                out.append(doc)
            example = example_for(module, fn)
            if example:
                code = example.read_text().strip().replace("\n", "\n    ")
                where = example.relative_to(ROOT)
                out.append(f'??? example "{t["example"]}"\n\n    ```zig\n    {code}\n    ```\n\n    [{where}]({REPO}{where})')
            out.append(f"[{t['source']}]({REPO}{rel}#L{number}){{ .api-source }}")
    if data["types"]:
        code, group = [], ""
        for title, text, path in data["types"]:
            prefix = title.rpartition(".")[0]
            if prefix != group:  # Types of a submodule, such as dynamodb.mapper.
                code.append(f"// aws.{module}{'.' * bool(prefix)}{prefix}")
                group = prefix
            code.append(spell_out(text, path))
        code = "\n\n".join(code)
        out += [f"## {t['types']} {{ #types }}", f"```zig\n{code}\n```"]
    return "\n\n".join(out) + "\n"


def shared_code(path, name):
    """The public part of one type in src/core, or of the whole file when it has no name."""
    if name:
        kind, lines = next((kind, lines) for kind, found, lines, *_ in declarations(path) if found == name)
        if kind == "fn":  # A generic type: its parameters, then the type it returns.
            body = lines.index("    return struct {")
            return "\n".join([signature(lines) + " {", outline(lines[body:])])
        return outline(lines)
    text = path.read_text().split('\ntest "')[0]
    # Drop the file comment, which is shown as text, and everything private.
    private = r"(?ms)^(?:///[^\n]*\n)*(?://![^\n]*|const \w+ = struct \{.*?^\};|const [^\n]*;)(?:\n|\Z)"
    return outline(re.sub(private, "", text).strip().split("\n"))


def shared_page(lang):
    root = (ROOT / "src/root.zig").read_text()
    exports = {name: (file, member) for name, file, member in re.findall(r'(?m)^pub const (\w+) = @import\("core/(\w+)\.zig"\)(?:\.(\w+))?;', root)}
    assert sorted(exports) == sorted(sum(SHARED.values(), [])), f"Update SHARED in {__file__}: {set(exports) ^ set(sum(SHARED.values(), []))}"
    out = [f"# {translate('Client and shared types', lang)}", TEXT[lang]["shared"]]
    for heading, names in SHARED.items():
        out.append(f"## {translate(heading, lang)}")
        for name in names:
            file, member = exports[name]
            # Provider is declared in one file and exported through another.
            file, others = RELATED.get(name, (file, []))
            path = ROOT / f"src/core/{file}.zig"
            out.append(f"### aws.{name} {{ #{name} }}")
            about = "" if member else " ".join(re.findall(r"(?m)^//! ?(.*)$", path.read_text()))
            about = about or next((doc for _, found, *_, doc in declarations(path) if found == member), "")
            out += [about] * bool(about)
            for item in [member, *others]:
                code = re.sub(r'(?<!Credentials = )(\b(?:auth|sig)|@import\("credentials\.zig"\))\.(Provider|Credentials|Config)\b', r"\2", spell_out(shared_code(path, item), path))
                code = re.sub(rf"(?m)^(    ///.*\n)*    (pub const )?({INTERNAL})\b.*\n", "", code) if item == "Client" else code
                out.append(f"```zig\n{code}\n```")
            out.append(f"[{TEXT[lang]['source']}]({REPO}src/core/{file}.zig){{ .api-source }}")
    return "\n\n".join(out) + "\n"


def service_tables(lang):
    about, out = descriptions(lang), []
    for category, modules in CATALOG.items():
        out += [f"## {translate(category, lang)}", ""]
        for module, name in modules.items():
            links = " ".join(f"[`{title}`](services/{module}.md#{title})" for title, *_ in MODULES[module]["ops"])
            out += [f"### [{name}](services/{module}.md) {{ #{module} }}", "", f"`aws.{module}` · {about[module]}", "",
                    links, "{ .api-list }", ""]
    return "\n".join(out)


def service_cards(lang):
    out = ['<div class="grid cards api-cards" markdown>', ""]
    for category, modules in CATALOG.items():
        links = "&nbsp;· ".join(f"[{name}](services/{module}.md)" for module, name in modules.items())
        out += [f"-   __{translate(category, lang)}__", "", f"    {links}", ""]
    return "\n".join(out + ["</div>"])


def translate(text, lang):
    return NAV_KO[text] if lang == "ko" else text


def on_config(config):
    global MODULES, NAV_KO
    modules = {p.parent.name for p in (ROOT / "src/services").glob("*/root.zig")}
    listed = [m for group in CATALOG.values() for m in group]
    assert sorted(listed) == sorted(modules), f"Update CATALOG in {__file__}: {set(listed) ^ modules}"
    MODULES = {m: read_module(m) for m in listed}
    assert all(data["ops"] for data in MODULES.values())
    korean = next(l for l in config.plugins["i18n"].config.languages if l.locale == "ko")
    NAV_KO = korean.nav_translations
    for section in config.nav:
        if "API reference" in section:
            section["API reference"] = ["services.md", {"Client and shared types": "services/shared.md"}] + [
                {category: [f"services/{m}.md" for m in group]} for category, group in CATALOG.items()]
    # Written to docs/, ignored by git, because the i18n plugin only translates files on disk.
    out = ROOT / "docs/services"
    out.mkdir(exist_ok=True)
    for lang, suffix in (("en", ""), ("ko", ".ko")):
        written = {m: service_page(m, name, lang) for group in CATALOG.values() for m, name in group.items()}
        for name, text in {"shared": shared_page(lang), **written}.items():
            path = out / f"{name}{suffix}.md"
            if not path.exists() or path.read_text() != text:  # Keep `mkdocs serve` from looping.
                path.write_text(text)
    return config


def on_page_markdown(markdown, page, **_):
    lang = "ko" if page.file.src_uri.endswith(".ko.md") else "en"
    # The site has its own language switcher.
    markdown = SWITCH.sub("", markdown, count=1)
    if page.file.src_uri.startswith("services."):
        markdown = re.sub(r"(?ms)^\| (Module|모듈) \|.*?(?=\n\n|\Z)", lambda _: service_tables(lang), markdown)
    elif page.file.src_uri.startswith("index."):
        total = sum(len(data["ops"]) for data in MODULES.values())
        examples = len(list((ROOT / "example").glob("*/*.zig")))
        markdown = markdown.replace("<!-- stats -->", TEXT[lang]["stats"].format(len(MODULES), total, examples))
        markdown = markdown.replace("<!-- services -->", service_cards(lang))
    elif page.file.src_uri.startswith("services/"):
        page.edit_url = None  # Generated from the source, so there is no page to edit.
    # Files outside docs/ are not part of the site, so link to them on GitHub.
    return re.sub(r"\]\(\.\./(?!client|memory-)", "](" + REPO, markdown)
