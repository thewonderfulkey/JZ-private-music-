# M8 片 1（系统面收尾 + 多人）证据索引（**r2 真机自动段已跑；人工段待机主**，2026-12-20；CI run #83 gates/logic/ipa 绿、simulator 进行中；未判）

> **状态：r2（2026-12-20）**。老板批准 r2 变更（`docs/requirements/2026-12-20-M8-S1r2-播放记忆与通知开关变更.md`；计划 §0.2 K6-r2/K8-r2）：播放记忆/车载改为「起播即记住、重开暂停不自动播、任意进度有效、自然播完归 0、仅无历史热门；K7 启动混音观察」；通知改为设置页开关（默认关，仅打开时请求权限）。**被验 commit `cdc5bcfc`**（`v3/m5-library`；`commit_time` 以 `git show` 为准）；**旧 r1 `ab0d0f40` 证据作废归档 `work/superseded-ab0d0f40/`；过渡 `f20846c4` 归档 `work/superseded-f20846c4/`**。本机 `verify.sh` 25 闸 + 25 考试 + `swift test` **1514/0/0**；CI run **#83**（id `50519953341`，head `cdc5bcfc`）：gates / logic / ipa success，simulator 进行中（完成后回填四绿/UI 计数）；IPA `JZ-Music-v2.5.0-cdc5bcf-r83-ios-unsigned.ipa`（5,201,958 bytes；已签名覆盖安装真机）；**r2 真机自动段已跑**：PRE 2/2、ABOUT 26/26、EXPORT 11/11 + pull/scan（files=1 favorites=1 issues=0）、SHARE 6/6；**人工段 D-W/D-I/D-C/D-N/D-E/D-M + cleanup/post/assemble + 独立裁判待机主接手机**；`checks.json`/成品 `manifest.json`/`judge-s1.md` 尚未生成，**不写 PASS**。r1 历史（run #81 四绿/1495/UI 115）保留在 git 与 `work/superseded-ab0d0f40/`。
> **r2 真机准备物**：`docs/dev/v3-M8-S1-device-checklist.md` **v2.0**（50 checks = 14 自动 + 36 人工；1 延后 + 4 条件；24 条 unverified；正常 `checks=45`）；6 个 `M8_SYS_*.json`（ABOUT 校准 retention/feedback 滚动；EXPORT/SHARE 旧校准沿用）；`tools/dev/device_system_evidence.py`（`--selftest` **45 PASS / 0 FAIL**；预/后快照对 `downloadNotifications` 缺省=false 归一；`sys.notify.default_off`；`sys.car.bt_hot` 条件项）；`tools/dev/judge-v3.md` M8-S1 段（r2）；`judge-s1-request.md`、本索引（r2 版本，未判）。
> **被验代码**：`cdc5bcfc`（分支 `v3/m5-library`）；真机后/送判前 `git diff --name-only cdc5bcfc..HEAD -- ios-v3/ ios/` 必须为空（证据/文档提交在其后）。**注意**：r2 真机中途因 K7 路由观察补了 `cdc5bcfc`；旧 `f20846c4` 的自动证据已归档，不混入。
> **证据目录**：真机段 `evidence/v3-M8/device/system/{pre,d_e/{about,export,share,deeplink},d_w,d_i,d_c,d_n,d_m,cleanup,post}/`、`d_e/export-pull/`、`d_e/export-scan.json`、`manual-report.md`、`checks.json`（人工段完成后生成）；自动侧 `evidence/v3-M8/{local-verify.txt,gates.txt,swift-test.txt,g28-g29-system-drill.log,ipa-audit.json,manifest-pre-device-cdc5bcfc.json,ci/,ipa/,simulator/}`（r2 自动产物待最终重生成/回填）。

## 0 一页状态与未验项（r2）

