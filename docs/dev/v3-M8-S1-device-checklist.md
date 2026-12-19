# M8 片 1（系统面收尾 + 多人）真机走查清单（Widget / 快捷指令 / 车载 / 通知 / 导出诊断 / 关于页 / 分享 / 深链 / G-12 / cleanup）

> **真机段状态（r2 自动段已跑、人工段待机主；旧包 `ab0d0f40` 轮次作废）**：**r2 清单 v2.0（2026-12-20）**。r2 按老板批准的新口径修订：① 播放记忆/车载：只要起播过就记住；重开恢复为**暂停态、不自动播**；自然播完/末尾从 0 秒开始；连蓝牙有当前曲续播当前、无当前曲有记忆恢复并续播、**只有无任何有效记忆才放热门**（退役 3s/8s 门槛）；**K7 r2 启动混音路由观察**（不占 owner/不播声音/不自动播/不打断其他 App）；② 下载完成通知：设置页「下载完成通知」开关，**默认关**；首次安装/首次下载/完成都不弹权限；**只有打开开关才请求系统允许/拒绝**；拒绝回关+提示去系统设置；关闭不撤销授权；下载照常完成。需求 `docs/requirements/2026-12-20-M8-S1r2-播放记忆与通知开关变更.md`；计划 §0.2 K6-r2/K8-r2。
> **旧轮次/过渡包**：r1（被验 commit `ab0d0f40`，CI #81，旧证据）归档 `work/superseded-ab0d0f40/`；过渡包 `f20846c4`（CI #82，含 r2 但缺 K7 路由观察）归档 `work/superseded-f20846c4/`，**不得与新包证据混用**；r2 最终被验 commit **`cdc5bcfc`**（`commit_time` 以 `git show` 为准）、CI run **#83**（gates/logic/ipa 绿，simulator 待回填）、IPA `JZ-Music-v2.5.0-cdc5bcf-r83-ios-unsigned.ipa`（5,201,958 bytes；已签名覆盖安装；`ipa-audit.json` 16/16）。本清单仍是 **50 项 `sys.*` check**（14 自动 + 36 人工；1 项恒延后、4 项条件：`sys.multi.devices`、`sys.multi.overwrite_keep`、`sys.car.bt_hot`、`sys.intent.fav_empty`）+ **24 条 `unverified`**；r2 新增/改义：`sys.car.resume_gate`（改为「任意进度记忆重开暂停+蓝牙续播当前，不放热门」）、`sys.car.bt_resume`（扩为「断连续播 + 重开暂停后蓝牙续播」）、`sys.car.bt_hot`（改为「仅无历史放热门」条件项）、`sys.notify.default_off`（替代 `sys.notify.first_enqueue`，默认关不弹窗）。正常完成时 `checks.json.checks` = **45 项**（50 − 1 延后 − 4 条件未验；条件项若实际 pass 则相应 +1）。**自动段已跑**：PRE 2/2、ABOUT 26/26、EXPORT 11/11 + pull/scan、SHARE 6/6；人工段待机主（见 §4/§8）。
> **状态**：r2 清单 v2.0（2026-12-20；真机前定稿，不跑真机、不联网、不写设备）。对应工具：`tools/dev/device_system_evidence.py`（`--selftest` **45 PASS**）；6 个场景 `tools/dev/scenarios/mtc/M8_SYS_{PRE,ABOUT,EXPORT,SHARE,DEEPLINK,CLEANUP}.json`；汇总产物 `evidence/v3-M8/device/system/checks.json`（真机段由 `--assemble` 生成，schema 见 §5.3）；`evidence/v3-M8/S1-EVIDENCE-INDEX.md`、`evidence/v3-M8/judge-s1-request.md`、`tools/dev/judge-v3.md`「M8 片 1」段、`evidence/v3-M8/ipa-audit.json`。**自动侧已更新（r2）：本机 `verify.sh` = 25 闸 + 25 考试 + `swift test` 1514/0；CI run #83 四绿/UI 计数/新 IPA/`ipa-audit` 以本条回填为准**。
> **目标**：按 `docs/dev/v3-M8-plan.md` §1 S1-1~S1-14，用一台真机（第二台设备用于 G-12）把系统面与多人规则逐条取证：Widget（FR-SYS-003）、3 个快捷指令（FR-SYS-004 / FR-APP-012）、车载自动播放（FR-SYS-005 / FR-SET-009）、下载完成通知（FR-SYS-006 / FR-APP-012）、导出诊断（FR-MULTI-004 / FR-DATA-007）、关于页四项与留存（FR-MULTI-002/006、FR-SET-011）、分享（FR-SYS-008 / FR-PLAY-016）、深链兜底、G-12 多人/数据（FR-MULTI-001/002/003/005）、`FR-SRCH-014` 程序化搜索抽验；相邻面：收藏/播放/搜索/下载/设置/识曲/心动/助眠回归。
> **真机**：iPhone 15（iOS 27.2.1；沿用 M7 设备）；G-12 第二台设备（iPhone 或 iPad，独立安装；**若不可得 → `sys.multi.devices` / `sys.multi.overwrite_keep` 在 manual-report 写 `unverified`，不得写 pass**）。被验包 = **被验 commit `f20846c4` 的 CI 未签名包 `JZ-Music-v2.5.0-f20846c-r82-ios-unsigned.ipa`**（`tools/dev/ci_fetch_v3.py --sha f20846c4 --round v3-M8 --require-success` → 全能签签名 → **覆盖安装，保留旧数据，不卸载**；以 CI 实际产物名为准，见 §7/§8）。
> **设备操作串行**：全部 `--lease lead-mtc`；同一时间只跑一个 `mtc_runner`；除本清单明确写「keep_existing / 不杀 App」的衔接段（`M8_SYS_DEEPLINK`、轮次间手动作业）外，每轮先 `device_kill_app.py`。
> **证据目录**：`evidence/v3-M8/device/system/<轮>/`（下表轮次名即目录名；D-E 下分 `about/export/share/deeplink`）；人工报告统一 `evidence/v3-M8/device/system/manual-report.md`；自动轮清单 `.../checks.json`；导出诊断拉取 `d_e/export-pull/` + 扫描 `d_e/export-scan.json`；pre/post 快照 `pre/snapshot.json`、`post/snapshot.json`。**r2 只使用新 `device/system`（旧证据在 `work/superseded-ab0d0f40/`，不混入）**；不覆盖 `evidence/v3-M7/`；不在 `evidence/v3-M8/` 写 `manifest*.json`（由 `sys-manifest`/lead 生成）。
> **时间链铁律**：代码 commit/push → CI 四 job 绿 → 取包签名装真机 → 跑轮次；**所有轮次/快照/导出扫描/人工报告的 `captured_at` 与截图 mtime 必须 ≥ 被验代码 `git.commit_time`**；`evidence_m8.py` 的时间顺序铁律强制（早于 commit → 红）；证据提交在代码之后；被验 commit 之后 `git diff --name-only <commit>..HEAD -- ios-v3/ ios/` 必须为空。
> **真机 vs 模拟器分工**：真机按本清单（主屏 Widget、Shortcuts 实跑、真实蓝牙/车机、系统通知权限/横幅/点击、Files App、G-12 两设备）。模拟器 UI 只证 `JZ_DEMO_INTENT` / `JZ_DEMO_DEEPLINK` 注入同一 Inbox/路由（**不是**系统 Shortcuts / Widget / 通知 / 蓝牙链路）；`JZ_DEMO*` 仅 `#if DEBUG`，真机 Release 包不认、**真机证据不得使用 demo 开关**。
> **请求预算（红线）**：沿用 M7——顺序执行、不并发、不重试刷成功；遇 429/403/验证码/风控立即停并如实记录，不换方法重试；本片不探源、不做 U13 探针；听歌识曲 Intent 只验「自动开始」不要求命中，触发通道请求 **≤3 次**；下载仅 N 轮所需（约 2–3 首，标准音质），清理时删除；r2 的 D-C 记忆子例/热门最多多 3 次取流，整片估算 **约 15–35 轮**，上限仍 **≤60 轮**（含重跑余量）；无历史热门不强求（本机不可构造）。

## 0 依据与口径（施工/取证唯一来源）

| 类别 | 文件 | 本清单采用的口径 |
|---|---|---|
| 计划 | `docs/dev/v3-M8-plan.md` §0.1 K1–K17、**§0.2 K6-r2/K8-r2**、§1 S1-1~S1-14、§2 契约、§4 G28/G29、§6 诚实缺口、§7 停止线、§9 锚点 | 唯一口径；K1–K17 为 r1 冻结契约，**K6/K8 由 r2 覆盖（§0.2）**；K17 为 2026-12-19 补记 |
| 需求 | `docs/requirements/2026-12-12-iOS重写-需求文档.md` §5.15/§5.17/§5.18、§9 D-19/D-23、§10.1 G-11/G-12 与 **2026-12-20 补记**；`docs/requirements/2026-12-20-M8-S1r2-播放记忆与通知开关变更.md`；FR-APP-008、FR-PLAY-012、FR-DL-005、FR-SET-006、FR-APP-012、FR-SYS-003~008、FR-MULTI-001~007、FR-DATA-007、FR-SET-009/010/011、FR-PLAY-016、FR-SRCH-014 | 判据原文（r2 以新补记为准） |
| 侦察 | `work/m8-sys-recon.md`（§2.7 通知/分享、§4 坑）、`work/m8-spec-recon.md`（§1 矩阵）、`work/m8-infra-recon.md` §4（证据/清单/CI） | 取证边界、CI 口径 |
| M7 范例 | `docs/dev/v3-M7-S3-device-checklist.md`、`evidence/v3-M7/{judge-s3-request,S3-EVIDENCE-INDEX}.md`、`tools/dev/mtc_runner.py`、`tools/dev/device_sleep_evidence.py`、`tools/dev/scenarios/mtc/M7_SLEEP_*.json` | 格式/轮次/手工报告/时间链/自测风格 |
| 落码事实（r2 已对齐） | `JZCore/AboutCopy.swift`、`JZCore/AppLink.swift`、`JZCore/DownloadNotificationCopy.swift`（r2）、`JZCore/{PlaybackRules,PlaybackReducer}.swift`（r2）、`JZCore/Policies/{WidgetPolicies,ExportPolicies,CarAudioPolicies,PlaybackPolicies,SettingsPolicies}.swift`、`JZCore/FailureCopy.swift`、`JZDomain/Settings/DiagnosticsExport{Models,Builder,Exporter}.swift`、`JZDomain/Audio/CarAudioCoordinator.swift`（r2 restore+play）、`JZDomain/Playback/PlaybackEngine.swift`（r2 快照/暂停恢复）、`JZDomain/Download/{DownloadPorts,DownloadEngine,DownloadNotificationCenter}.swift`（r2）、`JZAudio/{AudioSessionObserver,DownloadNotifierLive,DownloadNotificationPermissionLive,DemoPorts}.swift`（r2）、`JZPlatform/DeviceInfoLive.swift`、`JZFeatures/Shell/{AppIntentRouter,RootShellView}.swift`、`JZFeatures/Settings/{AboutScreen,SettingsModel,SettingsSectionDownloadsData}.swift`、`JZFeatures/FeatureFactory.swift`、`App/{JZIntents,AppDelegate,JZMusicApp,AppContainer}.swift`、`ios-v3/App/Resources/Info.plist`、`ios-v3/Widget/JZWidgets.swift`、`project.pbxproj`、`UITests/SettingsUITests.swift` | 文案/标识/坐标/诊断事件；被验 commit 落码与本节如有差异，以被验 commit 为准并回报 lead，**不改判据语义** |

**本片硬口径（与计划一致，不重复解释）**：
1. **Widget** 静态池 4 组 × 6 首（华语经典/粤语金曲/影视 OST/欧美热单；共 24 首）；按**本地日**取 3 首（同日本地稳定、相邻两天必不同组、8 天一轮）；小/中尺寸都只显示 3 首；整块点击 → `jzmusic://discover` → **发现页根部**（不自动播放、不弹播放页）；**无 App Group**；池只在 `JZCore/Policies/WidgetPolicies.swift`，不进发现页、不复活 `DiscoverCatalog`。真机执行日可复算当日组：**2026-12-19 → 华语经典 / 晴天·七里香·青花瓷；2026-12-20 → 粤语金曲 / 光辉岁月·海阔天空·喜欢你；2026-12-21 → 影视 OST / 体面·大鱼·凉凉；2026-12-22 → 欧美热单 / Shape of You·Perfect·See You Again；2026-12-23 → 华语经典 / 稻香·演员·后来**（以实际执行日为准；L 测试覆盖相邻日/8 天轮换）。
2. **快捷指令**：`openAppWhenRun = true`；Intent 只 `IntentInbox.shared.post(...)`；回前台由 `AppIntentRouter` 统一消费。① 播放我的收藏：收藏非空 → 收藏页 + 整列随机起播（**不自动打开播放页**，MiniPlayer 可见）；空 → 只落收藏页空态（不播、不造假）；② 听歌识曲：落识曲页 + 自动开始（busy 忽略）；③ 搜索歌曲：落搜索页已填词并出结果（trim 空不动作）。**冷启动时只验证落点/起播/自动开始/结果，不要求识别命中**。
3. **车载 r2**：`AudioRoute.isCarLike` = 车机 + 蓝牙（USB/外放/耳机/AirPlay/unknown 不触发）；开关关 → 不触发；resolving/loading/playing → 不动；已有当前曲（含暂停/失败/重开恢复的暂停曲）→ 续/重试当前曲（`.playCurrent`）；无当前曲 + 有效记忆（`PlaybackMemoryRules.isRestorable`：队列非空且下标合法，任意进度/自然播完都算）→ `.restore` 后立即 `.command(.play)` 续播；**只有无有效记忆（首次/清空）才 `.playHot`**（`loadChartSongs(force:false)` → 整列）；热门失败/空 → 只记诊断，不造假。只响应**新设备接入**（`.newDeviceAvailable`）；App 启动时已连接不主动触发（设置页说明「App 被系统杀掉后需先打开一次」）；断开（`routeLost`）暂停为既有行为。
3b. **路由观察 r2（K7）**：App 启动时由 `AppContainer.startCarAudio()` 经 `AudioSessionArbiter.activateForRouteObservation()` 在 `AudioSessionLive` 建一个 `.playback + [.mixWithOthers]` 混音观察会话（不占 owner、不播声音、不自动播、不打断其他 App；播放/助眠/采集结束 `deactivate` 仍保留；真正起播重新配独占）。目的：重开停在暂停态时连蓝牙/车机也能收到 `.newDeviceAvailable` 并续播；App 完全未运行/未打开时可能仍收不到（需先打开一次，设置说明保留）。
4. **通知 r2**：设置页「下载完成通知」开关，**默认关**；首次安装/首次下载/下载完成都不自动请求权限；**只有把开关打开**且系统未询问时弹一次允许/拒绝；允许 → 开关开并持久化，完成通知按 `deliveringEnabled`（设置开 && 系统授权）发送；拒绝 → 开关回关 + 提示去系统设置，不重复请求；关闭开关只停发通知、不撤销系统授权；重新打开已授权不弹窗；系统已拒绝时打开只回关+提示；启动对账发现权限被撤 → 回关（不请求）。`AppDelegate` 前台 `[.banner, .sound]`；点击 → `IntentInbox.post(.openDownloads)` → 下载页。标题 `FailureCopy.downloadDone`（`下载完成`），正文 `<歌名> - <歌手>`。下载完成不因通知关闭/拒绝失败。
5. **导出诊断**：关于页 CTA「导出诊断文件」→ `诊断/diagnostics-<UTC ISO8601 :→->.json`（`Documents/诊断`，Files App「JZ 音乐 › 诊断」）；单文件纯 JSON（非 ZIP）；K9 字段；`< 5,000,000` 字节；与既有 `favorites-*.json` 不混；不是备份；设置组旧「导出收藏数据」保持原样、不动。
6. **关于页**：顺序 = 版本/构建号 → 数据在哪 → 续签与更新 → 数据保留规则 → 诊断与反馈（含导出 CTA/结果）→ 版权；文案只引 `AboutCopy`/`FailureCopy`；旧 `about.*`/`screen.about` 标识保留。留存三句：`覆盖安装（同一个签名身份、不先卸载）：数据保留。` / `卸载 App、换签名身份或换新机：本地数据会丢。` / `不做备份同步，数据只在本机。`（既有断言关键词「覆盖安装」「换新机」「数据只在本机」保持；版本仍 `2.5.0 (1)`，本轮不 bump）。
7. **深链**：`jzmusic://discover|favorites|recognize|downloads|settings|search?q=|player`；非本 scheme 忽略；本 scheme 未知/坏目标 → 发现页根部 + 提示 `这个链接没有对应页面，已回到发现页`；`/player` 无当前曲 → 发现页；`onOpenURL` 只在 `RootShellView` 一处。
8. **多人/G-12**：无账号/无登录/无云/无同步/无 App Group；数据只在本机；两台设备互不影响；同 Apple ID/同签名工具覆盖安装保留数据；卸载/换签名/换新机丢；`FR-MULTI-003` 第二台旧数据升级留 M9/未验。**G-12 不可用单机冒充**。
9. **范围外**：G-11 / iPad（片 2）；通知点击以外的深链（M9）；`FR-MULTI-003` 实跑（M9）；iCloud 备份排除 `诊断`（登记缺口）；`TRACE-EXEMPT` 收窄（另立项）；旧 `ios/` 冻结线不动；不新增「清空当前播放」入口（无历史热门不可构造，L 覆盖）。
10. **播放记忆 r2**：只要起播过就写快照（当前曲 + 队列后最多 50 首 + 位置 + 时长 + 模式）；**重开恢复为暂停态**（不自动播、不预取流、不弹播放页；MiniPlayer 可见）；任意进度（<3s、近结尾、自然播完）都记住；`completedNaturally`/停在末尾 → 重开位置 0；点播放从记忆进度（或 0）续播；自然播完/末尾后点播放从头放；旧快照可解码；空队列/越界快照不恢复不崩，仍可走热门。**路由观察**：启动建混音观察会话，保证重开暂停后连蓝牙/车机能收事件；不占 owner/不自动播/不打断其他 App。

## 1 目标与范围

### 1.1 目标与完成定义

- 真机段完成后产出：`evidence/v3-M8/device/system/{pre,d_e/{about,export,share,deeplink},d_w,d_i,d_c,d_n,d_m,cleanup,post}/**`、`d_e/export-pull/**`、`d_e/export-scan.json`、`manual-report.md`（+ `manual-report.json`）、`pre|post/snapshot.json`、`checks.json`（`--assemble`）、`compare.json`（可选，`--compare-json`）；可选手动截图与诊断文本；独立裁判 `evidence/v3-M8/judge-s1.md`。
- **完成定义**：`checks.json` 存在；`checks` 非空且全 `ok=true`（**r2 正常 45 项** = 50 − 1 延后 − 4 条件未验；若条件项实际 pass 则相应 +1）；`runs` 6 个自动场景全 PASS；`issues=[]`；`unverified` 24 条与 §9 / 索引 / 请求同序同标题；证据 `captured_at` 均 ≥ 被验 commit；`git diff <被验 commit>..HEAD -- ios-v3/ ios/` 空；独立裁判 PASS。**未达到时不得写 PASS**；条件项/延后项按 §4.8、§9 如实登记（本机条件：`sys.multi.devices`、`sys.multi.overwrite_keep`、`sys.car.bt_hot`、`sys.intent.fav_empty` 写 `unverified`，`sys.multi.legacy_device` 恒 `unverified`）。

