# AppDuet release guide · 安装包与自动发布

## Published files

Only the manager and its license go into the disk image. The official delivery is a Universal 2 DMG with a Developer ID signature, a stapled Apple ticket, a source ZIP and a checksum manifest. Locally created third-party copies are outside the manager’s notarization.

Every push and pull request runs the macOS tests, release gate tests, a headless universal DMG build and a mounted installation check. CI on a bare tag does **not** publish. The release command dispatches [the publishing workflow](../.github/workflows/release.yml) only after preparing a verified draft. No signing certificate or Apple password is uploaded to GitHub.

## One-time setup on the signing Mac

- Use macOS 15 or later for packaging, Xcode with both Mac architectures available, Python 3.11+, Git and a current GitHub CLI. Users installing the DMG need only macOS 13+.
- Use a valid **Developer ID Application** certificate in Keychain. If there are multiple identities, set `APPDUET_SIGN_ID` to the desired certificate fingerprint or team ID.
- Open [setup-notary.command](../scripts/setup-notary.command) in Terminal. Enter the developer email and supply an [app-specific password](https://support.apple.com/102654) to Apple’s secure prompt. The default Keychain profile is `AppDuet`. To use an existing profile, set `APPDUET_NOTARY_PROFILE`. For multiple teams set `APPLE_TEAM_ID`.
- Sign in with `gh auth login` and check `gh auth status`. The maintainer needs repository write access, permission to dispatch workflows, and permission to pin the repository variable `APPDUET_TEAM_ID` on the first release. This public signing team ID must match the local identity. Existing values are not overwritten.

## Maintainer commands

Run from a clean checkout of the current `origin/main`. Bump [VERSION](../VERSION) using a numeric `major.minor.patch`, add the matching [changelog](../CHANGELOG.md) entry, commit and push. Keep each version component in the range 0–99. The installer workflow is intended for new, stable versions.

| Command | Effect |
| --- | --- |
| `./scripts/package.sh` | Build an ad hoc universal DMG for local tests. Dependencies are hash-pinned and installed in a private build environment. |
| `./scripts/release.sh prepare` | Build and verify the signed candidate in `dist/` without contacting the Apple notary service or publishing. Signing uses a secure timestamp. |
| `./scripts/release.sh notarize` | Submit to Apple, wait, staple, verify and prepare the source archive and hashes under `dist/vX.Y.Z/`. No GitHub release. |
| `./scripts/release.sh publish` | Run the full pipeline, including any preceding steps still needed. Push the exact tag, upload a draft and dispatch GitHub Actions to check it and publish. |
| `./scripts/Publish.command` | Terminal shortcut for setup and the full public release. Use only when ready to publish. |

The release script saves the candidate hash and Apple submission ID under `.build/`. Keep the signed candidate and state together until completion. If the wait times out, rerun the same command to continue the original submission. For an invalid submission, inspect `xcrun notarytool log SUBMISSION_ID --keychain-profile AppDuet` locally, fix the issue, and use a new version. Do not publish the `-local.dmg` or `-signed.dmg` candidates.

The GitHub runner compares the tag with main, downloads the draft and checks SHA-256 digests, source contents, both CPU architectures, license, languages, app identity, pinned team, signatures and the Apple ticket. The downloaded app is never launched on the publishing runner. If checks fail, the draft stays private. Fix the cause and rerun the local command. Existing published releases and conflicting assets are never overwritten. Confirm the final result in [Actions](https://github.com/xiaodou997/AppDuet/actions) and [Releases](https://github.com/xiaodou997/AppDuet/releases). A manual dispatch with both fields blank exercises the test job only.

## 中文速查

- 每次推送或提交 PR 都会构建临时通用 DMG，挂载、复制和验证。单独推送标签不会公开安装包。正式发布从持有 Developer ID 的 Mac 发起，私钥、Apple 账号和专用密码留在本机。
- 首次使用请在终端打开 [setup-notary.command](../scripts/setup-notary.command)。输入开发者邮箱，按 Apple 安全提示输入 [App 专用密码](https://support.apple.com/zh-cn/102654)。不要把密码写入仓库或发给他人。已有公证配置可通过 `APPDUET_NOTARY_PROFILE` 指定。
- 更新 `VERSION` 和 `CHANGELOG.md` 并推送 main。确保本地工作区干净、与远程一致。执行 `./scripts/release.sh publish` 或双击 [Publish.command](../scripts/Publish.command)。仅制作本地候选包用 `prepare`，仅做公证用 `notarize`。
- 脚本依次测试、签名、上传 Apple 公证、附加并校验票据、打标签、上传 GitHub 草稿，再触发云端独立检查。GitHub 只保存公开团队编号变量 `APPDUET_TEAM_ID`。检查通过后才公开 Release。
- 如果公证超时，保留 `.build/` 和 `dist/` 后重新运行相同命令。若公证拒绝，请先检查日志、修复并更新版本。禁止把临时包当作正式包分发。GitHub Actions 手动执行时两项留空仅执行测试，不会发布。