| 项 | 状态 | 证据 |
|---|---|---|
| 本机判据 / 闸 / 基线 | **已通过（2026-12-20 r2）**：`verify.sh` 全绿 = 25 闸 + 25 考试 + `swift test` **1514 / 0 failures / 0 skip**（基线 1514）+ pbxproj 124 对象 / 3 target；旧线冻结（`ios/` 无改动） | `local-verify.txt`、`gates.txt`、`swift-test.txt`（待重生成 r2 版本） |
| G28/G29 | **已通过（r2 代码）**：真实仓库 0 命中；G28 R6 改守 `PlaybackMemoryRules.isRestorable`；考试 101 红 + 10 绿 / 60 红 + 8 绿；演练待重跑（HEAD=cdc5bcfc） | `gates.txt`、`g28-g29-system-drill.log`（待重跑） |
| CI 四 job | **已通过（r2）**：run **#83**（id `50519953341`，head `cdc5bcfc`）：**四 job 全 success**；UI **115 / 0 failed / 0 skipped / TEST SUCCEEDED**（`SettingsUITests` 11/11 含 5 开关；`SystemSurfaceUITests` 8/8；既有 107）；A-1 演练通过；IPA `JZ-Music-v2.5.0-cdc5bcf-r83-ios-unsigned.ipa`（5,201,958 bytes）；`ipa-audit.json` 16/16 | `ci/{run.json,jobs.json}`、`simulator/build/{v3-uitest.log,a1-drill-result.log}`、`ipa/`、`ipa-audit.json` |
| 预设备 manifest | **已生成**：`manifest-pre-device-cdc5bcfc.json` **8/8 无红**（仅施工核对；r1 manifest 归档 `work/superseded-ab0d0f40/`） | `manifest-pre-device-cdc5bcfc.json` |
| 真机 `device/system` | **自动段已跑；人工段待跑**：PRE 2/2、ABOUT 26/26、EXPORT 11/11 + pull/scan（files=1 favorites=1 issues=0）、SHARE 6/6；D-W/D-I/D-C/D-N/D-E(人工)/D-M/cleanup/post 待机主；`checks` 正常预期 **45**、`runs` 6、`unverified` 24、`issues=[]` | `device/system/**`、`checks.json`（人工段后生成） |
| 独立裁判 | **未判**（人工段/成品证据冻结后送判 `judge-s1.md`） | `judge-s1-request.md`（r2 版本）、`judge-s1.md`（待生成） |
| 真机准备物 | **r2 已就绪**：checklist v2.0；6 场景；`device_system_evidence.py` selftest **45 PASS**；`evidence_m8.py`/selftest（待重跑）；judge-v3 r2 段；judge-s1-request；本索引 | 本索引 §3 |
| 未验/缺口 | **24 条**（与 checklist §9、`checks.json.unverified`、后续 `manifest.unverified`、`judge-s1-request.md` §5 同序同标题；r2 标题 5/6/8/9 已更新） | §4、checklist §9 |

## 1 真机轮次（计划；真机后回填实际结果/captured_at）

> **r2 实际进度（2026-12-20）**：`pre` **2/2 PASS**；`d_e/about` **26/26 PASS**；`d_e/export` **11/11 PASS** + `export-pull/export-scan`（files=1 favorites=1 issues=0）+ Files 人工截图已取（`m8-e-files-01/02`）；`d_e/share` **6/6 PASS**（面板截图已取，完整文案待机主确认）；`d_e/deeplink` **自动 4/4 PASS**（Safari 未知 URL → 提示；favorites 已验；其余路由待机主）；`d_w` **4/5 已由 Agent 实测**（add/three_songs/tap_discover/no_app_group；`next_day` 待机主改日期）；`d_i`、`d_c`、`d_n`、`d_e` 人工（share 文案/剩余深链）、`d_m`、`cleanup`、`post` **待机主接手机**（cleanup 自动可随人工段重跑）。下表的“待真机”为 r1 规划表述，r2 状态以本段与 §0 为准；r2 检查映射：D-C `sys.car.bt_resume`（断连续播+重开暂停后蓝牙续播）/`bt_hot`（条件：仅无历史）/`resume_gate`（任意进度记忆重开暂停+蓝牙续播当前，不放热门）；D-N `sys.notify.default_off`（必需；替代 `first_enqueue`）/`allow_fg`/`allow_bg`/`deny_download`/`tap`；条件项 `multi.devices`/`multi.overwrite_keep`/`car.bt_hot`/`intent.fav_empty`。
> 自动场景 = `tools/dev/scenarios/mtc/M8_SYS_*.json`；人工轮 = 操作者按 checklist §4 执行并填 `device/system/manual-report.md`。

