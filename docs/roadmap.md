# AppDuet 路线图 · Product roadmap

[English](#english) · [简体中文使用说明](../README.zh-CN.md)

目标是让需要多个身份的人在同一个 Mac 桌面上稳定收信、清楚地选择回复身份。按真实需求、原生能力缺口、可验证性和长期维护成本安排工作。某台 Mac 安装了什么软件不影响优先级。

## 路线选择

| 用户遇到的问题 | 优先做法 | 进入下一阶段前要验证的内容 |
| --- | --- | --- |
| 能登录多个账号，找不到独立窗口 | 引导使用客户端原生窗口或通知选项 | 区分只能切换账号、可后台收信、可并排操作 |
| 客户端明确支持自定义配置目录 | 启动原签名应用，为每个入口使用独立配置目录 | 登录、缓存和锁互不覆盖；可准确聚焦或退出目标实例 |
| 有可用的官方网页版 | 评估按入口划分网站数据存储 | 会话恢复、单点登录、通知、上传和下载边界 |
| 原生单实例客户端没有可用的独立配置 | 只为已验证的版本提供受控 APFS 副本 | 签名、账号独立、两边收信、通知归属、更新回退及安全移除 |
| 前提不足，或需要降低系统安全设置 | 说明未验证或不支持，保留官方入口 | 等待可复现的案例和安全的实现方式 |

### 0.3 · 已实现

- 「我的分身」优先显示备注，固定编号始终决定存储路径。常用启动、聚焦、诊断直接可达，维护操作留在对应行。
- 「应用兼容性」由用户选择应用，仅读取基本元数据。规则以明确的应用标识和版本为依据。检查结果是使用建议，创建时仍要校验签名、沙盒和磁盘条件。
- 中文、英文和跟随系统。界面、错误和诊断展示使用相同的本地化资源。旧配置、日志、备份和副本标识保持兼容。
- 创建能力仍限微信 4.2.x。内置多账号和浏览器配置仅提供指导。网页会话尚未实现。

### 0.4 · 建议先做一个独立配置适配

收集使用场景，选一款有公开配置接口且存在真实痛点的应用。把「检查能力、创建入口、启动或聚焦、退出、更新、移除」拆为可选操作。每个适配模块只声明经测试的操作。现有微信专用代码继续独立维护。

用工作和个人两个测试账号验收。重复点击不能意外创建第三个实例。退出 A 时 B 继续收信。无法确定目标进程时不给出单独退出操作。删除启动入口默认保留配置。不能仅凭使用 Electron 或 Chromium 就认定支持独立配置。

### 之后 · 依据反馈决定

如果主要问题是多个网页账号互相登出，就试做隔离网页会话。如果用户反复启动固定组合，再做按组启动。若原生功能已满足需求，补充兼容性说明即可。保留失败案例、具体版本与复现步骤，不把试验成功直接升级为全版本支持。

## English

Prioritize recurring needs, gaps in native functionality, reproducible tests and maintenance cost. The local app inventory is not a product backlog.

1. Prefer native multi-account controls when they already deliver messages and open the right window.
2. Pilot one documented profile mechanism before considering more signed app copies. Verify independent login, delivery, focus, quit, recovery and removal.
3. Evaluate isolated website sessions or grouped launch only when concrete workflows justify them. Unknown apps remain unverified. Never infer profile support solely from the UI framework.

The [compatibility template](../.github/ISSUE_TEMPLATE/compatibility.md) captures use cases and evidence. [Validation notes](verification.md) separate build checks from real account tests.
