# Security policy

[한국어](#한국어)

## Reporting a vulnerability

Please do not open a public issue or pull request. Report the problem privately on GitHub with [Report a vulnerability](https://github.com/companyjupiter/zig-aws-lib/security/advisories/new), under the Security tab of this repository. Only the maintainers can see the report.

Include the version or commit you used, what an attacker could do, and the smallest example that shows it. Remove real credentials, account IDs and signed URLs first.

For a vulnerability in an AWS service itself, contact [AWS Security](https://aws.amazon.com/security/vulnerability-reporting/) instead.

## Supported versions

| Version | Supported |
| --- | --- |
| Latest 0.x release and `main` | Yes |
| Older releases and commits | No |

Fixes land on `main` and ship in a new release. They are not backported, so update the pinned version to get them.

## 한국어

취약점은 공개 이슈나 풀 리퀘스트로 올리지 말고, 저장소 Security 탭의 [Report a vulnerability](https://github.com/companyjupiter/zig-aws-lib/security/advisories/new)에서 비공개로 알려 주세요. 신고 내용은 관리자만 볼 수 있습니다. 사용한 버전이나 커밋, 예상되는 피해, 문제를 재현하는 가장 작은 예제를 적고 실제 자격 증명, 계정 ID, 서명된 URL은 지워 주세요.

최신 0.x 릴리스와 `main`만 지원합니다. 수정은 `main`에 반영한 뒤 새 릴리스로 내고 이전 버전에는 따로 적용하지 않으므로, 고정해 둔 버전을 갱신해야 합니다.