### 1.2 覆盖项 ↔ 判据映射（计划 §1）

| 判据 | 真机取证落点 | 本清单 check（`device/system`） | 自动侧（非真机） |
|---|---|---|---|
| S1-1 Widget | D-W | `sys.widget.*`（5） | `WidgetPoliciesTests`、G28 R3/R4、`check_pbxproj_v3`、CI ipa 嵌入、`sys.widget.pool` |
| S1-2 深链 | D-W（点击）+ D-E（外部 URL / 未知） | `sys.deeplink.*`（3 人工 + `sys.deeplink.unknown_notice` 自动）、`sys.widget.tap_discover`、`sys.deeplink.discover` | `AppLinkPolicyTests`（`sys.deeplink.policy`）、G28 R5、`SystemSurfaceUITests` |
| S1-3 IntentInbox / 3 Intent | D-I | `sys.intent.*`（8） | `IntentInboxTests`（`sys.intent.inbox`）、G28 R1/R2、`SystemSurfaceUITests`（`sys.intent.demo_seam`） |
| S1-4 车载/记忆 | D-C + 重开 | `sys.car.*`（7） | `CarAudioRulesTests` / `CarAudioCoordinatorTests` / `PlaybackReducerTests` / `PlaybackEngineTests`（`sys.car.rules`）、G27/G28 R6/G16/G01 |
| S1-5 通知（r2） | D-N | `sys.notify.*`（5：`default_off`/`allow_fg`/`allow_bg`/`deny_download`/`tap`） | `DownloadNotificationCenterTests`（11）+ `DownloadEngineTests` + `DownloadNotificationCopyTests` + `SettingsPoliciesTests`（`sys.notify.center`）、`SettingsUITests`（开关/默认关/重启保留/无系统窗）、`SystemSurfaceUITests` `openDownloads` |
| S1-6 分享 | D-E | `sys.share.*`（2 人工 + `sys.share.entry` 自动） | `ShareTextTests`（`sys.share.text`）、`SystemSurfaceUITests` 入口 |
| S1-7 导出诊断 | D-E | `sys.export.*`（4 自动 + 2 人工） | `DiagnosticsExportBuilderTests` / `DiagnosticsExporterTests`（含 `sys.export.empty_logs`）、G29/G10/G01/G03、`SettingsUITests` |
| S1-8 关于页 | D-E | `sys.about.*`（4 自动） | `AboutCopyTests`（`sys.about.copy`）、`SettingsUITests` 扩展 |
| S1-9 错误文案 | 抽看 / 真机展示 | unverified §9-21 | `ErrorCopyAuditTests`、G15、`docs/dev/v3-M8-error-copy-audit.md` |
| S1-10 多人/数据 | D-M | `sys.multi.*`（3；2 条件 + 1 延后） | G28、`AboutCopyTests`、无账号/云/同步/App Group 静态（`sys.multi.no_cloud`） |
| S1-11 点歌手→搜索 | D-I（与搜索 Intent 共用路由） | unverified §9-20；`sys.intent.search` 侧证 | `SystemSurfaceUITests` / `PlayerUITests`（`sys.search.fr_srch_014`） |
| S1-12 G28/G29 | 非真机 | 见 §5.2；`gates.txt` + 演练日志 | `g28_*`/`g29_*` + 考试；`g28_g29_system_drill.py` → `g28-g29-system-drill.log` |
| S1-13 质量门 | 非真机 | 见 §5.2 | `verify.sh` 25+25、`swift test` ≥ 基线、UI 107+新增、CI 4 job、IPA Widget/版本/scheme、预设备 manifest |
| S1-14 真机前停止线 | 本文件 + 场景 + 工具 + 索引/请求/judge 段 | `sys.export.empty_logs` 等 L/U 项见 §5.2 | `device_system_evidence.py --selftest`、`evidence_m8.py` + selftest、`manifest-pre-device-<sha>.json` |

### 1.3 轮次总览（自动 vs 人工）

| 轮次 | 目录 | 方式 | 内容 | check 数 |
|---|---|---|---|---|
| PRE | `pre/` | **自动**（`M8_SYS_PRE` + `--snapshot-json`） | 基线快照（应用/数据/设置/导出目录/旧版/缓存/断点静默）+ 启动落发现 | 2 自动 |
| D-W | `d_w/` | **人工**（主屏 Widget 操作 + 截图） | 添加小/中、3 首、跨日/改日期、点击落发现页、无 App Group | 5 人工 |
| D-I | `d_i/` | **人工**（Shortcuts App 实跑 + 截图） | 3 动作可见；冷启动/前台/播放中三态；收藏页并起播/识曲自动开始/搜索已填词出结果 | 8 人工 |
| D-C | `d_c/` | **人工**（蓝牙/车机 + `--snapshot-json` 交叉证据） | 续播/任意进度记忆重开暂停+蓝牙续播/仅无历史热门/反向不触发/正在播不动/开关关/断开暂停 | 7 人工 |
| D-N | `d_n/` | **人工**（通知开关/权限/前后台/点击 + 下载） | 默认关不弹窗且下载完成、设置打开才弹允许/拒绝、允许前台/后台、拒绝回关+下载仍完成、点击落下载页 | 5 人工 |
| D-E | `d_e/` | **自动 + 人工** | `M8_SYS_ABOUT` / `M8_SYS_EXPORT`（+ 拉取/扫描）/ `M8_SYS_SHARE` / 手动深链 + `M8_SYS_DEEPLINK`；Files 可见/可打开、分享面板、深链各目标 | 4 自动（about）+ 4 自动（export）+ 1 自动（share）+ 1 自动（deeplink）+ 7 人工（export 2 / share 2 / deeplink 3） |
| D-M | `d_m/` | **人工**（第二台设备） | G-12 两设备独立、覆盖升级保留；第二台旧数据 M9/未验 | 3 人工（2 条件 + 1 延后） |
| cleanup/post | `cleanup/`、`post/` | **自动 + 人工收尾** | 清三类历史/播放缓存/发现缓存；人工删下载与导出诊断文件、复原开关；post 快照对比 | 1 自动（cleanup）+ 1 自动（post）+ 1 人工 |

> 自动轮顺序：**PRE → `d_e/about` → `d_e/export` →（拉取 + 扫描）→ `d_e/share` → 手动深链 + `d_e/deeplink` → cleanup + 人工收尾 + post**；D-W/D-I/D-C/D-N/D-M 人工轮按 §4 穿插执行（D-N 会下载歌曲、D-C/D-I/D-E 会播歌/搜索，cleanup 统一还原）。**先自动、后人工**可减少机主等待（M7 经验）；若机主时间集中，可连续做完 W/I/C/N/E/M 手动作业后再统一跑自动收尾（顺序可调，证据与时间链不变）。

### 1.4 真机前不做什么

不跑真机、不联网、不写设备；`device/system/**`、`checks.json`、成品 `manifest.json`、`judge-s1.md` 均不生成；不写 `PASS`；不声称 G-11（片 2）/G-12/FR-MULTI-003 已验。

### 1.5 请求预算（整片；顺序、不并发、不重试刷成功）

| 轮次 | 预计外部轮次 | 说明 |
|---|---|---|
| PRE | 1（发现页）+ 0–1（若断点不静默会续播） | pre 基线要求断点静默，正常 0 续播；发现页首次加载写缓存（cleanup 会清） |
| D-W | 0 | Widget 静态池，无网络 |
| D-I | 2–5 | 收藏起播取流（≤1）；搜索「晴天」（1）；识曲自动开始（≤1–2 次通道）；清除/切换不计 |
| D-C | 2–6 | 热门榜加载（0–1，日缓存）；续播/当前曲取流（1–2）；恢复门槛各子例取流（≤3） |
| D-N | 2–3 次下载 + 取流 | 3 首左右（允许前台、允许后台、拒绝各 1 次下载）；下载完成不额外取流 |
| D-E | 1–3 | 分享无网络；导出无网络；深链 search 1 次、recognize 不自动开录 |
| cleanup/post | 0 | 全部本地清理 |
| **合计** | **约 15–30 轮** | 上限 **≤60 轮**（含失败尝试/重跑余量）；识曲通道 ≤3 次；不探源、不做 U13 探针 |

**红线**：① 顺序不并发（同一时刻只跑一个真机动作/脚本；`--lease lead-mtc`）；② 不重试刷成功——取流/下载/搜索失败按 App 降级语义如实记录；③ 遇 429/403/验证码/风控：**立即停、记录现象与平台、如实报**，不换源/不换方法重试；④ 只允许「UI/坐标/OCR/截图」失败重跑该轮（计预算）；⑤ 真机 Release 包不认 `JZ_DEMO*`；⑥ 下载歌曲仅 N 轮所需，cleanup 删除，不囤积。

## 2 准备与基线

### 2.1 取包 / 签名 / 装包（真机阶段；USB 在线）

```powershell
# 0) 取被验包（r2 被验 commit `cdc5bcfc`；CI run #83：gates/logic/ipa 绿、simulator 待回填；旧包/过渡包已归档）→ 签名 → 覆盖安装（保留旧数据，不卸载）
py -3.14 tools/dev/ci_fetch_v3.py --sha cdc5bcfc --round v3-M8 --require-success
py -3.14 tools/dev/qn_sign.py pipeline "evidence/v3-M8/ipa/JZ-Music-v2.5.0-cdc5bcf-r83-ios-unsigned.ipa" --out build/signed
# 安装（沿用 M7 流程；覆盖安装，不先删 App；旧数据/旧快照保留）

# 1) 杀 App（确保无内存诊断/旧进程残留）→ pre 基线快照（必须在开 App 前拍）
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_system_evidence.py --snapshot-json evidence/v3-M8/device/system/pre/snapshot.json

# 2) PRE 轮：launch → 截图/发现可见 → home
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M8/device/system/pre `
  --case M8_SYS_PRE --lease lead-mtc --steps tools/dev/scenarios/mtc/M8_SYS_PRE.json
