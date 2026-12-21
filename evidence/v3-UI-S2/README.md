# v3-UI 阶段 2 收尾正式包 · 证据包（README）

> 用途：给老板/后续维护者一个索引。详细证据链、逐项落点、红项收口与未验/未做项见 [`S2-EVIDENCE-INDEX.md`](S2-EVIDENCE-INDEX.md)；独立裁判见 [`judge-stage2.md`](judge-stage2.md)（首轮 run98「有条件 PASS」→ 第二轮 run102「**PASS**」，最终口径在 §8）。

## 最终交付

| 项 | 值 |
|---|---|
| 最终全量 CI | **run #102**（run id `50697816641`；commit `881bdb21`；branch `v3/m5-library`；2026-12-21）**四绿** |
| gates | 28 闸 + 28 考 + pbxproj + 旧线冻结 + 篡改自检（日志 `ci/r50697816641-gates*.log`） |
| logic | `Executed 1536 tests, with 0 failures`；`执行 1536 条测试（基线 1536）`（`ci/r50697816641-logic*.log`） |
| ipa | CI 内 `audit_ipa_v3.py` 16/16；`build/ipa-audit.json` 入 artifact |
| simulator | **136 条 UI / 0 failed / 0 skipped**（5389.0s；`ci/run102-simulator-uitest.log`；`simulator-r102/` = 67 png + 7 log；无 tuning 截图） |
| 最终 IPA | `ipa/JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa` — 5,932,234 B；sha256 `e5c0bbff79d509af1dcf6f299b4b13272cac80ce61328957cfa8e576f7dd11f2`；artifact `ipa/JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.zip`（5,876,273 B）；包内 App/Widget 2.5.2(4)、bundle id `com.jz.musichelper`、`jzmusic`、无 App Group/entitlements；`JZ_UI_TUNING` 0 define、无调参入口 |
| 二进制身份 | 主二进制 `1a60bbb59f9bca2d`（19,413,656 B）= 与 r99/r101 相同（r100–r102 仅测试改动）；与 r98 `01c6e93a…`、r94 `e5134b02…` 不同 |
| 独立裁判 | **PASS**（`judge-stage2.md` §8：C1–C5 全部闭合；最终包可交付、可发 IPA 群） |
| 发送记录 | 2026-12-21 10:10:36（Asia/Shanghai）→ IPA 发布群 `oc_7415e1f3f566578d75b858996e5b39e8`；`file message: om_x100b7dbce4d6bca4c14d2948805ff3f`；`name=JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa`；`md5=192C1C36C979D89FB20D0F79C51CABD3`；`lark_fetch` 复核群消息 `[12-21 10:10:41] file id=om_x100b7dbce4d6bca4c14d2948805ff3f` |

> 归档约定：`evidence/*/ipa/` 与 `evidence/*/ci/*.zip` 按 `.gitignore` 不入库（上表记 sha256/字节数；IPA/zip 在本机 `ipa/` 目录）；`simulator-r98/logs`、`simulator-r102/logs` 的 7 个日志已 `git add -f` 入库；其余截图/日志/JSON 均入库。

## 目录

- `S2-EVIDENCE-INDEX.md`：证据索引（§1 交付/红项收口链/裁判与发送记录；§2 逐项落点；§3 未验/风险/未做）。
- `judge-request.md`：裁判请求（首轮 run98 事实 + 文末「第二轮：条件闭合复审」）。
- `judge-stage2.md`：独立裁判报告（首轮 §0–§6；**第二轮 §8 最终 PASS**）。
- `ipa/`（gitignore）：r94/r98/r99/r101/r102 IPA 与 artifact zip（最终 r102）。
- `ipa-audit-r98.json` / `ipa-audit-r99.json` / `ipa-audit-r101.json` / `ipa-audit-r102.json`：`tools/dev/audit_ipa_v3.py` 输出。
- `ci/`：run94/97/98/99/100/101/102 的 run/jobs JSON、job 日志、全量 UI 日志（`run102-simulator-uitest.log`）、probe run5/7/8 日志/工件、U21 隔离实验。
- `simulator-r98/`（首轮候选 run98）、`simulator-r102/`（最终 run102）：各 67 png + `logs/` 7 份。
- 文档：`docs/dev/v3-UI-test-guide.md`（安装/已验/未验/未做/真机走查重点）、`docs/dev/v3-UI-phase2-plan.md`、`docs/dev/v3-UI-ALIGN-INVENTORY.md`、`docs/requirements/FR-TRACE.md`（「UI 对齐片」）、`docs/requirements/2026-12-12-iOS重写-需求文档.md`。

## 真机未验 / 未做（如实，不写成已验）

- **真机 0 验**：触觉/亮带手感、开屏 0–2s 录屏、AX5 大字/VoiceOver、明暗/新旧并排截图/录屏、M8-S1 人工段（Widget/快捷指令/车载/通知/导出诊断/深链/关于）未做。
- **未做**：U42 进度条 0.34 缓冲段、U26、U28 余项、U57、U59 部分、U68 其余弹层、U19 其余 Toast、U23、U13 余量、U16/U34/U37/U33/U58/U44/U69/U70 其余、N01–N03/N08（含 iPad）。
- **已知限制（下一包）**：U21 重入信号目前只接「最近播放」；推入的播放诊断页、搜索历史在切 Tab 返回后仍可能不重读。测试覆盖缺口（R8/R9）与截图覆盖缺口（R10）见 `S2-EVIDENCE-INDEX.md` §3。
- **使用提示**：搜索范围条为固定 HStack（标准字号可放下，AX5 横向溢出未验）；助眠音量 sheet 220 在小屏/AX5 可能压到开关层；演示队列无真实封面；下载面板把手可下拉关闭（或「关闭」/「取消」/遮罩/完成态 1.8s 自动收起）。
