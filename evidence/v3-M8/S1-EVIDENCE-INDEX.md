# M8 片 1（系统面收尾 + 多人）证据索引（**真机前 v1.1 已回填**，2026-12-19；CI run #81 四绿；待真机段；未判）

> **状态：真机前（自动侧已回填；真机段未跑）**。本索引是「真机前停止线」的证据索引：**自动侧已回填**——被验 commit `ab0d0f40`、本机 `verify.sh` 25+25（246.0s）、`swift test` 1495/0/0、G28/G29 演练（17.1s）、CI run **#81** 四 job success、UI **115 / 0 failed / 0 skipped**、IPA `JZ-Music-v2.5.0-ab0d0f4-r81-ios-unsigned.ipa` + `ipa-audit.json` 16/16、`manifest-pre-device-ab0d0f40.json` 8/8；真机轮次（D-W / D-I / D-C / D-N / D-E / D-M / cleanup）、`evidence/v3-M8/device/system/**`、`checks.json`、成品 `manifest.json` 与独立裁判 `judge-s1.md` 仍**待真机段回填**；真机前 `device/system` 不存在、`checks.json` 不存在，**无任何真机证据、未写 PASS**。**CI 过程**：run #80（`863abb7a`）gates/logic/ipa 绿，simulator 唯一失败 = 既有 `DiscoverUITests.testBannerCardOpensNeteasePlaylist` 的 4s 轮播竞态（读到第 1 张、点开 002；产品 Banner 代码零改动；8 条 `SystemSurfaceUITests` 与其余 106 条既有 UI 全过）；`ab0d0f40` 仅把该用例改单张模式（`JZ_DISCOVER_BANNER_SINGLE=1`；三卡轮播/页码仍由 `testBannerAutoAdvancesAndSingleStays` 覆盖）→ run #81 四绿；失败原始证据保留在 `evidence/v3-M8/ci/run80-failure/`。
> **真机前已就绪（本线，sys-evidence）**：`docs/dev/v3-M8-S1-device-checklist.md` v1.0（50 checks = 14 自动 + 36 人工；24 条 unverified）；6 个 `tools/dev/scenarios/mtc/M8_SYS_{PRE,ABOUT,EXPORT,SHARE,DEEPLINK,CLEANUP}.json`（`py -3.14 -m json.tool` 全过；场景↔step 映射自测对齐）；`tools/dev/device_system_evidence.py`（`--selftest` **44 PASS / 0 FAIL**，实跑）；`tools/dev/judge-v3.md`「M8 片 1」段（自动侧已回填；真机段待回填）；`evidence/v3-M8/judge-s1-request.md`（真机前版本，未判）；本索引。
> **自动侧已回填（2026-12-19 20:45，lead）**：被验 commit `ab0d0f40`；`local-verify.txt`（25+25，246.0s）；`gates.txt`（25+25，246.0s；pbxproj 124/3）；`swift-test.txt`（1495/0/0）；`build/v3-uitest.log`（115/0/0；`SystemSurfaceUITests` 8/8、`SettingsUITests` 11/11）；`ci/`（run #81 四 job success）；`ipa/` + `ipa-audit.json`（16/16）；`g28-g29-system-drill.log`（HEAD=ab0d0f40，17.1s）；`manifest-pre-device-ab0d0f40.json`（8/8）；`evidence_m8.py`/selftest（63 PASS）。**真机槽仍待真机段。**
> **被验代码**：`ab0d0f40`（`ab0d0f407b3159ae8194c597f6ae4379ed61f029`；`commit_time = 2026-12-19T19:00:55+08:00`；分支 `v3/m5-library`）；真机后/送判前 `git diff --name-only ab0d0f40..HEAD -- ios-v3/ ios/` 必须为空（证据/文档提交在其后）。
> **证据目录**：真机段 `evidence/v3-M8/device/system/{pre,d_e/{about,export,share,deeplink},d_w,d_i,d_c,d_n,d_m,cleanup,post}/`、`d_e/export-pull/`、`d_e/export-scan.json`、`manual-report.md`、`checks.json`（真机段生成）；自动侧 `evidence/v3-M8/{local-verify.txt,gates.txt,swift-test.txt,g28-g29-system-drill.log,ipa-audit.json,manifest-pre-device-ab0d0f40.json,ci/,ipa/,simulator/}` 已生成。

## 0 一页状态与未验项