py -3.14 tools/dev/device_kill_app.py
```

### 2.2 pre 基线目标状态（M7 收尾状态；不满足先清/确认再重拍）

`pre/snapshot.json` 由 `device_system_evidence.py --snapshot-json` 生成（HouseArrest 只读），`--assemble` 的 `sys.pre.baseline` 按下列口径核（实现见 `snapshot_baseline_issues`）：

- **应用在**：HouseArrest 可读容器（`app.container_readable == true`；`bundle == com.jz.musichelper`）；版本 `2.5.0 (1)`（About 页截图另证）。
- **设置**：`settings.values` 可读，含 `appearance == "system"`、`playMode == "listLoop"`、`recognizeSeconds == 12`；`carAutoPlay` 应存在且为 `true`（若缺失按默认 true 但 pre 记录实际；D-C 后必须回 true）；**`downloadNotifications` 在新 pre 中可缺失（旧 Settings.json 无此键）或为 `false`（默认关）；若为 `true` 则 pre 基线红，先回关再重拍**；其余键保持 M7 收尾值（`heartbeatOldShare 0.35`、`lyricFont system`、`iCloudBackup false` 等）；D-N 完成后必须回 `false`（post 对比：缺省与 `false` 等价，且 post 非 `false` 会红）。
- **收藏**：恰 1 首（M7 收尾 `你比从前快乐`；`favorites.count == 1`、`titles` 非空）。
- **下载**：`Data/Downloads.json` `completed_count == 0`；`Download/Music` 仍 688 首（无 v3 新下载）。
- **搜索/最近/识曲**：`search_history.count == 0`、`recent_plays.count == 0`、`recognize_history.count == 0`。
- **心跳**：`HeartbeatState` 可解析、`disliked_songs_count == 0`、`disliked_artists_count == 0`、`events_count` 记实际值（M7 收尾 100；pre 记录实际，不硬编码）。
- **旧版**：`downloads.json` 可解析、`downloads_sha256` 为 64 位 hex、`legacy_record_count > 0`、`file_counts["Download/Music"] > 0`（M7 收尾 688/688/671 与 sha `cd482791…`；pre 记实际）。
- **导出目录**（`Documents/诊断`）：`exports.readable == true`、无读错误；**至少一份既有 `favorites-*.json`** 作为「不混」对照（设备现有 `favorites-2026-12-19T15-31-27Z.json`（249 B）；pre 照实记录，不硬编码；若缺失 → 先在 设置 → 存储 → 导出收藏数据 生成一份并重拍 pre；**不要删**）；记录 `diagnostics-*.json` 基线：以 pre 实际为准（旧轮可能遗留 0–2 份 diagnostics；若残留则作为既有文件保留，不在 pre 前手工删容器/不要手改文件）；新包 `M8_SYS_EXPORT` 会新增 1 份，cleanup 人工只删**本轮新增**的 diagnostics，保留 pre 已有的 diagnostics 与 favorites，使 post 与 pre 文件集一致；pre 记录实际 name/bytes/sha（不硬编码）；`favorites-*.json` 的 name/bytes/sha 进 pre 基线。
- **缓存**：`discover/images/media` 文件数 0、URL 缓存不存在（若脏 → 先 `device_discover_evidence.py --clean-cache` 与 设置 → 清空播放缓存 再拍 pre）。
- **播放记忆/静默（r2）**：旧包遗留下来的快照可包含当前曲、`position` 0（旧轮次收尾已拖到 0 并暂停）或空/自然播完；`playback_quiet` 口径仍为「无断点 / position < 3s / completed_naturally == true」；**r2 起重开一律恢复为暂停态、不自动播、不预取流**（所以 position≥3 也允许作为 pre，只要不自动播；`sys.pre.baseline` 会按原 3s 静默口径判，故 pre 保持 position 0/空）；启动不污染 recent；`sys.post.restored` 要求 post 同样静默（收尾暂停并拖回 0）。
- **睡前数据**：本片不消费/不改助眠数据；`sleep_presets` 等随快照记录（不作 M8 基线硬判据；若 M7 收尾为 0，保持不动）。
- 各段 `parse_error == null`。

**pre 不满足时**：按 §2.3/§4.7 清 v3 数据后重拍；**不要卸载 App**（会连旧版 688 首/既有导出一起删）、**不要手删容器文件**、**不要动旧版 `downloads.json` / `Download/*` / 老 SleepSounds**。若旧版数据缺失或收藏不是 1 首 → **停下与 lead 确认基线**，不静默通过。

### 2.3 设备准备（真机阶段）

- **通知权限（r2）**：真机段开始前在 设置 → 通知 → JZ 音乐 查看状态并记录（`未询问 / 已允许 / 已拒绝`）与 App 内「下载完成通知」开关（默认关），写入 `manual-report.md` 的 `notes` 或 `d_n/` 记录。**不要卸载 App 重置权限**（会丢旧数据）。r2 口径：`sys.notify.default_off` 是必需项——默认关时首次下载不弹权限窗、下载完成且无通知；`sys.notify.toggle_prompt` 不单列 check，系统「允许/拒绝」弹窗只在系统状态为**未询问**且用户打开 App 开关时出现（若 pre 已是已允许/已拒绝，弹窗无法再出现：在 `d_n/` 如实记录，`allow_fg`/`allow_bg`/`tap` 通过系统设置把权限置为允许后验证，`deny_download` 通过系统设置关闭权限/App 开关验证；不得写「弹窗已验」）。
- **蓝牙/车机**：准备蓝牙音箱或车机（A2DP/HFP 均可；`.bluetooth` 或 `.carAudio` 都算车里）；提前配对；准备可插拔的有线耳机（`sys.car.no_trigger` 必验耳机 + 外放；USB 声卡/音箱如有则验，AirPlay 如有则记录实际；无 USB 设备时在 detail 写清，规则表由 L 覆盖）。**r2**：D-C 记忆子例需要「杀 App → 重开（暂停）→ 连蓝牙」，不再要求全程存活；启动时 `AppContainer.startCarAudio()` 已建立混音路由观察会话（不占 owner/不播声音），重开后连蓝牙应能收事件；**App 完全未运行/未打开时**系统可能仍不投递（需先打开一次，设置说明保留）。**每步记录「App 是否存活/是否在本次进程内播放过/连 BT 前是否有暂停记忆」**，区分产品失败与 K7 平台限制；`bt_hot` 仅无历史时触发（本机已有历史、不卸载 → 条件项，如实记 unverified，L 覆盖）。
- **日期/时间**：D-W 跨日需改系统日期：设置 → 通用 → 日期与时间 → 关闭「自动设置」→ 调到**次日 00:02** → 回主屏等 Widget 刷新（或锁屏/解锁）→ 截图 → **恢复「自动设置」**。执行前记录原日期/时间；改日期可能影响日缓存/证书校验，若遇异常先恢复时间再判断。
- **勿扰 / 自动锁定 / 音量**：勿扰开（避免通知盖 OCR；D-N 需看通知时临时关勿扰或把 JZ 音乐加入允许）；自动锁定临时「永不」（D-W 跨日、D-C 车载等待、D-N 后台下载等）；媒体音量 ≥60%。
- **第二台设备（G-12）**：另一台 iPhone 或 iPad（有旧 v2.4.x 数据则更好，但 `FR-MULTI-003` 仍留 M9/未验）；同 Apple ID/同签名工具；数据独立。**若真机段无第二台设备**：`sys.multi.devices`、`sys.multi.overwrite_keep` 写 `unverified`（附原因），`sys.multi.legacy_device` 恒 `unverified`；`unverified` 保留 §9-13/14/15；不得写 pass。
- **Files App**：用于 D-E 手动确认 `文件 › JZ 音乐 › 诊断` 可见/可打开、删除本轮 `diagnostics-*.json`、确认 `favorites-*.json` 未被误删。
- **下载页**：D-N 下载的歌曲在 cleanup 用左滑删除（或编辑多选删除）清掉，确保 `Download/Music` 回到 pre 计数。

### 2.4 每轮前后固定动作（Agent）

```powershell
# 自动轮通用（DEEPLINK 用 keep_existing，不杀进程；其余先 kill）：
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M8/device/system/<轮/子轮> `
  --case M8_SYS_<场景> --lease lead-mtc --steps tools/dev/scenarios/mtc/M8_SYS_<场景>.json

# 导出诊断：自动导出后拉取 + 逐字节扫描（不杀 App 也可；只读）
py -3.14 tools/dev/device_system_evidence.py --pull-exports evidence/v3-M8/device/system/d_e/export-pull `
  --pull-json evidence/v3-M8/device/system/d_e/export-pull.json
py -3.14 tools/dev/device_system_evidence.py --export-scan-json evidence/v3-M8/device/system/d_e/export-scan.json `
  --export-paths evidence/v3-M8/device/system/d_e/export-pull

# pre/post 快照（post 在 cleanup 人工收尾后、杀 App 再拍）
py -3.14 tools/dev/device_system_evidence.py --snapshot-json evidence/v3-M8/device/system/post/snapshot.json
py -3.14 tools/dev/device_system_evidence.py --compare-json evidence/v3-M8/device/system/compare.json `
  --pre evidence/v3-M8/device/system/pre/snapshot.json `
  --post evidence/v3-M8/device/system/post/snapshot.json

# 人工报告解析（表格或行式；规则/模板见 §4.8）
py -3.14 tools/dev/device_system_evidence.py --manual-report evidence/v3-M8/device/system/manual-report.md `
  --manual-report-json evidence/v3-M8/device/system/manual-report.json

# 汇总 checks.json（真机段最终产物；自动 check + 人工 check + runs + unverified）
py -3.14 tools/dev/device_system_evidence.py --assemble `
  --evidence-root evidence/v3-M8/device/system `
  --out evidence/v3-M8/device/system/checks.json

# 可选补充证据（不参与 checks.json，但可给裁判/排障）：诊断页「复制全部」精确文本
py -3.14 tools/dev/phone_tool.py clipboard-get --output evidence/v3-M8/device/system/<轮>/diag-copy.txt
#   建议在 D-I / D-C / D-N / D-E 关键动作后各抓一次（杀 App 前；诊断是内存 ring）；
#   事件名参考计划 §2.6：intent.route:*、intent.unknown:*、deeplink.route:*|unknown、car.monitor:started、
#   car.autoplay:resume|restore|hot|hot-failed|ignored、diagnostics.export:ok:<bytes>|failed:<token>、
#   notification.prepare:<authorized|denied|failed>、notification.tap。
```

- **诊断抓取**：内存 ring，杀 App 即清空；必须在当前进程存活时做（设置 → 播放诊断 → 复制全部）。M8 的 check 不依赖诊断文本（避免 M7 长行 OCR 问题）；但诊断可作为 manual 的互证；有则归档 `d_*/diag-copy.txt`，无则如实记录。
- **`--snapshot-json` 只读**：只调用 HouseArrest `listdir`/`pull`；不写设备。D-C 每一步前拍 `d_c/<步骤>.json` 作为恢复门槛/非触发的机器交叉证据（见 §4.3）。
- **`--pull-exports` 只读**：只拉 `diagnostics-*.json`/`favorites-*.json` 到本机；不删不改设备文件。
- **失败 attempt 归档**：任何重跑保留 `*-attempt1/`、`*-attempt2/`；`checks.json` 只认最终轮（assemble 读固定路径）；原因写 §8.3。

### 2.5 首跑校准与重跑规则

- 首跑 **D-E/about + D-E/export** 时用截图校准：`关于 JZ 音乐` 入口位置、About 页滚动距离、`导出诊断文件` 按钮位置、`已导出` 结果行、`单份` 提示行；若 OCR needle 未命中（例如 `<5MB`、`Download`、`7 天`），按 `d_e/*/m8-*.png` 改场景 needle 后重跑该轮（归档 attempt；**不改判据语义/期望**）。
- 首跑 **D-E/share** 校准：更多弹层 `分享` 行 y（初值 region `[0,0.18,1,0.55]`；M7 实测更多按钮 `(0.903,0.102)`）；系统分享面板出现即可，面板内容由人工核。
- 首跑 **D-W / D-I / D-C / D-N** 由操作者按 §4 手动执行；截图/记录不足时补做，不改判据。
- 只改「坐标 / OCR needle / 等待时长 / 顺序」；**不改 check id、期望语义、阈值、人工报告 id 列表**。发现落码与清单不一致（文案/标识不同）→ 记录到 §8.3 并回报 lead，不自行改产品。
- **版本号**：本轮不 bump（`M8_SYS_ABOUT` 的 `m8-about-version` 期望 `2.5.0 (1)`，与 `SettingsUITests` 既有断言一致）；若出包前 lead 决定 bump，必须同步改场景 needle、`SettingsUITests` 断言与 checklist §9-11 / 证据口径，并重跑该轮。
- 重跑：`about` / `export` / `share` / `deeplink` / `cleanup` 均为幂等只读/可重跑（cleanup 幂等；export 多次会多份 diagnostics 文件，重跑前可先在 Files 删除旧 diagnostics 或保留并让 `no_mix` 接受多份 — 记录实际；**不混** 仍成立）。若重复导出产生多份 diagnostics，`export-scan` 逐份校验（都合法即可），cleanup 人工删全部本轮 diagnostics。

## 3 场景表（自动轮）

### 3.1 六个 `M8_SYS_*.json` 场景

| 场景文件 | 输出目录 | 步骤 / 带 id step | 自动 check | 关键动作（step id） |
|---|---|---|---|---|
| `M8_SYS_PRE.json` | `pre/` | 7 步 / 2 id | `sys.pre.launch` | launch → 9s → shot → `pre-discover`（发现）→ `pre-discover-search`（搜索歌曲）→ home |
| `M8_SYS_ABOUT.json` | `d_e/about/` | 47 步 / 26 id | `sys.about.four_items`、`sys.about.retention`、`sys.about.export_cta`、`sys.about.copyright` | 设置 → 关于 JZ 音乐 → 版本 `2.5.0 (1)` → 数据在哪（`不需要账号`/`Download`）→ 续签与更新（`7 天`/`不会自动检查更新`）→ 数据保留规则（`覆盖安装`/`换新机`/`数据只在本机`）→ 诊断与反馈（`诊断记录`/`发给发包的人`/`导出诊断文件`）→ 版权（`第三方公开接口`/`版权归各平台所有`）；截图 7 张 |
| `M8_SYS_EXPORT.json` | `d_e/export/` | 23 步 / 11 id | `sys.export.ui_result`；`sys.about.export_cta`（共用 `m8-export-result`） | 设置 → 关于 → 滚到 `单份`（导出提示）→ 点 `导出诊断文件`（`m8-export-tap`）→ 等 3s → 滚到 `已导出` → expect `已导出`/`diagnostics`/`发给发包的人`/no `没成功`；随后 `--pull-exports` + `--export-scan-json` |
| `M8_SYS_SHARE.json` | `d_e/share/` | 22 步 / 6 id | `sys.share.entry` | 收藏 Tab → 点第 1 行起播（`m8-share-pick-song`）→ MiniPlayer → 播放页（`播放列表`）→ 右上更多 `(0.903,0.102)` → 更多弹层 `分享` 可见（`m8-share-entry`）→ 点 `分享`（`m8-share-tap`）→ shot 系统面板 `m8-share-05-system-sheet` → home |
| `M8_SYS_DEEPLINK.json` | `d_e/deeplink/` | 10 步 / 4 id | `sys.deeplink.unknown_notice` | **先由机主打开未知链接**（见 §4.5），App 停在发现页+提示 → 场景 `launch keep_existing`（不杀进程）→ expect `发现`/`搜索歌曲`/`没有对应页面`/no `播放列表` → shot → home |
| `M8_SYS_CLEANUP.json` | `cleanup/` | 40 步 / 20 id | `sys.cleanup.actions` | 设置 → 清空播放缓存（确认）→ 清 识曲历史/最近播放/搜索历史（各确认）→ `0 条`/`0 首` → 发现（`搜索歌曲`）→ home；随后 `device_discover_evidence.py --clean-cache` |

> 场景步骤字段严格按 `mtc_runner.py` 已支持类型：`launch`（含 `keep_existing`）、`sleep`、`shot`、`tap`、`tap_text`、`tap_row`、`scroll_to`、`expect_text`、`expect_no_text`、`button`（home）。**没有 openurl/env 注入步骤**，所以深链/Widget/Shortcuts 不由场景直接触发，均走人工轮（§4）；`M8_SYS_DEEPLINK` 只做人工触发后的回前台取证。场景 JSON 已用 `py -3.14 -m json.tool` 校验；与 `device_system_evidence.py` 的 step 映射已自测对齐（`--selftest`）。
> 场景中所有坐标均带 `note`（TBD/实测来源）；首跑校准只改坐标/needle/等待，不改 id/期望语义。

### 3.2 自动 check ↔ 场景 step id（`assemble_checks` 硬映射；改场景必须同步改工具）

| 自动 check | 场景（目录） | 必需 step id（全部 ok 才 true） |
|---|---|---|
| `sys.pre.launch` | `pre` | `pre-discover`、`pre-discover-search` |
| `sys.about.four_items` | `d_e/about` | `m8-about-version`、`m8-about-data`、`m8-about-data-local`、`m8-about-renewal`、`m8-about-renewal-expiry`、`m8-about-renewal-update`、`m8-about-feedback`、`m8-about-feedback-copy` |
| `sys.about.retention` | `d_e/about` | `m8-about-retention`、`m8-about-retention-install`、`m8-about-retention-uninstall`、`m8-about-retention-local` |
| `sys.about.export_cta` | `d_e/about` + `d_e/export` | `m8-about-export-cta` + `m8-export-result` |
| `sys.about.copyright` | `d_e/about` | `m8-about-copyright`、`m8-about-copyright-2` |
| `sys.export.ui_result` | `d_e/export` | `m8-export-tap`、`m8-export-result`、`m8-export-filename`、`m8-export-no-fail` |
| `sys.share.entry` | `d_e/share` | `m8-share-entry`、`m8-share-tap` |
| `sys.deeplink.unknown_notice` | `d_e/deeplink` | `m8-deeplink-discover`、`m8-deeplink-unknown-notice`、`m8-deeplink-not-player` |
| `sys.cleanup.actions` | `cleanup` | `m8-cleanup-playback-cache`、`m8-cleanup-playback-cache-confirm`、`m8-cleanup-recognize-cleared`、`m8-cleanup-recent-cleared`、`m8-cleanup-search-cleared`、`m8-cleanup-zero-search`、`m8-cleanup-zero-tracks`、`m8-cleanup-discover` |
| `sys.pre.baseline` | `pre/snapshot.json` | `snapshot_baseline_issues(pre)` 为空（§2.2） |
| `sys.post.restored` | `pre/snapshot.json` + `post/snapshot.json` | `compare_snapshots(pre, post)` 的 `issues` 为空（§5.1） |
| `sys.export.fields` | `d_e/export-scan.json` | `checks["sys.export.fields"].ok`（逐份字段/格式/schema/上限/counts） |
| `sys.export.size_ok` | `d_e/export-scan.json` | `checks["sys.export.size_ok"].ok`（每份 `< 5,000,000` 字节） |
| `sys.export.no_mix_favorites` | `d_e/export-scan.json` | `checks["sys.export.no_mix_favorites"].ok`（diagnostics-*/favorites-* 前缀分离、互不冒充、有对照） |

> 场景中不在映射里的额外 `expect_*`（如 `m8-about-diagnostics`、`m8-about-data-location`、`m8-export-cta-visible`、`m8-export-next-step`、`m8-share-more-title`、`m8-deeplink-discover-search`、`m8-cleanup-settings-data` 等）仍会进该轮 manifest：任一失败 → 该轮 `verdict=FAIL` → `assemble` 记 run FAIL + issue，`checks` 中对应 run 的映射项变 false。**它们不是装饰**。

### 3.3 自动轮执行顺序与收尾

1. **PRE**：`device_kill_app.py` → 拍 `pre/snapshot.json` → `M8_SYS_PRE` → `device_kill_app.py`；核 `sys.pre.baseline` / `sys.pre.launch`。
2. **D-E/about**：`device_kill_app.py` → `M8_SYS_ABOUT`。
3. **D-E/export**：`device_kill_app.py` → `M8_SYS_EXPORT` → `--pull-exports` → `--export-scan-json`；核 `export-scan.ok` 与 3 个 export check；随后人工 Files 核对（§4.5）。
4. **D-E/share**：`device_kill_app.py` → `M8_SYS_SHARE`；随后人工分享面板核对（§4.5）。
5. **深链人工 + D-E/deeplink**：机主按 §4.5 打开未知 URL → Agent 跑 `M8_SYS_DEEPLINK`（keep_existing）→ 核 `sys.deeplink.unknown_notice`；其余目标由机主逐条验（§4.5）。
6. **cleanup/post**：`device_kill_app.py` → `M8_SYS_CLEANUP` → `device_discover_evidence.py --clean-cache --report-json evidence/v3-M8/device/system/cleanup/clean-cache.json` → 人工收尾（§4.7：删下载、删本轮 diagnostics、复原开关/权限）→ `device_kill_app.py` → 拍 `post/snapshot.json` → `--compare-json` → `--assemble`。
7. 人工轮 D-W/D-I/D-C/D-N/D-M 按 §4 在合适时点执行（可在 PRE 后、D-E 前后任意；**D-N 的下载与 D-C 的开关改动必须在 cleanup 前完成**，cleanup 统一还原）。

## 4 手动轮（D-W / D-I / D-C / D-N / D-E 人工部分 / D-M / cleanup 人工）

> 统一模式：Agent 准备 App/环境并告知机主「开始」→ 机主按步骤操作/口述/截图 → Agent 记录、必要时跑自动取证（快照/诊断/MTC 后置）→ 人工报告 `manual-report.md` 逐项填 `pass|fail|unverified` + detail（证据文件名/现象）。
> **手动报告是证词，裁判可打折；不得替代机器判据（快照/导出扫描/场景 manifest/截图），机器判据也不替代真实主屏/系统 App/蓝牙/通知/Files/第二台设备。** 任一项 `fail` → 对应 check false；必需项 `unverified` → issue（`device/system` 红）；条件/延后项按 §4.8。

### 4.1 D-W：Widget（主屏小/中组件；`d_w/`）

**前置**：App 已装、可主屏；记录执行日（决定当日组/3 首，§0 口径 1）；勿扰开；自动锁定「永不」；机主准备截图（主屏截图发群或让 Agent 用既定截图工具拉取，归档 `d_w/m8-w-*.png`）。
**步骤（机主操作 + 观察；Agent 记录/截图）**：
1. **添加小/中组件**：主屏长按空白 → 左上 `+` → 搜索 `JZ 音乐` → 选小组件（小尺寸）→ 添加；再添加一个中尺寸（若系统把两尺寸放在同一组件列表里，分别添加）。截图：`m8-w-01-small.png`、`m8-w-02-medium.png`。
2. **3 首与组标题**：小、中两个组件都读：组标题（华语经典/粤语金曲/影视 OST/欧美热单）+ 3 行歌名/歌手；核对 3 首互不重复、与执行日 `WidgetPolicies.picks` 复算一致（见 §0 口径 1；以实际日期为准）。截图覆盖两个尺寸。
3. **跨本地零点 / 改日期**：记录当前日期 → 设置 → 通用 → 日期与时间 → 关自动设置 → 调到**次日 00:02** → 回主屏（等 10–30s / 锁屏解锁触发刷新；若系统未立即刷新，记实际等待）→ 读组件：3 首应换成**下一组**的 3 首（与前一天组不同、3 首不同）；截图 `m8-w-03-next-day.png` → 恢复「自动设置」并核对时间/日期恢复。**若系统刷新延迟导致未变**：记录实际（等更久/重启主屏再读），仍不变则如实判 fail/让 lead 定；**不得用改数据/重装冒充**。
4. **点击落发现页**：先杀 App（`device_kill_app.py`）→ 主屏点小/中组件整块 → App 冷启动 → 应落**发现页根部**（标题 `发现`、`搜索歌曲` 可见；**不弹播放页、不自动播放**；无当前曲时 MiniPlayer 不出现/无播放声）；截图 `m8-w-04-tap-cold.png`。再让 App 停在其他 Tab（如设置/收藏）→ 回主屏点组件 → 回发现页（不弹播放页）；截图 `m8-w-05-tap-foreground.png`。机主确认无音乐自动响起。
5. **无 App Group 仍正常**：确认主屏组件在 **App 未打开/未播放** 时也能显示静态池（小组件进程独立、无共享容器）；静态证据由 G28 R4/`check_pbxproj_v3`/ipa 核（无 `application-groups`、无 `group.com.jz`、无 `UserDefaults(suiteName:)`）；机主只需确认「没登录/没打开 App 也能显示 3 首」；记录到 `sys.widget.no_app_group`。

**对应 check**：`sys.widget.add`、`sys.widget.three_songs`、`sys.widget.next_day`、`sys.widget.tap_discover`、`sys.widget.no_app_group`（5 项均人工）。
**失败处置**：添加后空白/占位（应显示组标题+3 首）→ 记录截图判 fail；中尺寸仍是 4 首/只有 2 首 → fail；改日期后不变 → 先确认 Timeline 刷新（可锁屏再解锁/等待）；点击落播放页/自动播放 → fail；改日期后**必须恢复自动时间**。

### 4.2 D-I：快捷指令（Shortcuts App；`d_i/`）

**前置**：预装 Shortcuts App；`carAutoPlay`/设置不动；记录 Shortcuts 里 App 动作显示名；网络可用（搜索/起播）；勿扰开；听歌识曲会触发麦克风/录音权限与识曲通道（≤3 次；不要求识别命中）。
**步骤**：
1. **可见性**：打开 Shortcuts → 新建快捷指令（或搜索）→ 搜索 `JZ 音乐`/动作名 → 应能看到 **3 个**动作：`播放我的收藏`、`听歌识曲`、`搜索歌曲`（标题以落码为准）；截图 `m8-i-01-shortcuts-visible.png`。分别创建 3 个快捷指令：收藏动作（无参数）、识曲动作（无参数）、搜索动作（关键词填 `晴天`）；截图命名 `m8-i-02..04-*.png`。
2. **冷启动三动作**（`sys.intent.cold_start` + `sys.intent.fav` / `recognize` / `search` 的冷启动面）：每次先 `device_kill_app.py` 杀 App，再从 Shortcuts 运行：
   > **K17 执行闸（已落码）**：`LaunchGate`（JZCore）保证冷启动 Intent/深链在 `playback.start()` 与 demo 种子之后才被 `AppIntentRouter.drain()/handle()` 消费（`playFavorites` 不被旧快照 restore 覆盖；识曲不被恢复的音乐打断）。`LaunchGateTests`（5）与 `IntentInboxTests` 为 L 级；**真机仍须核** Shortcuts 真实冷启动（同进程信箱 + 闸后动作落点）。
   - **播放我的收藏**：App 打开 → 落**收藏页**（`我喜欢的音乐` 可见；MiniPlayer 显示随机起播的收藏曲；**不自动弹播放页**）；截图 `m8-i-05-fav-cold.png`；确认有播放声/暂停键状态为播放。核对队列来自收藏（可在播放页看 `来自收藏`）——若方便，额外截 `m8-i-06-fav-queue.png`。
   - **听歌识曲**：App 打开 → 落**识曲页**并自动开始（按实际 UI：录音/识别进行态；首次会弹麦克风权限 → 允许；若显示「点一下麦克风」静止态且未自动开始 → fail）；截图 `m8-i-07-recognize-cold.png`；及时点停止/返回，避免长占通道。
   - **搜索歌曲（晴天）**：App 打开 → 落**搜索页**，关键词已填 `晴天` 且出现结果列表（不是空输入/历史页）；截图 `m8-i-08-search-cold.png`。
