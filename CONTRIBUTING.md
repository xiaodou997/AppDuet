# Contributing to AppDuet · 参与贡献

## Get started

Use `swift test` and `./scripts/build.sh` on a Mac. The default suite uses temporary fixtures and skips the real app test. With an eligible WeChat installation, `DUALMAC_TEST_WECHAT=1 swift test` explicitly opts into building temporary copies. It does not sign in or launch them. Public CI uses the default suite only.

See [Adding an adapter](docs/adapters.md) before proposing a new client. Report sensitive issues through [SECURITY.md](SECURITY.md).

Two Chrome checks are opt-in. The first verifies the stable installation and builds launch arguments in a temporary folder. The second **opens two temporary browser instances** and requests that they quit after checking the individual processes. Never sign into these test windows. If a test stops before ownership can be confirmed, it may leave a window or directory for manual review.

```bash
APPDUET_TEST_CHROME=1 swift test --filter BrowserProfileTests.testInstalledChromeIdentityAndTemporaryDirectories
APPDUET_LIVE_CHROME=1 swift test --filter BrowserProfileTests.testLiveChromeProfiles
```

- Keep decisions about app capabilities in [Compatibility.swift](Sources/DualCore/Compatibility.swift). Inspection must be read-only, initiated by the user and separate from authorization to create a copy.
- For new app requests, describe the problem, the built-in alternative and evidence for each capability in the [compatibility template](.github/ISSUE_TEMPLATE/compatibility.md). A running process is not proof of simultaneous message delivery.
- Preserve existing slot identifiers, paths and log decoding. Do not commit app bundles, credentials, real user data or private diagnostics. Never post sensitive security reports or account details in a public issue.
- Update both language tables under [Resources](Sources/DualCore/Resources). Use stable keys and numbered placeholders such as `{0}`. Preserve placeholder numbers across translations. Test both languages and narrow layouts. Adding a new language also requires updating the language selector, package resources and build script.
- Contributions are made under the [MIT license](LICENSE). Only submit material you have permission to share.

## 参与方式

使用 `swift test` 和 `./scripts/build.sh`。默认测试使用临时样例，跳过真实客户端检查。明确设置 `DUALMAC_TEST_WECHAT=1` 才会在临时目录内制作测试副本，不会启动客户端或登录账号。

上方两条 Chrome 命令分别验证安装签名与启动参数、实际启动两个临时浏览器进程。第二条测试会打开新窗口，测试期间请勿登录账号。测试只关闭确认由本次创建的进程。若无法确认进程归属，请自行检查遗留的窗口或目录。

- 新增客户端前先读[适配开发说明](docs/adapters.md)。敏感问题按[安全反馈说明](SECURITY.md)处理。
- 新应用建议请填写[兼容性模板](.github/ISSUE_TEMPLATE/compatibility.md)，说明使用频率、原生功能缺口和实测结果。区分进程可以启动、两个号能同时收信和通知可正确跳转。
- 兼容性检查只读且由用户触发。保留原有分身标识、路径与日志解码能力。不要提交应用包、凭据或个人日志。公开反馈请移除账号、消息、二维码和设备标识。
- 修改界面时同步维护两个语言表，保留 `{0}` 等占位符编号。增加语言还要更新选择器和构建脚本。
- 贡献内容适用[MIT 许可证](LICENSE)。请确认你有权分享提交的材料。