| 轮次 | 方式 | 目录 / 场景 | 计划 check（device/system） | 状态 / captured_at / 关键结果 |
|---|---|---|---|---|
| pre | 自动（场景 + 快照） | `pre/`；`M8_SYS_PRE`；`pre/snapshot.json` | `sys.pre.launch`、`sys.pre.baseline` | **r2 PASS**（2/2；clean pre） |
| d_w | 人工 | `d_w/` | `sys.widget.add`、`sys.widget.three_songs`、`sys.widget.next_day`、`sys.widget.tap_discover`、`sys.widget.no_app_group` | **部分 PASS**：add/three_songs/tap_discover/no_app_group 由 Agent 截图/点击实测（`d_w/m8-w-00/01/02/04/05`；2026-12-20 粤语金曲 光辉岁月/海阔天空/喜欢你）；`next_day` 待机主改日期（12-21 影视 OST） |
| d_i | 人工 | `d_i/` | `sys.intent.visible`、`sys.intent.fav`、`sys.intent.fav_empty`（条件）、`sys.intent.recognize`、`sys.intent.search`、`sys.intent.cold_start`、`sys.intent.foreground`、`sys.intent.playing` | 待真机 |
| d_c | 人工（+ 快照交叉） | `d_c/` | `sys.car.bt_resume`（断连续播+重开暂停后蓝牙续播）、`sys.car.bt_hot`（条件：仅无历史）、`sys.car.no_trigger`、`sys.car.playing_untouched`、`sys.car.switch_off`、`sys.car.resume_gate`（<3s/近尾/自然播完→重开暂停+蓝牙续播当前，自然播完 0 秒）、`sys.car.disconnect_pause` | 待人工 |
| d_n | 人工 | `d_n/` | `sys.notify.default_off`（必需；替代 first_enqueue）、`sys.notify.allow_fg`、`sys.notify.allow_bg`、`sys.notify.deny_download`、`sys.notify.tap` | 待人工 |
| d_e/about | 自动 | `d_e/about/`；`M8_SYS_ABOUT` | `sys.about.four_items`、`sys.about.retention`、`sys.about.export_cta`、`sys.about.copyright` | **r2 PASS（26/26）** |
| d_e/export | 自动 + 人工 | `d_e/export/`；`M8_SYS_EXPORT`；`d_e/export-pull/`；`d_e/export-scan.json` | `sys.export.fields`、`sys.export.size_ok`、`sys.export.no_mix_favorites`、`sys.export.ui_result`（自动）；`sys.export.files_visible`、`sys.export.openable`（人工） | **自动 PASS（11/11；scan files=1 favorites=1 issues=0）**；Files 人工截图已取并判 pass（`m8-e-files-01/02`） |
| d_e/share | 自动 + 人工 | `d_e/share/`；`M8_SYS_SHARE` | `sys.share.entry`（自动）；`sys.share.panel`、`sys.share.no_link`（人工） | **自动 PASS（6/6）**；面板截图已取（`m8-share-05-system-sheet.png`）；完整文案待机主确认 |
| d_e/deeplink | 人工触发 + 自动 | `d_e/deeplink/`；`M8_SYS_DEEPLINK`（keep_existing） | `sys.deeplink.unknown_notice`（自动）；`sys.deeplink.discover`、`sys.deeplink.routes`、`sys.deeplink.unknown`（人工） | **自动 PASS 4/4**（Safari 打开 `jzmusic://no-such-target` → 提示可见）；`discover`（Widget 点击=同 URL）与 `unknown` 已验；`favorites` 已验（`m8-dl-favorites.png`）；recognize/downloads/settings/search/player 待机主 |
| d_m | 人工（第二台设备） | `d_m/` | `sys.multi.devices`（条件）、`sys.multi.overwrite_keep`（条件）、`sys.multi.legacy_device`（延后，恒 unverified） | 待真机 |
| cleanup | 自动 + 人工收尾 | `cleanup/`；`M8_SYS_CLEANUP`；`cleanup/clean-cache.json` | `sys.cleanup.actions`（自动）、`sys.cleanup.files_restored`（人工） | 待真机 |
| post | 自动（快照对比） | `post/snapshot.json`；`compare.json` | `sys.post.restored` | 待真机 |