3. **前台态**（`sys.intent.foreground`）：App 保持前台（例如停在发现页），不杀进程；分别运行 3 个快捷指令：
   - 搜索 `晴天` → 切到搜索页且已填词出结果；
   - 听歌识曲 → 切到识曲页自动开始；
   - 播放我的收藏 → 切到收藏页并起播（若已在播则按整列随机起播，不叠声）。
   截图 `m8-i-09-foreground-*.png`。确认无「App 已在前台所以没反应」的情况（wakeup/drain 生效）。
4. **播放中态**（`sys.intent.playing`）：先在收藏页点第 1 行起播一首（正在播放）；不杀 App，然后：
   - 运行 **搜索 `晴天`**：播放页（若开着）关闭、切到搜索页已填词出结果；确认没有两路声音叠加/没有卡在原页面；
   - 重新播放一首后运行 **听歌识曲**：切到识曲页并自动开始；音乐应停止/暂停（不叠声；以耳听 + 界面为准）；
   - 重新播放一首后运行 **播放我的收藏**：按收藏整列随机起播（队列=收藏、仍然只有一路在播），落收藏页；
   截图 `m8-i-10-playing-*.png`；每步听/看确认只有一路音频。
5. **空收藏**（条件项 `sys.intent.fav_empty`）：**优先验**（若能在不破坏 pre 基线的前提下做）：在收藏页取消唯一收藏（心形）→ 收藏为空 → 运行「播放我的收藏」→ 应落收藏页空态、**不播、不造假**；截图；之后恢复收藏（重新收藏同曲）并记入 cleanup。若无法安全恢复/时间不允许 → 该项写 `unverified`（原因），不写 pass。
6. **可选诊断**：每步后可在 设置 → 播放诊断 → 复制全部，归档 `d_i/diag-copy.txt`（`intent.route:*`、`intent.unknown:*` 互证）。
**对应 check**：`sys.intent.visible`、`sys.intent.fav`、`sys.intent.fav_empty`（条件）、`sys.intent.recognize`、`sys.intent.search`、`sys.intent.cold_start`、`sys.intent.foreground`、`sys.intent.playing`（8 项）。
**失败处置**：Shortcuts 看不到动作（检查 App 是否已装/版本/系统；记录截图判 fail）；冷启动动作丢失（已知 §9-4 风险：若生效应记录并回报 lead，需另立 `NSUserActivity` 兜底）；听歌识曲未自动开始（看识别页状态/权限/通道）；搜索无结果（网络/关键词；如实记录，不重试刷成功）；播放收藏自动弹播放页（按 K5 口径为 fail，除非 lead 改口径）；空收藏若无法验证 → `unverified` 而非 pass。

### 4.3 D-C：车载自动播放与当前曲记忆（蓝牙音箱/车机；`d_c/`）

**r2 前置**：车机/蓝牙音箱已配对（`.bluetooth` 或 `.carAudio` 都算车里；本机用天猫精灵蓝牙）；设置 → 播放 → `车载自动播放` 为 **ON**；播放模式先确认为 **列表循环**（`listLoop`；否则自然播完子例会回绕）；勿扰开；预快照为 position 0 的暂停记忆（当前曲 `你比从前快乐`）或空。**记录每步「App 是否存活/本进程是否播放过」**：K7 要求 App 先打开一次（启动时建立混音路由观察）；App 完全未运行/被系统杀掉后未重开时连车机可能收不到事件。**每步前拍 `d_c/<步骤>.json` 快照**（`device_system_evidence.py --snapshot-json`；看 `playback_snapshot.titles/position/duration/completed_naturally`）；可选诊断 `car.autoplay:*`（设置 → 播放诊断 → 复制全部 → `d_c/diag-copy.txt`）。**每步用耳听 + 界面（MiniPlayer/播放页）+ 快照互证**。无历史热门（`sys.car.bt_hot`）在本机不可构造（已有历史且不卸载）→ 条件项 `unverified`，由 L 测试覆盖；不要为了测它加清空入口/卸载 App。

**建议顺序**（按状态最少切换）：

1. **`sys.car.playing_untouched`（正在播不动）**：在手机外放（未连 BT）从收藏起播 `你比从前快乐`；确认在播 → 连接蓝牙音箱（`.newDeviceAvailable`）→ 音乐应**继续原曲原进度**（不重启/不换歌/不打断、不重新起播其他歌）；截图 `m8-c-01-playing-untouched.png`；快照显示仍当前曲、index/模式不变、position 前进。机主记录「连接瞬间无中断/无换歌」。
2. **`sys.car.disconnect_pause`（断开暂停）**：接上一步（正在经 BT 播放）→ 断开 BT（关闭音箱/在控制中心切回手机/拔车机）→ 音乐应**暂停**（MiniPlayer 暂停态；不是继续外放/继续播）；截图 `m8-c-02-disconnected-paused.png`；拍 `d_c/disconnected-paused.json`（`position > 0`）。若此时没有任何暂停态/直接停掉，如实记录。
3. **`sys.car.bt_resume`（断开→重连续播当前）**：接上一步（当前曲暂停、有当前曲；App 存活）→ 重新连接 BT → 应**继续播放当前曲**（`.playCurrent`；从暂停位置继续，不从头/不换歌/不放热门）；截图 `m8-c-03-resumed.png`；拍 `d_c/resumed.json` 确认当前曲/位置前进。**若连上后无任何反应** → 先确认 App 存活、路由真实切换、本进程是否播放过；仍无 → 记录 K7 环境并如实 fail/与 lead 判断。之后断开 BT / 暂停，准备下一项。
4. **`sys.car.resume_gate`（r2 改义：任意进度记忆——重开暂停 + 蓝牙续播当前，不回落热门）**：三个子例，均为**收藏单曲队列（`你比从前快乐`）+ 列表循环**；每例：起播/暂停/结束 → **杀 App** → 重开（应暂停、不自动播、不弹播放页、MiniPlayer 显示同一首）→ 拍快照 → 连蓝牙 → 应续播**同一首**（`resume` 或 `restore+play`；不是热门）；记录实际分支/快照/截图：
   - **<3s**：起播后 **<3s 内暂停**（快照 position <3）→ 杀 App → 重开：应仍是同一首的**暂停记忆**（MiniPlayer 显示、无声、position<3，**不自动续播**）→ 拍 `d_c/gate-under3.json` → 连 BT → 应续播同一首（从 <3s 位置；不是热门）；截图 `d_c/m8-c-05-gate-under3.png`。
   - **余 <8s**：起播后拖到离结尾约 5s（`duration - position < 8`）→ 暂停 → 杀 App → 重开：同一首暂停在近尾位置（不自动播/不自动跳到结尾）→ 拍 `d_c/gate-remain.json` → 连 BT → 应续播同一首（从近尾位置继续）→ 截图 `d_c/m8-c-05-gate-remain.png`。
   - **自然播完**：列表循环 + 单曲队列起播，等它**自然播完**；到末尾应暂停（`phase paused`、`position ≈ duration`、快照 `completed_naturally == true`；若系统/队列回绕重播则立即暂停并记录实际，不回绕才符合本子例）→ 拍 `d_c/gate-natural-end.json` → 杀 App → 重开：应暂停记住同一首且**position ≈ 0**（自然播完归 0；不自动播）→ 拍 `d_c/gate-natural.json` → 连 BT → 应从 **0 秒**续播同一首（不是热门）→ 截图 `d_c/m8-c-05-gate-natural.png`。
   三个子例均须「同一首仍被记住、重开暂停、连 BT 从记忆/0 秒续播」；**任一子例重开后丢歌、自动播、或连 BT 放热门 → fail**（旧 r1 的「<3s/余<8s/自然播完→热门」已退役，不再按旧口径判）。每例后断开 BT/暂停，保持 `listLoop`。
5. **`sys.car.bt_hot`（无历史 → 热门；条件项）**：只有**没有任何有效记忆**（首次安装/明确清空后）才应走热门整列（`car.autoplay:hot`）。本机已有收藏/快照且不卸载，**无法构造无历史** → manual-report 写 `unverified`（原因：本机已有历史；L 测试覆盖）；若机主愿意另备一台干净设备可补验，否则不得写 pass。规则表由 `CarAudioRulesTests`/`CarAudioCoordinatorTests` 覆盖。
6. **`sys.car.no_trigger`（耳机/外放/USB/AirPlay 不触发）**：保持「当前曲暂停/记忆存在」状态（先断开 BT；可先杀 App 重开确认暂停记忆）→ 分别连接/切到：**有线耳机**（必验）、**外放/默认路由**（不接外设）、**USB 声卡/音箱**（如有）、**AirPlay**（如有）→ 均**不应开始播放**（无声、不自动续播、不加载热门）；每步截图/记录实际路由；耳机/外放必须验，USB/AirPlay 如有则验、没有则在 detail 写清「未接 USB/AirPlay 设备；规则表由 `CarAudioRulesTests` 覆盖」。完成后断开耳机。
7. **`sys.car.switch_off`（开关关 → 不触发）**：设置 → 播放 → 关闭 `车载自动播放`（截图 `m8-c-06-switch-off.png`）→ 保持当前曲暂停/重开暂停记忆 → 连 BT → **不播放任何内容**（无续播、无热门）；拍 `d_c/switch-off.json`；随后**恢复开关 ON**（截图/记录）并做一次短确认（可选：断开再连 BT 应续播当前）→ 确保 cleanup 后 `carAutoPlay == true`。

**对应 check**：`sys.car.bt_resume`、`sys.car.bt_hot`（条件）、`sys.car.no_trigger`、`sys.car.playing_untouched`、`sys.car.switch_off`、`sys.car.resume_gate`、`sys.car.disconnect_pause`（7 项人工；r2 正常记 6 pass + 1 条件 unverified）。

**失败处置**：连 BT 无反应 → 先确认 App 存活/是否本进程播放过/路由是否真的切换（控制中心音频输出）；若确为 K7 缺口（App 完全未运行/会话未激活）→ 如实记录，必要时与 lead 决定是否另立被动监听会话；正在播时被切歌/重启 → fail；开关关仍自动播 → fail；**重开后丢当前曲/自动播/连 BT 放热门（有记忆时）** → fail（不回退旧门槛迁就）；耳机/外放/USB 触发 → fail；热门失败仍播单曲/造假 → fail；**恢复 `carAutoPlay` ON、`playMode listLoop`、断开 BT、暂停并把进度拖回 0**（cleanup 对比会抓）。

### 4.4 D-N：下载完成通知（r2：设置开关；`d_n/`）

**r2 前置**：记录 设置 → 通知 → JZ 音乐 的系统权限（`未询问 / 已允许 / 已拒绝`）与勿扰状态；记录 App 内「下载完成通知」开关状态（**应为关**；若为开 → 先关并重拍 pre/记录）；网络可用；收藏/设置基线不动；勿扰建议临时关闭或允许 JZ 音乐通知（否则看不到横幅/通知，记录实际）。下载用搜索/播放页下载入口，标准档；约 2–3 首（默认关 1 次、允许前台/后台各 1 次、拒绝/关闭 1 次；同一首不可重复下载 → 选不同歌或先删再下）。**不要**改 `settings.exportFavorites` 或存储组其它开关；**不要卸载 App**（丢旧数据且无法恢复 pre；系统权限已确定时不能重置为未询问，如实记录）。**每一步记录系统权限状态、App 开关状态、是否出现权限弹窗（截图）、下载是否完成、是否出现通知**。

**步骤与顺序建议**（尽量少切换权限/开关）：

1. **默认关 + 首次下载不弹窗**（`sys.notify.default_off`，必需）：确认 App 内「下载完成通知」为**关**（截图 `m8-n-00-default-off.png`）；App 在前台发起第 1 次下载 → **不应出现系统通知权限弹窗**；下载应正常进行并完成（下载页/下载面板显示完成）；**不应出现完成通知**（前台/横幅/通知中心均无；`deliveringEnabled=false`）；等待完成期间截图/记录；完成后拍 `d_n/default-off.json`（快照设置 `downloadNotifications` 缺省/false）与 `m8-n-01-default-off-completed.png`。若首次下载仍弹权限窗 → fail（K8-r2 回归）；若下载因通知关而失败 → fail。
2. **打开开关 → 系统允许/拒绝弹窗**（并入 `allow_fg`/`deny_download` 的权限切换步，不单列 check）：
   - 若 pre 系统权限为**未询问**：设置页把「下载完成通知」打开 → 系统应弹「允许/拒绝」；**先按本步后续需要选择**：要走允许链路就点**允许**（截图 `m8-n-02-permission-allow.png`；开关应保持开并落盘）；要走拒绝链路可先点**拒绝**（截图 `m8-n-02-permission-deny.png`；开关应回关，说明行变「通知权限被关闭，请到系统设置 → JZ 音乐 里打开。」）。记录实际。
   - 若 pre 已是**已允许**：打开开关**不应再弹窗**，开关直接开；记录「系统已授权，无弹窗（不可重置，不写弹窗已验）」。
   - 若 pre 已是**已拒绝**：打开开关**不应再弹窗**，开关应回关 + 提示去系统设置；记录。后续允许链路需先在系统设置把「允许通知」打开，再回 App 打开开关（已授权直接开、不弹窗）。
3. **允许 + 前台完成通知**（`sys.notify.allow_fg`）：确保系统权限=允许、App 开关=开（`settings.downloadNotifications == true`）；App 保持前台，发起一次下载（不同曲目）→ 完成时应出现**横幅/通知**（`willPresent → [.banner, .sound]`；标题 `下载完成`、正文 `<歌名> - <歌手>`）；及时截图 `m8-n-03-foreground-banner.png`；记录通知出现/声音；截不到则用通知中心/锁屏截图并记录实际。若没出现 → 查权限/勿扰/系统通知设置；仍无 → fail。
4. **点击通知 → 下载页**（`sys.notify.tap`）：在上一步前台横幅或下面后台通知出现时**点通知** → App 回前台并落**下载页**（`下载` Tab，下载列表/完成行可见）；截图 `m8-n-04-tap-downloads.png`。若点后只回原页面/不落下载页 → fail（记录实际落点）。建议至少验一次「后台完成通知点击」（可在第 5 步做）。
5. **允许 + 后台完成**（`sys.notify.allow_bg`）：系统权限=允许、App 开关=开；发起另一次下载 → 立即按 home 退后台（或锁屏）→ 等下载完成（约 10–40s，视曲目/网络）→ 应在通知中心/锁屏/横幅看到完成通知（标题 `下载完成`）；机主截图（通知中心/锁屏，归档 `d_n/m8-n-05-background-notice.png`）并观察；点击该通知 → 应落下载页（与 `sys.notify.tap` 合并互证；若点击后 App 冷启动/前台 → 记录）。若后台完成无通知 → 排查权限/勿扰/低电量/通知摘要（iOS 可能延迟汇总，记录实际等待）；仍无 → 如实 fail 或让 lead 判定（不要用前台成功冒充后台）。
6. **拒绝/关闭 → 下载仍完成**（`sys.notify.deny_download`）：两种入口任选其一并记录实际（有则都做）：
   - **系统已拒绝 + 打开开关**：系统设置 → 通知 → JZ 音乐 → 关闭「允许通知」（若当前允许）；回 App，确认开关回关（或手动打开再被回关）；说明行显示「通知权限被关闭，请到系统设置 → JZ 音乐 里打开。」（截图 `m8-n-06-denied-notice.png`）；发起一次下载 → 不应弹权限（已拒绝）→ 下载正常完成、可播放，**无通知**；截图 `m8-n-07-denied-completed.png`。
   - **开关关（默认/手动关）**：保持系统允许但 App 开关关；发起下载 → 应完成且**不发通知**；记录。
   关闭开关只停发通知、不撤销系统授权（可回系统设置确认授权仍在）。
7. **重启保留 + 收尾**：在开关=开且系统允许时杀 App 重开 → 设置页开关应仍为开（`DownloadNotificationCenter` 启动 reconcile 保持）；截图 `d_n/m8-n-08-relaunch-on.png`。收尾时把 App 开关**关闭**（`downloadNotifications == false`），并恢复系统通知权限到 pre 状态（pre 已允许→保持允许；pre 拒绝→拒绝；pre 未询问→如实际已变为允许/拒绝，记录并**不能**通过卸载重置；需在 `d_n/notes` 说明）；拍 `d_n/final.json` 确认 `downloadNotifications == false`。
8. **下载列表/数量核对**：记录本轮下载曲目（标题/数量）到 `d_n/downloads.txt`；下载行数/`已完成` 可见；供 cleanup 删除与 `post` 对比。
9. **可选诊断**：设置 → 播放诊断 → 复制全部 → `d_n/diag-copy.txt`；r2 期望可见 `notification.toggle:<enabled|disabled|denied>`、`notification.reconcile:disabled`（若撤权）、`download.notification-add-failed:<error>`（若添加失败）、`notification.tap`（若实现记录；以实际为准）；**不再有** `notification.prepare:*`；若诊断未含某事件不据此单独判红（人证 + 系统通知截图为主）。

**对应 check**：`sys.notify.default_off`（必需，替代旧 `first_enqueue`）、`sys.notify.allow_fg`、`sys.notify.allow_bg`、`sys.notify.deny_download`、`sys.notify.tap`（5 项）。

**失败处置**：默认关仍弹权限/发通知 → fail；打开开关（未询问）不弹系统窗 → fail（记录系统权限 pre 状态）；拒绝后开关没回关/无提示 → fail；被拒后下载失败/卡住/丢下载 → fail；允许后前台无横幅 → 查 delegate/勿扰/系统设置并记录；后台完成无通知 → 记录实际等待/通知中心；点击通知不落下载页 → fail；**不要**为了触发弹窗而卸载 App；系统已是已允许/已拒绝时无法观察弹窗 → 在 detail 写清「pre 已确定，无法重置」，不写弹窗已验；可验的 `allow_*`/`deny_download`/`tap` 仍必须验。

### 4.5 D-E 人工部分：Files / 分享 / 深链

