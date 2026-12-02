# PbBridge.Toolkit

当前版本：`7.7.3`。

## 当前入口

1. Codex：`CODEX-START.md`
2. CLI：`runtime/cli/win-x86/PbBridge.Cli.exe`
3. V8 preflight/continue wrapper：`templates/external-project/pbbridge-delivery-close-loop.ps1`、`pbbridge-delivery-continue.ps1`
4. 共享 PowerShell module：`templates/external-project/PbBridge.Wrapper.psm1`
5. 项目/工作区配置示例：`templates/external-project/pbbridge-project.example.json`、`pbbridge-workspace.example.json`
6. 文档：`docs/README.md`

V8 `delivery close-loop` 纯预检与 `delivery continue --from <preflight>` 是当前 `.sr*` 写回主路径。非当前 Delivery/session 输入会在当前执行前被拒绝。

`pbbridge delivery history --session-file <path> [--result <new-independent-json>]`。运行随包的 `pbbridge delivery --help` 可查看所支持的 V8 session 版本。默认 stdout，显式结果须为既存独立任务目录的新 JSON。独立报告为 `pbbridge-delivery-history` schemaVersion 1、reportMode historical-read-only、canContinue false；原状态仅在 recordedState，当前未评估，附件 not-rechecked。查询不刷新、不恢复、不写原件；原 session 与报告均不能作为当前执行或 evidence 输入。

当前 Windows 环境不支持 Codex 操控 PowerBuilder IDE。Apply 后由 Codex 生成人工交接，用户执行 Regenerate、Full Build 与业务运行验收；收到实际结果后再记录证据。未验收项保持 `not-checked`，人工确认与机器验证分别报告。具体执行边界见 `CODEX-START.md`。

分发沿 GitHub `main` 历史正常快进交付，保留 Git LFS；完整 checksums 与独立下载用于核验实际分发字节。当前 7.7.0 使用已验生产 NativeAOT CLI 和 SharpIDE 字节，正式发布资格仍须独立完成。Git/LFS 运输与 Package 不代表可发布；tag、Release、部署分别遵循父仓授权与发布合同。
