# AppDuet release guide · 安装包与自动发布

## Published files

Only the manager and its license go into the disk image. The official delivery is a Universal 2 DMG with a Developer ID signature, a stapled Apple ticket, a source ZIP and a checksum manifest. Locally created third-party copies are outside the manager’s notarization.

Run `./scripts/release.sh publish` on the signing Mac to build, notarize, upload, verify and publish. Keep the Mac online until the command prints the public release URL. The signing key and Apple credentials stay on that Mac.

The [macOS workflow](../.github/workflows/macos.yml) independently runs tests, builds a test DMG and checks a copy installed from it. Its GitHub token has read-only access. Pushing a branch or tag does not publish a release, and publication does not wait for a hosted runner.

## One-time setup on the signing Mac

- Use macOS 15 or later for packaging, Xcode with both Mac architectures available, Python 3.11+, Git and a current GitHub CLI. Users installing the DMG need only macOS 13+.
- Use a valid **Developer ID Application** certificate in Keychain. If there are multiple identities, set `APPDUET_SIGN_ID` to the desired certificate fingerprint or team ID.
- Open [setup-notary.command](../scripts/setup-notary.command) in Terminal. Enter the developer email and supply an [app-specific password](https://support.apple.com/102654) to Apple’s secure prompt. The default Keychain profile is `AppDuet`. To use an existing profile, set `APPDUET_NOTARY_PROFILE`. For multiple teams set `APPLE_TEAM_ID`.
- Sign in with `gh auth login` and check `gh auth status`. The maintainer needs to push tags, manage releases and read the repository variable `APPDUET_TEAM_ID`. On first use, the script sets this public team ID if missing, which requires permission to create a repository variable. An existing value must match the local signing team.

## Maintainer commands

Run from a clean checkout of the current `origin/main`. Bump [VERSION](../VERSION) using a numeric `major.minor.patch`, add the matching [changelog](../CHANGELOG.md) entry, commit and push. Keep each version component in the range 0–99. The installer workflow is intended for new, stable versions.

| Command | Effect |
| --- | --- |
| `./scripts/package.sh` | Build an ad hoc universal DMG for local tests. Dependencies are hash-pinned and installed in a private build environment. |
| `./scripts/release.sh prepare` | Build and verify the signed candidate in `dist/` without contacting the Apple notary service or publishing. Signing uses a secure timestamp. |
| `./scripts/release.sh notarize` | Submit to Apple, wait, staple, verify and prepare the source archive and hashes under `dist/vX.Y.Z/`. No GitHub release. |
| `./scripts/release.sh publish` | Run the tests, sign and notarize, push the tag and upload a draft with `gh`. Download and verify all three files locally, then publish the release as latest. |
| `./scripts/Publish.command` | Terminal shortcut for setup and the full public release. Use only when ready to publish. |

The release script saves the candidate hash and Apple submission ID under `.build/`. Keep the signed candidate and state together until completion. If the wait times out, rerun the same command to continue the original submission. For an invalid submission, inspect `xcrun notarytool log SUBMISSION_ID --keychain-profile AppDuet` locally, fix the issue, and use a new version. Do not publish the `-local.dmg` or `-signed.dmg` candidates.

The Mac checks the downloaded files against GitHub’s digests, the local checksum manifest and the tagged source. It checks both CPU architectures, the license, languages, app identity, pinned team, signatures and Apple ticket without launching the downloaded app. Immediately before publishing, it rechecks the clean checkout, local and remote tags, `origin/main` and the draft attachments.

If verification fails, the draft stays private. Resolve the error and rerun `publish` to reuse matching uploads and send only missing files. The script stops on conflicting attachments or an already published version. If the network drops during the final request, check [Releases](https://github.com/xiaodou997/AppDuet/releases) before retrying.

## 中文速查

- 正式发布全程在持有 Developer ID 的 Mac 上执行，私钥和 Apple 凭据留在本机。GitHub Actions 只负责测试、构建和安装检查，发布无需等待云端运行器。
- 发布前用 `gh auth status` 确认账号，未登录时执行 `gh auth login`。需要推送标签、管理 Release、读取仓库变量的权限。首次发布会写入公开的签名团队编号 `APPDUET_TEAM_ID`，已有编号必须与本机签名团队一致。
- 首次使用请在终端打开 [setup-notary.command](../scripts/setup-notary.command)。输入开发者邮箱，按 Apple 安全提示输入 [App 专用密码](https://support.apple.com/zh-cn/102654)。不要把密码写入仓库或发给他人。已有公证配置可通过 `APPDUET_NOTARY_PROFILE` 指定。
- 更新 `VERSION` 和 `CHANGELOG.md` 并推送 main。确保本地工作区干净、与远程一致。执行 `./scripts/release.sh publish` 或双击 [Publish.command](../scripts/Publish.command)。仅制作本地候选包用 `prepare`，仅做公证用 `notarize`。
- 脚本完成测试、签名和公证后推送标签，用 `gh` 上传草稿，再把 DMG、源码包和校验文件下载到本机。核对文件内容、双架构、签名、公证票据、提交和附件清单后，才会公开发布。请保持联网，直到终端显示发布链接。
- 公证超时或上传中断时，保留 `.build/` 和 `dist/`，排查后重新执行同一命令。脚本会复用公证记录和内容相同的附件，遇到冲突或已发布的版本会停止。若最后一步断网，先查看 [Releases](https://github.com/xiaodou997/AppDuet/releases)。若公证被拒，请检查日志、修复并更新版本。
