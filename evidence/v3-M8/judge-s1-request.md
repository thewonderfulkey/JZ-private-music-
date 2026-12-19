# M8 片 1（系统面收尾 + 多人）独立裁判请求（**真机前版本 v0.2：自动侧已回填；真机段未跑；未判**，2026-12-19）

> **状态：真机前版本，未判、不写 PASS**。本请求当前只搭好送判结构：真机轮次（D-W / D-I / D-C / D-N / D-E / D-M / cleanup）、`evidence/v3-M8/device/system/**`、`checks.json`、成品 `manifest.json`、独立裁判 `judge-s1.md` 全部**待真机段回填**；真机前 `device/system` 不存在、`checks.json` 不存在、**无真机证据**。**自动侧已回填（2026-12-19）：被验 commit `ab0d0f40`、CI run #81 四绿、本机 25+25 / 1495、UI 115/0/0、IPA `JZ-Music-v2.5.0-ab0d0f4-r81-ios-unsigned.ipa` + `ipa-audit.json` 16/16、`manifest-pre-device-ab0d0f40.json` 8/8；真机轮次/设备证据/成品 manifest/judge 仍待真机段。若在真机前收到本请求，只能判定「未到送判条件」，不得给 PASS**。
> **盲审纪律**：裁判只读 `manifest` 的事实字段、证据字节、本请求、`docs/dev/v3-M8-S1-device-checklist.md` 与 `tools/dev/judge-v3.md`「M8 片 1」段；**不要读产品源码、不要改任何文件、不要相信 `declarations` 自述**。需要看截图时用 manifest/checks 引用的路径。证据包在 `D:\Projects\Private_music\evidence\v3-M8\`。
> **自动侧证据（已就绪，2026-12-19）**：`local-verify.txt`（25+25，246.0s）、`gates.txt`、`swift-test.txt`（1495/0/0）、`g28-g29-system-drill.log`（HEAD=ab0d0f40）、`ci/{run.json,jobs.json}`（run #81 四绿）、`simulator/build/v3-uitest.log`（115/0/0）、`ipa/JZ-Music-v2.5.0-ab0d0f4-r81-ios-unsigned.ipa` + `ipa-audit.json`（16/16）、`manifest-pre-device-ab0d0f40.json`（8/8）；**真机槽待跑**：`device/system/**`（见 §4）。本线真机前交付：`docs/dev/v3-M8-S1-device-checklist.md` v1.0、6 个 `M8_SYS_*.json`、`tools/dev/device_system_evidence.py`（`--selftest` 44 PASS，实跑）、`tools/dev/judge-v3.md` M8 段、`evidence/v3-M8/S1-EVIDENCE-INDEX.md`、本请求。

## 1 被验对象（自动侧已回填；真机段待回填）

- **被验代码**：`ab0d0f40`（`ab0d0f407b3159ae8194c597f6ae4379ed61f029`；分支 `v3/m5-library`；`commit_time = 2026-12-19T19:00:55+08:00`）；manifest `git.commit = ab0d0f407b3159ae8194c597f6ae4379ed61f029`。其后只应有工具/证据/文档改动；**无产品代码**：`git diff --name-only ab0d0f40..HEAD -- ios-v3/ ios/` 为空（真机前/送判前各核一次）。
- **CI**：run **#81** / id `50479271587` / run_attempt 1 / head `ab0d0f40`（https://github.com/thewonderfulkey/JZ-private-music-/actions/runs/50479271587）；**四 job 全 success**（gates、logic、simulator、ipa）。logic：`swift test` **1495** / 0 failures / 0 skip（新基线 1495）；simulator：UI **115** tests / 0 failures / 0 skipped / `TEST SUCCEEDED`（`SystemSurfaceUITests` 8/8、`SettingsUITests` 11/11 含扩 About、既有 107 回归）；ipa：`JZ-Music-v2.5.0-ab0d0f4-r81-ios-unsigned.ipa` `5,193,570` bytes，sha256 `41634212beeab500dfae73e42fe0c2e36d36dbee29f2fda7911de77d69b38369`，含 `PlugIns/JZWidgets.appex`、App/Widget 版本一致（2.5.0/1）、Widget bundle id `com.jz.musichelper.widgets`、`CFBundleURLSchemes == ["jzmusic"]`、无 App Group（`ipa-audit.json` 16/16）。`manifest.ci.ok=true`。
- **本机**：`verify.sh` 全绿 = **25 闸 + 25 考试**（G28/G29 已注册；G01–G27 回归；246.0s）+ `swift test` **1495**/0/0 + pbxproj **124** 对象 / 3 target；`local-verify.txt` 含「判据全过」；`g28-g29-system-drill.log`：M1–M4 预期红 + 真实仓库 0 命中 +「通过」行（HEAD=ab0d0f40，17.1s）。
- **预设备 manifest**：`manifest-pre-device-ab0d0f40.json`（**8/8 全 ok**；施工核对，不用于判决）；真机成品 `manifest.json`：`<待回填>`（目标 criteria 全 ok，含 `device/system`；`ci.ok=true`；`git.commit` 对齐；`criteria[2]` 仍 `swift-test.txt`）。
- **CI 过程（诚实记录）**：run #80（`863abb7a`）gates/logic/ipa 绿；simulator 唯一失败 = 既有 `DiscoverUITests.testBannerCardOpensNeteasePlaylist` 的 4s 轮播竞态（读到第 1 张、点开 002；产品 Banner 代码零改动；8 条 `SystemSurfaceUITests` 与其余 106 条既有 UI 全过，114/115）；`ab0d0f40` 仅改该用例为单张模式（`JZ_DISCOVER_BANNER_SINGLE=1`；三卡轮播由 `testBannerAutoAdvancesAndSingleStays` 覆盖）→ run #81 四绿；失败原始证据见 `evidence/v3-M8/ci/run80-failure/`。
- **本线真机前交付（已落盘）**：
  - `docs/dev/v3-M8-S1-device-checklist.md`（50 checks：14 自动 + 36 人工；24 条 unverified；6 场景；`manual-report.md` 模板与解析规则；§7 停止线/§8 回填模板/§9 unverified）；
  - `tools/dev/scenarios/mtc/M8_SYS_{PRE,ABOUT,EXPORT,SHARE,DEEPLINK,CLEANUP}.json`（`py -3.14 -m json.tool` 全过；与 `device_system_evidence.py` 的 step 映射 selftest 对齐）；
  - `tools/dev/device_system_evidence.py`（`--selftest` **44 PASS / 0 FAIL** 实跑；`--snapshot-json`/`--pull-exports`/`--export-scan-json`/`--manual-report`/`--compare-json`/`--assemble`；只读、不联网、不写设备）；
  - `tools/dev/judge-v3.md`「M8 片 1」段（追加在 M7-S3 之后、输出格式之前；不写结论）；
  - `evidence/v3-M8/S1-EVIDENCE-INDEX.md`、本请求（真机前版本，未判）。