**A. Files App（`sys.export.files_visible`、`sys.export.openable`）** — 在自动 `M8_SYS_EXPORT` + `--pull-exports` + `--export-scan-json` 之后：
1. 打开系统「文件」App → 浏览 → 我的 iPhone → **JZ 音乐** → **诊断**；应看到新增的 `diagnostics-<UTC>.json`（与既有 `favorites-*.json` 并列；文件名与 `export-pull/` / `export-scan.json` 对得上）；截图 `d_e/m8-e-files-01.png`。
2. 点该 `diagnostics-*.json` → 应能预览/打开（纯 JSON 文本；不是 ZIP/二进制/乱码）；可看到 `format`/`app`/`device`/`logs` 等字段；截图 `d_e/m8-e-files-02-open.png`。
3. 确认 `favorites-*.json` 仍在、未被覆盖/改名；诊断文件与收藏文件不混（诊断文件是 `diagnostics-` 前缀、内容为 `jz-diagnostics`；`favorites-` 保持在原处）。
4. 记录实际路径显示（「文件 › JZ 音乐 › 诊断」或系统实际措辞）；若 Files 中看不到 → fail（检查 `UIFileSharingEnabled`/`LSSupportsOpeningDocumentsInPlace`，记录截图）。**本步不删除文件**（cleanup 再删）。
**B. 分享面板（`sys.share.panel`、`sys.share.no_link`）** — 在自动 `M8_SYS_SHARE` 之后：
1. 查看/复现：收藏第 1 行起播 → MiniPlayer → 播放页 → 右上更多 → 分享 → 系统分享面板弹出；结合 `d_e/share/m8-share-05-system-sheet.png` 或机主复现观察；截图/记录面板预览文案。
2. 文案应含：《歌名》· 歌手 · 专辑 · 来源（如 `来自网易云`/`来自 B站`，按实际平台）；**不含** `http`/`https`/`://`/`sign=`/`token=`/接口地址/封面域名/直链；可点「拷贝」粘贴到备忘录/发给机主自己核对（可选）；记录接收方式（拷贝/备忘录即可，不强制发第三方）。截图 `d_e/m8-e-share-01.png`（若自动截图已足够可复用）。
3. 若面板文案出现链接/签名/接口字段 → fail；若面板未弹出 → 看更多弹层是否点中/系统 ShareLink 行为，记录。
**C. 深链（`sys.deeplink.discover`、`sys.deeplink.routes`、`sys.deeplink.unknown`）** — 用 Safari 地址栏或 Shortcuts「打开 URL」逐条打开（每条约 2s；遇到系统「在 JZ 音乐中打开？」选打开）：
- **`jzmusic://discover`**：App 冷启动（先杀 App）落发现页根部；App 在前台（如收藏/设置）时打开 → 回发现页；不自动播放、不弹播放页。截图 `d_e/deeplink/m8-dl-discover.png`。
- **`jzmusic://favorites`** → 收藏页；**`jzmusic://recognize`** → 识曲页（仅打开，不自动开录；`点一下麦克风` 静止态为正确）；**`jzmusic://downloads`** → 下载页；**`jzmusic://settings`** → 设置页；**`jzmusic://search?q=晴天`** → 搜索页已填词并出结果（若 Safari/Shortcuts 对中文编码不稳，可用 percent 编码 `jzmusic://search?q=%E6%99%B4%E5%A4%A9`，两者等价）；**`jzmusic://player`**：**无当前曲**时（先杀 App 重开、断点静默/无当前曲）→ 发现页根部（不白屏）；**有当前曲**时（先起播一首再打开）→ 打开播放页。逐条记录落点；截图（可合并 `m8-dl-routes-*.png`）。
- **未知/坏目标**：先让 App 在前台（任意页面；可开着播放页）→ 打开 `jzmusic://no-such-target`（或 `jzmusic://discover/unknown`、`jzmusic://search?q=%ZZ` 等坏编码）→ 应落**发现页根部** + 顶部提示 `这个链接没有对应页面，已回到发现页`（不白屏、不弹播放页、不崩）；**保持 App 在运行且提示可见** → 立即告知 Agent 跑 `M8_SYS_DEEPLINK`（keep_existing；不要先杀 App）→ 自动截图/断言；之后机主可点提示右侧 `×` 关闭（可选）。若 App 被意外杀掉 → 提示丢失，重开未知 URL 后再跑 `M8_SYS_DEEPLINK`。
- 记录每条结果到 `manual-report.md`（detail 写落点/截图名/是否重启 App）；`sys.deeplink.unknown` 以「未知链接 → 发现 + 提示 + 不白屏」为准（自动 `sys.deeplink.unknown_notice` 另做机器断言）；若某路由失败 → 对应 detail 写清失败目标（`sys.deeplink.routes` fail）；不阻塞其他目标，但整体不得写 pass 掩盖。
**对应 check**：`sys.export.files_visible`、`sys.export.openable`、`sys.share.panel`、`sys.share.no_link`、`sys.deeplink.discover`、`sys.deeplink.routes`、`sys.deeplink.unknown`（7 项人工）+ 自动 `sys.export.*`、`sys.share.entry`、`sys.deeplink.unknown_notice`、`sys.about.*`。

### 4.6 D-M：G-12 多人 / 第二台设备（`d_m/`）

**前置**：第二台物理设备（另一台 iPhone 或 iPad；同 Apple ID/同签名工具；**若不可得，两个条件项写 `unverified`（原因），`sys.multi.legacy_device` 恒 `unverified`；不得写 pass**）。第二台设备上可安装同一被验包（签名流程同主设备；不要求 USB 接本机；截图由机主提供或两台并排拍）。主设备当前数据状态先记录（收藏 1、下载 0 等；若在 D-N 之后、cleanup 之前，记录实际）。
**步骤**：
1. **`sys.multi.devices`（两设备独立）**：设备 A（主设备）与设备 B 各装同一包、各自打开一次（不登录/无账号）；在 A 上已有数据（收藏 `你比从前快乐`、如已做 D-N 则含下载；或让 A 加 1 首收藏/下载）；在 B 上应**看不到** A 的收藏/下载/最近/设置改动（B 显示自己的空态或原有数据）；在 B 上加 1 首收藏/改一个设置 → A 不受影响；两机无同步/无账号/无云（界面无入口）；记录两台截图（A/B 收藏/下载页），`d_m/m8-m-01-A.png`、`m8-m-02-B.png`；无抓包条件时不做抓包（无账号/无云由 G28/静态守；真机验“互不同步”）。
2. **`sys.multi.overwrite_keep`（覆盖升级保留）**：在设备 B 上准备数据（至少 1 首收藏 + 如可 1 个下载 + 改一个设置如外观/播放模式）→ 用**同一 Apple ID、同一签名工具**重新签名同一被验包（或同版本新构建）→ **覆盖安装**（不卸载）→ 打开：收藏/下载/设置（外观/播放模式等）应保留；关于页/导出仍可用；记录安装前后截图 `d_m/m8-m-03-overwrite-before.png`、`m8-m-04-after.png`。**不要**卸载（卸载后丢数据是另一条 FR-MULTI-002 证据，不用于本项）。
3. **`sys.multi.legacy_device`（第二台旧数据升级，FR-MULTI-003）**：**S1 恒 `unverified`（M9/未验）**；若设备 B 恰有旧 v2.4.x 数据，可只做观察记录（`d_m/m8-m-05-legacy-note.md`），但不得写成已验/pass；正式验收留 M9/G-12。
**对应 check**：`sys.multi.devices`（条件）、`sys.multi.overwrite_keep`（条件）、`sys.multi.legacy_device`（延后，恒 `unverified`）。
**失败处置**：第二台不可得 → 条件项 `unverified`（原因），`unverified_ids` 会记入，`checks` 不含；两机数据串了/同步了 → fail；覆盖安装丢数据 → fail；卸载/换签名丢数据（FR-MULTI-002）另由关于页文案与 M9 真机矩阵覆盖（本片不单独验卸载丢数据）。

### 4.7 cleanup 人工收尾（`cleanup/`、`post/`）

在自动 `M8_SYS_CLEANUP` 与 `device_discover_evidence.py --clean-cache` 之后，机主/Agent 完成：
1. **删除本轮下载**：打开下载页，左滑 D-N 下载的歌曲 → 删除（或编辑多选删除）；确认下载列表回到空态（`还没有下载的歌`）；记录删除的曲目/数量到 `d_n/downloads.txt` 或 `cleanup/notes.md`。`post` 快照会核 `downloads.completed_count==0` 且 `Download/Music` 计数回到 pre（688）。
2. **删除本轮导出诊断文件**：Files App → JZ 音乐 → 诊断 → 删除**本轮新增**的 `diagnostics-*.json`（pre 已有的 diagnostics 若存在则**保留**；**保留既有 `favorites-*.json`，不删不改**）；确认目录文件集与 pre 一致；截图 `cleanup/m8-cleanup-05-files.png`。若故意保留本轮诊断文件作为证据副本，`post` 快照 exports 会与 pre 不一致 → 必须删除（或与 lead 确认并在 unverified 记录，`sys.post.restored` 会 false）。
3. **复原状态**：`carAutoPlay` 回到 ON（若 D-C 关了）；**`downloadNotifications` 回到关闭/false（D-N 必做）**；播放模式 `listLoop`、外观 `system`、识曲 12 秒、心跳熟悉度 0.35 等与 pre 一致；**播放暂停 + 进度拖回 0**（r2：当前曲暂停记忆可保留；`post` 的 `playback_quiet` 按 position<3/空/自然播完核；自然播完记忆也应为 0）；**系统通知权限恢复 pre 状态**（无法重置为未询问时记录实际，`post` 不比较系统权限）；断开蓝牙/车机；恢复系统日期/时间自动设置（若 D-W 改过）；勿扰/自动锁定恢复原设置；收藏回到 pre（若 D-I 空收藏测试过，恢复 1 首 `你比从前快乐`）；搜索/最近/识曲由自动 cleanup 清空；收藏不增不减；**pre 已有 diagnostics 保留、本轮新增删除**。
4. **收尾**：`device_kill_app.py` → 拍 `post/snapshot.json` → `--compare-json` → `--assemble`（§2.4）。`sys.cleanup.files_restored`（人工）在以上 1–3 完成后写 `pass`，detail 记实际删除/复原项；`sys.post.restored`（自动）以快照对比为准，不以人工报告代替。
**对应 check**：`sys.cleanup.actions`（自动）、`sys.cleanup.files_restored`（人工）、`sys.post.restored`（自动）。
**失败处置**：`post` 与 pre 不一致 → 看 `compare.json` 的 `issues`（收藏/下载/设置/导出/旧版/缓存/播放/心跳/三类历史），逐项补清后重拍 post（幂等）；不要改比较器/放宽判据。

### 4.8 `manual-report.md` 模板与解析规则（`device_system_evidence.py --manual-report` 同格式）

**文件路径**：`evidence/v3-M8/device/system/manual-report.md`（真机段填写；真机前不存在/为空模板）。**解析器**：`parse_manual_report`；**36 项人工 check** 与 §5.1 一一对应（`MANUAL_CHECK_IDS`）。`--assemble` 自动读取该文件。

**格式**（表格或行式二选一，可混用；建议表格）：
- 元信息行（必填 `captured_at`/`operator`；可选 `device`/`app_build`/`round`/`notes`）：
  `- captured_at: 2026-12-20T10:00:00+08:00`（ISO 8601 带时区；≥ 被验 commit_time）
  `- operator: 机主（操作/口述）+ Agent 代记`
- 表格行：`| sys.widget.add | pass | 小/中均可添加；截图 d_w/m8-w-01-small.png、m8-w-02-medium.png |`
- 或行式：`sys.widget.add: pass — 小/中均可添加；截图 …`
- 状态：`pass`（实际做到/看到，detail 写证据文件名/现象）、`fail`（实际失败，detail 写现象）、`unverified`（没做/条件不具备，detail 写原因）。**不确定/没听到/没验 → 不要写 pass**；`fail`/`unverified` 必须有 detail。
- 解析规则（`--manual-report` 与 `--assemble` 共用）：
  1. 36 项**全部要出现**；缺 → `missing:<id>`（issue）且该项 check false；未知 `sys.*` → `unknown:<id>`；重复 → `duplicate:<id>`；状态不是 pass/fail/unverified 的 `sys.` 行 → `malformed:<id>`。
  2. 必需项（31 项：36 − 4 条件 − 1 延后）：非 `pass` 即 issue（`fail:<id>` / `unverified-not-accepted:<id>`），`fail`/`unverified` 缺 detail → `missing-detail:<id>`。
  3. 条件项（4 项：`sys.multi.devices`、`sys.multi.overwrite_keep`、`sys.car.bt_hot`、`sys.intent.fav_empty`）：允许 `unverified`（须 detail）；`pass` 才入 `checks`，`unverified` 只入 `unverified_ids`、不判 issue；`fail` 仍 fail。
  4. 延后项（1 项：`sys.multi.legacy_device`）：**必须 `unverified`**（detail 写 `M9/FR-MULTI-003`）；写 `pass` → `deferred-cannot-pass:<id>`；不进入 `checks`。
  5. 缺 `captured_at` / 格式不对 / 缺 `operator` → `missing-meta:*` / `bad-meta:*`。
  6. 顶层 `ok = issues 为空`；`checks[].ok` 仅 `status == "pass"` 为 true。
  7. 真机前模板：全部 `unverified`（见下）；真机段逐项改；`--assemble` 在缺报告时直接红（`manual-report:missing` + 必需项 false）。

**模板（真机前占位；复制后逐项改）**：

```markdown
# M8-S1 真机人工报告（evidence/v3-M8/device/system/manual-report.md）

- captured_at: <实际填写时间 ISO8601 带时区，≥ 被验 commit_time>
- operator: <机主/操作者；Agent 代记写清口述者>
- device: <iPhone 15（iOS 27.x）；第二台设备型号/系统>
- app_build: <JZ-Music-v2.5.0-<sha>-r<N>-ios-unsigned.ipa>
- notes: <通知权限 pre 状态、蓝牙设备、是否改日期、第二台设备可得性、异常/重跑等>

| check_id | status | detail |
|---|---|---|
| sys.widget.add | unverified | 待真机 |
| sys.widget.three_songs | unverified | 待真机 |
| sys.widget.next_day | unverified | 待真机 |
| sys.widget.tap_discover | unverified | 待真机 |
| sys.widget.no_app_group | unverified | 待真机 |
| sys.intent.visible | unverified | 待真机 |
| sys.intent.fav | unverified | 待真机 |
| sys.intent.fav_empty | unverified | 待真机（条件：可不破坏基线才验） |
| sys.intent.recognize | unverified | 待真机 |
| sys.intent.search | unverified | 待真机 |
| sys.intent.cold_start | unverified | 待真机 |
| sys.intent.foreground | unverified | 待真机 |
| sys.intent.playing | unverified | 待真机 |
| sys.car.bt_resume | unverified | 待真机（断开→重连续播当前；r2） |
| sys.car.bt_hot | unverified | 待真机（条件：仅无历史；本机已有历史→unverified，L 覆盖） |
| sys.car.no_trigger | unverified | 待真机 |
| sys.car.playing_untouched | unverified | 待真机 |
| sys.car.switch_off | unverified | 待真机 |
| sys.car.resume_gate | unverified | 待真机（r2：<3s/近尾/自然播完→重开暂停+蓝牙续播当前，不放热门） |
| sys.car.disconnect_pause | unverified | 待真机 |
| sys.notify.default_off | unverified | 待真机（默认关：首次下载不弹窗、下载完成、无通知） |
| sys.notify.allow_fg | unverified | 待真机 |
| sys.notify.allow_bg | unverified | 待真机 |
| sys.notify.deny_download | unverified | 待真机 |
| sys.notify.tap | unverified | 待真机 |
| sys.export.files_visible | unverified | 待真机 |
| sys.export.openable | unverified | 待真机 |
| sys.share.panel | unverified | 待真机 |
| sys.share.no_link | unverified | 待真机 |
| sys.deeplink.discover | unverified | 待真机 |
| sys.deeplink.routes | unverified | 待真机 |
| sys.deeplink.unknown | unverified | 待真机 |
| sys.multi.devices | unverified | 待真机（条件：需第二台设备） |
| sys.multi.overwrite_keep | unverified | 待真机（条件：需第二台设备） |
| sys.multi.legacy_device | unverified | M9/FR-MULTI-003，第二台旧数据升级留 M9/G-12 |
| sys.cleanup.files_restored | unverified | 待真机 |
```

> 填写纪律：`pass` 只写亲眼看到/亲耳听到/机器截图可回看的；detail 指向证据（截图/快照/`diag-copy.txt`/Files 截图）；`fail` 如实写并记 §8.3；`unverified` 写原因。条件/延后项按 §4.8 规则；**任何一项 fail 都会让 `checks.json` 对应 check false + issue**。

## 5 checks 表

### 5.1 `device/system` checks（**50 项**：14 自动 + 36 人工；写入 `checks.json`）

> r2 正常完成时 `checks.json.checks` = **45 项**（50 − 恒延后 `sys.multi.legacy_device` − 4 条件未验：`sys.multi.devices`/`sys.multi.overwrite_keep`/`sys.car.bt_hot`/`sys.intent.fav_empty`；条件项若实际 `pass` 则从 `unverified_ids` 移入 `checks`，最多 49）。`方式`：**自动** = 由场景 manifest / 快照 / export-scan / 人工报告解析经 `--assemble` 判定；**人工** = `manual-report.md` 的 pass/fail/unverified。`§` 列指本清单章节。