| 项 | 状态 | 证据 |
|---|---|---|
| 本机判据 / 闸 / 基线 | **已通过（2026-12-19）**：`verify.sh` 全绿 = 25 闸 + 25 考试（246.0s）+ `swift test` **1495 / 0 failures / 0 skip**（基线 1495）+ pbxproj 124 对象 / 3 target；旧线冻结（`ios/` 无改动） | `local-verify.txt`、`gates.txt`、`swift-test.txt` |
| G28/G29 | **已通过**：真实仓库 0 命中 + 考试（101 红 10 绿 / 60 红 8 绿）+ 演练 M1–M4 预期红 + 通过行（HEAD=ab0d0f40，17.1s） | `gates.txt`、`g28-g29-system-drill.log` |
| CI 四 job | **已通过**：run **#81**（id `50479271587`，attempt 1，head `ab0d0f40`）四 job success；UI **115 / 0 failed / 0 skipped**；IPA `JZ-Music-v2.5.0-ab0d0f4-r81-ios-unsigned.ipa` + `ipa-audit.json` 16/16 | `ci/{run.json,jobs.json}`、`simulator/build/v3-uitest.log`、`ipa/`、`ipa-audit.json` |
| 预设备 manifest | **已生成**：`manifest-pre-device-ab0d0f40.json` **8/8 无红**（仅施工核对，不用于判决） | `manifest-pre-device-ab0d0f40.json` |
| 真机 `device/system` | **未跑**（真机前不存在；计划 `checks` 正常 49 项、`runs` 6 自动场景、`unverified` 24 条、`issues=[]`） | `device/system/**`、`checks.json`（真机段生成） |
| 独立裁判 | **未判**（未写 PASS；真机段证据冻结后送判 `judge-s1.md`） | `judge-s1-request.md`（真机前 v0.2）、`judge-s1.md`（待真机段生成） |
| 真机前就绪物 | **已就绪**：checklist v1.0；6 场景；`device_system_evidence.py` selftest 44 PASS；`evidence_m8.py`/selftest 63 PASS；`manifest-pre-device-ab0d0f40.json` 8/8；`ipa-audit.json` 16/16；judge-v3 M8-S1 段；judge-s1-request；本索引 | 本索引 §3 |
| 未验/缺口 | **24 条**（与 checklist §9、`checks.json.unverified`、后续 `manifest.unverified`、`judge-s1-request.md` §5 同序同标题） | §4、checklist §9 |

## 1 真机轮次（计划；真机后回填实际结果/captured_at）

> 自动场景 = `tools/dev/scenarios/mtc/M8_SYS_*.json`；人工轮 = 操作者按 checklist §4 执行并填 `device/system/manual-report.md`；**真机前均为“待真机”**。

| 轮次 | 方式 | 目录 / 场景 | 计划 check（device/system） | 状态 / captured_at / 关键结果 |
|---|---|---|---|---|
| pre | 自动（场景 + 快照） | `pre/`；`M8_SYS_PRE`；`pre/snapshot.json` | `sys.pre.launch`、`sys.pre.baseline` | 待真机 |
| d_w | 人工 | `d_w/` | `sys.widget.add`、`sys.widget.three_songs`、`sys.widget.next_day`、`sys.widget.tap_discover`、`sys.widget.no_app_group` | 待真机 |
| d_i | 人工 | `d_i/` | `sys.intent.visible`、`sys.intent.fav`、`sys.intent.fav_empty`（条件）、`sys.intent.recognize`、`sys.intent.search`、`sys.intent.cold_start`、`sys.intent.foreground`、`sys.intent.playing` | 待真机 |
| d_c | 人工（+ 快照交叉） | `d_c/` | `sys.car.bt_resume`、`sys.car.bt_hot`、`sys.car.no_trigger`、`sys.car.playing_untouched`、`sys.car.switch_off`、`sys.car.resume_gate`、`sys.car.disconnect_pause` | 待真机 |
| d_n | 人工 | `d_n/` | `sys.notify.first_enqueue`（条件）、`sys.notify.allow_fg`、`sys.notify.allow_bg`、`sys.notify.deny_download`、`sys.notify.tap` | 待真机 |
| d_e/about | 自动 | `d_e/about/`；`M8_SYS_ABOUT` | `sys.about.four_items`、`sys.about.retention`、`sys.about.export_cta`、`sys.about.copyright` | 待真机 |
| d_e/export | 自动 + 人工 | `d_e/export/`；`M8_SYS_EXPORT`；`d_e/export-pull/`；`d_e/export-scan.json` | `sys.export.fields`、`sys.export.size_ok`、`sys.export.no_mix_favorites`、`sys.export.ui_result`（自动）；`sys.export.files_visible`、`sys.export.openable`（人工） | 待真机 |
| d_e/share | 自动 + 人工 | `d_e/share/`；`M8_SYS_SHARE` | `sys.share.entry`（自动）；`sys.share.panel`、`sys.share.no_link`（人工） | 待真机 |
| d_e/deeplink | 人工触发 + 自动 | `d_e/deeplink/`；`M8_SYS_DEEPLINK`（keep_existing） | `sys.deeplink.unknown_notice`（自动）；`sys.deeplink.discover`、`sys.deeplink.routes`、`sys.deeplink.unknown`（人工） | 待真机 |
| d_m | 人工（第二台设备） | `d_m/` | `sys.multi.devices`（条件）、`sys.multi.overwrite_keep`（条件）、`sys.multi.legacy_device`（延后，恒 unverified） | 待真机 |
| cleanup | 自动 + 人工收尾 | `cleanup/`；`M8_SYS_CLEANUP`；`cleanup/clean-cache.json` | `sys.cleanup.actions`（自动）、`sys.cleanup.files_restored`（人工） | 待真机 |
| post | 自动（快照对比） | `post/snapshot.json`；`compare.json` | `sys.post.restored` | 待真机 |

