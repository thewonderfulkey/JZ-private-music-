# M8 片 1（系统面收尾 + 多人）独立裁判请求（**r2：真机自动段已跑；人工段待机主；未判**，2026-12-20）

> **状态：r2 人工段进行中，未判、不写 PASS**。老板 2026-12-20 批准 r2 变更（`docs/requirements/2026-12-20-M8-S1r2-播放记忆与通知开关变更.md`；计划 §0.2 K6-r2/K8-r2）：播放记忆/车载改为「起播即记住、重开暂停不自动播、任意进度有效、自然播完归 0、仅无历史热门；K7 启动混音观察」；通知改为设置页开关（默认关，仅打开时请求权限）。**被验 commit `cdc5bcfc`**（分支 `v3/m5-library`）；旧 r1 `ab0d0f40` 证据归档 `work/superseded-ab0d0f40/`，过渡包 `f20846c4` 归档 `work/superseded-f20846c4/`，均不混入。**自动侧 r2 已就绪**：本机 `verify.sh` 25 闸 + 25 考试 + `swift test` **1514/0/0**；CI run **#83**（id `50519953341`，head `cdc5bcfc`）**四 job 全 success**（UI **115 / 0 failed / 0 skipped / TEST SUCCEEDED**）；IPA `JZ-Music-v2.5.0-cdc5bcf-r83-ios-unsigned.ipa`（5,201,958 bytes，已签名装机；`ipa-audit.json` 16/16）；预设备 `manifest-pre-device-cdc5bcfc.json` **8/8**；**r2 真机自动段已跑**：PRE 2/2、ABOUT 26/26、EXPORT 11/11 + pull/scan（files=1 favorites=1 issues=0）+ Files 截图、SHARE 6/6、DEEPLINK 自动 4/4；D-W 4/5 与 Files 由 Agent 实测；**人工段 D-W next_day、D-I、D-C、D-N、D-E 剩余人工、D-M + cleanup/post/assemble + 独立裁判待机主接手机**；`checks.json`/成品 `manifest.json`/`judge-s1.md` 尚未生成；若在人工段完成前收到本请求，只能判定「未到送判条件」，不得给 PASS。
> **盲审纪律**：裁判只读 `manifest` 的事实字段、证据字节、本请求、`docs/dev/v3-M8-S1-device-checklist.md`（r2 v2.0）与 `tools/dev/judge-v3.md`「M8 片 1」段（r2）；**不要读产品源码、不要改任何文件、不要相信 `declarations` 自述**。需要看截图时用 manifest/checks 引用的路径。证据包在 `D:\Projects\Private_music\evidence\v3-M8\`。
> **自动侧证据（r2 待最终重生成）**：`local-verify.txt`（25+25 + 1514/0）、`gates.txt`、`swift-test.txt`（1514/0/0）、`g28-g29-system-drill.log`（待重跑 HEAD=cdc5bcfc）、`ci/{run.json,jobs.json}`（run #83：gates/logic/ipa 绿；simulator 待回填）、`simulator/build/v3-uitest.log`（待回填）、`ipa/JZ-Music-v2.5.0-cdc5bcf-r83-ios-unsigned.ipa` + `ipa-audit.json`（待重跑）、`manifest-pre-device-cdc5bcfc.json`（待生成）；**真机槽**：`device/system/**`（自动段已有；人工段待跑，见 §4）。r2 真机准备物：`docs/dev/v3-M8-S1-device-checklist.md` v2.0、6 个 `M8_SYS_*.json`、`tools/dev/device_system_evidence.py`（`--selftest` **45 PASS**）、`tools/dev/judge-v3.md` M8 段（r2）、`evidence/v3-M8/S1-EVIDENCE-INDEX.md`、本请求。

## 1 被验对象（r2：自动侧已回填；人工段/裁判待回填）

- **被验代码**：`cdc5bcfc`（分支 `v3/m5-library`；`commit_time` 以 `git show -s --format=%cI cdc5bcfc` 为准）；manifest `git.commit` 必须等于 `cdc5bcfc` 的完整 sha。其后只应有工具/证据/文档改动；**无产品代码**：`git diff --name-only cdc5bcfc..HEAD -- ios-v3/ ios/` 为空（人工段/送判前各核一次）。r2 期间过渡提交 `f20846c4` 已被 `cdc5bcfc` 取代，其自动证据归档 `work/superseded-f20846c4/`，不混入；r1 `ab0d0f40` 归档 `work/superseded-ab0d0f40/`。
- **CI**：run **#83** / id `50519953341` / head `cdc5bcfc`（https://github.com/thewonderfulkey/JZ-private-music-/actions/runs/50519953341）；**四 job 全 success**（gates、logic、simulator、ipa）；logic：`swift test` **1514** / 0 failures / 0 skip（基线 1514）；simulator：UI **115** tests / 0 failures / 0 skipped / `TEST SUCCEEDED`（`SettingsUITests` 11/11 含 5 开关/默认关/打开重启保留/无系统窗；`SystemSurfaceUITests` 8/8；既有 107；A-1 演练通过）；ipa：`JZ-Music-v2.5.0-cdc5bcf-r83-ios-unsigned.ipa` `5,201,958` bytes，已签名覆盖安装真机；`ipa-audit.json` **16/16**（含 Widget 嵌入/版本/scheme/无 App Group）。`manifest.ci.ok=true`。
- **本机**：`verify.sh` 全绿 = **25 闸 + 25 考试**（264.9s）+ `swift test` **1514/0/0** + pbxproj 124 对象 / 3 target；G28 R6 改守 `PlaybackMemoryRules.isRestorable`（考试 101 红 + 10 绿）；`local-verify.txt`/`gates.txt`/`swift-test.txt` 已重生成 r2 版本；G28/G29 演练已重跑（HEAD=cdc5bcfc；17.3s；M1–M4 预期红 + 真实仓库 0 命中）。
- **预设备 manifest**：`manifest-pre-device-cdc5bcfc.json` **8/8 无红**（施工核对，不用于判决）；真机成品 `manifest.json`：`<待回填>`（目标 criteria 全 ok，含 `device/system`；`ci.ok=true`；`git.commit` 对齐；`criteria[2]` 仍 `swift-test.txt`）。
- **r2 CI 过程（诚实记录）**：run #82（`f20846c4`）gates/logic 绿；因真机准备时发现 K7「重开暂停→连蓝牙」需启动混音路由观察，补 `cdc5bcfc` 并 push；#82 被并发取消/归档；run #83 为最终被验提交。
- **r2 真机准备物（已落盘）**：
  - `docs/dev/v3-M8-S1-device-checklist.md` v2.0（50 checks：14 自动 + 36 人工；1 延后 + 4 条件；正常 `checks=45`；24 条 unverified；r2 检查映射：`sys.notify.default_off` 替代 `first_enqueue`；`sys.car.bt_resume`/`resume_gate`/`bt_hot` 改义；`manual-report.md` 模板与解析规则；§7 停止线/§8 回填模板/§9 unverified）；
  - `tools/dev/scenarios/mtc/M8_SYS_{PRE,ABOUT,EXPORT,SHARE,DEEPLINK,CLEANUP}.json`（ABOUT 校准 retention/feedback 滚动，attempt1–3 归档 `work/`；EXPORT/SHARE 旧校准沿用）；
  - `tools/dev/device_system_evidence.py`（`--selftest` **45 PASS / 0 FAIL**；预/后快照对 `downloadNotifications` 缺省=false 归一；`sys.notify.default_off`；`sys.car.bt_hot` 条件项；`--snapshot-json`/`--pull-exports`/`--export-scan-json`/`--manual-report`/`--compare-json`/`--assemble`；只读、不联网、不写设备）；
  - `tools/dev/judge-v3.md`「M8 片 1」段（r2）；`evidence/v3-M8/S1-EVIDENCE-INDEX.md`、本请求（r2 版本，未判）。

## 2 真机轮次与摘要（r2：自动段已回填；人工段待机主）

> r2 执行（2026-12-20，被验 commit `cdc5bcfc`，final build 安装后）：PRE（自动）→ ABOUT → EXPORT（+pull/scan）→ SHARE 已在新包完成；D-W/D-I/D-C/D-N/D-E（Files/分享/深链人工）/D-M/cleanup/post 待机主接手机。执行时间与 `checks.json` 待人工段完成后回填。

- **PRE（自动，已过）**：`M8_SYS_PRE` 2/2；`pre/snapshot.json`：收藏 1、下载 0、搜索/最近/识曲 0、旧版 688、缓存空、导出仅 `favorites-2026-12-19T15-31-27Z.json`、播放记忆 `你比从前快乐` paused at `0.5s`（`repeatAll`/`listLoop`）、`carAutoPlay=true`、`downloadNotifications=false`、`appearance=system`；`pre-discover`/`pre-discover-search` PASS。旧 diagnostics 在 pre 前清除（Files 实删 3 份，保留 favorites）；pre 基线 clean。
- **D-E/about（自动，已过）**：`M8_SYS_ABOUT` **26/26**；四项/留存三句/CTA/版权；ABOUT 校准 retention/feedback 滚动（`target_y` 0.55/0.48；attempt1–3 归档 `work/`）；截图 `d_e/about/m8-about-*.png`。
- **D-E/export（自动，已过）**：`M8_SYS_EXPORT` **11/11**；新导出 `diagnostics-2026-12-19T18-20-03Z.json`；`--pull-exports` + `export-scan`：**files=1 favorites=1 issues=0**；Files 人工可见/可打开待 D-E 人工。
- **D-E/share（自动，已过）**：`M8_SYS_SHARE` **6/6**；系统分享面板截图已取；人工核对文案无链接/签名待 D-E 人工。
- **D-E/deeplink（待人工触发）**：人工打开未知/各目标 URL + `M8_SYS_DEEPLINK`（keep_existing）。
- **D-W / D-I / D-C / D-N / D-M（待人工）**：人工报告 36 项；r2 条件：`sys.multi.devices`、`sys.multi.overwrite_keep`、`sys.car.bt_hot`、`sys.intent.fav_empty`；延后：`sys.multi.legacy_device` 恒 `unverified`；第二台设备不可得 → 2 项条件 `unverified`；`sys.car.bt_hot` 本机不可构造 → `unverified`（L 覆盖）；`sys.notify.default_off` 必需项；D-C 覆盖任意进度记忆重开暂停+蓝牙续播当前（<3s/近尾/自然播完，自然播完 0 秒）；D-N 覆盖默认关不弹窗/打开开关权限/允许前后台/拒绝回关+下载完成/点击。
- **cleanup/post（待人工收尾）**：`M8_SYS_CLEANUP` + 人工删本轮下载/删本轮 diagnostics（保留 favorites）/恢复 `carAutoPlay`、`downloadNotifications=false`、`listLoop`、暂停拖回 0、权限/日期/收藏 + `post/snapshot.json` + `compare.json`。
- **汇总（待回填）**：`checks` 预期 **45** 项全 true（4 条件 unverified + 1 延后）；`runs` 6 条全 PASS；`issues=[]`；`unverified=24`；`unverified_ids` 预期 `["sys.multi.devices","sys.multi.overwrite_keep","sys.car.bt_hot","sys.multi.legacy_device","sys.intent.fav_empty"]`；`first/last_captured_at` ≥ `commit_time`；截图数/预算/429 待回填。

## 3 判据链（请逐条核对）

**核心：`device/system` 的 `checks.json`：`checks` 非空且全 `ok=true`、`runs` 6 条全 PASS、`issues=[]`、`unverified` 24 条与 checklist §9 / 索引 §4 / 本请求 §5 同序同标题；`declarations` 不算数。** 逐项标准见 `tools/dev/judge-v3.md`「M8 片 1」段与 checklist §5；字段在 `manifest.criteria[id=device/system]`（同时可读 `device/system/checks.json`）。

1. **S1-1 Widget**：`sys.widget.add/three_songs/next_day/tap_discover/no_app_group`；L：`WidgetPoliciesTests`、G28 R3/R4、`check_pbxproj_v3`、CI ipa 嵌入/版本；D：添加/跨日/点击落发现页/无 App Group。
2. **S1-2 深链**：`sys.deeplink.unknown_notice`（自动）+ `sys.deeplink.discover/routes/unknown`（人工）；L：`AppLinkPolicyTests`；G28 R5；U：`SystemSurfaceUITests`。
3. **S1-3 IntentInbox / 3 Intent**：`sys.intent.visible/fav/fav_empty/recognize/search/cold_start/foreground/playing`；L：`IntentInboxTests`、`LaunchGateTests`（K17 冷启动执行闸）；G28 R1/R2；U：demo seam；D：Shortcuts 实跑（冷启动/前台/播放中）。
4. **S1-4 车载/记忆（r2）**：`sys.car.bt_resume/bt_hot（条件）/no_trigger/playing_untouched/switch_off/resume_gate/disconnect_pause`；L：`CarAudioRulesTests`/`CarAudioCoordinatorTests`/`PlaybackReducerTests`/`PlaybackEngineTests`/`AudioSessionArbiterTests`；K7 r2 启动混音观察不占 owner；G27/G28 R6/G16/G01；D：断开→重连续播当前、任意进度记忆重开暂停+蓝牙续播当前（自然播完 0 秒）、仅无历史热门（条件 unverified）、反向不触发、正在播不动、开关关、断开暂停。
5. **S1-5 通知（r2）**：`sys.notify.default_off（必需）/allow_fg/allow_bg/deny_download/tap`；L：`DownloadNotificationCenterTests`（11）/`DownloadEngineTests`/`DownloadNotificationCopyTests`/`SettingsPoliciesTests`；U：`SettingsUITests`（5 开关/默认关/打开重启保留/收尾关/无系统窗）、`openDownloads` 落点；D：默认关不弹窗/仅打开开关请求/允许前后台/拒绝回关+下载完成/点击。
6. **S1-6 分享**：`sys.share.entry`（自动）+ `sys.share.panel/no_link`（人工）；L：`ShareTextTests`；U：更多菜单入口。
7. **S1-7 导出诊断**：`sys.export.fields/size_ok/no_mix_favorites/ui_result`（自动）+ `files_visible/openable`（人工）；L：`DiagnosticsExportBuilderTests`/`DiagnosticsExporterTests`（含 `sys.export.empty_logs` 空日志）、G29/G10/G01/G03；U：`SettingsUITests`；D：Files/字段/<5MB/不混/空日志（L 覆盖）。
8. **S1-8 关于页**：`sys.about.four_items/retention/export_cta/copyright`；L：`AboutCopyTests`；U：`SettingsUITests` 扩展（保留旧断言）；D：四项/留存/CTA/截图。
9. **S1-9 错误文案**：`ErrorCopyAuditTests`、G15、`docs/dev/v3-M8-error-copy-audit.md`；D：20 条抽看（§4-21 未验）。
10. **S1-10 多人/数据**：`sys.multi.devices`（条件）/`sys.multi.overwrite_keep`（条件）/`sys.multi.legacy_device`（延后/未验）；G28、`AboutCopyTests`、无账号/云/同步/App Group 静态；G-12 需第二台设备。
11. **S1-11 点歌手→搜索**：U：`SystemSurfaceUITests`/`PlayerUITests`；D：抽验（与 `sys.intent.search` 共用路由）。
12. **S1-12 G28/G29**：`gates.txt` 25+25、`g28-g29-system-drill.log`（M1–M4 预期红 + 真实仓库 0 命中 + 通过）；`g28_*`/`g29_*` + 考试；README/`run_all.py`；`ci.jobs`。
13. **S1-13 质量门**：`local-verify.txt` 全绿、`gates.txt` 25+25、`swift-test.txt` ≥ 新基线 **1514** 0 skip、UI 107+新增 0/0（r2 仍 115）、CI 四 job、IPA Widget 嵌入/版本/scheme、预设备 manifest 无红。
14. **S1-14 真机前停止线**：checklist/场景/工具 selftest/`evidence_m8.py`+selftest/judge 段/本请求/索引/`FR-TRACE`/计划状态/预设备 manifest；**真机成品**：`device/system` checks/runs、时间链、`unverified` 对齐、独立裁判 PASS。

## 4 证据文件（r2：自动段已回填；人工段待回填）

| 类别 | 路径 | 状态 |
|---|---|---|
| 清单 / 场景 / 工具 | `docs/dev/v3-M8-S1-device-checklist.md`（v2.0）、`tools/dev/scenarios/mtc/M8_SYS_*.json`、`tools/dev/device_system_evidence.py`（45 PASS） | 已有（r2） |
| CI 失败/被取代 attempt（诚实保留） | `ci/run80-failure/`（r1 run #80 Banner 竞态；`ab0d0f40` 修）；r2 过渡 `f20846c4` 归档 `work/superseded-f20846c4/`（被 `cdc5bcfc` 取代） | 已有/已归档 |
| 自动判据槽 | `local-verify.txt`、`gates.txt`、`swift-test.txt`（r2 已重生成：1514/0、25+25）、`g28-g29-system-drill.log`（HEAD=cdc5bcfc，17.3s）、`ipa/JZ-Music-v2.5.0-cdc5bcf-r83-ios-unsigned.ipa`、`ipa-audit.json`（16/16）、`ci/{run.json,jobs.json}`（run #83 gates/logic/ipa 绿，simulator 进行中）、`simulator/build/{a1-drill-result.log,v3-uitest.log}`（待回填）、`manifest-pre-device-cdc5bcfc.json`（待生成） | **r2 部分已回填；simulator/预设备待回填** |
| 真机：快照/场景/截图 | `device/system/{pre,post}/snapshot.json`；`device/system/{pre,d_e/about,d_e/export,d_e/share,d_e/deeplink,cleanup}/manifest.json` + `*.png`；`d_w/d_i/d_c/d_n/d_m/**` | pre/about/export/share **已有（r2 新包）**；post/deeplink/d_w/d_i/d_c/d_n/d_m 待人工 |
| 真机：导出 | `device/system/d_e/export-pull/{diagnostics-*.json,favorites-*.json}`、`export-pull.json`、`export-scan.json` | **已有**（1 diagnostics + 1 favorites；issues=0；旧 3 份诊断已 pre 前实删） |
| 真机：人工/汇总 | `device/system/manual-report.md`（+ `manual-report.json`）、`device/system/checks.json`、`compare.json`（可选） | 模板已有（36 项 unverified）；人工段后填/生成 |
| 成品 | `evidence/v3-M8/manifest.json`、`judge-s1.md`（FAIL 归档 `judge-s1-attemptN-FAIL.md`）；本请求（人工段回填后定稿） | 待人工段 + 独立裁判 |

## 5 诚实缺口与已登记 `unverified`（**24 条**，与 checklist §9 / 索引 §4 / `checks.json.unverified` / 后续 `manifest.unverified` **同序同标题**）

> **r2 口径**：以下全部为「待人工 / 未验 / 已登记」；**不得写成已验/PASS**。人工段后：可验证项按证据转验；条件项（G-12 第二台、`sys.car.bt_hot` 无历史、空收藏）不可得则保留未验；`FR-MULTI-003`/iPad 恒未验；`unverified` 清单本身保留为边界/未验登记（被验情况写入 §2 与 manifest 字段）。**不据此单独判红，但裁判须点名；不得把未验写成已验。**

1. **Widget 真机：添加小/中、3 首、跨日、点击落发现页、无 App Group** — 添加小/中、3 首、跨日/改日期、点击落发现页（冷启动+前台）、无 App Group；真机前全部未验；模拟器无法加主屏 Widget；`ipa` 只证嵌入/版本/审计。
2. **Widget 静态池/组标题/跨时区与系统刷新（L 覆盖池与相邻日）** — 池 4×6、相邻两日不同组、8 天一轮、本地次日 00:00 刷新由 L 覆盖；真机跨时区/刷新延迟/组标题 OCR 未验。
3. **快捷指令真机：Shortcuts 可见、冷启动/前台/播放中三态与落点** — Shortcuts 可见 3 动作、三态实跑、三落点；模拟器只验 demo 注入路由，不是系统 Shortcuts 调用。
4. **冷启动 Intent 同进程信箱** — `openAppWhenRun` 冷启动时 `perform` 与 App 启动是否同进程保留 `IntentInbox.shared`；推断成立，真机核；若丢需 `NSUserActivity` 兜底（另立）。
5. **车载/记忆真机：任意进度记忆重开暂停+蓝牙续播、断开暂停、正在播不动、反向不触发、开关关；无历史热门（条件）** — 蓝牙音箱/车机：断开→重连续播当前、任意进度记忆（<3s/近尾/自然播完）重开暂停+连蓝牙续播当前（自然播完从 0 秒）、USB/外放/耳机/AirPlay 不触发、正在播不动、开关关不触发、断开暂停；**无历史→热门**在本机不可构造（已有历史且不卸载）→ 条件项 unverified，L 覆盖；全部未验。
6. **车载 K7/路由观察：重开暂停后连蓝牙可收事件（启动混音观察）；App 完全未运行/未打开、启动时已连接不主动触发** — r2 启动时经 `AudioSessionArbiter.activateForRouteObservation()` 建混音观察会话（不占 owner/不播声音/不打断其他 App；真正起播重新配独占），保证重开暂停态下连蓝牙/车机收到 `.newDeviceAvailable`；**App 完全未运行/未打开**时系统可能仍不投递（需先打开一次，与设置说明一致）；启动时已连接不主动触发；真机核。
7. **车载热门失败/离线降级（只记诊断、不造假、无可见提示；假件覆盖）** — 失败/为空不造假、不播单曲、只诊断；无可见提示；真机可离线触发，规则由假件覆盖。
8. **通知真机：默认关不弹窗、打开开关才请求允许/拒绝、允许前台/后台、拒绝回关+仍完成、点击落下载页** — 默认关首次下载不弹窗/无通知/下载完成；设置页打开开关才请求系统允许/拒绝（仅系统未询问时可观察弹窗；pre 已允许/已拒绝时无法重置，只能经系统设置切换验证）；允许后前台/后台完成通知；拒绝→开关回关+去系统设置提示，下载仍完成；点击落下载页；全部未验；`DownloadNotifierLive` 依赖系统 UN，只能真机。
9. **通知权限已确定无法重置为未询问、勿扰/低电量/通知摘要、重启与系统撤权对账** — 不卸载 App 无法把已确定权限重置为未询问，弹窗路径可能只能记「pre 已确定」；勿扰/低电量/通知摘要对横幅/通知中心的影响、App 开关重启保留与系统撤权后启动 reconcile 回关，单测覆盖中心逻辑（11 条）但真实系统状态切换需真机；真机权限状态切换后需恢复 pre。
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

1. 逐条核对 `manifest`/`checks.json`：`checks` 全 true（**r2 正常 45** = 50 − 1 延后 − 4 条件未验；条件 pass 时相应 +1）、`runs` 6 PASS、`issues=[]`、`unverified` 24 与 checklist §9 / 索引 §4 / 本请求 §5 同序同标题；`pre/post` 快照、`export-scan`、`export-pull` 字节/sha、人工报告 36 项与截图互证；D-C 记忆三子例（<3s/近尾/自然播完）与 D-N 默认关/开关/允许/拒绝/点击截图互证；`first/last_captured_at ≥ commit_time`；`git diff <被验 commit>..HEAD -- ios-v3/ ios/` 空；证据已在被验 commit 之后提交冻结。
2. 重点反作弊：被验 commit 后是否改产品代码；真机是否用 demo 开关/改数据伪造（Release 不认；快照/导出原始字节/截图/人工报告互证）；是否重跑刷绿/改判据阈值迁就（`--max-bytes`、字段校验、基线要求、人工报告规则均不得放宽）；`sys.multi.devices`/`overwrite_keep` 是否在无第二台设备时被写成 pass；`sys.multi.legacy_device`/G-11/FR-MULTI-003 是否被写成已验；`sys.car.bt_hot`（无历史）/空收藏是否条件项如实 unverified；通知默认关/权限已确定是否如实（不得把已允许/已拒绝写成弹窗已验）；`sys.notify.default_off` 必需项是否 pass；manual-report 是否被当作自动证据；`checks.json` 是否由 `--assemble` 从证据生成（非手改）。
3. 输出 `VERDICT: PASS | FAIL` / `REASONS`（每条引用 manifest/checks.json 字段值与证据字节）/ `MUST_FIX`（只写补证据、修文档或口径；不写代码建议）。

## 7 送判纪律与输出格式

- **r2 当前**：自动侧 r2 已回填（被验 commit `cdc5bcfc`、CI run #83 gates/logic/ipa 绿、本机 25+25/1514、**真机自动段 pre/about/export/share 已过**）；人工段 D-W/D-I/D-C/D-N/D-E（人工）/D-M/cleanup/post、成品 `manifest.json`、`judge-s1.md` 仍待机主；**未到送判条件，不得判 PASS**；真机人工项均为「待人工/未验」。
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
- [device/system] checks 45/45（或实际）全 true、runs 6 PASS、issues=[]、unverified=24、first/last ≥ commit_time …（并点名 §5 的缺口）
- [反作弊] git diff 空 / 未改阈值 / G-12 条件项/FR-MULTI-003/G-11 未验已登记 / checks.json 由 --assemble 生成 …
MUST_FIX:
- （仅补证据/修口径/文档）
```

**REASONS 的每条必须引用 manifest / `checks.json` 里的具体字段和值**，不许写「看起来没问题」。
