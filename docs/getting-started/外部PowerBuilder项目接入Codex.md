> 本文档由 `PbBridge.Toolkit` 从父仓库手册同步生成。
> 7.10.0 · 本包包含 CLI win-x86、IDE win-x64 和 PB9 运行时。实际发行范围以当版发布说明和回执为准。
# 外部 PowerBuilder 项目接入 Codex

## 登记工作区

在业务项目根目录按[安装与升级](安装与升级说明.md)放置完整 Toolkit，让项目 `AGENTS.md` 引用 `.pbbridge/PbBridge.Toolkit/CODEX-START.md`。以下以工作区 `canyin` 为例。使用包内 `templates/external-project/` 下的同版样板，保留已有配置、版本字段和项目定制。

| 来源与目标 | 必须核对的内容 |
| --- | --- |
| `pbbridge-project.example.json` → `.pbbridge/project.json` | 在 `workspaces` 中登记唯一的 `id`，示例为 `canyin`。`configurationPath` 填 `.pbbridge/workspaces/canyin/workspace.json` |
| `pbbridge-workspace.example.json` → `.pbbridge/workspaces/canyin/workspace.json` | `id` 与项目登记一致。`pbwPath` 填相对项目根的真实 PBW 路径。替换各路径中的工作区占位符，核对库筛选、源码布局和保留策略 |

已有项目先运行模板迁移器的 Plan，核对工作区、定制和共享脚本。只有取得模板修改授权后才执行 Apply，再用 Plan 确认无待写。首次接入时，也可用下面的只读检查核对实际配置。示例要求完整安装和 PowerShell 7.4+。

```powershell
$toolkit = (Resolve-Path -LiteralPath './.pbbridge/PbBridge.Toolkit').Path
$cli = Join-Path $toolkit 'runtime/cli/win-x86/PbBridge.Cli.exe'
& $cli version
& $cli doctor
& $cli toolkit preflight --project-root . --workspace canyin
```

核对实际 CLI 版本与包内版本，检查预检报告的工作区、PBW 及阻塞原因。缺少映射、依赖或受管文件时先按安装说明处理。多工作区分别检查。

## 从项目接入到写回

1. 用 `pbbridge toolkit entrypoints explain --intent object-find` 选择定位入口。`pbbridge` 表示上面的 `& $cli`。使用 `object find` 确认对象，导出、比较或修复前查[对象命令及实库回读](../reference/V3契约参考.md)。
2. 修改最小范围 `.sr*`，按[协作模板](../workflows/PbBridge.Cli协作模板.md)运行 V8 preflight，并把 full result 保存到 workspace 的 `results/delivery-v8/`。
3. 获得授权后使用 `delivery continue --from <v8-preflight.json> --apply|--apply-if-eligible`，检查 post-apply review、promotion intent 与 recovery。
4. 使用 `handoff-summary` 生成人工交接，列明 workspace/PBW、PBL/对象、session、操作步骤和所需日志或场景结果。由用户在 PowerBuilder IDE 完成 Regenerate、Full Build、运行与业务验收；收到实际结果后再向现有有效 session 执行 `ingest-ide-log` 或 `attest`，最后刷新 handoff。

当前 Windows 环境不支持 Codex 操控 PowerBuilder IDE。Codex 不使用桌面自动化、UIA、SendKeys、鼠标坐标或临时脚本操作 PB IDE，不寻找 GUI 替代工具或自动终止 IDE 进程。已授权的 CLI 写回仍按既有门禁执行。不主动扫描或检查 PB90/PB IDE 是否运行，不把进程存在或“已关闭”回复设为预检、写回的前置条件，也不为此询问许可。由 CLI 的实际文件锁、目标快照、冲突与恢复结果判断能否继续；确有阻断时报告具体对象、原因和所需操作，不自动关闭或终止 IDE 进程。

用户已授权当前任务的源码修改和受控写回时，明确的源码语法/编译错误可自行做最小修复、重新预检，并在门禁通过后继续，无需逐次确认。即使 CLI 将此类错误标为 `manual-action`，也先结合诊断、reason code 和实际所需动作判断；该标签本身不撤销既有授权。修复后使用新预检结果及其可信依赖计划继续；核对已有成功对象与当前目标事实，避免重复写入。每次重试必须有源码、依赖或环境事实变化；同一原因在没有新修复依据时仍失败，应报告阻断，禁止原样循环 Apply。源码修正、预检通过、实际写入和 IDE 验收分别汇报，累计写入只计实际成功结果。

只有实际需要 PB IDE 操作、人工验收、用户决策或无法在授权范围内解决的阻断，才完成其余独立工作后生成 checklist/handoff，列明 workspace/PBW、PBL/对象、session、原因、人工步骤与所需证据，并暂停依赖步骤。`manual-action` 或 `ide-fallback-required` 的人工动作说明不得拼成命令执行，也不得通过修改结果 JSON、跳过门禁或伪造证据继续。未验收项保持 `not-checked`，已有失败或阻断继续保留；人工确认记为 `attested`，不能冒充 `verified`。

外部项目不得把 wrapper 变成业务规则引擎，不得隐式发现 workspace，也不得转换、补写或映射非当前 delivery/session JSON 来绕过 V8 门禁。遇到旧输入必须升级后重新生成当前 V8 preflight/session。