> 自动 `runs`：`pre`、`d_e/about`、`d_e/export`、`d_e/share`、`d_e/deeplink`、`cleanup`（6 个；`checks.json.runs` 全 `verdict=PASS` 才过）。**r2 条件项：`sys.multi.devices`、`sys.multi.overwrite_keep`、`sys.car.bt_hot`、`sys.intent.fav_empty`**（unverified 允许、不入 checks）；延后项：`sys.multi.legacy_device`（恒 unverified）；`sys.notify.default_off` 为必需项。
> 顺序建议：PRE → `d_e/about` → `d_e/export`（+ 拉取/扫描）→ `d_e/share` → 深链人工 + `d_e/deeplink` → cleanup/post；D-W/D-I/D-C/D-N/D-M 人工轮穿插（D-N 下载、D-C 开关改动须在 cleanup 前完成）；详见 checklist §3.3。

## 2 判据对照（S1-1~S1-14 → 证据）

> **r2 状态**：自动侧 = 被验 commit `cdc5bcfc`（本机 25+25 + 1514/0；G28/G29 演练已重跑 HEAD=cdc5bcfc 17.3s；CI run #83 gates/logic/ipa 绿、simulator 待回填）；真机自动轮 pre/about/export/share/deeplink 已过，D-W 部分由 Agent 实测；人工轮待机主。下表 r1 状态/行名保留为历史，r2 变化见 §0/§1 与 checklist v2.0；S1-4/S1-5 已更新为 r2。

| 判据 | 自动侧证据（L/G/U/CI） | 真机侧（`device/system`） | 真机前状态 |
|---|---|---|---|
| S1-1 Widget | `WidgetPoliciesTests`、G28 R3/R4、`check_pbxproj_v3`、CI ipa + `ipa-audit.json`（16/16）、`sys.widget.pool` | `sys.widget.add`、`three_songs`、`next_day`、`tap_discover`、`no_app_group` | 自动侧已过；真机待跑 |
| S1-2 深链 | `AppLinkPolicyTests`、G28 R5、`SystemSurfaceUITests`（demo seam；run #81 8/8）、`sys.deeplink.policy`/`unique` | `sys.deeplink.unknown_notice`（自动）、`sys.deeplink.discover/routes/unknown`、`sys.widget.tap_discover` | 自动侧已过；真机待跑 |
| S1-3 IntentInbox / 3 Intent | `IntentInboxTests`、`LaunchGateTests`（冷启动执行闸 K17）、G28 R1/R2、`SystemSurfaceUITests`（run #81 8/8）、`sys.intent.inbox`/`demo_seam` | `sys.intent.visible/fav/fav_empty/recognize/search/cold_start/foreground/playing` | 自动侧已过；真机待跑 |
| S1-4 车载/记忆（r2） | `CarAudioRulesTests`、`CarAudioCoordinatorTests`、`PlaybackReducerTests`、`PlaybackEngineTests`、`AudioSessionArbiterTests`、G27/G28 R6/G16/G01、`sys.car.rules`/`memory` | `sys.car.bt_resume/bt_hot（条件）/no_trigger/playing_untouched/switch_off/resume_gate/disconnect_pause` | r2 自动侧已过；真机人工待跑 |
| S1-5 通知（r2） | `DownloadNotificationCenterTests`（11）、`DownloadEngineTests`、`DownloadNotificationCopyTests`、`SettingsPoliciesTests`、`sys.notify.center`、`SettingsUITests`（5 开关）、`SystemSurfaceUITests` `openDownloads` | `sys.notify.default_off/allow_fg/allow_bg/deny_download/tap` | r2 自动侧已过；真机人工待跑 |
| S1-6 分享 | `ShareTextTests`、`sys.share.text`、`SystemSurfaceUITests` 入口 | `sys.share.entry`（自动）、`sys.share.panel`、`sys.share.no_link` | 自动侧已过；真机待跑 |
| S1-7 导出诊断 | `DiagnosticsExportBuilderTests`、`DiagnosticsExporterTests`、`sys.export.empty_logs`/`no_backup`、G29/G10/G01/G03、`SettingsUITests` | `sys.export.fields/size_ok/no_mix_favorites/ui_result`（自动）、`sys.export.files_visible/openable`（人工） | 自动侧已过；真机待跑 |
| S1-8 关于页 | `AboutCopyTests`、`sys.about.copy`、`SettingsUITests` 扩展（保留旧断言） | `sys.about.four_items/retention/export_cta/copyright` | 自动侧已过；真机待跑 |
| S1-9 错误文案 | `ErrorCopyAuditTests`、G15、`docs/dev/v3-M8-error-copy-audit.md` | 真机抽看未验（§4-21） | 自动侧已过；真机待跑 |
| S1-10 多人/数据 | G28、`AboutCopyTests`、`sys.multi.no_cloud` | `sys.multi.devices`（条件）、`sys.multi.overwrite_keep`（条件）、`sys.multi.legacy_device`（延后/未验） | 自动侧已过；真机待跑 |
| S1-11 点歌手→搜索 | `SystemSurfaceUITests`/`PlayerUITests`、`sys.search.fr_srch_014` | 真机抽验（§4-20）；与 `sys.intent.search` 共用路由 | 自动侧已过；真机待跑 |
| S1-12 G28/G29 | `gates.txt` 25+25、`g28-g29-system-drill.log`（HEAD=ab0d0f40）、`sys.gates.g28_g29`、`ci.jobs` | 非真机项（不放进 `checks.json`） | 已通过 |
| S1-13 质量门 | `local-verify.txt`、`gates.txt`、`swift-test.txt`、`build/v3-uitest.log`、`ci/*`、`ipa/*`、`ipa-audit.json`、`manifest-pre-device-ab0d0f40.json` | 非真机项 | 已通过（8/8） |
| S1-14 真机前停止线 | 本索引、checklist §7、场景、`device_system_evidence.py --selftest`（44 PASS）、`evidence_m8.py`/selftest（63 PASS）、judge 段/请求、`manifest-pre-device-ab0d0f40.json`（8/8） | 真机成品 `checks.json`/`manifest.json`/`judge-s1.md`（待真机段） | 真机前停止线已达；真机段待跑 |

