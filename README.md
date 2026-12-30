# 双开 · macOS 多账号方案草案

希望工作号和个人号能同时收消息，点开通知就能回到对应账号。先验证两个微信能否在同一桌面独立使用，再决定是否值得开发通用菜单栏工具。当前仓库仅记录设计，尚无可运行程序。

## 本机情况

只读检查了应用包中的版本、签名权限和本地化资源。测试环境为 Apple Silicon，macOS 27.2.1。未启动副本或测试登录。

| 应用 | 检查结果 | 优先方案 |
| --- | --- | --- |
| 微信 4.2.1（270627） | 启用了沙盒和应用组。[Mac 版更新记录](https://apps.apple.com/cn/app/微信/id836500024)未明确说明此版本支持两个账号同时在线 | 先确认原版是否提供并行登录入口。如果只能切换账号，再单独测试一个副本 |
| Telegram for macOS 13.3.0 | 本机包含[添加账号](https://translations.telegram.org/en/macos/settings/AccountSettings.AddAccount)和切换账号的界面文案 | 直接用内置多账号。如需并排窗口，可将另一个号登录到[官方桌面版或网页版](https://telegram.org/apps) |

## 路线选择

| 路线 | 适用场景 | 局限 |
| --- | --- | --- |
| 应用内添加账号 | 只需多个账号在线，能切换查看 | 账号上限、通知和窗口行为由应用决定 |
| 启动原版，指定独立配置目录 | 应用明确支持指定用户配置目录 | 要逐一确认登录凭据、缓存、进程锁是否跟随配置目录 |
| 制作独立应用副本 | 想在同一桌面并排使用，且原版没有可用的并行登录入口 | 修改副本的 Bundle ID 并重新签名后，权限、通知和更新都需重测。不能保证账号安全或完整隔离 |
| [macOS 快速用户切换](https://support.apple.com/zh-cn/guide/mac-help/mchlp2439/mac) | 保持官方客户端原样，按系统用户隔离数据 | 需要切换桌面，不能直接并排，后台收信要验证 |
| [VirtualBuddy](https://github.com/insidegui/VirtualBuddy) 运行另一套 macOS | 需要更强隔离，能接受在虚拟机窗口使用第二个原版客户端 | 占用更多内存和磁盘，登录、音视频、通知仍取决于实际环境 |

macOS 的 [createsNewApplicationInstance](https://developer.apple.com/documentation/appkit/nsworkspace/openconfiguration/createsnewapplicationinstance) 或 `open -n` 可以请求启动新实例，但不会自动分配新的账号数据。两个进程仍可能共用文件或触发应用自身的单实例检查。[应用沙盒与应用组](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox)也允许多个组件共享数据。不能只靠进程数量或不同的 Bundle ID 判断隔离成功。

## 先验证微信

[WeChat Multi Launch v1.3.1](https://github.com/yueshaosheng/wechat-multi-launch/releases/tag/v1.3.1) 作者报告，在 Apple Silicon、macOS 26.7.3、微信 4.2.1（270690）上实现了三个账号同时在线，使用不同的数据目录。该版本还修复过副本启动即退出的问题。本机的系统和微信构建号均不同，暂列为待验证。

1. **确认需求。** 检查原版是否允许保留当前会话并登录第二个号。若已满足收信和窗口需求，就沿用原版。
2. **隔离试验。** 若需要副本，优先在临时 macOS 用户中用测试账号验证。保留原版不动，只创建一个有独立名称和标识的副本。不迁移登录凭据或聊天记录，不关闭系统安全功能。若需要访问原版数据容器或降低系统保护，停止试验。
3. **验证实际使用。** 两个号分别登录，交替收发测试消息。检查通知是否打开正确账号，文件下载和历史记录是否混用。退出一个号，另一个应继续收信。再测试重启、休眠恢复，以及需要的语音和视频功能。
4. **验证更新与卸载。** 记录系统版本和应用构建号。升级后重新验证副本。移除副本与清理数据分开处理，回退应用包不能恢复聊天记录。

## 如果验证通过

用 SwiftUI 做菜单栏入口，用 AppKit 启动或聚焦指定实例。每个入口显示自定义名称、颜色和运行状态，例如“微信 · 工作”和“微信 · 个人”。只记录应用路径、版本、实例标识和用户设置的标签，不保存密码、二维码、令牌或消息。运行状态只表示进程存在，登录状态由客户端展示。

先支持已验证的应用和构建版本。遇到未知版本时显示“待验证”，保留原有数据，不自动重建。可参考 [App Clone](https://github.com/tobemaster56/app-clone)（MIT）的 SwiftUI 操作流程和 [小绿书](https://github.com/joeseesun/qiaomu-wechat-multi)（MIT）的微信副本重建思路。[AppTwin](https://github.com/uxvic/AppTwin) 展示了按应用选择配置目录或副本的做法，其说明明确排除了沙盒应用。
