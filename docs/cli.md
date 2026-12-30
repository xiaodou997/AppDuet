# AppDuet CLI · 命令行

Run these examples from a built checkout. The executable name remains `DualMac` for compatibility.
请从已构建的项目目录执行。为兼容旧版，保留可执行文件名 `DualMac`。

```bash
app="./AppDuet.app/Contents/MacOS/DualMac"
"$app" --cli help
"$app" --cli adapters
"$app" --cli inspect /Applications/WeChat.app
"$app" --cli --slot 2 status
```

| Command | English | 中文 |
| --- | --- | --- |
| `help` | Print syntax | 查看语法 |
| `adapters` | List compiled-in capabilities, independent of installed apps | 查看内置适配与操作范围，不枚举本机应用 |
| `inspect PATH` | Read selected app metadata and report guidance | 仅读取指定应用元数据，返回建议与可用操作 |
| `list` | List managed WeChat copies | 列出微信分身 |
| `status` | Inspect original and selected copy | 查看原版和选中副本状态 |
| `verify` | Verify the original and the copy if present | 校验原版和已存在副本的签名与权限 |
| `logs` | Show up to 20 local diagnostic entries | 显示最近 20 条以内诊断记录 |
| `probe` | Build and check a temporary WeChat copy, then clean up | 临时构建和校验微信副本后清理，不启动或安装 |

**The following commands execute immediately.** The default WeChat slot is 2. To choose a different slot, put `--slot N` before the command, for example `"$app" --cli --slot 3 status`. Reusing an old slot can restore earlier account state. Browser profile creation and launch are available in the graphical interface only.

**下列命令执行时不会再次弹窗确认。** 微信默认使用编号 2，可在子命令前加 `--slot N`。指定旧编号可能恢复旧账号状态。浏览器配置的创建与启动只在图形界面提供。

| Command | English | 中文 |
| --- | --- | --- |
| `create` | Create a new copy without replacing an existing target | 创建新副本，拒绝覆盖 |
| `original` | Open or focus the original | 启动或显示原版 |
| `open`, `open --background` | Launch or focus the copy. A new launch is checked after 15 seconds. | 打开副本，首次启动 15 秒后检查进程。后台模式不主动切换焦点 |
| `stop` | Request a normal quit for this copy | 请求当前副本正常退出 |
| `rebuild` | Rebuild and retain one previous app bundle | 重建并保留上一版应用包 |
| `rollback` | Swap the current and previous app bundles | 交换当前与上一版应用包 |
| `trash-backup` | Move the previous build to the Trash | 将上一版备份移到废纸篓 |
| `trash` | Move the selected copy to the Trash, keeping account data | 将副本移到废纸篓，保留账号数据 |

Review output before sharing. Status and error output can include local paths. [Privacy notes](../PRIVACY.md).
命令输出可能包含本机路径，请核对后再分享。参阅[隐私说明](../PRIVACY.md#简体中文)。