## 3 证据文件

| 类别 | 路径 | 当前 / 计划 |
|---|---|---|
| 清单 | `docs/dev/v3-M8-S1-device-checklist.md` | **已有（r2 v2.0）**；§7/§8 自动段已回填，人工段待填 |
| 场景 | `tools/dev/scenarios/mtc/M8_SYS_{PRE,ABOUT,EXPORT,SHARE,DEEPLINK,CLEANUP}.json` | **已有**（6 个；ABOUT retention/feedback 滚动校准；JSON 校验通过） |
| 取证工具 | `tools/dev/device_system_evidence.py` | **已有**（`--selftest` **45 PASS**；r2 新检查/缺省归一；只读；无网络） |
| 裁判标准 | `tools/dev/judge-v3.md`「M8 片 1」段 | **已有（r2）**；自动段已回填；人工段待填 |
| 裁判请求 | `evidence/v3-M8/judge-s1-request.md` | **已有（r2，未判）**；自动段/人工段模板 |
| 本索引 | `evidence/v3-M8/S1-EVIDENCE-INDEX.md` | **已有（r2）**；自动段已回填；人工段待填 |
| 证据生成器 | `tools/dev/evidence_m8.py`、`tools/dev/m8_s1_evidence_selftest.py`、`tools/dev/audit_ipa_v3.py` | **已有**（selftest **63 PASS**；IPA 审计 **16/16**） |
| 本机/闸/逻辑 | `local-verify.txt`、`gates.txt`、`swift-test.txt`、`build/a1-drill-result.log` | **r2 已重生成**（1514/0；25+25；pbxproj 124；A-1 待 CI 回填） |
| UI / CI / IPA | `simulator/build/v3-uitest.log`、`ci/{run.json,jobs.json}`、`ipa/`、`ipa-audit.json` | **r2 已通过**（run #83 四绿；UI 115/0/0；IPA `JZ-Music-v2.5.0-cdc5bcf-r83-ios-unsigned.ipa`；审计 16/16，sha256 `330b0091…`） |
| CI 失败 attempt（诚实保留） | `ci/run80-failure/`（run #80：`run.json`/`jobs.json`/`v3-uitest.log`/README） | **已有**（r1 唯一失败 = 既有 Banner 轮播竞态；`ab0d0f40` 测试改单张模式；run #81 四绿；r2 #82 被取代归档 `work/superseded-f20846c4/`） |
| G28/G29 演练 | `g28-g29-system-drill.log` | **r2 已重跑**（HEAD=cdc5bcfc；17.3s；M1–M4 预期红 + 真实仓库 0 命中） |
| 预设备 manifest | `manifest-pre-device-cdc5bcfc.json` | **已有（8/8 无红）**（CI 后生成；r1 `manifest-pre-device-ab0d0f40.json` 仅历史、归档 `work/`） |
| 真机：快照 | `device/system/{pre,post}/snapshot.json`、`d_c/*.json` | pre **已有**（clean）；post 待人工收尾 |
| 真机：场景 | `device/system/{pre,d_e/about,d_e/export,d_e/share,d_e/deeplink,cleanup}/manifest.json` + `*.png` | pre/about/export/share **已有**；deeplink/cleanup 待人工 |
| 真机：导出 | `device/system/d_e/export-pull/{diagnostics-*.json,favorites-*.json}`、`export-pull.json`、`export-scan.json` | **已有**（1 diagnostics + 1 favorites；issues=0） |
| 真机：人工 | `device/system/manual-report.md`（+ `manual-report.json`）；`d_w/d_i/d_c/d_n/d_e/d_m/**` 截图 | **模板已建（36 项 unverified）**；人工段待填 |
| 真机：汇总 | `device/system/checks.json`（`--assemble`）；`compare.json`（可选） | 待人工段（预期 checks 45） |
| 真机：成品 | `evidence/v3-M8/manifest.json`、`judge-s1.md`（FAIL attempt 归档 `judge-s1-attemptN-FAIL.md`） | 待人工段 + 独立裁判 |