| # | check id | 方式 | 判据（机器/人工） | 证据来源 | 章节 |
|---|---|---|---|---|---|
| 1 | `sys.pre.launch` | 自动 | PRE 启动落发现页：`pre-discover`（发现）+ `pre-discover-search`（搜索歌曲）均 ok | `pre/manifest.json` | §2.1/§3 |
| 2 | `sys.pre.baseline` | 自动 | pre 基线有效：收藏 1/下载 0/搜索·最近·识曲 0/心跳 disliked 0/旧版 sha 64hex+记录>0+Music>0/缓存空/断点静默/导出目录可读/设置含 appearance·playMode·recognizeSeconds/各 parse_error null | `pre/snapshot.json` | §2.2 |
| 3 | `sys.about.four_items` | 自动 | 关于页四项齐全：版本 `2.5.0 (1)`、数据在哪（`不需要账号`）、续签与更新（`7 天`/`不会自动检查更新`）、怎么反馈（`诊断与反馈`/`发给发包的人`） | `d_e/about/manifest.json` + 截图 | §3/§4.5 |
| 4 | `sys.about.retention` | 自动 | 留存三句：`覆盖安装`、`换新机`、`数据只在本机`（含分组标题 `数据保留规则`） | `d_e/about/manifest.json` | §3 |
| 5 | `sys.about.export_cta` | 自动 | 关于页导出 CTA 可见（`导出诊断文件`）且导出成功结果（`已导出`）出现 | `d_e/about/manifest.json` + `d_e/export/manifest.json` | §3/§4.5 |
| 6 | `sys.about.copyright` | 自动 | 版权声明：`第三方公开接口` + `版权归各平台所有` | `d_e/about/manifest.json` | §3 |
| 7 | `sys.export.fields` | 自动 | `diagnostics-*.json` 逐份：可打开、format `jz-diagnostics`、schemaVersion 1、K9 必填字段与类型、上限（日志 ≤200、失败 ≤200、收藏 ≤2000、最近 ≤50、event ≤2000）、counts 自洽 | `d_e/export-scan.json` | §5.3/§6 |
| 8 | `sys.export.size_ok` | 自动 | 每份导出诊断 `< 5,000,000` 字节（严格小于） | `d_e/export-scan.json` | §5.3 |
| 9 | `sys.export.no_mix_favorites` | 自动 | 与 `favorites-*.json` 不混：既有 favorites 文件作对照、diagnostics/favorites 前缀分离且互不冒充（无错名/串型） | `d_e/export-pull/`、`d_e/export-scan.json`、`pre/snapshot.json` | §4.5/§5.3 |
| 10 | `sys.export.ui_result` | 自动 | 关于页点 `导出诊断文件` 后出现 `已导出`、含 `diagnostics` 文件名、含下一步（`发给发包的人`）、无 `没成功` | `d_e/export/manifest.json` | §3 |
| 11 | `sys.share.entry` | 自动 | 播放页更多弹层出现 `分享` 且可点开系统分享面板（截图 `m8-share-05-system-sheet.png`） | `d_e/share/manifest.json` + 截图 | §3 |
| 12 | `sys.deeplink.unknown_notice` | 自动 | 手动打开未知 URL 后（keep_existing）：落发现页（`发现`/`搜索歌曲`）、提示 `没有对应页面`、不落播放页（无 `播放列表`） | `d_e/deeplink/manifest.json` | §4.5 |
| 13 | `sys.cleanup.actions` | 自动 | 清空播放缓存（确认）、清空 识曲/最近/搜索历史（确认）、`0 条`/`0 首`、回发现页（`搜索歌曲`） | `cleanup/manifest.json` | §3 |
| 14 | `sys.post.restored` | 自动 | post 与 pre 一致：收藏/下载/设置/导出目录/旧版不变；搜索·最近·识曲 0；心跳事件不倒退、disliked 0；断点静默；缓存空 | `post/snapshot.json` + `pre/snapshot.json` + `compare.json` | §4.7 |
| 15 | `sys.widget.add` | 人工 | 主屏可添加小尺寸与中尺寸 Widget，两尺寸显示正常（非占位/空白） | `manual-report.md` + `d_w/m8-w-01-small.png`、`m8-w-02-medium.png` | §4.1 |
| 16 | `sys.widget.three_songs` | 人工 | 小、中两尺寸都显示组标题 + **3 首**（歌名+歌手），3 首互不重复且与当日 `WidgetPolicies` 复算一致；同日稳定 | `d_w/m8-w-01-small.png`、`m8-w-02-medium.png`（可选 `m8-w-06-same-day.png`） | §4.1 |
| 17 | `sys.widget.next_day` | 人工 | 改系统日期到次日（或跨本地零点）后 3 首换到相邻组、与前一天不同；恢复自动时间 | `d_w/m8-w-03-next-day.png` | §4.1 |
| 18 | `sys.widget.tap_discover` | 人工 | 点整块 Widget → 进 App 落**发现页根部**（冷启动 + 前台）；不自动播放、不弹播放页 | `d_w/m8-w-04-tap-cold.png`、`m8-w-05-tap-foreground.png` | §4.1 |
| 19 | `sys.widget.no_app_group` | 人工 | 无 App Group 仍正常（App 未打开也显示静态池；无共享容器/无 entitlement；静态侧 G28 R4/ipa 核） | `manual-report.md` + 静态证据 | §4.1 |
| 20 | `sys.intent.visible` | 人工 | Shortcuts App 可见 3 个动作：`播放我的收藏`、`听歌识曲`、`搜索歌曲` | `d_i/m8-i-01-shortcuts-visible.png` | §4.2 |
| 21 | `sys.intent.fav` | 人工 | 播放我的收藏（收藏非空）：落收藏页 + 整列随机起播（队列来自收藏，MiniPlayer 可见；不自动弹播放页） | `d_i/m8-i-05-fav-cold.png`（+ 队列截图） | §4.2 |
| 22 | `sys.intent.fav_empty` | 人工（条件） | 空收藏：只落收藏页空态、不播不造假；无法在不破坏基线时验证 → `unverified`（条件项） | `d_i/m8-i-11-fav-empty.png`（若做） | §4.2 |
| 23 | `sys.intent.recognize` | 人工 | 听歌识曲：落识曲页并**自动开始**（非静止 `点一下麦克风`；及时停止） | `d_i/m8-i-07-recognize-cold.png` | §4.2 |
| 24 | `sys.intent.search` | 人工 | 搜索歌曲（`晴天`）：落搜索页、关键词已填 `晴天`、出现结果列表 | `d_i/m8-i-08-search-cold.png` | §4.2 |
| 25 | `sys.intent.cold_start` | 人工 | 杀 App 后从 Shortcuts 运行 3 个动作均生效（落点/起播/自动开始/结果正确；无动作丢失） | `d_i/*-cold.png`、detail | §4.2 |
| 26 | `sys.intent.foreground` | 人工 | App 已在前台时运行 3 个动作均生效（切页/起播/自动开始/结果；不因已在前台而无反应） | `d_i/m8-i-09-foreground-*.png` | §4.2 |
| 27 | `sys.intent.playing` | 人工 | 播放中运行 3 个动作：落点正确、无两路声音叠加（搜索关播放页；识曲停/暂停音乐；收藏整列随机起播） | `d_i/m8-i-10-playing-*.png` + 耳听 | §4.2 |
| 28 | `sys.car.bt_resume` | 人工 | 断开后重连蓝牙/车机：有当前暂停曲（App 存活）→ 继续当前曲（`.playCurrent`，不从头/不换歌/不放热门）；记录实际分支 | `d_c/m8-c-03-resumed.png`、`d_c/resumed.json`、诊断 | §4.3 |
| 29 | `sys.car.bt_hot` | 人工（条件） | 仅**无有效记忆**（首次/清空）→ 热门歌单整列起播（非单曲/非造假）；失败/离线不播只诊断；本机已有历史、不卸载无法构造 → `unverified`（条件项），L 覆盖 | `manual-report.md`、`d_c/notes`（若另机可补 `m8-c-04-hot.png`） | §4.3 |
| 30 | `sys.car.no_trigger` | 人工 | USB/外放/耳机（必验耳机+外放；USB/AirPlay 如有）不触发自动播放 | `d_c/m8-c-05-*.png`、detail | §4.3 |
| 31 | `sys.car.playing_untouched` | 人工 | 正在播时连接蓝牙/车机：继续原曲原进度，不重启/不换歌/不打断 | `d_c/m8-c-01-playing-untouched.png`、快照 | §4.3 |
| 32 | `sys.car.switch_off` | 人工 | 关闭 `车载自动播放` 后连接车机/蓝牙不触发（无热门/无续播）；之后恢复 ON | `d_c/m8-c-06-switch-off.png`、快照 | §4.3 |
| 33 | `sys.car.resume_gate` | 人工 | r2：三个子例（<3s、离结尾 <8s、自然播完）→ 重开**均记住同一首且暂停**（自然播完 position≈0）；连蓝牙 → **均续播同一首**（自然播完从 0 秒），**不回落热门**；快照数值互证 | `d_c/gate-*.json`、`m8-c-05-gate-*.png` | §4.3 |
| 34 | `sys.car.disconnect_pause` | 人工 | 蓝牙/车机断开（routeLost）→ 音乐暂停（MiniPlayer 暂停；不继续外放） | `d_c/m8-c-02-disconnected-paused.png`、快照 | §4.3 |
| 35 | `sys.notify.default_off` | 人工 | 默认关：首次下载不出现系统通知权限弹窗；下载正常完成；无完成通知 | `d_n/default-off.json`、`m8-n-01-default-off-completed.png`、notes | §4.4 |
| 36 | `sys.notify.allow_fg` | 人工 | 设置页打开开关 + 系统允许（未询问时弹窗点允许；已确定时经系统设置允许、不弹窗），开关保持开；前台完成下载出现横幅/通知（标题 `下载完成`、正文 `<歌名> - <歌手>`） | `d_n/m8-n-02-permission-allow.png`（若弹窗）、`m8-n-03-foreground-banner.png` | §4.4 |
| 37 | `sys.notify.allow_bg` | 人工 | 开关开 + 系统允许 + 后台完成下载：通知到达（通知中心/锁屏/横幅）；记录实际等待 | `d_n/m8-n-05-background-notice.png` | §4.4 |
| 38 | `sys.notify.deny_download` | 人工 | 系统拒绝（或开关关）：打开开关被回关并显示去系统设置提示（若处于拒绝）；下载仍完成、列表正常可播、不卡不丢、无通知；关闭开关不撤销系统授权 | `d_n/m8-n-06-denied-notice.png`、`m8-n-07-denied-completed.png`、下载记录 | §4.4 |
| 39 | `sys.notify.tap` | 人工 | 点击完成通知 → App 回前台落**下载页**（下载 Tab 列表可见） | `d_n/m8-n-04-tap-downloads.png` | §4.4 |
| 40 | `sys.export.files_visible` | 人工 | Files App「JZ 音乐 › 诊断」可见本轮 `diagnostics-*.json`（与 `favorites-*.json` 并列） | `d_e/m8-e-files-01.png` | §4.5 |
| 41 | `sys.export.openable` | 人工 | 文件 App / 普通工具可打开（纯 JSON，可读字段；非 ZIP/乱码） | `d_e/m8-e-files-02-open.png` | §4.5 |
| 42 | `sys.share.panel` | 人工 | 系统分享面板弹出，文案含《歌名》/歌手/专辑/来源（按实际平台） | `d_e/share/m8-share-05-system-sheet.png` 或 `m8-e-share-01.png` | §4.5 |
| 43 | `sys.share.no_link` | 人工 | 面板文案不含 `http`/`://`/`sign=`/`token=`/接口地址/封面域名/直链 | 同上 + `ShareTextTests` | §4.5 |
| 44 | `sys.deeplink.discover` | 人工 | `jzmusic://discover`（含 Widget 点击/外部 URL）→ 发现页根部；冷启动/前台；不自动播放、不弹播放页 | `d_e/deeplink/m8-dl-discover.png` | §4.5 |
| 45 | `sys.deeplink.routes` | 人工 | `/favorites`→收藏、`/recognize`→识曲（只打开不自动开录）、`/downloads`→下载、`/settings`→设置、`/search?q=晴天`→已填词出结果、`/player`→有当前曲开播放页/无当前曲回发现 | `d_e/deeplink/m8-dl-routes-*.png` | §4.5 |
| 46 | `sys.deeplink.unknown` | 人工 | 未知/坏 URL → 发现页 + 提示 `这个链接没有对应页面，已回到发现页`、不白屏、不弹播放页（与自动 `sys.deeplink.unknown_notice` 互证） | `d_e/deeplink/m8-deeplink-02-notice.png` | §4.5 |
| 47 | `sys.multi.devices` | 人工（条件） | 两设备各装、数据独立互不影响（无账号/云/同步）；第二台设备不可得 → `unverified`（条件项） | `d_m/m8-m-01-A.png`、`m8-m-02-B.png` | §4.6 |
| 48 | `sys.multi.overwrite_keep` | 人工（条件） | 同 Apple ID/同签名工具覆盖安装（不卸载）：收藏/下载/设置保留；第二台设备不可得 → `unverified`（条件项） | `d_m/m8-m-03/04-*.png` | §4.6 |
| 49 | `sys.multi.legacy_device` | 人工（延后） | 第二台旧 v2.4.x 设备旧数据升级（FR-MULTI-003）→ **M9/未验**；恒 `unverified`、不得 pass、不入 checks | `manual-report.md`、§9-15 | §4.6 |
| 50 | `sys.cleanup.files_restored` | 人工 | 人工收尾：删除本轮下载、删除本轮 `diagnostics-*.json`（保留 favorites）、复原开关/权限/日期/收藏/断点静默 | `manual-report.md` + `cleanup/m8-cleanup-05-files.png`、`post/snapshot.json` | §4.7 |

> 计数：自动 14（#1–#14）；人工 36（#15–#50，其中条件 4：**#22 `sys.intent.fav_empty`、#29 `sys.car.bt_hot`、#47 `sys.multi.devices`、#48 `sys.multi.overwrite_keep`**；延后 1：#49 `sys.multi.legacy_device`）；总 50。r2 本机预期：4 条件均 `unverified`、1 延后 → `checks.json.checks` = **45**；条件项实际 pass 时相应 +1（最多 49）；延后项永不计入。

### 5.2 L/U/G 级 checks（非 `device/system`，不进 `checks.json`；由 `evidence_m8.py` / CI / `swift test` / UI / 闸覆盖）

> 这些不是真机项，列此仅为「`sys.*` check 总表」与计划 §1 的对应关系；`evidence_m8.py` 用 `swift-test.txt`、`build/v3-uitest.log`、`gates.txt`、`g28-g29-system-drill.log`、`local-verify.txt` 等 criteria 核，**不要**把它们塞进 `device/system/checks.json`（真机前/真机后都不需要；若 sys-manifest 选择纳入，另议）。

| check id | 方式 | 判据 | 证据 / 用例 |
|---|---|---|---|
| `sys.export.empty_logs` | L | 空日志（`logs=[]`）也导出合法 JSON；`counts` 全 0；真机 `export-scan` 也接受 `logs_count==0`（不强制真机空环） | `DiagnosticsExportBuilderTests`（空日志用例）；`swift-test.txt`；`export-scan` 规则 |
| `sys.export.no_backup` | L/G | 关于/导出文案不把诊断称「备份」；不写「不上传」；导出不是备份 | `AboutCopyTests`、`FailureCopy` 断言；G29 R4/G15 |
| `sys.widget.pool` | L | 静态池 4×6=24、`dailyCount=3`、同日本地稳定、相邻两日不同组/3 首不同、8 天一轮、`nextRefresh` 为本地次日 00:00、负日序号 | `WidgetPoliciesTests`、`swift-test.txt`；G28 R3 |
| `sys.intent.inbox` | L | `IntentInbox` FIFO/takeAll 清空/clear/并发 post/先 post 后订阅不丢/wakeup；Intent 只 `post` 且 `openAppWhenRun=true` | `IntentInboxTests`；G28 R1/R2 |
| `sys.intent.demo_seam` | U/G | `JZ_DEMO_INTENT`/`JZ_DEMO_DEEPLINK` 仅 `#if DEBUG` + `JZ_DEMO=1`、只在 `App/JZMusicApp.swift` 读、Release 不读取；UI 走同一 Inbox/路由 | `SystemSurfaceUITests`、G28、Release 源码扫描 |
| `sys.car.rules` | L | 规则全表（r2：车机/蓝牙触发；USB/外放/耳机/AirPlay/unknown 不触发；开关关；resolving/loading/playing 不动；暂停/失败/重开恢复→当前；无当前+有效记忆→restore+play；仅无有效记忆→热门；任意进度/自然播完均算有效记忆；热门空/失败→只诊断）；协调器假路由集成；只监听 `.newDeviceAvailable`；监听只在 `AudioSessionObserver.swift` | `CarAudioRulesTests`、`CarAudioCoordinatorTests`、`PlaybackReducerTests`、`PlaybackEngineTests`；G27/G28 R6/G16/G01 |
| `sys.car.memory` | L | 只要起播过就写快照；重开恢复为暂停态（不自动播/不预取流）；<3s/近尾/自然播完都记住；自然播完/末尾归 0；点播放从记忆/0 续播；`CarAudioCoordinator` restore 后补 `.command(.play)`；旧快照可解码、坏队列不恢复不崩；**启动混音路由观察不占 owner/不写锁屏/仍可正常起播** | `PlaybackReducerTests`、`PlaybackEngineTests`、`CarAudioRulesTests`、`CarAudioCoordinatorTests`、`BiliPlaybackWiringTests`、`HeartbeatPlaybackTests`、`AudioSessionArbiterTests`；`swift-test.txt`（1514） |
| `sys.notify.center` | L | r2：`DownloadNotificationCenter`（11 条：默认关不请求/打开才请求/允许保持开/拒绝回关不再请求/系统已拒不再请求/请求未通过→denied/`deliveringEnabled` 双条件/关开关不请求不撤授权/未决定关开关不请求/reconcile 撤权回关/下载不受通知影响）；`DownloadEngine` 入队不碰权限、完成只通知一次；`DownloadNotifierLive` 仅 `deliveringEnabled` 时 add；文案/G15；新键默认关/legacy 唯一 | `DownloadNotificationCenterTests`、`DownloadEngineTests`、`DownloadNotificationCopyTests`、`SettingsPoliciesTests`；`swift-test.txt` |
| `sys.multi.no_cloud` | G/静态 | 无账号/登录/云/同步/App Group/统计 SDK；无首次引导；关于页「数据只在本机」 | G28 R4、`AboutCopyTests`、静态 grep/依赖清单 |
| `sys.about.copy` | L | 四项/留存三句/到期+以实际签名工具为准/不写不上传/不含 G15 禁用词/关键词保留 | `AboutCopyTests`、G15 |
| `sys.share.text` | L | `ShareText` 全平台（含 B站）无 `http`/`://`/`sign=`/`token=`/封面域名；含歌名/歌手/专辑/来源 | `ShareTextTests`、`DiscoverPoliciesTests` |
| `sys.deeplink.policy` | L | 各路由构造/解析往返、`?q=` 解码、空 q/未知/坏编码→discover+`isKnown:false`、非本 scheme→nil、`/player` 无曲→discover、`widgetURL` | `AppLinkPolicyTests`、G28 R5 |
| `sys.deeplink.unique` | G | `onOpenURL` 唯一（`RootShellView`）；scheme 与 `AppLinkPolicy.scheme` 单一源；`jzmusic://` 字面量只在 `AppLink.swift` | G28 R5、`gates.txt` |
| `sys.search.fr_srch_014` | U | 播放页点「未收录」歌手 → 搜索页已填词并出结果（歌手档）；搜索/播放既有回归 | `SystemSurfaceUITests` / `PlayerUITests`、`DiscoverUITests`；真机抽验见 §9-20 |
| `sys.gates.g28_g29` | G | G28/G29（系统面单一源：Intent 只经 Inbox/Inbox 唯一/Widget 单池只依赖 JZCore/无 App Group/scheme 单一源/Car 规则复用/demo 词根限制；诊断读只点/builder 纯/上限目录前缀单一源/不混收藏/不冒充备份）；G10/G01/G03/G15 回归；红绿考试 + 真实仓库 0 命中 + 变异演练 | `gates.txt`、`g28_*`/`g29_*` + `_test.py`、`g28-g29-system-drill.log` |

### 5.3 `checks.json` 结构与 `--assemble` 口径（与 sys-manifest 的接口）

**路径**：`evidence/v3-M8/device/system/checks.json`（**真机前不存在**；`sys-manifest` 的 `--device` 模式要求存在）。**生成**：

```powershell
py -3.14 tools/dev/device_system_evidence.py --assemble `
  --evidence-root evidence/v3-M8/device/system `
  --out evidence/v3-M8/device/system/checks.json
```

**结构**：

