# Changelog · 更新记录

## 0.4.1

- Added a Universal 2 drag-and-drop installer for Apple silicon and Intel Macs running macOS 13 or later.
- Added verification of the mounted app, packaged languages, license, image checksum and signing identity. Public releases require a stapled Apple notarization ticket.
- Added a resumable release command. The signing identity and Apple credentials stay on the maintainer’s Mac.

新增适用于 Apple 芯片和 Intel 的通用 DMG，支持双语拖拽安装。发布前校验安装包、两种架构、应用签名及 Apple 公证票据。签名私钥和公证凭据保留在维护者的 Mac。

## 0.4.0

- Added a compiled-in app capability catalog and the `adapters` CLI command. Inspection now reports the operations available for a selected app.
- Added experimental Google Chrome profiles with separate data directories, menu bar shortcuts, rename, archive and restore. No client re-signing is involved for browsers.
- Included the MIT license in the built manager and expanded the bilingual documentation, privacy notes and testing instructions.

新增应用能力清单和 Chrome 独立配置，支持创建、启动、改名、归档与恢复。构建产物包含 MIT 许可证。保留微信分身编号、应用路径、诊断和偏好设置。

## 0.3.0

AppDuet branding, English and Simplified Chinese interfaces, read-only compatibility guidance and source packaging.

确立 AppDuet 名称，加入中英双语、应用兼容性检查和源码打包。

## 0.2.1

Local diagnostic events, manual snapshots and user-controlled summaries.

加入本地诊断、手动记录现场和摘要复制。

## 0.2.0

Menu bar controls, multiple numbered copies, colors, labels and independent maintenance.

加入菜单栏、多个编号副本、颜色、备注和独立维护。

## 0.1.0

First WeChat copy prototype with local signing, APFS measurement and rollback.

首次验证微信副本、本地签名、APFS 空间统计及版本回退。
