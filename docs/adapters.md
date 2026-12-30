# Adding an adapter · 新增应用适配

## Contract

The [catalog](../Sources/DualCore/Compatibility.swift) is compiled into the application. Each entry declares a bundle identifier, a route, a localized guidance key and a set of supported operations. `--cli adapters` reports the catalog. `--cli inspect PATH` narrows it for the selected path and version.

An inspection result is not permission to execute the selected path. Every operation must validate its own prerequisites. Unknown clients receive only the inspect capability. There is no runtime plugin loader or remote shell manifest.

| Route | Implementation and limits |
| --- | --- |
| `builtIn` | Present native account instructions. Do not claim AppDuet can switch accounts inside the client. |
| `profile` | [BrowserProfiles](../Sources/DualCore/BrowserProfiles.swift) verifies the Chrome installation and creates UUID directories. [BrowserLauncher](../Sources/DualCore/BrowserLauncher.swift) launches the fixed browser with a separate user data directory. It never quits a browser by bundle ID. Firefox receives guidance only. |
| `copy` | [Manager](../Sources/DualCore/Manager.swift) owns the WeChat lifecycle. Keep slot paths, local signatures, backups and rollback isolated per copy. |
| `web` | Planned. Define site storage, session recovery and authentication boundaries first. |
| `unknown` | No launch, signing or automatic fallback. |

## Pull request checklist

1. Document the account workflow that native controls cannot solve. Link the vendor’s supported interface and list the tested builds.
2. Add the smallest capability set. Keep labels out of executable paths, identifiers and command arguments. Pass arguments as an array and verify the actual target. Never reuse another client’s credentials or overwrite its private data.
3. Implement only the declared operations. Provide a reversible way to hide or remove the shortcut. Avoid process-wide quit operations when a client hosts more than one account.
4. Include positive and negative fixtures. Test repeated launch, update, missing or linked directories, recovery and removal. Record process and account tests separately.
5. Update both language tables, both READMEs and the compatibility matrix. Run the default suite without any installed client.

## 中文说明

[适配清单](../Sources/DualCore/Compatibility.swift)随应用编译。每项声明应用标识、处理方式、提示文案键和支持的操作。`--cli adapters` 查看清单，`--cli inspect PATH` 按所选应用路径与版本缩小范围。检查结果不能替代真正执行时的身份和路径校验。

新增适配先描述原生功能无法解决的高频需求，提供厂商公开接口和实测版本，再选择最小操作集合。原生多账号以使用建议为主，独立配置使用专属目录，应用副本单独验证兼容性。未知应用只允许检查。当前不加载外部脚本或远程插件。

配置名称只用于展示。启动参数使用数组传递，不能将用户输入拼接成命令。移除入口应可恢复，无法准确定位实例时不提供按应用标识统一退出。提交应包含成功与失败样例、两种语言文案、测试说明和恢复方式。进程启动、账号在线和消息送达分开记录。
