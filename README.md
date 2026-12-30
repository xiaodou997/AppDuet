# 双开 · macOS 多账号同时收信方案

**目标是在同一个 Mac 桌面上，让工作号和个人号保持登录，两个号都能及时收到消息。** 两个窗口并排、独立 Dock 图标、分别退出属于额外能力。客户端自行处理登录、存储、同步和通知，双开工具只管理启动入口。

当前阶段为方案定稿。本机已核对应用版本和部分原生能力，已用模拟应用验证 APFS 克隆。尚未使用两个实际账号验收，仓库没有可运行的分身程序。

## 怎么选

| 本机应用 | 首选做法 | 何时需要额外实例 |
| --- | --- | --- |
| Telegram for macOS 13.3.0（283611） | 在设置中添加账号，开启“所有账号”通知。要并排操作，在设置的账号列表中右键另一个账号，选择“在窗口中打开”（Open In Window） | 首版沿用原生功能。若确实需要两个独立进程，可以另用 [Telegram Desktop](https://telegram.org/apps) |
| 微信 4.2.1（270627） | 保留 A 登录，在原版中查找能同时登录 B 的入口。如果要求先退出 A，取消操作。登录后做双号收信测试 | 原版确实不能同时收信，且已排除静音或系统通知设置影响时，再评估一个独立副本 |

Telegram 的[账号菜单](https://github.com/TelegramMessenger/telegram-macos/blob/46a3378ec05122a2adddd6ba32e0419f6c770a26/packages/SettingsUI/Sources/SettingsUI/SettingsRootActions.swift#L366-L375)和[跨账号通知逻辑](https://github.com/TelegramMessenger/telegram-macos/blob/46a3378ec05122a2adddd6ba32e0419f6c770a26/packages/NotificationsCore/Sources/NotificationsCore/NotificationListener.swift#L269-L276)有官方源码可核对。本机语言资源也包含相应选项，菜单名称随语言版本可能有差异。

[微信 Mac 版更新记录](https://apps.apple.com/cn/app/微信/id836500024)未明确说明这个构建的并行登录能力。[华为支持页](https://consumer.huawei.com/cn/support/content/zh-cn16095163/)提到 Windows 和 Mac 多开，页面适用系统却仅列 Windows 10/11。暂时不能由版本号判断本机的可用性。

## 产品边界

**原生多账号**　一个客户端可以同时维护多个账号。工具只提供一个应用入口和设置指引。用户在客户端内选账号、开窗口、退出账号。若两款应用原生都满足收信需求，首阶段到此完成，无须制作副本。

**额外实例**　一个入口对应一个应用实例，实例内能登录几个号由客户端决定。应用有官方新开入口或明确支持独立配置目录时，优先启动原版。每个实例通过客户端自己的登录流程建立会话。客户端能记住多个账号，并不能证明两个进程可以同时写同一份设置、索引或会话文件。工具不让两个进程强行共用可写资料目录，也不复制账号数据。仅执行 [`open -n` 对应的新实例请求](https://developer.apple.com/documentation/appkit/nsworkspace/openconfiguration/createsnewapplicationinstance)无法保证数据分离。

**菜单栏**　若需要独立实例，用 SwiftUI 的 `MenuBarExtra` 配合 AppKit 的 `NSWorkspace`、`NSRunningApplication` 启动或聚焦具体应用。区分“打开或聚焦”“退出这个实例”“移除启动入口”。退出同一客户端会影响其所有原生账号。工具显示“运行中 / 未运行”和兼容性提示，不推断在线、掉线或未读数量。

**本地配置**　JSON 仅记录入口 UUID、显示名和颜色、应用路径、Bundle ID、版本和构建号、启动方式、验证结果。标签由用户指定，可随时修改，与实际登录账号无强制绑定。不读取聊天库、钥匙串、二维码或登录令牌，不拦截通知。

## 微信需要副本时

1. **先做兼容性验证。** 建议在独立测试用户中，用两个测试号验证同一桌面双开。原版保留不动，只在用户应用目录建立一个测试副本。若需要降低系统保护或访问原版私有数据，停止该路径并标明不支持。
2. **只克隆应用包。** 同卷优先使用 APFS 写时复制。为副本分配稳定的 Bundle ID 和名称，按需更换图标，对改过的副本单独签名和验证。修改后的签名不再代表原开发者，权限、通知、登录和更新均可能受影响。不同 Bundle ID 也不能证明[应用组等共享数据](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox)已分离。
3. **验证后再开放。** 两个号分别通过微信登录。按[验收清单](docs/verification.md)检查同时收信、通知归属、账号退出、重启恢复。没有验证的组合标为“待验证”。如果验证失败，保留原版，不在此版本启用分身。
4. **升级可回退。** 记录 macOS 版本、应用版本和构建号。升级后先重测原生能力，仍需副本时从新版重新克隆并沿用稳定标识。候选副本与旧副本不同时运行。保留上一版直到验收结束，回退仅覆盖应用包，无法撤销客户端对数据格式的升级。移除分身默认保留数据。

已有[社区测试报告](https://github.com/yueshaosheng/wechat-multi-launch/releases/tag/v1.3.1)称 macOS 26.7.3 上微信 4.2.1（270690）可三开。本机是 macOS 27.2.1、微信 4.2.1（270627），需要重新验证。

## 开发顺序

| 阶段 | 交付及退出条件 |
| --- | --- |
| 1. 原生验证 | 记录两款客户端的并行收信、通知和窗口能力。能满足目标的应用直接使用原版 |
| 2. 微信最小验证 | 仅在第一阶段出现实际缺口时测试“原版 + 一个副本”。失败时不接入正式入口 |
| 3. 菜单栏工具 | 对通过验证的独立实例提供命名、启动、聚焦、退出、版本检查和安全移除。若只有原生模式，按实际需要决定是否开发 |

首版不做通用应用扫描、任意数量克隆或虚拟机管理。后续应用如果明确支持独立配置目录，优先让原版客户端使用独立目录。可参考 [AppTwin](https://github.com/uxvic/AppTwin) 的启动策略、[App Clone](https://github.com/tobemaster56/app-clone) 的操作界面和 [WeChat Multi Launch](https://github.com/yueshaosheng/wechat-multi-launch) 的回退流程。
