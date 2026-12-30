# AppDuet privacy notes · 隐私说明

[English](#english) · [简体中文](#简体中文)

## English

AppDuet has no analytics, advertising, account service or automatic log upload. It runs locally. WeChat and Chrome make their own network requests and handle sign-in according to their own settings. A separate entry is not a separate macOS user.

| Data | Location and purpose |
| --- | --- |
| Language, labels, colors, used numbers and manual checks | Local preferences under `local.dualmac.manager`. Labels are visible in the manager and menu bar. |
| App copies | `~/Applications/双开/`. AppDuet manages the bundles. The client manages its login and message data. |
| Chrome profile index | `~/Library/Application Support/AppDuet/Chrome/index.json` stores a UUID, label and archive flag per entry. |
| Chrome browsing data | Chrome writes into a separate UUID folder beneath the same directory. Treat it as sensitive. A profile can contain cookies, history and signed-in sessions. |
| Diagnostic events | `~/Library/Logs/DualMac/diagnostics.json`. Up to 200 events, pruned on app startup, reads and writes after 30 days. |

**Inspection.** The compatibility picker examines the selected app’s metadata. The manager also checks its fixed client paths and managed entries for status and maintenance. It does not enumerate personal Chrome profiles, request passwords or parse chat history.

**Diagnostics.** Events may contain timestamps, app and system versions, action, slot number, error category, status codes, process state and elapsed times. The local diagnostic file excludes user-defined labels, account identifiers, command arguments and raw tool output. Interactive error messages and CLI output can include local paths. Review them before sharing. Copy summary sends visible entries to the system clipboard, which may sync according to your macOS settings.

**Removal.** Archiving a browser entry hides its shortcut and retains the underlying data. Moving a WeChat copy to the Trash leaves account data intact. To retire a browser profile, first sign out and back up what you need. Use Show in Finder to identify its exact directory, then close that Chrome instance before managing files. AppDuet refuses to launch a missing directory. Clear diagnostic events from Diagnostics. Deleting the manager alone does not erase data.

## 简体中文

AppDuet 在本地运行，不提供账号服务，不含广告、行为统计或自动日志上传。微信和 Chrome 自行处理联网、登录及同步。多个入口仍属于同一个 macOS 用户。

| 内容 | 保存位置与用途 |
| --- | --- |
| 界面语言、备注、颜色、历史编号和手动检查结果 | 保存在 `local.dualmac.manager` 本机偏好设置。备注会出现在窗口与菜单栏中。 |
| 微信副本 | `~/Applications/双开/` 保存应用包。账号与消息数据由客户端管理。 |
| Chrome 配置索引 | `~/Library/Application Support/AppDuet/Chrome/index.json` 保存每个入口的 UUID、名称和归档状态。 |
| Chrome 浏览资料 | Chrome 写入同级的独立 UUID 目录。可能包含登录状态、Cookie 和历史记录，请勿公开分享。 |
| 本地诊断事件 | `~/Library/Logs/DualMac/diagnostics.json` 最多保留 200 条，启动、读取或写入时清理超过 30 天的记录。 |

**检查应用**　兼容性选择器读取你选定的应用元数据。管理器还会检查固定客户端路径和自己管理的入口。不会遍历已有个人 Chrome 配置、索取密码或解析聊天记录。

**诊断信息**　事件可包含时间、版本、操作、分身编号、错误类型与代码、进程状态和运行时长。日志不保存自定义备注、账号标识、命令参数或原始工具输出。界面报错或命令行输出可能包含本机路径，分享前请核对。「复制摘要」写入系统剪贴板，可能随 macOS 设置同步到其他设备。

**移除数据**　归档浏览器入口会隐藏快捷方式并保留资料。移除微信副本仅处理应用包。停用浏览器配置前，请先退出网站账号并备份所需内容，通过「在访达中显示」确认对应目录，关闭该 Chrome 实例后再自行处理文件。目录丢失时 AppDuet 会停止启动。可在「诊断日志」清空事件。删除管理器本身不会清除上述资料。