> 自动 `runs`：`pre`、`d_e/about`、`d_e/export`、`d_e/share`、`d_e/deeplink`、`cleanup`（6 个；`checks.json.runs` 全 `verdict=PASS` 才过）。条件项：`sys.multi.devices`、`sys.multi.overwrite_keep`、`sys.notify.first_enqueue`、`sys.intent.fav_empty`（unverified 允许、不入 checks）；延后项：`sys.multi.legacy_device`（恒 unverified）。
> 顺序建议：PRE → `d_e/about` → `d_e/export`（+ 拉取/扫描）→ `d_e/share` → 深链人工 + `d_e/deeplink` → cleanup/post；D-W/D-I/D-C/D-N/D-M 人工轮穿插（D-N 下载、D-C 开关改动须在 cleanup 前完成）；详见 checklist §3.3。

## 2 判据对照（S1-1~S1-14 → 证据）

> 真机前状态 = 「自动侧已过（被验 commit ab0d0f40；CI run #81 四绿）；真机侧未跑」。真机后逐条回填 manifest 字段与 `checks.json` 的 check 结果。

| 判据 | 自动侧证据（L/G/U/CI） | 真机侧（`device/system`） | 真机前状态 |
|---|---|---|---|
| S1-1 Widget | `WidgetPoliciesTests`、G28 R3/R4、`check_pbxproj_v3`、CI ipa + `ipa-audit.json`（16/16）、`sys.widget.pool` | `sys.widget.add`、`three_songs`、`next_day`、`tap_discover`、`no_app_group` | 自动侧已过；真机待跑 |
| S1-2 深链 | `AppLinkPolicyTests`、G28 R5、`SystemSurfaceUITests`（demo seam；run #81 8/8）、`sys.deeplink.policy`/`unique` | `sys.deeplink.unknown_notice`（自动）、`sys.deeplink.discover/routes/unknown`、`sys.widget.tap_discover` | 自动侧已过；真机待跑 |
| S1-3 IntentInbox / 3 Intent | `IntentInboxTests`、`LaunchGateTests`（冷启动执行闸 K17）、G28 R1/R2、`SystemSurfaceUITests`（run #81 8/8）、`sys.intent.inbox`/`demo_seam` | `sys.intent.visible/fav/fav_empty/recognize/search/cold_start/foreground/playing` | 自动侧已过；真机待跑 |
| S1-4 车载 | `CarAudioRulesTests`、`CarAudioCoordinatorTests`、G27/G28 R6/G16/G01、`sys.car.rules` | `sys.car.bt_resume/bt_hot/no_trigger/playing_untouched/switch_off/resume_gate/disconnect_pause` | 自动侧已过；真机待跑 |
| S1-5 通知 | `DownloadEngineTests`（prepare/拒绝不挡）、`sys.notify.prepare`、`SystemSurfaceUITests` `openDownloads` | `sys.notify.first_enqueue/allow_fg/allow_bg/deny_download/tap` | 自动侧已过；真机待跑 |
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
| 清单 | `docs/dev/v3-M8-S1-device-checklist.md` | **已有**（v1.0；§7 真机前停止线已回填；§8 真机段待回填） |
| 场景 | `tools/dev/scenarios/mtc/M8_SYS_{PRE,ABOUT,EXPORT,SHARE,DEEPLINK,CLEANUP}.json` | **已有**（6 个；JSON 校验通过） |
| 取证工具 | `tools/dev/device_system_evidence.py` | **已有**（`--selftest` 44 PASS；只读；无网络） |
| 裁判标准 | `tools/dev/judge-v3.md`「M8 片 1」段 | **已有**（自动侧已回填；真机段待回填） |
| 裁判请求 | `evidence/v3-M8/judge-s1-request.md` | **已有**（真机前 v0.2：自动侧已回填；真机段待回填） |
| 本索引 | `evidence/v3-M8/S1-EVIDENCE-INDEX.md` | **已有**（真机前 v1.1：自动侧已回填；§1/§4 真机段待回填） |
| 证据生成器 | `tools/dev/evidence_m8.py`、`tools/dev/m8_s1_evidence_selftest.py`、`tools/dev/audit_ipa_v3.py` | **已有**（selftest 63 PASS；IPA 审计 16/16） |
| 本机/闸/逻辑 | `local-verify.txt`、`gates.txt`、`swift-test.txt`、`build/a1-drill-result.log` | **已有**（1495/0；25+25；pbxproj 124） |
| UI / CI / IPA | `simulator/build/v3-uitest.log`、`ci/{run.json,jobs.json}`、`ipa/`、`ipa-audit.json` | **已有**（run #81；UI 115/0/0；IPA `JZ-Music-v2.5.0-ab0d0f4-r81-ios-unsigned.ipa`；审计 16/16） |
| CI 失败 attempt（诚实保留） | `ci/run80-failure/`（run #80：`run.json`/`jobs.json`/`v3-uitest.log`/README） | **已有**（唯一失败 = 既有 Banner 轮播竞态；`ab0d0f40` 测试改单张模式；run #81 四绿） |
| G28/G29 演练 | `g28-g29-system-drill.log` | **已有**（HEAD=ab0d0f40；17.1s） |
| 预设备 manifest | `manifest-pre-device-ab0d0f40.json` | **已有**（8/8 无红；仅施工核对） |
| 真机：快照 | `device/system/{pre,post}/snapshot.json`、`d_c/*.json` | 待真机 |
| 真机：场景 | `device/system/{pre,d_e/about,d_e/export,d_e/share,d_e/deeplink,cleanup}/manifest.json` + `*.png` | 待真机 |
| 真机：导出 | `device/system/d_e/export-pull/{diagnostics-*.json,favorites-*.json}`、`export-pull.json`、`export-scan.json` | 待真机 |
| 真机：人工 | `device/system/manual-report.md`（+ `manual-report.json`）；`d_w/d_i/d_c/d_n/d_e/d_m/**` 截图 | 待真机 |
| 真机：汇总 | `device/system/checks.json`（`--assemble`）；`compare.json`（可选） | 待真机（真机前不存在） |
| 真机：成品 | `evidence/v3-M8/manifest.json`、`judge-s1.md`（FAIL attempt 归档 `judge-s1-attemptN-FAIL.md`） | 待真机段 + 独立裁判 |