```json
{
  "kind": "m8-system-checks",
  "schema": 1,
  "tool": "device_system_evidence.py",
  "generated_at": "2026-12-20T02:30:00+00:00",
  "evidence_root": "evidence/v3-M8/device/system",
  "check_ids": ["sys.pre.launch", "…50 项…"],
  "checks": [{"id": "sys.pre.launch", "ok": true, "note": "scenario steps ok"}],
  "runs": [
    {"id": "pre", "case": "M8_SYS_PRE", "status": "PASS", "verdict": "PASS",
     "passed": 2, "total": 2, "captured_at": "…", "manifest": "pre/manifest.json"}
  ],
  "issues": [],
  "unverified": ["Widget 真机：添加小/中、3 首、跨日、点击落发现页、无 App Group", "…24 条标题…"],
  "unverified_ids": ["sys.multi.legacy_device"],
  "ok": true
}
```

- `checks`：r2 正常 = 45 项且全 `ok=true`（4 条件未验 + 1 延后不计入）；任一必需人工 fail/unverified/missing、自动 step fail/missing、export-scan issue、pre/post 基线红 → 对应 check `ok=false` 且 `issues` 非空、`ok=false`。
- `runs`：6 个自动场景（`pre`、`d_e/about`、`d_e/export`、`d_e/share`、`d_e/deeplink`、`cleanup`）；`status/verdict` 来自 `mtc_runner` manifest（`PASS`/`FAIL`；缺失 `MISSING`）；`passed/total` 为该轮 results 计数；`sys-manifest` 只接受每条 `verdict=="PASS"`（或 `ok=true`/`passed==total`）。
- `unverified`：24 条 canonical 标题（与 §9、`S1-EVIDENCE-INDEX.md` §4、`judge-s1-request.md` §5 同序同标题；`sys-manifest` 可直接透传到 `manifest.unverified`）。
- `unverified_ids`：条件项 `unverified` 与延后项 id（附加信息；r2 本机预期为 `["sys.multi.devices","sys.multi.overwrite_keep","sys.car.bt_hot","sys.multi.legacy_device","sys.intent.fav_empty"]`，顺序以 `--assemble` 实际为准）。
- **条件/延后规则**：`CONDITIONAL = {sys.multi.devices, sys.multi.overwrite_keep, sys.car.bt_hot, sys.intent.fav_empty}`（`unverified` 允许且不入 `checks`）；`DEFERRED = {sys.multi.legacy_device}`（恒 `unverified`，永不入 `checks`；写 pass → issue）。必需项 `unverified` → issue（不放宽）。
- **与 sys-manifest 约定**：两边**不互相 import**；`sys-manifest` 只读 `checks.json`（+ 证据文件/截图/时间链），不依赖 `device_system_evidence.py` 内部；`device_system_evidence.py` 不写 `manifest*.json`。`checks.json` 是唯一汇总产物；`--selftest` 已合成夹具验证该结构。
- **独立使用（排障/局部复跑）**：
  - `--export-scan-json <out> --export-paths <dir>[,<file>]`（独立扫描；`ok=false` 退出 1；写文件后仍退出 1）；
  - `--manual-report <md> [--manual-report-json <out>]`（独立解析；`ok=false` 退出 1）；
  - `--compare-json <out> --pre <pre.json> --post <post.json>`（独立对比；`ok=false` 退出 1）；
  - `--selftest`（45 PASS，0 FAIL）；`--snapshot-json`、`--pull-exports` 需 USB 真机（真机段用；本机不跑）。

### 5.4 `device/system` 红/绿边界（供裁判）

满足全部才算 `device/system` 绿：`checks.json` 存在；`checks` 非空且全 `ok=true`；`runs` 6 条全 `status/verdict=PASS`；`issues=[]`；`unverified` 与 §9 同序同标题；`manual-report.md` 存在且 36 项齐全（条件/延后允许规则内）；`d_e/export-scan.json` `ok=true`；`pre/post` 快照存在且 `sys.pre.baseline`/`sys.post.restored` true；`d_e/export-pull/` 实文件与 `export-scan.json` sha 一致；截图存在（`device/system/**/*.png` ≥ 20 张；本清单场景 shot 约 21 张 + 人工截图，保守下限 15；最终以实际为准）；`first/last_captured_at ≥ commit_time`；`git diff <被验 commit>..HEAD -- ios-v3/ ios/` 为空。**任一必需 check false、`checks.json` 缺失、必需人工缺项/unverified、自动场景缺轮/FAIL、导出扫描红、post 未复原、G-12 条件项被写成 pass、G-11/FR-MULTI-003 被写成已验 → 红。**

## 6 证据与命名

### 6.1 目录树（真机段；真机前不存在）

```
evidence/v3-M8/device/system/
├── pre/                    snapshot.json, manifest.json, m8-pre-01-launch.png
├── d_e/
│   ├── about/              manifest.json, m8-about-00..07-*.png
│   ├── export/             manifest.json, m8-export-01-cta.png, m8-export-02-result.png
│   ├── export-pull/        diagnostics-<UTC>.json, favorites-<UTC>.json（与设备一致的原始字节）
│   ├── export-pull.json    --pull-exports 摘要（name/bytes/sha256）
│   ├── export-scan.json    --export-scan-json 输出（files/favorites_files/issues/checks）
│   ├── share/              manifest.json, m8-share-01..05-*.png
│   └── deeplink/           manifest.json, m8-deeplink-01-unknown.png, m8-deeplink-02-notice.png
├── d_w/                    m8-w-01-small.png, m8-w-02-medium.png, m8-w-03-next-day.png,
│                           m8-w-04-tap-cold.png, m8-w-05-tap-foreground.png,（可选 m8-w-06-same-day.png）
├── d_i/                    m8-i-01-shortcuts-visible.png … m8-i-10-playing-*.png,（可选 diag-copy.txt）
├── d_c/                    m8-c-01..06-*.png, d_c/{pre-hot,gate-under3,gate-remain,gate-natural,switch-off,...}.json,（可选 diag-copy.txt）
├── d_n/                    m8-n-01..05-*.png, downloads.txt,（可选 diag-copy.txt）
├── d_m/                    m8-m-01-A.png, m8-m-02-B.png, m8-m-03-overwrite-before.png, m8-m-04-after.png,（可选 legacy-note）
├── cleanup/                manifest.json, clean-cache.json, m8-cleanup-01..05-*.png, notes.md
├── post/                   snapshot.json
├── manual-report.md        36 项人工报告（§4.8 模板）
├── manual-report.json      --manual-report 解析输出（可选但建议）
├── compare.json            --compare-json 输出（可选但建议；与 assemble 判定一致）
└── checks.json             --assemble 汇总（真机段最终产物；sys-manifest 消费）
```

- **截图**：自动 `mtc_runner` 的 `shot` 名见 §3（`m8-<轮>-NN-*.png`）；人工截图 `m8-w/i/c/n/m/e-*.png`（机主提供或 Agent 用既有截图工具/手机截图拉取）；全部置于 `device/system/**`，`evidence_m8` 的顶层 `screenshots` 收 `device/**/*.png`。**不设 `shots/` 单独目录**（若 sys-manifest 需要额外 `shots/` 可同时复制；以 `checks.json` 为准）。
- **导出原始文件**：`d_e/export-pull/` 保存从设备拉回的原始字节（未转码/未改写）；`export-scan.json` 的 `sha256/bytes` 必须与文件可重算一致。诊断文件含设备型号/系统版本/日志摘要（不含音频/直链/签名/token/绝对路径/设备名）；作为证据归档，不再分发。
- **快照**：`pre/snapshot.json`、`post/snapshot.json`、`d_c/*.json`；均 `device_system_evidence.py --snapshot-json` 生成（`tool= device_system_evidence.py`、`mode=m8-system-pre-post`）。
- **人工报告**：统一 `manual-report.md`（不按轮拆 JSON）；`--manual-report-json` 输出 `manual-report.json` 便于机器读；截图引用写 detail。
- **证据提交**：真机段证据/工具/文档在 `manifest.json` 前提交；送判期间冻结；失败 attempt 归档 `*-attempt*/`（不覆盖、不删除）。

### 6.2 时间链与源码边界

- 被验 commit = `manifest.git.commit`（`evidence_m8.py` 取 `git log -1 --format=%cI`）；`first_captured_at`/`last_captured_at` 取 `device/system` 引用证据（快照/导出扫描/场景 manifest/人工报告/截图 mtime）的 min/max，**必须 ≥ `commit_time`**。
- 代码 commit/push → CI 四 job 绿 → 取包签名 → 装真机 → 跑轮次 → 证据提交；**设备操作前**先填 §7 的被验 commit/CI run/包名；**设备操作后**不得再改 `ios-v3/`、`ios/`。
- `git diff --name-only <被验 commit>..HEAD -- ios-v3/ ios/` 必须为空（证据/工具/文档可改）；`declarations` 不算数。
- 快照/扫描/人工报告均带 `captured_at`；截图/录屏 mtime 与证据一致；**人工报告 `captured_at` 不得早于 commit**（解析器校验 ISO 格式；`evidence_m8` 校验时间链）。

### 6.3 取证命令清单（真机段；真机前不执行）

见 §2.4 的完整命令块（`--snapshot-json`、`--pull-exports`、`--export-scan-json`、`--compare-json`、`--manual-report`、`--assemble`、`--selftest`、`device_kill_app.py`、`mtc_runner.py`、`device_discover_evidence.py --clean-cache`、可选 `phone_tool.py clipboard-get`）。补充：
- 先验证工具：`py -3.14 tools/dev/device_system_evidence.py --selftest`（应 **45 PASS / 0 FAIL**；不连手机）。
- 场景 JSON 校验：`py -3.14 -m json.tool tools/dev/scenarios/mtc/M8_SYS_<名>.json`。
- `--manual-report` 未达标退出码 1（issues 打印到 stderr）；`--assemble` 未全绿退出码 1；`--export-scan-json`/`--compare-json` 同理。**退出码 0 只表示本次聚合通过，不替代裁判**。

### 6.4 与 `sys-manifest` / `evidence_m8.py` 的接口约定（不依赖彼此文件）

1. `evidence_m8.py`（sys-manifest）只读 `evidence/v3-M8/device/system/checks.json` 与证据文件；**不 import** `device_system_evidence.py`；`checks.json` 缺失/非空/有 false/有 issues/run 非 PASS → `device/system` 红（`--device` 模式）。真机前无该文件 → 不纳入（不红）。
2. `device_system_evidence.py` 不生成 `manifest*.json`、不写 `evidence/v3-M8/manifest*.json`；不依赖 `evidence_m8.py`。
3. `unverified` 的 24 条标题是两边共同口径：真机后 `manifest.unverified` 与 `checks.json.unverified`、checklist §9、`S1-EVIDENCE-INDEX.md` §4、`judge-s1-request.md` §5 **同序同标题**；任何一方追加/改标题必须同步全部（由 lead/sys-manifest 对齐）。
4. `runs` 的 6 个 run id 固定：`pre`、`d_e/about`、`d_e/export`、`d_e/share`、`d_e/deeplink`、`cleanup`；对应 manifest 相对路径见 §3.2。
5. 截图：`device/system/**/*.png`（顶层 `device/**/*.png` 可收）；`evidence_m8` 的 `device` criterion 记 `first/last_captured_at`；`checks.json` 不重复记录截图清单。
6. 若真机段需要局部复跑：重跑后重跑 `--pull-exports`/`--export-scan-json`/`--manual-report`/`--compare-json`/`--assemble`；`checks.json` 始终由 `--assemble` 重生成（不手改）。

## 7 真机前停止线（r2 已回填；2026-12-20，lead）

> 本表按 `docs/dev/v3-M8-plan.md` §7 的 6 条；**r2 状态已回填（2026-12-20）**；人工段状态仍待 §8 回填。**自动段完成、CI simulator 完成后才叫机主接手机做人工段**；未满足不得进入送判。

| # | 停止线项 | 口径 | r2 状态（2026-12-20） | 证据槽 / 负责线 |
|---|---|---|---|---|
| 1 | 代码/测试/闸落地 + 干净 commit/push | S1 范围工作区干净、已 commit/push；被验 commit 后 `git diff --name-only <commit>..HEAD -- ios-v3/ ios/` 为空 | ☑ 已满足：r2 被验 commit `cdc5bcfc`（`v3/m5-library`；`commit_time` 见 `git show -s --format=%cI cdc5bcfc`）；已 push；r1 `ab0d0f40`、过渡 `f20846c4` 已被取代并归档；证据/文档提交只动 docs/tools/evidence；`git diff cdc5bcfc..HEAD -- ios-v3/ ios/` 空 | `local-verify.txt`、`git`；lead |
| 2 | 本机 `verify.sh` 全绿 | **25 闸 + 25 考试** + `swift test` ≥ 新基线（0 skip）+ pbxproj + 旧线冻结只读核对 | ☑ 已满足：25+25（264.9s；gates 单项 264.9s）、executed **1514** / 0 failures / 0 skip（基线 1514）、pbxproj **124** 对象 / 3 target；G28/G29 真实仓库 0 命中 + 演练 M1–M4 预期红（HEAD=cdc5bcfc，17.3s） | `local-verify.txt`、`gates.txt`、`swift-test.txt`、`g28-g29-system-drill.log`；lead |
| 3 | CI 四 job 全绿 | gates/logic/simulator/ipa 全 success；记录 run 号/UI 计数/IPA/包内 Widget+scheme；UI 115 / 0 failed 0 skipped；IPA 含 `PlugIns/JZWidgets.appex`、版本一致、Widget bundle id `com.jz.musichelper.widgets`、`CFBundleURLSchemes == ["jzmusic"]`、无 App Group | ☑ **已满足（r2）**：run **#83**（id `50519953341`，head `cdc5bcfc`）**四 job 全 success**；UI **115 / 0 failed / 0 skipped / TEST SUCCEEDED**（`SystemSurfaceUITests` 8/8、`SettingsUITests` 11/11 含 5 开关/默认关/打开重启保留/无系统窗、既有 107 全绿）；A-1 演练通过；IPA `JZ-Music-v2.5.0-cdc5bcf-r83-ios-unsigned.ipa`（5,201,958 bytes；已签名覆盖安装真机）；`ipa-audit.json` **16/16**（sha256 `330b009120a44a43475c9d91be261087cdeb1e8a657cbd4cb492a36f66a32aca`）。r2 过程：run #82（`f20846c4`）gates/logic 绿，因补 K7 路由观察被 #83 取代（并发取消）；#83 simulator 耗时约 91min（UI 步骤 5087s）。 | `ci/`、`simulator/build/v3-uitest.log`、`ipa/`、`ipa-audit.json`；lead |
| 4 | 真机准备物就绪 | 本清单、6 个 `M8_SYS_*.json`、`device_system_evidence.py --selftest`、`evidence_m8.py` + `m8_s1_evidence_selftest.py`、`judge-v3.md` M8-S1 段、`judge-s1-request.md`、`S1-EVIDENCE-INDEX.md`、预设备 manifest | ☑ 已满足（r2）：清单 v2.0；6 场景 JSON 通过（ABOUT 校准 retention/feedback 滚动；attempt1–3 归档 `work/`）；`device_system_evidence.py --selftest` **45 PASS**；`evidence_m8.py` + `m8_s1_evidence_selftest.py` **63 PASS**；`manifest-pre-device-cdc5bcfc.json` **8/8 无红**（CI 后生成）；judge-v3 r2 段 / 请求 / 索引 r2；`manual-report.md` 已预填 8 项 Agent 实测 pass + 条件项原因，其余待机主 | 本文件、场景、工具、`evidence/v3-M8/*`；lead |
| 5 | 文档回填 | 计划状态/§0.2/§6、`FR-TRACE` M8-S1 段、架构 §4.17（记忆/路由观察/通知开关）、需求文档补记、预设备 manifest 无红 | ☑ 已回填：计划 §0.2 K6-r2/K8-r2、状态；需求 2026-12-20 补记 + 变更需求文档；架构 §4.17；`FR-TRACE` M8 段；本清单；索引/请求；预设备 manifest 待生成 | `docs/**`、`evidence/v3-M8/*`；lead |
| 6 | 停下向老板报告 | CI run/本机判据/清单入口/机主手动项/未验项；**等机主接手机** | **自动段完成，待回报**：CI run #83 四绿 + UI 115/0/0；真机自动段 pre/about/export/share/deeplink 已过、D-W 4/5 与 Files 已实测；人工段（D-W next_day、D-I、D-C、D-N、D-E 剩余人工、D-M、cleanup/post）待机主 | 回报；lead |

**r2 真机前已就绪（本线）**：本清单 v2.0；6 个场景；`device_system_evidence.py`（`--selftest` **45 PASS / 0 FAIL**）；`evidence_m8.py` + `m8_s1_evidence_selftest.py`（**63 PASS**）；`g28-g29-system-drill.log`（HEAD=cdc5bcfc，17.3s）；`ipa-audit.json`（16/16）；`S1-EVIDENCE-INDEX.md`、`judge-s1-request.md`（r2，未判）、`judge-v3.md` M8-S1 段（r2）；`manual-report.md` 模板。
**r2 真机段进度**：自动轮 pre 2/2、about 26/26、export 11/11 + pull/scan、share 6/6（均在新包）；D-C/D-N/D-W/D-I/D-E 人工/D-M/cleanup/post 待机主；`checks.json`/成品 `manifest.json`/`judge-s1.md` 待人工段后生成。

## 8 真机执行与回填（r2 自动段已回填；人工段待填）

> 真机段执行后由执行者回填本节（与 `checks.json`、`manifest.json`、`S1-EVIDENCE-INDEX.md`、`judge-s1-request.md` 同步）。**人工段未完成前不写 PASS**。执行顺序可调但必须在同一被验 commit 上、同一证据批次内。

### 8.1 已跑轮次（r2；人工段待回填）

