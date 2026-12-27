# 证据对账裁判请求（v3-M8-15 / 最终包 r27 · round 2）

你是**证据对账裁判**（没有参与本轮实现）。按 `tools/dev/judge-v3.md` 的规则工作：
- 只审证据包：`evidence/v3-M8-15/manifest.json` 与它引用的磁盘文件（logs/截图/CI JSON/审计/知识库/git 事实）；
- **不读源码**、不改任何文件（你只输出判决文本，主 Agent 落盘）；
- 不信 `declarations/task_rows` 的自述，只信 `criteria` / `git` / `ci` / 磁盘文件与哈希；
- 判不了、字段为 null、引用文件不存在、CI job 非 success → FAIL；
- 时间顺序：真机/CI/证据时间必须晚于/对应最终产品代码 `d36fd8bd`（r27）或显式登记的历史证据复用
  （r24 真机证据 + r24→r26→r27 fix-scope，说明 T40/T41/T42/T43 路径未改；r26c T43 受控复验、r26/r27 T40 补充）；
- 注意：`judge-evidence` 与 `judge-functional` 两条判据在本次判决落盘前处于 pending 属预期（不要据此判 FAIL）；
  其余判据必须为 OK；`pending_fields` 中除两条 judge 外不得有其它项。
- 请特别核对：
  1) `ci-verify-fast`（#51，head d36fd8bd，三 job success、gates 66/66、logic **1817/0**、adapters 39/0）；
  2) `ci-ui-targeted`（#47，head d36fd8bd，scope PlayerUITests SystemSurfaceUITests DownloadsUITests）：
     #47 里 DownloadsUITests 11/0 通过，Player/SystemSurface 13 条因模拟器 AX 无响应（kAXErrorCannotComplete /
     Timed out while evaluating UI query，环境异常）失败 → 重跑 **#48** / run `52132216470`（scope PlayerUITests
     SystemSurfaceUITests），判据同时要求 #48 success / TEST SUCCEEDED / 0 failures；以及 `ci-ui-other-classes`
     （#44/#46 历史证据：DownloadsUITests #46 11/0；其余 3 类 #44 27/0）；
  3) `ci-ipa`（#27，head d36fd8bd）与 `ipa-audit`（r27 16/16、sha/bytes 与磁盘一致：6,910,588 B /
     sha256 `3f15a48a…` / main binary `c1494e32…` 22,860,280 B）；
  4) 真机：`device-install-r27`（22:49:52）、`device-t47`（旧错版缓存 4:15.36 + 旧 sidecar → 新 4:19.40 +
     schema2 sidecar；`diagnostics-r27-t47.json` 含 `stream.cache-reject reason=identity`、`stream.resolved stage=rescue
     backend=qq.luoyue sourceDuration=259`、`stream.cache`）；`device-t46`（离线失败→`playback.retry-on-network`
     自动起播同一首，`diagnostics-r27-t46.json`）；`device-t40`（分轮不混写：r27-t40f p2..p13 12 页→249/1225
     且 step-log `clearedCache=[]`（该轮未删任何缓存，未导出诊断）；另有 `r27-gate-00-bottom.png`（23:21:04）
     显示 304/1225，仅页面状态截图，不归因于 23:21:22 开始的 `r27-gate-step-log.json` 轮次（未导出诊断）；
     r27-t40diag 清掉 16 个 artist-1062-p2..p17 旧缓存后 p2..p11 10 页→211/1225，`diagnostics-r27-t40diag.json`
     含 ok artist=1062 page=1..11 共 11 条无 fail；r27 真机 2s 节流排队 `diagnostics-r27-gatepair.json` 两条 ok
     15:48:44→15:48:46 + `r27-gatepair3-step-log.json` 第二次 load 0.840s 对照 0.369s；r26c 20→280/1225 等价代码）；
     `device-t43`（r26c 受控同名 Inbox 残留 20 → removed=20 / callback 690 /
     imported=0 dup=688 fail=2 / Inbox 0）；`device-t41`/`device-t42`（r24 证据 + fix-scope 复用正当性）；
  5) `product-tree-frozen`（d36fd8bd..HEAD 无产品改动；本判决落盘前 HEAD 可能含 docs/evidence 变更，请核 manifest 记录）；
  6) `kb-check`（**33** 张，含 KB-0032/KB-0033）、本地 verify（gates 66/66、core 1817/0、adapters 39/0）；
  7) 事实数字自洽：版本 2.5.12 (15)、包 6,910,588 B / sha256 `3f15a48a…`、安装 22:49:52、CI run 号/ID 与日志一致。

输出格式（只输出这一段）：

```
VERDICT: PASS | FAIL
REASONS:
- [本机判据] ...
- [闸+考试] ...
- [核心断言] ...
- [CI] ...
- [IPA/audit] ...
- [真机] ...
- [知识库] ...
MUST_FIX:
- （只写要补什么证据/改什么数字；不写代码建议）
```
每条引用 manifest 字段/文件/数值，不写“看起来没问题”。