## 4 未验清单（**24 条**；与 checklist §9、`checks.json.unverified`、后续 `manifest.unverified`、`judge-s1-request.md` §5 同序同标题）

> 真机前：全部为「待真机 / 未验 / 已登记」；真机后按证据转验（条件/延后项见注）；标题不得改写/调序。

1. **Widget 真机：添加小/中、3 首、跨日、点击落发现页、无 App Group** — 添加小/中组件、小/中各 3 首、跨本地零点/改日期、点击落发现页（冷启动+前台）、无 App Group 正常；真机前全部未验；模拟器无法加主屏 Widget；`ipa` 只证嵌入/版本/审计。
2. **Widget 静态池/组标题/跨时区与系统刷新（L 覆盖池与相邻日）** — 4 组 × 6 首、同日本地稳定、相邻两天不同组、8 天一轮、本地次日 00:00 刷新由 `WidgetPoliciesTests` 覆盖；真机跨时区/刷新延迟/组标题 OCR 未验。
3. **快捷指令真机：Shortcuts 可见、冷启动/前台/播放中三态与落点** — Shortcuts 可见 3 个动作、三态实跑、落点（收藏页并起播/识曲自动开始/搜索已填词出结果）；模拟器只验 `JZ_DEMO_INTENT` 注入路由，不是系统 Shortcuts 调用。
4. **冷启动 Intent 同进程信箱** — `openAppWhenRun` 冷启动时 `perform` 与 App 启动是否同进程保留 `IntentInbox.shared`；推断成立，真机核；若丢需 `NSUserActivity` 兜底（另立）。
5. **车载真机：蓝牙/车机续播/热门、反向不触发、正在播不动、开关关、断开暂停** — 蓝牙音箱/车机连接触发续播/热门、USB/外放/耳机/AirPlay 不触发、正在播不动、开关关、无快照热门、<3s/余<8s/自然播完不续、断开暂停；全部未验。
6. **车载 K7 缺口：App 存活但从未播放时 .newDeviceAvailable 是否到达；启动时已连接不主动触发** — 只在 acquire 时激活会话，App 存活但从未播放/会话未激活时可能收不到事件；K7 已登记，真机核；不够再评估被动监听会话（另立 ADR）。
7. **车载热门失败/离线降级（只记诊断、不造假、无可见提示；假件覆盖）** — 热门加载失败/为空时不造假、不播单曲，只记诊断（`car.autoplay:hot-failed`）；车机场景无可见提示；真机可离线触发，规则由 `CarAudioCoordinatorTests` 假件覆盖。
8. **通知真机：首次入队权限、允许前台/后台、拒绝仍完成、前台横幅、点击落下载页** — 首次入队权限弹窗（仅 pre `.notDetermined` 可观察）、允许后前台/后台完成通知、拒绝后下载仍完成、前台横幅、点击落下载页；全部未验；无通知权限的模拟器/恢复场景未验。
9. **通知权限恢复/模拟器场景与 DownloadNotifierLive 无单测** — 权限被拒后再恢复、低电量/通知摘要/勿扰、模拟器/恢复场景未验；`DownloadNotifierLive` 无单测（引擎级 fake 覆盖拒绝不挡下载）；真机权限切换后恢复 pre。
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