## 4 未验清单（**24 条**；与 checklist §9、`checks.json.unverified`、后续 `manifest.unverified`、`judge-s1-request.md` §5 同序同标题）

> 真机前：全部为「待真机 / 未验 / 已登记」；真机后按证据转验（条件/延后项见注）；标题不得改写/调序。

1. **Widget 真机：添加小/中、3 首、跨日、点击落发现页、无 App Group** — 添加小/中组件、小/中各 3 首、跨本地零点/改日期、点击落发现页（冷启动+前台）、无 App Group 正常；真机前全部未验；模拟器无法加主屏 Widget；`ipa` 只证嵌入/版本/审计。
2. **Widget 静态池/组标题/跨时区与系统刷新（L 覆盖池与相邻日）** — 4 组 × 6 首、同日本地稳定、相邻两天不同组、8 天一轮、本地次日 00:00 刷新由 `WidgetPoliciesTests` 覆盖；真机跨时区/刷新延迟/组标题 OCR 未验。
3. **快捷指令真机：Shortcuts 可见、冷启动/前台/播放中三态与落点** — Shortcuts 可见 3 个动作、三态实跑、落点（收藏页并起播/识曲自动开始/搜索已填词出结果）；模拟器只验 `JZ_DEMO_INTENT` 注入路由，不是系统 Shortcuts 调用。
4. **冷启动 Intent 同进程信箱** — `openAppWhenRun` 冷启动时 `perform` 与 App 启动是否同进程保留 `IntentInbox.shared`；推断成立，真机核；若丢需 `NSUserActivity` 兜底（另立）。
5. **车载/记忆真机：任意进度记忆重开暂停+蓝牙续播、断开暂停、正在播不动、反向不触发、开关关；无历史热门（条件）** — 蓝牙音箱/车机：断开→重连续播当前、任意进度记忆（<3s/近尾/自然播完）重开暂停+连蓝牙续播当前（自然播完从 0 秒）、USB/外放/耳机/AirPlay 不触发、正在播不动、开关关不触发、断开暂停；**无历史→热门**在本机不可构造（已有历史且不卸载）→ 条件项 unverified，L 覆盖；全部未验。
6. **车载 K7/路由观察：重开暂停后连蓝牙可收事件（启动混音观察）；App 完全未运行/未打开、启动时已连接不主动触发** — r2 启动时经 `AudioSessionArbiter.activateForRouteObservation()` 建混音观察会话（不占 owner/不播声音/不打断其他 App；真正起播重新配独占），保证重开暂停态下连蓝牙/车机收到 `.newDeviceAvailable`；**App 完全未运行/未打开**时系统可能仍不投递（需先打开一次，与设置说明一致）；启动时已连接不主动触发；真机核。
7. **车载热门失败/离线降级（只记诊断、不造假、无可见提示；假件覆盖）** — 热门加载失败/为空时不造假、不播单曲，只记诊断（`car.autoplay:hot-failed`）；车机场景无可见提示；真机可离线触发，规则由 `CarAudioCoordinatorTests` 假件覆盖。
8. **通知真机：默认关不弹窗、打开开关才请求允许/拒绝、允许前台/后台、拒绝回关+仍完成、点击落下载页** — 默认关首次下载不弹窗/无通知/下载完成；设置页打开开关才请求系统允许/拒绝（仅系统未询问时可观察弹窗；pre 已允许/已拒绝时无法重置，只能经系统设置切换验证）；允许后前台/后台完成通知；拒绝→开关回关+去系统设置提示，下载仍完成；点击落下载页；全部未验；`DownloadNotifierLive` 依赖系统 UN，只能真机。
9. **通知权限已确定无法重置为未询问、勿扰/低电量/通知摘要、重启与系统撤权对账** — 不卸载 App 无法把已确定权限重置为未询问，弹窗路径可能只能记「pre 已确定」；勿扰/低电量/通知摘要对横幅/通知中心的影响、App 开关重启保留与系统撤权后启动 reconcile 回关，单测覆盖中心逻辑（11 条）但真实系统状态切换需真机；真机权限状态切换后需恢复 pre。
10. **导出诊断真机：Files 可见/可打开/字段/<5MB/不混收藏；强制空日志环不可构造（L 覆盖）** — Files App「JZ 音乐 › 诊断」可见/可打开、K9 字段、单份 <5MB、与 `favorites-*.json` 不混、空日志合法（真机无法强制空环；`DiagnosticsExportBuilderTests` 覆盖；`export-scan` 接受 `logs_count==0`）。
11. **关于页四项/留存/导出 CTA 真机截图与版本号联动（本轮不 bump；SettingsUITests 硬编码 2.5.0 (1)）** — 四项/留存/CTA 真机截图与 OCR 核对；版本仍 `2.5.0 (1)`，出包前如 bump 需同步 UI 断言/截图/清单；真机前未验。
12. **分享系统面板：无链接/签名文案与接收方；M8_SYS_SHARE 只保证入口与截图** — `ShareText` 无链接/签名由 L 覆盖；真机系统分享面板实际文案/接收方未验；`M8_SYS_SHARE` 只保证入口、点击与截图；面板为系统 UI，内容由人工核。
13. **G-12 两设备独立（sys.multi.devices）需第二台设备；不可得则登记未验** — 两设备各装、数据互不影响、无账号/云/同步；需第二台物理设备；不可得写 `unverified`（条件项），不得单机冒充/写 pass。
14. **G-12 覆盖升级保留（sys.multi.overwrite_keep）需同签名覆盖安装** — 同 Apple ID/同签名工具覆盖安装（不卸载）后收藏/下载/设置保留；需第二台设备；不可得写 `unverified`（条件项）。
15. **G-12 第二台旧数据升级（FR-MULTI-003，sys.multi.legacy_device）→ M9/未验** — 本片只做通用性静态核对；另一台 v2.4.x 设备旧数据升级留 M9/G-12；manual-report 恒 `unverified`，写 pass 判 issue。
16. **深链全目标真机（favorites/recognize/downloads/settings/search/player/未知/坏 URL）** — Widget 只走 discover；其余目标通过 Safari/Shortcuts 外部 URL 手动验证；`/player` 有当前曲开播放页/无当前曲回发现；未知/坏 URL 提示；冷启动/前台；真机未验。
17. **通知点击以外的深链** — FR-APP-012 的「通知」分支本轮只做下载完成通知点击 → 下载页；其它通知类型/其它深链来源无；未知/坏链接兜底只覆盖本 scheme。
18. **诊断目录与 iCloud 备份（不在 BackupPolicies.excludedDirectories，本片不改）** — 开 iCloud 备份时诊断文件可能随系统备份；本片不改（避免动 M5 已验 FR-SET-010），登记缺口/后续决策。
19. **播放收藏不自动弹播放页（K5 口径）与空收藏只落空态** — K5：落收藏页 + MiniPlayer，不自动打开播放页（旧版会弹）；若产品改口径另立变更；空收藏仅落收藏页空态（`sys.intent.fav_empty` 条件项）。
20. **FR-SRCH-014 点未收录歌手 → 搜索已填词出结果（真机抽验；模拟器/L 覆盖）** — 播放页点「未收录」歌手 → 搜索页已填词并出结果（歌手档）；与搜索 Intent 共用 `submit(keyword:scope:)`；真机抽验未验。
21. **错误文案 20 条评审抽看与真机展示（FR-MULTI-007）** — 20 条审计文档与 `ErrorCopyAuditTests` 为 L 级；真机抽看 20 条展示未验；平台显示名/识曲原因/httpStatus 去术语由单测与 G15 守。
22. **iPad（片 2）与 G-11：FR-IPAD-001~009、PadShell/G-11 未开始** — 本片不改 iPad 壳/布局；片 2 方案见 `work/m8-ipad-recon.md`；G-11 需 iPad 真机，S1 不含/不判。
23. **模拟器/Demo 接缝非真机（JZ_DEMO_INTENT/JZ_DEMO_DEEPLINK 仅 DEBUG；模拟器只证同一 Inbox/路由）** — Demo 开关仅 `#if DEBUG` + `JZ_DEMO=1`，真机 Release 不认、真机证据不得使用；模拟器 UI 不证明系统 Shortcuts/Widget/通知/蓝牙真实链路。
24. **真机成品/独立裁判：真机前只有预设备 manifest；device/system checks/runs、judge-s1.md 下一段** — 真机前 `device/system`、`checks.json`、成品 `manifest.json`、`judge-s1.md` 均不存在；预设备 manifest 仅施工核对；独立裁判未判，不写 PASS。

