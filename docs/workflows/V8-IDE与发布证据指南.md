# V8 IDE 与发布证据指南

写回后核对实际成功对象和恢复责任。需要 PB IDE 操作时，用本轮 session 先生成交接清单。

```powershell
pbbridge delivery handoff-summary --session <id> --format markdown
```

将 PBW、PBL、对象、Regenerate、Full Build 及适用业务场景交给验收人。按[协作模板的证据登记步骤](PbBridge.Cli协作模板.md#3-先交接再登记实际证据)选择适用的动作。

- 收到实际日志后才运行 `delivery ingest-ide-log`。PB9 R0006 等错误可映射到对象、成员与源码行，无法定位的原文保留为 `unmapped`。
- 人工验收使用 `delivery attest` 登记实际结果及证据。缺失保持 `not-checked`，已失败的项目保留失败。人工声明仅为 `attested`，不能当成 `verified`。
- 任务涉及包装或部署时，才按[专项步骤](PbBridge.Cli协作模板.md#4-任务确需包装与部署时)检查相应产物。

登记后重新执行上面的命令，刷新同一 session 的交接。只有工具证据均为 `verified` 或 `not-applicable` 时，发布就绪状态才可能为 `ready`。