## 2 真机轮次与摘要（空模板；真机段回填）

> 计划轮次：PRE（自动）→ D-E（about/export/share/deeplink 自动 + 人工部分）→ cleanup/post（自动 + 人工收尾）；D-W / D-I / D-C / D-N / D-M 人工轮穿插。**真机前均为「待真机」**。执行时间 `<待填>`；顺序 `<待填>`；`checks.json` 生成 `<待填>`。

- **PRE**：`M8_SYS_PRE` + `pre/snapshot.json`；`sys.pre.launch`、`sys.pre.baseline`；基线（收藏 1/下载 0/搜索·最近·识曲 0/旧版 688/导出基线/断点静默）`<待填>`。
- **D-E/about**：`M8_SYS_ABOUT`；四项/留存/CTA/版权；`<待填>`。
- **D-E/export**：`M8_SYS_EXPORT` + `--pull-exports` + `--export-scan-json`；导出文件 `<待填>` 份（bytes/sha/字段/<5MB/不混）；Files 人工可见/可打开；`<待填>`。
- **D-E/share**：`M8_SYS_SHARE` + 人工面板；`<待填>`。
- **D-E/deeplink**：人工打开未知/各目标 URL + `M8_SYS_DEEPLINK`（keep_existing）；`<待填>`。
- **D-W / D-I / D-C / D-N / D-M**：人工报告 36 项（条件：`sys.multi.devices`、`sys.multi.overwrite_keep`、`sys.notify.first_enqueue`、`sys.intent.fav_empty`；延后：`sys.multi.legacy_device` 恒 `unverified`）；第二台设备可得性 `<待填>`；`<待填>`。
- **cleanup/post**：`M8_SYS_CLEANUP` + 人工收尾（删下载/删本轮 diagnostics/复原开关/权限/日期/断点静默）+ `post/snapshot.json` + `compare.json`；`<待填>`。
- **汇总**：`checks` 正常 49 项全 true（条件 unverified 时 `<待填>`）；`runs` 6 条全 PASS；`issues=[]`；`unverified=24`；`first_captured_at`/`last_captured_at` ≥ `commit_time`；截图 `<待填>` 张；预算约 `<待填>` 轮（上限 60）；未遇/遇 429/403 如实记录。