| 轮次 | 方式 | 结果 | captured_at（+0800） | 关键事实（实测） |
|---|---|---|---|---|
| pre | 自动 | **PASS 2/2** | 2026-12-20 02:15 | 快照 clean：收藏 1 / 下载 0 / 搜索·最近·识曲 0 / 旧版 688 / 缓存空 / 导出仅 favorites / 播放记忆 `你比从前快乐` paused 0.5s / `repeatAll`/`listLoop` / `carAutoPlay=true` / `downloadNotifications=false` / `appearance=system`；旧 3 份 diagnostics 已在 pre 前经 Files 实删（保留 favorites）；`M8_SYS_PRE` 2/2 |
| d_e/about | 自动 | **PASS 26/26** | 2026-12-20 02:16–02:18 | 四项/留存三句/CTA/版权；ABOUT 校准 retention/feedback 滚动（因 r2 暂停记忆 MiniPlayer 占底部）；attempt1–3 归档 `work/` |
| d_e/export | 自动 + 人工 | **自动 PASS 11/11** + pull/scan；Files 已验 | 2026-12-20 02:20 | 新导出 `diagnostics-2026-12-19T18-20-03Z.json`；`export-pull` 1 diagnostics + 1 favorites；`export-scan` files=1 favorites=1 issues=0；Files 截图 `m8-e-files-01/02`（已判 pass） |
| d_e/share | 自动 + 人工 | **自动 PASS 6/6**；面板截图已取；完整文案待机主确认 | 2026-12-20 02:21 | 播放页更多→分享→系统面板截图已取（预览《你比从前快乐》· 吴宗宪…）；文案完整核对待机主 |
| d_e/deeplink | 人工触发 + 自动 | **自动 PASS 4/4**；部分人工已验 | 2026-12-20 02:39 | Safari 打开 `jzmusic://no-such-target` → 提示可见 → `M8_SYS_DEEPLINK` 4/4；`discover`（Widget 点击同 URL）与 `unknown` pass；`favorites` 已验（`m8-dl-favorites.png`）；recognize/downloads/settings/search/player 待机主 |
| d_w | 人工 | **部分 PASS（4/5）**；`next_day` 待机主 | 2026-12-20 02:37 | 主屏已有 JZ 音乐小/中组件（2026-12-20 粤语金曲：光辉岁月/海阔天空/喜欢你）；add/three_songs/tap_discover（冷启动+前台）/no_app_group pass；`next_day` 待改日期到 12-21（影视 OST） |
| d_i | 人工 | 待人工 | 待填 | 3 动作可见；冷启动/前台/播放中；三落点 |
| d_c | 人工 | 待人工 | 待填 | r2：断连续播、任意进度记忆重开暂停+蓝牙续播、自然播完归 0、仅无历史热门（条件 unverified）、反向/正在播/开关/断开 |
| d_n | 人工 | 待人工 | 待填 | r2：默认关不弹窗、打开开关权限、允许前后台、拒绝回关+下载完成、点击 |
| d_m | 人工 | 待人工（预期条件 unverified） | 待填 | 无第二台设备 → `multi.devices`/`multi.overwrite_keep` unverified；`legacy_device` 恒 unverified |
| cleanup | 自动 + 人工 | 待人工段收尾（可重跑） | 待填 | 清三类历史/缓存/播放缓存；人工删本轮下载/本轮 diagnostics、复原开关/权限/日期/断点静默 |
| post | 自动 | 待人工段收尾 | 待填 | `post/snapshot.json` + `compare.json` issues=`[]`（预期 `downloadNotifications` 缺省/ false 等价、post 必须 false；导出文件集回到 pre：仅 favorites） |
| 预算 | — | 自动段约 8 轮；人工段待计（上限 60） | — | 自动段未遇 429/403/验证码；人工段待记录 |

### 8.2 当前停点 / 交付状态（人工段待填）

- **当前停点**：r2 新包自动段完成（pre/about/export/share）；**停在人工段 D-W / D-I / D-C / D-N / D-E 人工 / D-M / cleanup / post**，等机主接手机；`checks.json`/成品 `manifest.json`/独立裁判未生成，**未写 PASS**。
- **真机完成、数据复原**：`<待填：post 快照>`；收藏/下载/搜索/最近/识曲/设置/旧版/导出/缓存/断点；与 pre 的差异逐项说明。
- **被验代码后产品零改动**：`git diff --name-only cdc5bcfc..HEAD -- ios-v3/ ios/` 为空。
- **`checks.json`**：`--assemble` 生成时间 `<待填>`；`checks` 预期 **45** 项全 true（4 条件 unverified + 1 延后；条件 pass 时 +1）；`runs` 6 全 PASS；`issues=[]`；`unverified=24`；`unverified_ids=<待填>`（预期含 `sys.multi.devices`、`sys.multi.overwrite_keep`、`sys.car.bt_hot`、`sys.multi.legacy_device`、`sys.intent.fav_empty`）。
- **导出扫描**：`d_e/export-pull/` `<待填>` 份 diagnostics、`<待填>` 份 favorites；`export-scan.json` 的 bytes/sha256/字段/上限；无混（r2 自动段：1 diagnostics + 1 favorites、issues=0；cleanup 后 post 应回到仅 favorites）。
- **独立裁判**：`evidence/v3-M8/judge-s1.md` = `<待填：PASS/FAIL/attempt>`；FAIL attempt 归档 `judge-s1-attemptN-FAIL.md`；送判期间证据冻结。
- **回填文档**：`S1-EVIDENCE-INDEX.md`、`judge-s1-request.md`、`judge-v3.md` M8-S1 回填、计划状态、`FR-TRACE` M8-S1。

### 8.3 真机发现 / 判据校正（r2；只记录，不预先编造）

| # | 现象（真机） | 处置（工具/场景/判据） | 依据（截图/快照/扫描/人工报告） |
|---|---|---|---|
| 1 | r2 重开有暂停 MiniPlayer 占底部，ABOUT 页「数据只在本机」「诊断记录」「发给发包的人」在旧滚动位置被挤出可视区 | 仅校准 `M8_SYS_ABOUT.json` 的 `scroll_to`（retention `target_y=0.55,tol=0.12`；feedback `target_y=0.48,tol=0.08`）；判据不变；尝试 1–3 归档 `work/` | `m8-about-04-retention.png`、`m8-about-05-feedback.png`；最终 26/26 |
| 2 | 旧包/过渡包遗留 3 份 diagnostics 混在导出目录（会污染 export-pull/scan 与 pre 基线） | 在 pre 前用 Files App 实删 3 份旧 diagnostics（保留 favorites）；pre 导出仅 favorites；本机 `filesdel*` 截图归档 | pre snapshot `exports`；`export-scan` files=1 favorites=1 |
| 3 | K7 原「只在 acquire 时激活会话」→ 重开暂停（未起播）时连蓝牙可能收不到 `.newDeviceAvailable`，无法满足「重开暂停→连蓝牙续播」 | 补 `cdc5bcfc`：`AudioSessionArbiter.activateForRouteObservation()` + `AudioSessionLive` 启动混音观察（不占 owner/不播声音/不打断其他 App；起播重新配独占；`deactivate` 后保留观察）；App 完全未运行/未打开仍需先打开一次；L 新增 arbiter 测试 | `AudioSessionArbiterTests`、`cdc5bcfc`；真机 D-C 待核 |
| 4 | 播放中/暂停中 seek 与历史清理联动的具体操作（r2 需把 post 拖回 0 且 recent=0、media 缓存 0） | 暂停→拖 thumb 到 0→播放约 0.9s→暂停持久化；再清三类历史/播放缓存/发现缓存后拍 pre/post；按实际校准（旧 `work/seek0.json` 不直接复用） | `work/seekpause/*.png`、`work/resetplay2/*.png`、pre snapshot |
| 5 | 待人工段回填 | 待填 | 待填 |

**口径**：只允许校准坐标 / OCR needle / 等待时长 / 场景顺序 / 文档口径；**不得**放宽 check 判据、改 check id、改导出扫描上限/字段要求、改基线判定、改人工报告规则；发现落码与清单不符 → 回报 lead 决策（改契约或修产品，不在证据侧打补丁）；失败 attempt 归档 `*-attempt*/`；不改产品代码（如确需改，回退到真机前流程重出包，另开证据批次）。

### 8.4 证据包与裁判（人工段后填）

- `checks.json` 定位：`checks` **45**（或实际）项、`runs` 6 条、`issues`、`unverified` 24、`unverified_ids`；与 checklist §9 / 索引 §4 / 请求 §5 同序同标题。
- 被验 commit 零改动核对：`git diff --name-only cdc5bcfc..HEAD -- ios-v3/ ios/` 空。
- 独立裁判：`judge-s1.md` `<待填>`；未判前不写 PASS。

### 8.5 复跑/交接提示

- 被验 commit `cdc5bcfc`；r2 自动段证据已落 `evidence/v3-M8/device/system/{pre,d_e/about,d_e/export,d_e/share}`；旧 r1 / `f20846c4` 证据在 `work/superseded-*`，不混入。
- 若需重跑自动段：先 `device_kill_app.py`；pre 基线需干净（cleanup + clean-cache + 暂停拖 0 + 仅 favorites 导出）；ABOUT 需用 r2 校准后的 `target_y`；EXPORT 后 `--pull-exports`/`--export-scan-json`；D-N 下载与 D-C 开关改动后必须 cleanup + 人工收尾 + 重拍 post；`M8_SYS_DEEPLINK` 必须保持 App 进程（提示可见）再跑；改日期后恢复自动时间；`--assemble` 重生成 `checks.json`（不手改）。
- 工具：`device_system_evidence.py --selftest`（45 PASS）；场景 6 个；`evidence_m8.py` 由 sys-manifest 提供；`mtc_runner.py` 字段以本文件 §3 为准。
- 坐标初值以首跑截图校准；`§4` 的步骤以落码实际文案为准（AboutCopy/`FailureCopy`/`AppLinkPolicy.unknownNotice`/`DownloadNotificationCopy` 已对齐，见 §0）。

## 9 已知缺口与 unverified 模板（**24 条**；与 `checks.json.unverified` / 后续 `manifest.unverified` / `S1-EVIDENCE-INDEX.md` §4 / `judge-s1-request.md` §5 **同序同标题**）

> **真机前口径**：以下全部为「待真机 / 未验 / 已登记缺口」；**不得写成已验/PASS**。真机后：可验证项按证据转为已验（并在 §8.1 记实际）；条件项（G-12 第二台、通知首次权限、空收藏）若不可得则保留未验；`FR-MULTI-003`/iPad 恒未验；`unverified` 清单本身（24 条）保留为「边界/未验登记」，不因部分转验而删除条目（被验情况写入 §8 / manifest 的字段/notes）。**manifest 由 sys-manifest 对齐；本清单标题是 canonical。**

1. **Widget 真机：添加小/中、3 首、跨日、点击落发现页、无 App Group** — 添加小/中组件、小/中各 3 首（组标题+歌名/歌手）、跨本地零点/改日期换日、点击落发现页（冷启动+前台、不自动播放/不弹播放页）、无 App Group 正常；真机前全部未验；模拟器无法加主屏 Widget；`ipa` 只证嵌入/版本/审计。
2. **Widget 静态池/组标题/跨时区与系统刷新（L 覆盖池与相邻日）** — 4 组 × 6 首、`dailyCount=3`、同日本地稳定、相邻两天不同组、8 天一轮、`nextRefresh` 本地次日 00:00 由 `WidgetPoliciesTests` 覆盖；真机跨时区、系统刷新延迟（改日期后不立即刷）与组标题 OCR 未验；`sys.widget.three_songs`/`next_day` 按执行日复算核对。
3. **快捷指令真机：Shortcuts 可见、冷启动/前台/播放中三态与落点** — Shortcuts App 里可见 3 个动作、冷启动/前台/播放中三态实跑、收藏页并起播/识曲自动开始/搜索已填词出结果；模拟器只验 `JZ_DEMO_INTENT` 注入路由（同一 Inbox/路由，不是系统 Shortcuts 调用）；真机前全部未验。
4. **冷启动 Intent 同进程信箱** — `openAppWhenRun` 冷启动时 `perform` 与 App 启动是否同进程保留 `IntentInbox.shared`；推断成立，真机核；若丢，需 `NSUserActivity`/其它兜底（另立）；`sys.intent.cold_start` 覆盖该风险。K17 `LaunchGate` 只解决「执行时序」（等 `playback.start()`/种子后再 drain），不替代同进程信箱验证。
5. **车载/记忆真机：任意进度记忆重开暂停+蓝牙续播、断开暂停、正在播不动、反向不触发、开关关；无历史热门（条件）** — 蓝牙音箱/车机：断开→重连续播当前、任意进度记忆（<3s/近尾/自然播完）重开暂停+连蓝牙续播当前（自然播完从 0 秒）、USB/外放/耳机/AirPlay 不触发、正在播不动、开关关不触发、断开暂停；**无历史→热门**在本机不可构造（已有历史且不卸载）→ 条件项 unverified，L 覆盖；全部未验；需蓝牙/车机设备。
6. **车载 K7/路由观察：重开暂停后连蓝牙可收事件（启动混音观察）；App 完全未运行/未打开、启动时已连接不主动触发** — r2 启动时经 `AudioSessionArbiter.activateForRouteObservation()` 建混音观察会话（不占 owner/不播声音/不打断其他 App；真正起播重新配独占），保证重开暂停态下连蓝牙/车机收到 `.newDeviceAvailable`；**App 完全未运行/未打开**时系统可能仍不投递（需先打开一次，与设置说明一致）；启动时已连接不主动触发；真机核。
7. **车载热门失败/离线降级（只记诊断、不造假、无可见提示；假件覆盖）** — 热门加载失败/为空时不造假、不播单曲，只记诊断（`car.autoplay:hot-failed`）；车机场景无可见提示（当前无 Toast 基础设施）；真机可离线触发验证，规则由 `CarAudioCoordinatorTests` 假件覆盖，真机未验。
8. **通知真机：默认关不弹窗、打开开关才请求允许/拒绝、允许前台/后台、拒绝回关+仍完成、点击落下载页** — 默认关首次下载不弹窗/无通知/下载完成；设置页打开开关才请求系统允许/拒绝（仅系统未询问时可观察弹窗；pre 已允许/已拒绝时无法重置，只能经系统设置切换验证）；允许后前台/后台完成通知；拒绝→开关回关+去系统设置提示，下载仍完成；点击落下载页；全部未验；`DownloadNotifierLive` 依赖系统 UN，只能真机。
9. **通知权限已确定无法重置为未询问、勿扰/低电量/通知摘要、重启与系统撤权对账** — 不卸载 App 无法把已确定权限重置为未询问，弹窗路径可能只能记「pre 已确定」；勿扰/低电量/通知摘要对横幅/通知中心的影响、App 开关重启保留与系统撤权后启动 reconcile 回关，单测覆盖中心逻辑（11 条）但真实系统状态切换需真机；真机权限状态切换后需恢复 pre。
10. **导出诊断真机：Files 可见/可打开/字段/<5MB/不混收藏；强制空日志环不可构造（L 覆盖）** — Files App「JZ 音乐 › 诊断」可见/可打开、K9 字段、单份 <5MB、与 `favorites-*.json` 不混、空日志合法（真机无法强制诊断环为空；`DiagnosticsExportBuilderTests` 覆盖空日志；`export-scan` 接受 `logs_count==0`）；不强制真机空环。
11. **关于页四项/留存/导出 CTA 真机截图与版本号联动（本轮不 bump；SettingsUITests 硬编码 2.5.0 (1)）** — 四项/留存/CTA 真机截图与 OCR 核对；版本仍 `2.5.0 (1)`，出包前如 bump 需同步 `SettingsUITests`/截图/本清单；真机前未验。
12. **分享系统面板：无链接/签名文案与接收方；M8_SYS_SHARE 只保证入口与截图** — `ShareText` 全平台无链接/签名由 L 测试覆盖；真机系统分享面板实际文案/接收方（拷贝/备忘录/微信）未验；`M8_SYS_SHARE` 只保证弹层入口、点击与截图；面板为系统 UI，内容由人工核。
13. **G-12 两设备独立（sys.multi.devices）需第二台设备；不可得则登记未验** — 两设备各装、数据互不影响、无账号/云/同步；需第二台物理设备；若不可得写 `unverified`（条件项），不得单机冒充/写 pass。
14. **G-12 覆盖升级保留（sys.multi.overwrite_keep）需同签名覆盖安装** — 同 Apple ID/同签名工具覆盖安装（不卸载）后收藏/下载/设置保留；需第二台设备；不可得写 `unverified`（条件项）；卸载/换签名/换新机丢数据由关于页文案与 M9 矩阵覆盖。
15. **G-12 第二台旧数据升级（FR-MULTI-003，sys.multi.legacy_device）→ M9/未验** — 本片只做通用性静态核对；另一台 v2.4.x 设备旧数据升级留 M9/G-12；manual-report 恒 `unverified`，写 pass 判 issue。
16. **深链全目标真机（favorites/recognize/downloads/settings/search/player/未知/坏 URL）** — Widget 只走 discover；其余目标通过 Safari/Shortcuts 外部 URL 手动验证；`/player` 有当前曲开播放页/无当前曲回发现；未知/坏 URL 提示；冷启动/前台；真机未验（`sys.deeplink.*`）。
17. **通知点击以外的深链** — FR-APP-012 的「通知」分支本轮只做下载完成通知点击 → 下载页；其它通知类型/其它深链来源无；未知/坏链接兜底只覆盖本 scheme。
18. **诊断目录与 iCloud 备份（不在 BackupPolicies.excludedDirectories，本片不改）** — 当前不在 `BackupPolicies.excludedDirectories`；开 iCloud 备份时诊断文件可能随系统备份；本片不改（避免动 M5 已验 FR-SET-010），登记缺口/后续决策。
19. **播放收藏不自动弹播放页（K5 口径）与空收藏只落空态** — K5 口径：播放收藏落收藏页 + MiniPlayer，不自动打开播放页（旧版会弹播放页）；真机按此口径核，若产品改口径另立变更；空收藏仅落收藏页空态、不播不造假（`sys.intent.fav_empty` 条件项，可在不破坏基线时验）。
20. **FR-SRCH-014 点未收录歌手 → 搜索已填词出结果（真机抽验；模拟器/L 覆盖）** — 播放页点「未收录」歌手 → 关播放页 → 发现 Tab → 搜索页已填词并出结果（歌手档）；与搜索 Intent 共用 `submit(keyword:scope:)`；模拟器 UI/路由单测覆盖，真机抽验未验。
21. **错误文案 20 条评审抽看与真机展示（FR-MULTI-007）** — 20 条审计文档与 `ErrorCopyAuditTests` 为 L 级；真机抽看 20 条展示未验；平台显示名/识曲原因/httpStatus 去术语由单测与 G15 守。
22. **iPad（片 2）与 G-11：FR-IPAD-001~009、PadShell/G-11 未开始** — 本片不改 iPad 壳/布局（`RootShellView` 仍为 iPhone 壳）；片 2 方案见 `work/m8-ipad-recon.md`；G-11 需 iPad 真机，S1 不含/不判。
23. **模拟器/Demo 接缝非真机（JZ_DEMO_INTENT/JZ_DEMO_DEEPLINK 仅 DEBUG；模拟器只证同一 Inbox/路由）** — Demo 开关仅 `#if DEBUG` + `JZ_DEMO=1`，真机 Release 不认、真机证据不得使用；模拟器 UI 只证同一 Inbox/路由/程序化搜索，不证明系统 Shortcuts/Widget/通知/蓝牙真实链路。
24. **真机成品/独立裁判：真机前只有预设备 manifest；device/system checks/runs、judge-s1.md 下一段** — 真机前 `device/system`、`checks.json`、成品 `manifest.json`、`judge-s1.md` 均不存在；真机前仅预设备 manifest（施工核对，不用于判决）；独立裁判未判，不写 PASS。

**与计划 §6 的对应**：§6-1 → #1/#2；§6-2 → #3（+ #23 模拟器/真机分工）；§6-3 → #4；§6-4 → #5/#6/#7；§6-5 → #8/#9；§6-6 → #10；§6-7 → #11/#12/#13/#14；§6-8 → #18；§6-9 → #17；§6-10 → #22；§6-11 → #15；§6-12 → #24。细节另含：#16（深链全目标）、#19（K5 口径/空收藏）、#20（FR-SRCH-014）、#21（错误文案 20 条）、#23（Demo/模拟器分工）。