- [x] **真机前集成（已完成 2026-12-19）**：被验 commit `ab0d0f40`；25+25；1495/0；pbxproj 124/3；G28/G29 演练；CI run #81 四绿；UI 115/0/0；IPA + audit 16/16；`manifest-pre-device-ab0d0f40.json` 8/8；计划状态/`FR-TRACE`/架构/需求回填；§7 停止线填完。原清单：被验 commit + `verify.sh`（25+25、`swift test` 新基线 0 skip、pbxproj）→ `local-verify.txt`/`gates.txt`/`swift-test.txt`；CI 四 job 全绿 → `ci/`、`simulator/build/v3-uitest.log`、`ipa/`；`g28-g29-system-drill.log`；`evidence_m8.py` + `m8_s1_evidence_selftest.py`；预设备 `manifest-pre-device-<sha>.json` 无红；计划状态/`FR-TRACE`/架构/需求回填；§7 停止线填完。
- [ ] **真机准备**：`device_system_evidence.py --selftest`（44 PASS）复核；场景 JSON 校验；按 §2 准备基线（pre 目标状态、通知权限状态、蓝牙/日期/第二台设备/Files）。
- [ ] **真机轮次**：PRE、D-E（about/export+拉取扫描/share/深链）、D-W/D-I/D-C/D-N/D-M 人工轮、cleanup/post；顺序与记录按 checklist §3.3/§4；失败 attempt 归档。
- [ ] **汇总**：`manual-report.md`（36 项）→ `--manual-report`；`--compare-json`；`--assemble` 生成 `checks.json`；确认 `checks` 全 true（正常 49）、`runs` 6 PASS、`issues=[]`、`unverified=24` 同序同标题、`first/last_captured_at ≥ commit_time`。
- [ ] **源码边界**：`git diff --name-only <被验 commit>..HEAD -- ios-v3/ ios/` 为空；证据提交在代码之后。
- [ ] **送判**：回填 `judge-s1-request.md` 真机段 + 本索引 §1/§4 + checklist §8；证据冻结（提交）后送独立裁判 → `judge-s1.md`；FAIL 归档 attempt；**PASS 后才写交付完成**。
- [ ] **收尾文档**：`FR-TRACE` M8-S1 段、计划状态行、架构/需求口径、预设备→成品 manifest 回填；`evidence/v3-M8/` 不覆盖 M7。