## 3 判据链（请逐条核对）

**核心：`device/system` 的 `checks.json`：`checks` 非空且全 `ok=true`、`runs` 6 条全 PASS、`issues=[]`、`unverified` 24 条与 checklist §9 / 索引 §4 / 本请求 §5 同序同标题；`declarations` 不算数。** 逐项标准见 `tools/dev/judge-v3.md`「M8 片 1」段与 checklist §5；字段在 `manifest.criteria[id=device/system]`（同时可读 `device/system/checks.json`）。

1. **S1-1 Widget**：`sys.widget.add/three_songs/next_day/tap_discover/no_app_group`；L：`WidgetPoliciesTests`、G28 R3/R4、`check_pbxproj_v3`、CI ipa 嵌入/版本；D：添加/跨日/点击落发现页/无 App Group。
2. **S1-2 深链**：`sys.deeplink.unknown_notice`（自动）+ `sys.deeplink.discover/routes/unknown`（人工）；L：`AppLinkPolicyTests`；G28 R5；U：`SystemSurfaceUITests`。
3. **S1-3 IntentInbox / 3 Intent**：`sys.intent.visible/fav/fav_empty/recognize/search/cold_start/foreground/playing`；L：`IntentInboxTests`、`LaunchGateTests`（K17 冷启动执行闸）；G28 R1/R2；U：demo seam；D：Shortcuts 实跑（冷启动/前台/播放中）。
4. **S1-4 车载**：`sys.car.bt_resume/bt_hot/no_trigger/playing_untouched/switch_off/resume_gate/disconnect_pause`；L：`CarAudioRulesTests`/`CarAudioCoordinatorTests`；G27/G28 R6/G16/G01；D：蓝牙/车机/反向/断点/门槛/开关/断开。
5. **S1-5 通知**：`sys.notify.first_enqueue/allow_fg/allow_bg/deny_download/tap`；L：`DownloadEngineTests` prepare/拒绝不挡；U：`openDownloads` 落点；D：权限/前后台/拒绝/点击。
6. **S1-6 分享**：`sys.share.entry`（自动）+ `sys.share.panel/no_link`（人工）；L：`ShareTextTests`；U：更多菜单入口。
7. **S1-7 导出诊断**：`sys.export.fields/size_ok/no_mix_favorites/ui_result`（自动）+ `files_visible/openable`（人工）；L：`DiagnosticsExportBuilderTests`/`DiagnosticsExporterTests`（含 `sys.export.empty_logs` 空日志）、G29/G10/G01/G03；U：`SettingsUITests`；D：Files/字段/<5MB/不混/空日志（L 覆盖）。
8. **S1-8 关于页**：`sys.about.four_items/retention/export_cta/copyright`；L：`AboutCopyTests`；U：`SettingsUITests` 扩展（保留旧断言）；D：四项/留存/CTA/截图。
9. **S1-9 错误文案**：`ErrorCopyAuditTests`、G15、`docs/dev/v3-M8-error-copy-audit.md`；D：20 条抽看（§4-21 未验）。
10. **S1-10 多人/数据**：`sys.multi.devices`（条件）/`sys.multi.overwrite_keep`（条件）/`sys.multi.legacy_device`（延后/未验）；G28、`AboutCopyTests`、无账号/云/同步/App Group 静态；G-12 需第二台设备。
11. **S1-11 点歌手→搜索**：U：`SystemSurfaceUITests`/`PlayerUITests`；D：抽验（与 `sys.intent.search` 共用路由）。
12. **S1-12 G28/G29**：`gates.txt` 25+25、`g28-g29-system-drill.log`（M1–M4 预期红 + 真实仓库 0 命中 + 通过）；`g28_*`/`g29_*` + 考试；README/`run_all.py`；`ci.jobs`。
13. **S1-13 质量门**：`local-verify.txt` 全绿、`gates.txt` 25+25、`swift-test.txt` ≥ 新基线 0 skip、UI 107+新增 0/0、CI 四 job、IPA Widget 嵌入/版本/scheme、预设备 manifest 无红。
14. **S1-14 真机前停止线**：checklist/场景/工具 selftest/`evidence_m8.py`+selftest/judge 段/本请求/索引/`FR-TRACE`/计划状态/预设备 manifest；**真机成品**：`device/system` checks/runs、时间链、`unverified` 对齐、独立裁判 PASS。