## 5 回填清单

- [x] **r1 真机前集成（历史，2026-12-19）**：被验 commit `ab0d0f40`；25+25；1495/0；pbxproj 124/3；G28/G29 演练；CI run #81 四绿；UI 115/0/0；IPA + audit 16/16；`manifest-pre-device-ab0d0f40.json` 8/8；旧证据归档 `work/superseded-ab0d0f40/`。
- [x] **r2 自动段（2026-12-20）**：被验 commit `cdc5bcfc`；本机 verify 25+25 + 1514/0；G28 R6 改守 `PlaybackMemoryRules`；CI run #83 gates/logic/ipa 绿（simulator 待回填）；r2 IPA 已签名装机；真机自动轮 pre 2/2、about 26/26、export 11/11 + pull/scan、share 6/6；ABOUT 校准 attempt1–3 归档 `work/`；旧包/过渡包证据归档。
- [ ] **r2 人工段（待机主）**：D-W/D-I/D-C/D-N/D-E 人工/D-M；cleanup/post；`manual-report.md` 36 项；`--assemble` 生成 `checks.json`（预期 45 项）；成品 `manifest.json`；独立裁判 `judge-s1.md`。
- [ ] **r2 证据回填**：`local-verify.txt`/`gates.txt`/`swift-test.txt` 重生成；CI simulator 完成后 `ci/` + UI 日志；`ipa-audit.json` r2；`g28-g29-system-drill.log` r2；`manifest-pre-device-cdc5bcfc.json`；`judge-s1-request.md` r2；本索引 §0/§1/§3 回填；计划/`FR-TRACE` 状态。
- [ ] **真机轮次**：PRE、D-E（about/export+拉取扫描/share/深链）、D-W/D-I/D-C/D-N/D-M 人工轮、cleanup/post；顺序与记录按 checklist §3.3/§4；失败 attempt 归档。
- [ ] **汇总**：`manual-report.md`（36 项）→ `--manual-report`；`--compare-json`；`--assemble` 生成 `checks.json`；确认 `checks` 全 true（正常 49）、`runs` 6 PASS、`issues=[]`、`unverified=24` 同序同标题、`first/last_captured_at ≥ commit_time`。
- [ ] **源码边界**：`git diff --name-only <被验 commit>..HEAD -- ios-v3/ ios/` 为空；证据提交在代码之后。
- [ ] **送判**：回填 `judge-s1-request.md` 真机段 + 本索引 §1/§4 + checklist §8；证据冻结（提交）后送独立裁判 → `judge-s1.md`；FAIL 归档 attempt；**PASS 后才写交付完成**。
- [ ] **收尾文档**：`FR-TRACE` M8-S1 段、计划状态行、架构/需求口径、预设备→成品 manifest 回填；`evidence/v3-M8/` 不覆盖 M7。
