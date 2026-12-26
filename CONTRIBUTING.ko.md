# 기여하기

[English](CONTRIBUTING.md) · 한국어

도와주셔서 감사합니다. 작은 수정이 아니라면 먼저 이슈를 열어 방향을 논의하고, 커밋에 이슈 번호를 남겨 주세요.

## 준비

Zig 0.17.1이 필요합니다. 전체 테스트에는 Python 3.9 이상, 에뮬레이터 테스트에는 Docker와 AWS CLI v2도 필요합니다.

```sh
git clone https://github.com/companyjupiter/zig-aws-lib.git
cd zig-aws-lib
zig build unit
```

## 소스 구조

| 경로 | 내용 |
| --- | --- |
| [src/root.zig](src/root.zig) | 공개 진입점 |
| [src/core](src/core) | 클라이언트, 자격 증명, 서명 |
| [src/protocol](src/protocol) | JSON, Query, XML 처리 |
| [src/services](src/services) | 서비스별 디렉터리. 각 `root.zig`가 공개 API입니다 |
| [example](example) | 작업별 예제 파일 |
| [tests](tests) | 통합 테스트와 뮤테이션 테스트 |

[operations.zig](src/core/operations.zig)는 작업마다 서명 이름, 프로토콜, 엔드포인트를 정의합니다. 작업을 추가하는 순서는 다음과 같습니다.

1. `Operation` 끝에 ID를 추가하고 담당 서비스에 한 번 등록합니다. 누락되거나 중복되면 컴파일되지 않습니다.
2. 기본값은 한 번만 보내는 POST입니다. 다른 HTTP 메서드는 `method`로, ID와 다른 AWS 작업 이름은 `action`으로 지정합니다.
3. `retry`는 반복해도 안전한 호출에만 켭니다.
4. 서비스의 `root.zig`에 공개 함수를 추가합니다.
5. 예제를 만들고 [목록](example/catalog.zig)과 [build.zig](build.zig)에 등록합니다.

## 테스트

풀 리퀘스트를 열기 전에 `zig build test`를 실행하세요. 단위 테스트, 예제, 패키지 설치, 뮤테이션 검사를 모두 실행합니다. 개발 중에는 변경한 부분과 가까운 테스트만 실행해도 됩니다.

| 명령 | 확인 내용 |
| --- | --- |
| `zig build unit` | 단위 테스트 |
| `zig build examples` | 모든 예제의 오프라인 실행 |
| `zig build integration` | 압축 파일 설치, 로컬 서버에서 요청 본문·대상·서명 범위 확인 |
| `zig build mutation` | 일부러 넣은 버그를 단위 테스트가 잡아내는지 확인 |
| `zig build resilience` | 재시도, 연결 끊김, 메모리 정리 |
| `zig build timeouts` | 제한 시간, 취소, 클라이언트 재사용 |
| `zig build concurrency` | 병렬 요청, 동시 실행 제한, 연결 재사용, 키 갱신. `CONCURRENCY_TSAN=1`을 지정하면 스레드 새니타이저를 사용 |
| `zig build eventstream` | Bedrock 이벤트 스트림의 전달 시점, 스트림 안의 오류, 끊긴 스트림, 제한 시간, 취소, 메모리 사용 |
| `zig build streaming` | 응답 스트리밍, 바이트 범위, 크기 제한 |
| `zig build download` | 검증 다운로드와 정리 |
| `zig build multipart` | 멀티파트 업로드, 파트 병렬 전송과 재시도, 정리, 메모리 사용량 |
| `zig build ranges` | 범위 병렬 다운로드, 바뀐 객체 감지, 재시도, 정리, 메모리 사용량 |
| `zig build waiters` | 테이블과 인스턴스 대기의 상태 판정, 제한 시간, 취소 |
| `zig build typed-api` | 타입 지정 요청과 테이블의 형식, 컴파일 오류, 서비스 모듈과 같은 요청을 보내는지 확인 |
| `zig build docs` | 문서의 모든 Zig 코드가 컴파일되는지, 한영 문서의 코드가 같은지, 타입이 고정되지 않은 호출 목록에 빠진 것이 없는지 확인. 링크, 설치 명령의 버전, 오류 이름도 확인 |
| `zig build api` | 마지막 릴리스 이후 제거되거나 바뀐 공개 함수, 타입, 필드가 없는지 확인 |
| `zig build quickstart` | README의 설치 순서와 빠른 시작이 빈 프로젝트에서 동작하는지 확인 |
| `zig build benchmark-check` | [벤치마크](docs/benchmarks.ko.md)의 응답이 맞는지, 문서의 표가 저장된 결과와 같은지 확인. 다시 측정하려면 `zig build benchmark`를, [SDK 비교](docs/sdk-comparison.ko.md)는 [compare.py](tests/benchmark/compare.py)를 사용 |