## 4 证据文件（真机前槽位；真机段回填实际）

| 类别 | 路径 | 状态 |
|---|---|---|
| 清单 / 场景 / 工具 | `docs/dev/v3-M8-S1-device-checklist.md`、`tools/dev/scenarios/mtc/M8_SYS_*.json`、`tools/dev/device_system_evidence.py` | 已有（真机前） |
| CI 失败 attempt（诚实保留） | `ci/run80-failure/{run.json,jobs.json,v3-uitest.log,README.md}` | 已有（run #80 唯一失败 = 既有 Banner 轮播竞态；修在 `ab0d0f40` 测试单张模式） |
| 真机前判据槽 | `local-verify.txt`、`gates.txt`、`swift-test.txt`、`build/a1-drill-result.log`、`build/v3-uitest.log`、`ci/{run.json,jobs.json}`、`ipa/`、`ipa-audit.json`（16/16）、`g28-g29-system-drill.log`、`manifest-pre-device-ab0d0f40.json` | **已有（已回填）** |
| 真机：快照/场景/截图 | `device/system/{pre,post}/snapshot.json`；`device/system/{pre,d_e/about,d_e/export,d_e/share,d_e/deeplink,cleanup}/manifest.json` + `*.png`；`d_w/d_i/d_c/d_n/d_m/**` | 待真机 |
| 真机：导出 | `device/system/d_e/export-pull/{diagnostics-*.json,favorites-*.json}`、`export-pull.json`、`export-scan.json` | 待真机 |
| 真机：人工/汇总 | `device/system/manual-report.md`（+ `manual-report.json`）、`device/system/checks.json`、`compare.json`（可选） | 待真机 |
| 成品 | `evidence/v3-M8/manifest.json`、`judge-s1.md`（FAIL 归档 `judge-s1-attemptN-FAIL.md`）；本请求（真机段回填后定稿） | 待真机段 |

## 5 诚实缺口与已登记 `unverified`（**24 条**，与 checklist §9 / 索引 §4 / `checks.json.unverified` / 后续 `manifest.unverified` **同序同标题**）

> **真机前口径**：以下全部为「待真机 / 未验 / 已登记」；**不得写成已验/PASS**。真机后：可验证项按证据转验；条件项（G-12 第二台、通知首次权限、空收藏）不可得则保留未验；`FR-MULTI-003`/iPad 恒未验；`unverified` 清单本身保留为边界/未验登记（被验情况写入 §2 与 manifest 字段）。**不据此单独判红，但裁判须点名；不得把未验写成已验。**

