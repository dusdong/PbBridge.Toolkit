# PbBridge.Toolkit 文档

资产生成版本为 `7.10.0`。本包包含 CLI win-x86、IDE win-x64 和 PB9 运行时。实际发行范围以当版发布说明和回执为准。

日常 `.sr*` 写回使用 V8 delivery。版本的完整发行资格和发布事实须另查独立回执。

历史查询：`pbbridge delivery history --session-file <path> [--result <new-independent-json>]`。运行随包的 `pbbridge delivery --help` 可查看所支持的 V8 session 版本。独立历史报告的当前状态未评估，附件未复查，不能继续执行或进入当前 evidence；不改变 workspace 和原文件。

## 按任务开始

[入门与接入](getting-started/README.md) · [工作流](workflows/README.md) · [契约与边界](reference/README.md)

- 第一次做业务修改：[第一次完成一次业务变更](getting-started/第一次完成一次业务变更.md) → [分段协作模板](workflows/PbBridge.Cli协作模板.md)。
- 已接入、准备写回：[快速开始](getting-started/快速开始.md)；查看实际结果用[业务变更交付视图](reference/业务变更交付视图.md)。
- 遇到失败：[项目健康检查阻塞](reference/project-health-blocked清理指引.md)、[编译诊断定位](reference/编译诊断到原始源码定位.md)与[问题反馈模板](reference/Toolkit问题反馈模板.md)。

AI 协作见[当前协作指南](workflows/Codex与Copilot协作指南.md)。

## 首次安装与升级

[安装与升级](getting-started/安装与升级说明.md) · [项目接入](getting-started/外部PowerBuilder项目接入Codex.md)。从 7.6.2 升级先 Plan、处理定制与批准 Apply，再 Plan no-change，逐 workspace upgrade-check 和新预检。

## 查阅契约与版本

- [V8 交付证据闭环使用手册](getting-started/V8交付证据闭环使用手册.md) · [V8 迁移说明](getting-started/V8迁移说明.md) · [V8 交付 JSON 契约参考](reference/V8交付JSON契约参考.md) · [V8 IDE 与发布证据指南](workflows/V8-IDE与发布证据指南.md)
- [源码规范化预览与独立采用](reference/源码规范化预览与独立采用.md) · [DataWindow 分类与 PB9 验收](reference/DataWindow分类与PB9验收.md)
- [本包冻结说明与外部回执位置](7.10.0发布说明.md) · [历史版本索引](history/历史版本索引.md) · [随包历史发布说明](history/README.md)。未随包分发的资料只保留名称，完整目录在父仓手册。

## 产品边界

PbBridge 负责高保真文本投影、对象级审查、受控 PBL 写回，以及构建和运行证据编排。PB9 GUI 编译、运行场景和业务正确性仍由 PB IDE 与验收人员负责。

历史报告默认输出 stdout。显式 `--result` 位于 Git 仓库内时，必须指向最近所属仓库（含 `.git` 文件边界）的既存 `.pbbridge/local/<task>/new.json`，外层仓库不改变归属；仓库外的独立任务目录继续按既有本地路径规则判断。两种情况均须使用本地固定盘上既存的父目录，拒绝链接、受保护路径及记录的 workspace 受管位置，所有祖先的身份与安全检查仍生效。目标只能是新建 JSON，重复路径拒绝且原报告不变。历史读取不会访问记录的 workspace 或附件；当前交付必须重新生成同构建 preflight/session。