모두 AWS에 연결하지 않습니다.

### 문서의 Zig 코드

`main` 함수가 없는 코드 블록은 함수 본문으로 넣어 컴파일합니다. `client`, `a`, `io` 같은 이름은 선언하지 않고 쓸 수 있습니다. 다른 이름이 필요하면 [docs.py](tests/integration/docs.py)의 `NAMES`에 추가하세요. 한영 문서의 코드는 같아야 하며 주석은 달라도 됩니다.

`anytype`을 받는 공개 함수를 새로 만들면 두 언어 문서의 [타입이 고정되지 않은 호출](docs/client.ko.md#타입이-고정되지-않은-호출) 표에도 추가해야 합니다.

### 호환성

`zig build api`는 공개 API를 [tests/api](tests/api)에 있는 마지막 릴리스의 목록과 비교합니다. 새 함수, enum 값, 기본값이 있는 필드처럼 추가만 하는 변경은 괜찮습니다. 기존 코드를 깨뜨릴 수밖에 없다면 새 마이너 버전으로 내야 합니다. 패치 버전에서는 이 검사가 거부합니다. 검사가 알려 주는 함수, 타입, 필드 이름을 두 언어의 [docs/upgrading.ko.md](docs/upgrading.ko.md)에 있는 그 버전 항목에 백틱으로 적고 대처 방법을 설명하세요.

### 뮤테이션 항목

모든 단위 테스트는 [뮤테이션 실행기](tests/mutation/run.py)의 `CASES`에 항목이 있어야 합니다. 고유한 테스트 이름 접두사, 소스 모듈, 원래 코드, 잘못된 대체 코드를 적습니다. 실행기는 임시 복사본에 변경을 하나씩 적용하고 지정한 테스트가 실패하는지 확인합니다. 항목이 없거나 바꿀 위치가 분명하지 않으면 검사가 실패합니다.

### AWS Emulator

다음 테스트는 AWS 계정 없이 Docker에서 [AWS Emulator](https://github.com/aws/aws-emulator)를 실행합니다. [AWS 안내](https://docs.aws.amazon.com/emulator/latest/userguide/getting-started-docker.html)에 따라 저장소 루트에서 이미지를 한 번 빌드하세요.

```sh
docker build --build-arg RPM_ARCH="$(docker version --format '{{.Server.Arch}}' | sed 's/arm64/aarch64/;s/amd64/x86_64/')" -t aws-emulator -f tests/integration/aws-emulator.Dockerfile tests/integration
```

| 명령 | 확인 내용 |
| --- | --- |
| `zig build emulator` | HTTPS와 SigV4를 사용한 [SQS](tests/integration/emulator.zig) 호출, 재전달과 FIFO 중복 제거 포함 |
| `zig build services` | SQS와 [나머지 서비스](tests/integration/services.zig) |
| `zig build localstack` | LocalStack 3의 SQS |

다른 이미지를 쓰려면 `AWS_EMULATOR_IMAGE=my-image:tag`를 설정하세요. Dockerfile은 테스트가 통과하는 버전으로 고정되어 있습니다. 새 버전을 시험하려면 `--build-arg EMULATOR_VERSION=버전`을 추가하세요. 실행기는 임의의 로컬 포트를 사용하고 텔레메트리를 끄며, 끝나면 컨테이너와 임시 자격 증명을 삭제합니다.

에뮬레이터로 확인할 수 없는 부분도 있습니다.

- 1.0.1295에서 Cost Explorer `GetCostAndUsage`와 Translate `ListLanguages`는 NotImplemented를 반환하므로 로컬 HTTP 테스트로 확인합니다.
- IAM Identity Center 권한 세트에는 조직 인스턴스가 필요해 에뮬레이터에서는 건너뛰고 로컬 HTTP로 확인합니다.
- Bedrock 응답은 모의 응답입니다.
- 실제 AWS의 IAM 권한은 검증하지 않습니다.

### 지속적 통합

[CI](.github/workflows/ci.yml)는 모든 풀 리퀘스트와 `main` 푸시에서 실행됩니다. 비밀 값이나 AWS 계정은 쓰지 않습니다.

| 작업 | 실행 내용 |
| --- | --- |
| Test | Linux와 macOS에서 형식 검사, `unit`, `examples`, `integration` |
| Mutation | Linux에서 `mutation` |
| Windows | Windows에서 `unit`과 `examples`. 로컬 HTTP 테스트는 실행하지 않음 |
| Release check | Linux에서 `release-check` |
| AWS Emulator | Linux에서 이미지를 새로 빌드해 `services` 실행 |

## 문서

문서는 영어와 한국어(`*.ko.md`)로 관리합니다. 동작이 바뀌면 두 언어를 함께 고쳐 주세요.

- 라이브러리의 동작은 [docs](docs)에 적습니다. `main`에 반영되면 [문서 사이트](https://companyjupiter.github.io/zig-aws-lib/ko/)에도 게시됩니다.
- 새 작업은 [docs/services.ko.md](docs/services.ko.md)와 [예제 목록](example/README.ko.md#목록)에 추가합니다. 사이트의 API 목록은 `src`와 `example`에서 자동으로 만들어집니다. 새 서비스는 [.github/mkdocs_hook.py](.github/mkdocs_hook.py)의 `CATALOG`에, `src/core`에서 새로 공개한 이름은 `SHARED`에 등록하세요.
- 새로운 종류의 결과, 오류, 해제할 값이 생기면 [docs/memory-and-errors.ko.md](docs/memory-and-errors.ko.md)에 추가합니다.
- README는 설치, 빠른 시작, 제한 사항이 바뀔 때만 고칩니다.
- 사용자가 알아야 할 변경은 [변경 이력](CHANGELOG.md)에 적습니다.

사이트를 미리 보려면 다음 명령을 실행하세요.

```sh
python3 -m venv .venv
.venv/bin/pip install -r .github/requirements-docs.txt
.venv/bin/mkdocs serve
```

## 릴리스

```sh
zig build release-check
```

커밋하지 않은 변경을 제외하고 HEAD 커밋을 패키징하며, 1분쯤 걸립니다. 릴리스 태그가 필요하므로 없으면 `git fetch --tags`로 받으세요. 패키지 캐시가 비어 있는 새 앱에서 다음을 확인합니다.

- 마지막 릴리스를 설치하고, 새 압축 파일로 올렸다가, 다시 되돌립니다.
- 내용이 바뀐 압축 파일과 바뀐 해시를 Zig가 거부하는지 확인합니다.
- `-dev`가 없는 버전이면 변경 이력, 업그레이드 안내, API 목록에 그 버전이 있는지, 태그가 다른 커밋에 달려 있지 않은지 확인합니다.

그런 다음 패키지 해시와 압축 파일의 SHA-256을 출력하고, 압축 파일과 체크섬 파일을 `zig-out/COMMIT/`에 저장합니다. 외부에 게시하지는 않습니다. CI가 변경마다 실행합니다.

새 버전을 발행하는 순서는 다음과 같습니다.

1. `build.zig.zon`의 `.version`, `CHANGELOG.md`, `docs/upgrading.ko.md`, 설치 명령의 버전을 고칩니다. `python3 tests/integration/api.py zig --save`로 이 버전의 공개 API를 저장하고, CI가 통과하면 병합합니다.
2. 병합된 커밋에서 `zig build release-check`를 실행합니다. 마지막 릴리스 이후 요청을 보내는 코드가 바뀌었다면 `zig build benchmark`도 실행해 [공개한 결과](docs/benchmarks.ko.md)와 비교합니다.
3. 그 커밋에 `v버전` 태그를 달고 태그로 GitHub 릴리스를 만듭니다. 릴리스 노트에 패키지 해시, CI 실행 링크, 벤치마크 결과를 적습니다. 요청 코드가 바뀌지 않았다면 그렇게 적습니다.
4. 빈 프로젝트에 태그를 설치하고 패키지 해시가 2단계와 같은지 비교합니다.

이미 발행한 태그는 옮기거나 다시 쓰지 않습니다. 사용자가 그 해시를 고정해 두었기 때문입니다. 릴리스에 문제가 있으면 GitHub 릴리스 노트에 표시하고 새 패치 버전을 발행합니다. 사용자는 이전 태그를 고정해 되돌릴 수 있습니다.

버전 정책은 [CHANGELOG.md](CHANGELOG.md)에 있습니다.