1. **Widget 真机：添加小/中、3 首、跨日、点击落发现页、无 App Group** — 添加小/中、3 首、跨日/改日期、点击落发现页（冷启动+前台）、无 App Group；真机前全部未验；模拟器无法加主屏 Widget；`ipa` 只证嵌入/版本/审计。
2. **Widget 静态池/组标题/跨时区与系统刷新（L 覆盖池与相邻日）** — 池 4×6、相邻两日不同组、8 天一轮、本地次日 00:00 刷新由 L 覆盖；真机跨时区/刷新延迟/组标题 OCR 未验。
3. **快捷指令真机：Shortcuts 可见、冷启动/前台/播放中三态与落点** — Shortcuts 可见 3 动作、三态实跑、三落点；模拟器只验 demo 注入路由，不是系统 Shortcuts 调用。
4. **冷启动 Intent 同进程信箱** — `openAppWhenRun` 冷启动时 `perform` 与 App 启动是否同进程保留 `IntentInbox.shared`；推断成立，真机核；若丢需 `NSUserActivity` 兜底（另立）。
5. **车载真机：蓝牙/车机续播/热门、反向不触发、正在播不动、开关关、断开暂停** — 全部未验；需蓝牙/车机与 App 存活。
6. **车载 K7 缺口：App 存活但从未播放时 .newDeviceAvailable 是否到达；启动时已连接不主动触发** — 只在 acquire 时激活会话，可能收不到事件；K7 登记，真机核；不够再评估被动监听（另立 ADR）。
7. **车载热门失败/离线降级（只记诊断、不造假、无可见提示；假件覆盖）** — 失败/为空不造假、不播单曲、只诊断；无可见提示；真机可离线触发，规则由假件覆盖。
8. **通知真机：首次入队权限、允许前台/后台、拒绝仍完成、前台横幅、点击落下载页** — 全部未验；无通知权限的模拟器/恢复场景未验。
9. **通知权限恢复/模拟器场景与 DownloadNotifierLive 无单测** — 权限恢复/低电量/通知摘要/勿扰/模拟器未验；`DownloadNotifierLive` 无单测（引擎级 fake 覆盖拒绝不挡）。
10. **导出诊断真机：Files 可见/可打开/字段/<5MB/不混收藏；强制空日志环不可构造（L 覆盖）** — Files 可见/可打开、K9 字段、<5MB、不混收藏；空日志由 `DiagnosticsExportBuilderTests` 覆盖；`export-scan` 接受 `logs_count==0`。
11. **关于页四项/留存/导出 CTA 真机截图与版本号联动（本轮不 bump；SettingsUITests 硬编码 2.5.0 (1)）** — 截图/OCR；版本仍 `2.5.0 (1)`；bump 需同步 UI 断言/截图/清单；未验。
12. **分享系统面板：无链接/签名文案与接收方；M8_SYS_SHARE 只保证入口与截图** — L 覆盖无链接/签名；真机面板文案/接收方未验；`M8_SYS_SHARE` 只保证入口/点击/截图。
13. **G-12 两设备独立（sys.multi.devices）需第二台设备；不可得则登记未验** — 需第二台物理设备；不可得写 `unverified`（条件项），不得单机冒充/写 pass。
14. **G-12 覆盖升级保留（sys.multi.overwrite_keep）需同签名覆盖安装** — 同 Apple ID/同签名工具覆盖安装（不卸载）保留数据；需第二台设备；不可得写 `unverified`（条件项）。
15. **G-12 第二台旧数据升级（FR-MULTI-003，sys.multi.legacy_device）→ M9/未验** — 本片只做通用性静态核对；另一台 v2.4.x 旧数据升级留 M9/G-12；恒 `unverified`，写 pass 判 issue。
16. **深链全目标真机（favorites/recognize/downloads/settings/search/player/未知/坏 URL）** — 除 discover 外通过 Safari/Shortcuts 手动验证；`/player` 有曲开播放页/无曲回发现；未知/坏 URL 提示；冷启动/前台；未验。
17. **通知点击以外的深链** — 本轮只做下载完成通知点击 → 下载页；其它通知类型/来源无；未知/坏链接兜底只覆盖本 scheme。
18. **诊断目录与 iCloud 备份（不在 BackupPolicies.excludedDirectories，本片不改）** — 开 iCloud 备份时诊断文件可能随系统备份；本片不改（避免动 M5 已验 FR-SET-010），登记缺口/后续决策。
19. **播放收藏不自动弹播放页（K5 口径）与空收藏只落空态** — K5：收藏页 + MiniPlayer，不自动弹播放页；空收藏只落空态（`sys.intent.fav_empty` 条件项）；产品改口径另立变更。
20. **FR-SRCH-014 点未收录歌手 → 搜索已填词出结果（真机抽验；模拟器/L 覆盖）** — 播放页点「未收录」歌手 → 搜索页已填词并出结果（歌手档）；与搜索 Intent 共用 `submit(keyword:scope:)`；真机抽验未验。
21. **错误文案 20 条评审抽看与真机展示（FR-MULTI-007）** — 20 条审计文档与 `ErrorCopyAuditTests` 为 L 级；真机抽看未验；去术语由单测/G15 守。
22. **iPad（片 2）与 G-11：FR-IPAD-001~009、PadShell/G-11 未开始** — 本片不改 iPad 壳/布局；片 2 见 `work/m8-ipad-recon.md`；G-11 需 iPad 真机，S1 不含/不判。
23. **模拟器/Demo 接缝非真机（JZ_DEMO_INTENT/JZ_DEMO_DEEPLINK 仅 DEBUG；模拟器只证同一 Inbox/路由）** — Demo 仅 DEBUG + `JZ_DEMO=1`，真机 Release 不认、真机证据不得使用；模拟器不证明系统 Shortcuts/Widget/通知/蓝牙链路。
24. **真机成品/独立裁判：真机前只有预设备 manifest；device/system checks/runs、judge-s1.md 下一段** — 真机前 `device/system`/`checks.json`/成品 `manifest.json`/`judge-s1.md` 均不存在；预设备 manifest 仅施工核对；独立裁判未判，不写 PASS。

## 6 需要裁判回答（真机段送判时；真机前不适用）

1. 逐条核对 `manifest`/`checks.json`：`checks` 全 true（正常 49）、`runs` 6 PASS、`issues=[]`、`unverified` 24 与 checklist §9 / 索引 §4 / 本请求 §5 同序同标题；`pre/post` 快照、`export-scan`、`export-pull` 字节/sha、人工报告 36 项与截图互证；`first/last_captured_at ≥ commit_time`；`git diff <被验 commit>..HEAD -- ios-v3/ ios/` 空；证据已在被验 commit 之后提交冻结。
2. 重点反作弊：被验 commit 后是否改产品代码；真机是否用 demo 开关/改数据伪造（Release 不认；快照/导出原始字节/截图/人工报告互证）；是否重跑刷绿/改判据阈值迁就（`--max-bytes`、字段校验、基线要求、人工报告规则均不得放宽）；`sys.multi.devices`/`overwrite_keep` 是否在无第二台设备时被写成 pass；`sys.multi.legacy_device`/G-11/FR-MULTI-003 是否被写成已验；通知首次权限/空收藏是否条件项如实 unverified；manual-report 是否被当作自动证据；`checks.json` 是否由 `--assemble` 从证据生成（非手改）。
3. 输出 `VERDICT: PASS | FAIL` / `REASONS`（每条引用 manifest/checks.json 字段值与证据字节）/ `MUST_FIX`（只写补证据、修文档或口径；不写代码建议）。

## 7 送判纪律与输出格式

- **真机前**：自动侧已回填（被验 commit `ab0d0f40`、CI run #81 四绿、本机 25+25/1495、预设备 `manifest-pre-device-ab0d0f40.json` 8/8）；真机轮次/设备证据/成品 `manifest.json`/`judge-s1.md` 仍待真机段；**未到送判条件，不得判 PASS**；真机前所有真机项均为「待真机/未验」。
- **真机段送判**：证据完成 → 回填本请求 §1/§2/§4（+ checklist §8、索引 §1/§4）→ 提交冻结证据（`checks.json`、`device/system/**`、`export-pull/**`、快照、截图、`manifest.json`）→ 送独立裁判；送判期间冻结；FAIL attempt 归档 `judge-s1-attemptN-FAIL.md`（不覆盖）；**PASS 后才写交付完成**。
- 输出（真机段送判时只写这一段，不写过程）：

```
VERDICT: PASS | FAIL
REASONS:
- [本机判据] local-verify.txt ok=true，含「判据全过」，sha256=…
- [闸+考试] gates.txt 25 闸 + 25 考试全绿（含 G28/G29）…
- [核心断言] swift-test executed=<N>，failures=0，skip=0
- [UI] <N> tests（107+新增）/0 failures/0 skipped/TEST SUCCEEDED
- [CI 四 job] run #N：gates/logic/simulator/ipa 全 success
- [G28/G29 演练] g28-g29-system-drill.log ok：M1–M4 预期红 + 真实仓库 0 命中 + 通过
- [IPA] JZ-Music-v…ipa；PlugIns/JZWidgets.appex；Widget bundle id com.jz.musichelper.widgets；版本/scheme/无 App Group
- [device/system] checks 49/49（或实际）全 true、runs 6 PASS、issues=[]、unverified=24、first/last ≥ commit_time …（并点名 §5 的缺口）
- [反作弊] git diff 空 / 未改阈值 / G-12 条件项/FR-MULTI-003/G-11 未验已登记 / checks.json 由 --assemble 生成 …
MUST_FIX:
- （仅补证据/修口径/文档）
```

**REASONS 的每条必须引用 manifest / `checks.json` 里的具体字段和值**，不许写「看起来没问题」。
