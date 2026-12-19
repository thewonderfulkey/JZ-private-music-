# v3-M8 施工计划：iPad + 系统面收尾 + 多人

> **状态（2026-12-19 17:00；片 1 非真机段开工）**：M8 实拆 2 片——**片 1 系统面收尾 + 多人**（本轮）／**片 2 iPad 适配**（下一轮）。
> 本轮只做不需要真机实测的部分，做到 **片 1 真机前停止线**（§7）后停下叫机主接手机；真机轮次、成品 `evidence/v3-M8/manifest.json`、独立裁判 `judge-s1.md` 在下一段。
> 片 2 iPad 的勘察与方案已落盘：`work/m8-ipad-recon.md`（8–11 人日量级、需 iPad 模拟器/真机与 G-11），下一轮直接施工；本轮不改 iPad 壳与布局（`RootShellView` 仅做片 1 需要的路由/Intent 接线）。
> 切片依据：`work/m8-spec-recon.md`、`work/m8-sys-recon.md`、`work/m8-ipad-recon.md`、`work/m8-infra-recon.md`；需求 `docs/requirements/2026-12-12-iOS重写-需求文档.md` §5.15/§5.17/§5.18、§9 D-19/D-23、§10.1 G-11/G-12；架构 §4.1/§4.17/§8.6/§8.7、§12 M8 行；原型 `docs/design/2026-12-12-原型/`（关于页、弹层「导出诊断」、P1–P4）。

## 0 范围与切片

| 片 | 交付 | 不做（登记） |
|---|---|---|
| **S1 系统面收尾 + 多人（本轮）** | ① 主屏 Widget：静态池按本地日轮换 3 首、小/中尺寸、点击 `jzmusic://discover`、无 App Group（FR-SYS-003）；② 3 个 App Intents（播放我的收藏 / 听歌识曲 / 搜索歌曲）+ `IntentInbox` + 回前台路由（FR-SYS-004/FR-APP-012）；③ 车载自动播放：`CarAudioRules` 纯规则 + `CarAudioCoordinator` + 路由监听 + 开关消费 + 断点/热门兜底（FR-SYS-005/FR-SET-009）；④ 下载完成通知核验与收口：入队请求权限、完成通知、拒绝不影响、前台横幅、点击落下载页（FR-SYS-006/FR-APP-012）；⑤ 分享收口与证据（FR-SYS-008/FR-PLAY-016）；⑥ 一键导出诊断：`diagnostics-<UTC>.json`（版本/构建/设备/iOS/最近 200 条/设置摘要/下载未解决/收藏与最近播放摘要，<5MB，普通工具可打开，写 `诊断/`）+ About 入口与结果提示（FR-MULTI-004/FR-DATA-007）；⑦ 关于页四项 + 数据保留三句 + 导出 CTA（FR-MULTI-002/006/FR-SET-011）；⑧ 错误文案审计 20 条 + 平台显示名/识曲原因/HTTP 码去术语（FR-MULTI-007）；⑨ `FR-SRCH-014` 程序化搜索（播放页点歌手 → 搜索页已填词并出结果）；⑩ 数据/多人：无账号/无云/无 App Group 静态闸与口径、无首次引导核验（FR-MULTI-001/005）；⑪ 新闸 **G28/G29** + 考试 + 变异演练（25 闸 + 25 考试）；⑫ 真机前清单/场景/取证工具/selftest/judge 请求 | 真机实测（Widget 添加/跨日/点击、快捷指令 App 实跑、蓝牙/车机、通知权限/横幅/点击、Files App 导出、G-12 两设备/覆盖升级/第二台旧数据）；iPad（片 2）；通知点击以外的深链（M9）；成品 manifest/裁判 |
| **S2 iPad（下一轮）** | `PadShell` + 侧栏两栏 + 常驻播放器 + 横竖屏/分屏/键盘/助眠与下载多列（FR-IPAD-001~009）；iPad 模拟器 `PadUITests` + G-11 真机清单 | 本轮不做；方案与断点/文件归属见 `work/m8-ipad-recon.md`（下一轮开工时按老板/lead 拍板定稿） |

**为什么先片 1**：① 现有手机即可验 G-12（Widget/Intents/车载/通知/导出/关于/分享），片 2 的 G-11 需 iPad 真机（架构 R7，设备尚未确认）；② `FR-SRCH-014` 与 Intent「搜索歌曲」共用程序化搜索路由，是两片共用地基；③ 避免把「手机系统面」与「iPad 布局」两类风险混进同一包（一次只动一类风险）。

**K17 补记（2026-12-19，CI #79 期间发现）**：冷启动 Intent 可能早于 `playback.start()` 被首轮 drain → 加 `LaunchGate`（§0.1 K17）；这是结构性启动顺序闸，不是特判；demo 与真机 Shortcuts 同路径。

**本轮不做（明确）**：iPad 壳/布局/键盘/多列（片 2）；通知点击以外的深链（M9）；`FR-MULTI-003` 另一台设备旧数据（M9 实跑，本片只在 checklist 登记）；iCloud 备份排除 `诊断`（改 `BackupPolicies` 会动 M5 已验 FR-SET-010，本片不改，登记缺口）；旧 `ios/` 冻结线；`TRACE-EXEMPT` 收窄（另立项）。

## 0.1 S1 口径裁决（lead 定稿；实现前唯一口径）

| # | 事项 | 本片口径 | 依据 / 登记 |
|---|---|---|---|
| **K1** | Widget 静态池与轮换 | 池放 `JZCore/Policies/WidgetPolicies.swift`（Widget target 已依赖 JZCore）：**4 组 × 6 首**（华语经典/粤语金曲/影视 OST/欧美热单，共 24 首，全部为静态数据）。`dayIndex` = 本地日序号（以 2026-01-01 本地零点为基准，按日历天差，支持负值取模）；`group = floorMod(dayIndex, 4)`；组内起始 `= (floorDiv(dayIndex, 4) % 2) * 3`；取 **3 首**。→ 同日本地稳定、相邻两天必不同组（3 首不同）、8 天一轮。时间线给未来 7 天 entry + `policy: .after(本地次日 00:00)` | FR-SYS-003；旧版 UTC 日（北京 08:00 才换）与 medium 4 首是缺陷，不继承；池只给 Widget 用，**不进发现页、不复活 `DiscoverCatalog`**（G22 R4 仍禁该词）；登记 ADR：Widget 池不是发现页冷启动种子 |
| **K2** | Widget 点击落点 | 整块 Widget → `jzmusic://discover` → **发现页根部**；不自动播放、不弹播放页；有当前曲时 MiniPlayer 自然可见 | FR-SYS-003「合理落点、不白屏」；架构 §4.17 原写「点击深链到播放页」——因无 App Group、静态池不在主 App 数据里、冷启动无当前曲，改落发现页；**修订架构 §4.17 并在此登记**；若产品坚持播放页，另开「今日精选」页（B 方案），本轮不做 |
| **K3** | Widget bundle id | `com.jz.musichelper.widget` → **`com.jz.musichelper.widgets`**（对齐需求 C7 与旧版；`project.pbxproj` 两处 + 计划/证据说明） | 需求 C7（`...widgets`）；旧桌面已添加的 Widget 迁移兼容；无数据迁移风险（旧 Widget 无用户数据） |
| **K4** | 深链与 Intent 统一路由 | `AppLinkPolicy`（JZCore）管 scheme/URL 构造/解析：`jzmusic://discover|favorites|recognize|downloads|settings|search?q=|player`；非本 scheme 忽略（返回 nil）；本 scheme 未知/坏目标 → 发现页根部 + 页面提示「这个链接没有对应页面，已回到发现页」；`/player` 有当前曲才开播放页，否则发现页。`IntentInbox`（JZCore actor）只传意图值；`AppIntentRouter`（Features）统一处理 Intent 与深链；回前台只在一处 drain | FR-APP-012；架构 §8.6；G02 禁 Features `URL(string:)` → URL 解析只在 JZCore `AppLinkPolicy`；`onOpenURL` 只挂 `RootShellView` 一处 |
| **K5** | 三个 Intent 行为 | ① `playFavorites`：回前台 → 关播放页/侧栏 → 切收藏 Tab → `await favorites.start()` → 取 `entries`；空 → 只停收藏页空态（不播、不造假）；非空 → `player.shuffleAll(tracks, origin: .favorites)`（唯一队列入口；**不自动打开播放页**，落点保持收藏页 + MiniPlayer）；② `startRecognition`：关播放页/侧栏 → 切识曲 Tab → `recognizeModel.requestAutoStart()`，由识曲页先 `startObserving` 再消费自动开始（busy 时忽略；非 busy 开始新一轮）；③ `search(keyword)`：trim 空 → 不动作；非空 → 关播放页/侧栏 → 切发现 Tab → 路由 `.search(keyword:scope: .all)` → `SearchModel.submit(keyword:scope:)` 出结果；④ `openDownloads`（通知点击/测试用）：切下载 Tab。`openAppWhenRun = true`；Intent 里只 `IntentInbox.shared.post` | FR-SYS-004 / FR-APP-012（判据原文：播放我的收藏→收藏页并起播；识曲→识曲页自动开始；搜索「晴天」→搜索页已填词并出结果）；旧版弹播放页会盖住收藏页，不继承 |
| **K6** | 车机判定与动作 | 复用 `AudioRoute.isCarLike`（车机 + 蓝牙；USB/外放/耳机/AirPlay/unknown 不触发）；`CarAudioRules.action(enabled:phase:hasCurrentTrack:route:snapshot:)`：开关关/非车里 → `.none`；`phase` 为 resolving/loading/playing → `.none`；已有当前曲 → `.playCurrent`（含暂停续播/失败重试）；否则快照可续（复用 `PlaybackRestoreRules.shouldResume`：播过≥3s、离结尾≥8s、上轮非自然播完）→ `.restore(snapshot)`；否则 `.playHot`（走 `DiscoverRepository.loadChartSongs(force:false)` → `QueueStarter.playAll`；失败/空 → 只记诊断，不造假）。不新增 3s/8s 阈值、不改播放核心 | FR-SYS-005；FR-PLAY-012；旧版 `CarAudioAutoPlay` 语义；G01/G16/G27 约束 |
| **K7** | 车机路由监听与触发时机 | 监听放 `JZAudio/AudioSessionObserver.swift` 内新增 `CarAudioRouteMonitorLive`（G27 R2 只允许该文件与 `AudioSessionLive.swift` 出现 `AVAudioSession`；**不新建 AVAudioSession 文件**）；只处理 `routeChangeNotification` 的 `.newDeviceAvailable`，复用 `AudioRouteMapping.currentRoute()`。**只响应连接事件**，不在启动/回前台主动读路由（避免带蓝牙耳机打开 App 就自动放歌）。已知缺口登记：App 不在运行/会话未激活时连接车机可能收不到事件——真机段验证；不够再评估被动监听会话（另立 ADR） | 架构 §4.17 `CarAudioRules`；旧版行为；设置页既有说明「App 被系统杀掉后需先打开一次」 |
| **K8** | 通知权限时机与前台/点击 | ① 首次**发起下载入队**时（`DownloadEngine.enqueue` 新任务）异步调 `DownloadNotifying.prepare()` 请求权限（不阻塞下载；`.notDetermined` 才问；被拒只记一次诊断）；② `completed` 只在已授权时 `add`；若完成时仍 `.notDetermined`（极快/后台/未走 enqueue 的导入）再请求一次兜底；③ `AppDelegate` 加 `UNUserNotificationCenterDelegate`：前台 `[.banner, .sound]`；点击 → `IntentInbox.shared.post(.openDownloads)` → 回前台落下载页；④ 不新增设置开关，保持 11 组/4 开关；⑤ 通知标题用 `FailureCopy.downloadDone` | FR-SYS-006 / FR-APP-012；旧版在开始下载时请求；M5 已验「拒绝不影响下载」保持 |
| **K9** | 导出诊断文件 | 文件名 `diagnostics-<UTC ISO8601 :→->.json`；目录 `ExportPolicies.directory`（`诊断`，`Documents` 下，Files App 可见）；**单文件 JSON**（非 ZIP；可被普通工具打开）；字段：`format`/`schemaVersion`/`generatedAt`/`app{version,build}`/`device{modelIdentifier,modelName,systemName,systemVersion}`/`lastLaunch{stage,cleanExit}`/`settings{...11 个类型化键}`/`logs[{level,at,event}]`（≤200，event 截断 2000 字符）/`downloadFailures[{title,artist,kind,failureCode,reason}]`（失败 + 文件丢失）/`favorites[{title,artist,album,platform,trackID}]`（紧凑，最多 2000）/`recentPlays[...]`（≤50）/`counts{...total/included,truncated}`；**< 5,000,000 字节**（超限确定性裁剪：先丢最旧日志 → 再丢收藏尾部 → 再丢最近播放尾部；仍超抛 `AppFailure.unknown("diagnostics-too-large")`）；不含音频/直链/签名/token/绝对路径/设备名；**不是备份**（“数据在哪/怎么反馈”文案不写备份） | FR-MULTI-004 / FR-DATA-007；原型弹层与 About CTA；`ExportPolicies` 唯一来源；G29/G10/G01 |
| **K10** | 导出入口与旧按钮 | 关于页主 CTA「导出诊断文件」（`about.exportDiagnostics`）+ 结果提示 `about.exportDiagnostics.result`；设置存储组既有「导出收藏数据（排查用）」`settings.exportFavorites` **保持原样**（写 `诊断/favorites-*.json`，M5 已验）；两个提示分开（`settings.exportNote` vs `about.exportDiagnostics.result`），不做合并/改名 | FR-DATA-007「同一入口」= 关于页诊断导出为主入口并含收藏/播放摘要；保留旧入口避免破坏 M5 已验与 `SettingsUITests`；`ExportPolicies.favoritesPrefix != diagnosticsPrefix` |
| **K11** | 关于页四项与留存 | `AboutCopy`（JZCore）承载全部文案；顺序：版本/构建号 → 数据在哪 → 续签与更新（到期 + 怎么更新）→ 数据保留规则（三句，保留 `about.retention.install/uninstall/local`）→ 诊断与反馈（保留 `about.diagnostics` 条数 + `about.feedback` + 导出 CTA）→ 版权。留存三句：`覆盖安装（同一个签名身份、不先卸载）：数据保留。` / `卸载 App、换签名身份或换新机：本地数据会丢。` / `不做备份同步，数据只在本机。`（既有断言关键词「覆盖安装」「换新机」「数据只在本机」保持）。到期文案：免费 Apple ID 约 7 天、付费账号约 1 年，**加「以实际签名工具为准」**；**不写「不上传」**（识曲会上传音频片段，M7 已登记） | FR-MULTI-002/006、FR-SET-011、需求 C6；原型 13-about；G15/G12；`SettingsUITests` 既有断言保留 |
| **K12** | 错误文案审计 | 产出 `docs/dev/v3-M8-error-copy-audit.md`（20 条：原文 / 问题 / 改为 / 下一步）；`ErrorCopyAuditTests` 断言 20 条代表文案：无内部术语黑名单（http/url/json/timeout/domain/nsurl/avfoundation/fingerprint/wasm/token/rawValue/-1009/code=/小写平台码作为平台名/“指纹组件”“采集会话”“音频转换”等）+ 失败类含下一步词；`FailureCopy.platformUnavailable` 改用 `ShareText.displayName`（一套平台显示名）；`httpStatus` 改「服务器暂时没响应，稍后重试」；识曲通道原因改普通人话；同步更新 `RecognizeRulesTests`/`RecognizeEngineTests`/`SleepCopyTests` 中旧断言 | FR-MULTI-007；G15；旧文案见 `FailureCopy.swift:81-86,116-137` |
| **K13** | 分享 | 不改 `MoreMenu`/`ShareText`；补 `ShareTextTests` 全平台无 URL/签名参数化；`SystemSurfaceUITests` 断言更多菜单分享入口存在且不崩；状态更新为通过（自动）+ 真机待验 | FR-SYS-008 / FR-PLAY-016；`FR-TRACE` 旧「未开始」行修正 |
| **K14** | 多人/数据规则 | 代码无账号/云/同步/App Group（G28 守）；关于页文案说明数据只在本机；不新增引导页（走查/G28 可选）；`FR-MULTI-003` 另一台设备旧数据与 G-12 两设备属真机段（checklist 覆盖，未验登记） | FR-MULTI-001/002/003/005；D-23；架构 R7 |
| **K15** | FR-SRCH-014 收口 | 播放页「未收录歌手」→ 关播放页 → 切发现 Tab → 设 `scope=.artist`、路由 `.search(keyword:)` → 搜索页自动出结果（与 Intent 共用 `submit(keyword:scope:)`）；iPhone 一并改 | FR-SRCH-014（现「半程」）；`RootShellView.openArtist`；`SearchModel` 新增 `submit(keyword:scope:)`；`DiscoverUITests`/`PlayerUITests` 回归 |
| **K16** | 测试缝（仅 DEBUG + `JZ_DEMO=1`） | `JZ_DEMO_INTENT=playFavorites|startRecognition|search:<kw>|openDownloads`：App 启动 task 里向 `IntentInbox.shared` post，走真实 drain/路由；`JZ_DEMO_DEEPLINK=<url>`：App 把 URL 交给 `RootShellView` 的 `onOpenURL` 同一处理器。**Release 不读取**；不进产品判断；G28 允许 App/UITests 的 demo 词根、禁止 `Sources/**` 出现 | 模拟器可验 Intent/深链落点（真机 Shortcuts/Widget 仍真机验）；与现有 `JZ_SLEEP_*`/`JZ_HEARTBEAT_*` 同模式 |
| **K17** | 冷启动执行闸 | `LaunchGate`（JZCore actor）唯一实现：`AppContainer` 持有，`JZMusicApp` 启动 task 在 `playback.start()` + 车机监听 + 库/下载/心动 + demo 种子 + 测试缝投递之后 `markLaunchReady()`；`AppIntentRouter.drain()` / `handle(_:)` 先 `await launchGate.waitUntilReady()`。原因：快捷指令冷启动时 `perform()` 可能早于 `playback.start()` 投递，若先 drain 会被快照 restore 覆盖队列（`playFavorites`）/被恢复的音乐打断识曲；demo 测试缝与真机 Shortcuts 走同一闸。`LaunchGateTests`（5）钉住先 mark/先 wait/多等待者/幂等/并发；预览/旧调用 `launchGate: nil` 不等待（App 组合根必传） | FR-SYS-004/FR-APP-012（冷启动）；架构 §8.6；`LaunchGate.swift` + `LaunchGateTests` |

## 1 S1 退出判据

> 类型：**L** = JZCoreKit 单测（WSL 可跑）；**G** = 静态闸/考试；**U** = 模拟器 XCUITest；**D** = 真机（下一段，本轮不做）。

| # | 判据 | 判据实现 | FR |
|---|---|---|---|
| **S1-1** | Widget：静态池 4×6、本地日 3 首、相邻日不重复、跨本地零点换日、次刷本地 00:00；Widget 小/中均 3 首、只 import SwiftUI/WidgetKit/JZCore、引用 `WidgetPolicies`/`AppLinkPolicy`、`.widgetURL`；bundle id `...widgets` | `WidgetPoliciesTests`（L）；G28 R3/R4；`check_pbxproj_v3`；CI ipa 嵌入；D：添加/跨日/点击 | FR-SYS-003 |
| **S1-2** | 深链：`AppLinkPolicy` 各路由构造/解析/未知兜底/非本 scheme nil；Info.plist `jzmusic` 与常量一致；`onOpenURL` 唯一；未知 URL → 发现页 + 提示、不白屏；`/player` 无曲 → 发现页 | `AppLinkPolicyTests`（L）；G28 R5；`SystemSurfaceUITests`（U：`JZ_DEMO_DEEPLINK=discover`、未知链接提示）；D：Widget 点击/外部 URL | FR-APP-012 |
| **S1-3** | IntentInbox：FIFO、取空、clear、并发 post、先 post 后订阅不丢、wakeup 触发；3 个 Intent `openAppWhenRun=true` 只 `post`；路由：收藏非空起播整列/空只落收藏页、识曲自动开始、搜索出结果、`openDownloads` 落下载页；回前台/启动都消费、不重复 | `IntentInboxTests`（L）；G28 R1/R2；`SystemSurfaceUITests`（U：`JZ_DEMO_INTENT=search:晴天|startRecognition|playFavorites|openDownloads`）；D：快捷指令 App 实跑 3 动作（冷启动/前台） | FR-SYS-004 / FR-APP-012 |
| **S1-4** | 车载：规则全表（车机/蓝牙触发；USB/外放/耳机/AirPlay/unknown 不触发；开关关；resolving/loading/playing 不动；暂停/失败→当前；快照可续→restore；<3s/余<8s/自然播完→热门；热门空→不播只诊断）；协调器假路由集成；监听只在 `AudioSessionObserver.swift`；启动接线幂等；设置开关即改即生效 | `CarAudioRulesTests`（L）+ `CarAudioCoordinatorTests`（L）；G27/G28 R6/G16/G01；D：蓝牙/车机/USB/耳机/断点/热门/开关 | FR-SYS-005 / FR-SET-009 |
| **S1-5** | 通知：入队 `prepare()` 请求一次且不阻塞；拒绝/失败不影响下载与完成状态；完成只在已授权时 add（未决定兜底请求）；前台横幅；点击 → 下载页 | `DownloadEngineTests`（L：prepare 调用/拒绝不挡）；G28（Intent 仅 inbox）；`SystemSurfaceUITests`（U：`openDownloads` 落点）；D：允许/拒绝/后台/点击 | FR-SYS-006 / FR-APP-012 |
| **S1-6** | 分享：`ShareText` 全平台无 `http`/`://`/`sign=`/`token=`；更多菜单分享入口存在；系统面板真机待验 | `ShareTextTests`（L）；`SystemSurfaceUITests`（U 入口）；D：分享面板文案 | FR-SYS-008 / FR-PLAY-016 |
| **S1-7** | 导出诊断：字段齐全（K9）；日志 ≤200、截断、失败清单 failed+fileMissing、收藏/最近摘要、空日志合法；超限裁剪后 `< 5_000_000` 且合法 JSON；确定性（同输入同字节）；写 `诊断/diagnostics-*.json`、不写 `Data/`、不覆盖/不混 `favorites-`；不读收藏源文件；缺/写失败上抛；G10 marker 仅 exporter | `DiagnosticsExportBuilderTests` + `DiagnosticsExporterTests`（L）；G29/G10/G01/G03；`SettingsUITests`（U 导出提示）；D：Files App 可见/可打开/<5MB/与收藏不混 | FR-MULTI-004 / FR-DATA-007 |
| **S1-8** | 关于页：四项（版本/构建、数据在哪、续签与更新、怎么反馈）+ 留存三句 + 导出 CTA/结果 + 版权；`about.*` 旧标识全保留；导出成功/失败文案可读；`AboutCopyTests` 四项关键句 | `AboutCopyTests` + `SettingsModel` 导出状态（L）；`SettingsUITests` 扩展（U）；D：截图/文案核对 | FR-MULTI-002/006 |
| **S1-9** | 错误文案：20 条审计文档 + `ErrorCopyAuditTests`（黑名单 + 下一步）；平台显示名统一；识曲原因/httpStatus 去术语；既有断言同步；G15 绿 | `ErrorCopyAuditTests`（L）；G15；`docs/dev/v3-M8-error-copy-audit.md`；D：20 条评审抽看 | FR-MULTI-007 |
| **S1-10** | 多人/数据：无账号/云/同步/App Group/统计 SDK（G28 R4 + 静态检查）；无首次引导；关于页「数据只在本机」；`FR-MULTI-003`/G-12 列入真机清单 | G28；`AboutCopyTests`；D：G-12 两设备/覆盖升级/第二台旧数据（未验登记） | FR-MULTI-001/002/003/005 |
| **S1-11** | 播放页点「未收录」歌手 → 搜索页已填词并出结果（歌手档）；搜索/播放既有用例不回归 | `SystemSurfaceUITests` 或 `PlayerUITests` 增用例（U）；`DiscoverUITests`/`PlayerUITests` 回归；G28 R5 | FR-SRCH-014 |
| **S1-12** | 新闸 G28（系统面单一源：Intents 只经 Inbox / Inbox 唯一 / Widget 单池只依赖 JZCore / 无 App Group / scheme 单一源 / Car 规则复用 / 可选 demo 词根限制）与 G29（诊断读只点 / builder 纯 / 上限目录前缀单一源 / 不混收藏 / 不冒充备份）；考试红绿 + 逃逸 + 空仓；真实仓库 0 命中；变异演练 M1–M4 + 交叉闸保持绿；`run_all.py` 25 闸 + 25 考试；README | `g28_*`/`g29_*` + `_test.py`；`tools/dev/g28_g29_system_drill.py` + `evidence/v3-M8/g28-g29-system-drill.log`；`run_all.py`；`tools/gates/README.md` | NFR-TEST / G-2 |
| **S1-13** | 质量门：`verify.sh` 全绿（25 闸 + 25 考试 + `swift test` ≥ 新基线 + 0 skip + pbxproj）；既有 107 UI + 新增 UI 0 失败 0 跳过；CI 4 job 全绿（gates/logic/simulator/ipa）；IPA 含 Widget 嵌入 + 版本 + scheme；预设备 manifest 无红 | 证据：`local-verify.txt`/`gates.txt`/`swift-test.txt`/`build/v3-uitest.log`/`ci/*`/`ipa/*`/`manifest-pre-device-<sha>.json` | G-3/G-4/G-6 |
| **S1-14** | 真机前停止线：checklist、`M8_SYS_*.json`、`device_system_evidence.py`（`--selftest`）、`evidence_m8.py`+`m8_s1_evidence_selftest.py`、`judge-v3.md` M8-S1 段、`judge-s1-request.md`、`S1-EVIDENCE-INDEX.md`、FR-TRACE M8-S1 段、计划状态行、架构/需求口径回填；`unverified` 同序 | 同左；`git diff 被验commit..HEAD -- ios-v3/ ios/` 为空；停在真机前报告 | 全 |

## 2 S1 契约（lead 已冻结；改动先找 lead）

### 2.1 JZCore（纯逻辑，`JZCoreKit/Sources/JZCore/`）

- `LaunchGate.swift`（新，K17）：`public actor LaunchGate { markReady(); waitUntilReady(); isReady; waiterCount(internal) }`；无 I/O/时钟；幂等；先 mark 后 wait 立即返回；多等待者并发；测试 `LaunchGateTests`（5）。
- `IntentInbox.swift`（新）：
  ```swift
  public enum AppIntentRequest: Equatable, Sendable {
      case playFavorites, startRecognition, search(String), openDownloads
  }
  public actor IntentInbox {
      /// singleton-ok 唯一持有者=App 进程：AppIntent.perform 与 SwiftUI 只能通过它交接；测试用新实例
      public static let shared = IntentInbox()
      public init()
      public func post(_ request: AppIntentRequest)   // append + 唤醒 waiters
      public func takeAll() -> [AppIntentRequest]     // 原子取走并清空
      public func clear()
      public func pendingCount() -> Int
      public func wakeups() -> AsyncStream<Void>      // 只发“有新请求”信号；buffer newest 1；先 post 后订阅不丢（首轮 takeAll）
  }
  ```
- `AppLink.swift`（新）：`AppLinkRoute`（`.discover/.favorites/.recognize/.downloads/.settings/.search(String?)/.player`）、`AppLinkRequest{route,isKnown}`、`AppLinkPolicy{scheme="jzmusic"; unknownNotice="这个链接没有对应页面，已回到发现页"; widgetURL; url(for:) -> URL?; parse(_:) -> AppLinkRequest?}`。非本 scheme → nil；本 scheme 未知/坏百分号 → `.discover, isKnown:false`；空 `q` → `.search(nil), isKnown:true`；兼容 `jzmusic:///discover`。**`jzmusic://` 字面量只在此文件**（G28）。
- `Policies/WidgetPolicies.swift`（新）：`WidgetSong{title,artist}`、`WidgetSongGroup{title,songs}`、`WidgetPolicies{dailyCount=3; groups(4×6); picks(for:calendar:); groupTitle(for:calendar:); nextRefresh(after:calendar:)}`。
- `Policies/CarAudioPolicies.swift`（新）：`CarAudioAction{.none,.playCurrent,.restore(PlaybackSnapshot),.playHot}`、`CarAudioRules{action(enabled:phase:hasCurrentTrack:route:snapshot:), canResume(_:)}`；只调 `AudioRoute.isCarLike`、`PlaybackRestoreRules.shouldResume`、`PlaybackPolicies`（不写第二套 3/8）。
- `AboutCopy.swift`（新）：`sectionData/dataLocation/sectionRetention/retentionInstall/retentionUninstall/retentionLocal/sectionRenewal/renewalExpiry/renewalUpdate/sectionFeedback/feedback/sectionDiagnostics/diagnosticsHint/exportButtonTitle/exportHint/copyright`（K11 文案；供 AboutScreen 与 `AboutCopyTests`）。
- `Policies/ExportPolicies.swift`（改）：保留现有；增 `diagnosticsPrefix="diagnostics-"`、`maxDiagnosticsBytes=5_000_000`、`maxDiagnosticsLogEntries=DiagnosticsPolicy.bufferEntries`、`maxDiagnosticsFailures=200`、`maxDiagnosticsEventCharacters=2_000`、`diagnosticsSchemaVersion=1`、`diagnosticsFormat="jz-diagnostics"`、`diagnosticsFileName(at:)`。
- `FailureCopy.swift`（改）：增 `exportDiagnosticsFailed`、`exportDiagnosticsDone(_:)`；`platformUnavailable` 用 `ShareText.displayName`；`httpStatus` 去码；识曲原因去术语（K12）；不动 G15 口径。
- 测试（新）：`IntentInboxTests`、`AppLinkPolicyTests`、`WidgetPoliciesTests`、`CarAudioRulesTests`、`AboutCopyTests`、`ExportPoliciesDiagnosticsTests`、`ErrorCopyAuditTests`；改：`RecognizeRulesTests`/`SleepCopyTests` 等旧断言同步。

### 2.2 JZDomain（`JZCoreKit/Sources/JZDomain/`）

- `Settings/DiagnosticsExportModels.swift`（新）：`DeviceInfo`、`DeviceInfoReading`、`DiagnosticsAppInfo`、`DiagnosticsSettingsSummary`、`DiagnosticsLogEntry`、`DiagnosticsDownloadFailure`、`DiagnosticsFavorite`、`DiagnosticsRecentPlay`、`DiagnosticsLaunchInfo`、`DiagnosticsCounts`、`DiagnosticsReport`、`DiagnosticsExportResult`、`DiagnosticsExporting`（`exportDiagnostics() async throws(AppFailure) -> DiagnosticsExportResult`）。
- `Settings/DiagnosticsExportBuilder.swift`（新）：纯 `DiagnosticsExportBuilder.build(_ input: DiagnosticsExportInput) throws(AppFailure) -> Data`；无 IO/无 `Date()`/无 `try?`；`JSONEncoder`（prettyPrinted + sortedKeys + withoutEscapingSlashes）；确定性裁剪至 `< ExportPolicies.maxDiagnosticsBytes`；`counts` 记录 total/included/truncated。
- `Settings/DiagnosticsExporter.swift`（新）：`struct DiagnosticsExporter: DiagnosticsExporting`；init 收 `files: any FileStore`、`diagnostics: any DiagnosticsReading`、`version: any AppVersionReading`、`device: any DeviceInfoReading`、`settings: SettingsStore`、`launchState: any LaunchStateReading`、`favorites: @Sendable () async -> [FavoriteEntry]`、`recentPlays: @Sendable () async -> [DisplayedTrack]`、`downloadItems: @Sendable () async -> [DownloadItem]`、`clock: @Sendable () -> Date = { Date() }`；**唯一诊断读取行**：`await diagnostics.recentEntries(limit: ExportPolicies.maxDiagnosticsLogEntries) // diagnostics-read-ok 导出诊断只写入文件，不进任何业务分支`；写 `ExportPolicies.directory + "/" + ExportPolicies.diagnosticsFileName(at: clock())`。
- `Audio/CarAudioCoordinator.swift`（新）：`CarRouteObserving{routes() -> AsyncStream<AudioRoute>}`、`CarChartSongsLoading{loadChartSongs(force:) -> Result<[DisplayedTrack], AppFailure>}`、`CarAutoPlayReading{carAutoPlayEnabled() async -> Bool}`；`actor CarAudioCoordinator`（init 含 playback/starter/snapshots/charts/settings/routes/diagnostics；`start()` 幂等订阅；`handle(route:)` 可测；`isHandling` 防重入；动作执行见 K6；诊断 `car.autoplay:resume|restore|hot|hot-failed|ignored`）；`extension DiscoverRepository: CarChartSongsLoading {}`；`extension SettingsStore: CarAutoPlayReading {}`。
- `Download/DownloadPorts.swift`（改）：`DownloadNotifying` 增 `func prepare() async`；`DownloadEngine.enqueue`（新任务分支）`Task { await notifier.prepare() }`；`DownloadFakes.FakeDownloadNotifier` 记 `prepared` 计数；`DownloadEngineTests` 增 prepare/拒绝不挡用例。
- 测试（新）：`DiagnosticsExportBuilderTests`、`DiagnosticsExporterTests`、`CarAudioCoordinatorTests`；改：`DownloadEngineTests`/`DownloadFakes`。

### 2.3 JZPlatform / JZAudio

- `JZPlatform/DeviceInfoLive.swift`（新）：`struct DeviceInfoLive: DeviceInfoReading`；`utsname.machine` + `UIDevice.current.model/systemName/systemVersion`（不读 `name`）。
- `JZAudio/AudioSessionObserver.swift`（改）：文件内新增 `final class CarAudioRouteMonitorLive: CarRouteObserving, @unchecked Sendable`（`EventBroadcaster<AudioRoute>` + `NSLock`；只 `.newDeviceAvailable`；`AudioRouteMapping.currentRoute()`）；**不新建 AVAudioSession 使用文件**。
- `JZAudio/DownloadNotifierLive.swift`（改）：实现 `prepare()`（`.notDetermined` 请求；拒绝记录一次；不抛）；`completed` 已授权才 add，`.notDetermined` 兜底请求后 add；标题用 `FailureCopy.downloadDone`。

### 2.4 JZFeatures（`JZMusicUI/Sources/JZFeatures/`）

- `Shell/AppIntentRouter.swift`（新）：`@MainActor final class AppIntentRouter`，init `(root: Search…, launchGate: LaunchGate? = nil)`（K17：`drain()`/`handle(_:)` 先等闸）；`drain() async`（`IntentInbox.shared.takeAll()` → `route`）、`route(_ request:) async`、`handle(_ url: URL) async`、`route(_ link: AppLinkRequest) async`（K4/K5）；drain 时用 `isDraining` 串行防重入；深链未知设 `root.linkNotice = AppLinkPolicy.unknownNotice`，路由成功清空。
- `Shell/RootViewModel.swift`（改）：`DiscoverRoute` 增 `.search(keyword: String?, scope: SearchScope)`（`SearchScope` 在 JZCore；Hashable 若需）；`var linkNotice: String?`；`openSearch(keyword:scope:)`（切发现、设 searchModel 值、置路径、去重）；`setLinkNotice`/`clearLinkNotice`；保留 `.sleep` 与既有 `openSleep`/`openSidebar`。
- `Shell/RootShellView.swift`（改）：init 末增 `initialDeepLink: URL? = nil`、`launchGate: LaunchGate? = nil`；`.onOpenURL` → router.handle；`.task` 先订阅 `IntentInbox.shared.wakeups()` 再 `await router.drain()` + 循环消费 wakeups + `initialDeepLink`；`.onChange(scenePhase == .active)` 再 drain；`navigationDestination` 增 `.search(keyword:scope:)` → `SearchScreen(model:initialKeyword:initialScope:onSelect:)`；`openArtist(_:)` 走同一 `openSearch(keyword: scope: .artist)`；顶部 overlay `deeplink.notice`（可关闭）；`DiscoverScreen.searchEntry` 改 `NavigationLink(value: DiscoverRoute.search(keyword: nil, scope: .all))`（`DiscoverScreen` 只改这一处；不再自行构造 SearchScreen）。
- `Search/SearchModel.swift`（改）：`submit(keyword:scope:)`（幂等；抑制 `input/scope` 的自动触发后只搜一次；空词不搜）；`inputDidChange`/`scopeDidChange` 尊重 `suppressAutoTriggers`；既有 `submit()`/`chooseHistory` 行为不变。
- `Search/SearchScreen.swift`（改）：init 增 `initialKeyword: String? = nil`、`initialScope: SearchScope? = nil`（默认保持旧调用）；`.task(id:)` 加载历史并在有 initialKeyword 时 `await model.submit(keyword:scope:)`。
- `Recognize/RecognizeModel.swift`（改）：`autoStartRequest` 计数 + `requestAutoStart()` + `consumeAutoStartIfNeeded()`（busy 忽略、已消费不重复、非 busy 调 `start()`）；不改既有 `start/cancel/leave` 语义。
- `Recognize/RecognizeScreen.swift`（改）：`.task { await model.startObserving(); await model.consumeAutoStartIfNeeded() }` + `.onChange(of: model.autoStartRequest)` 消费。
- `Settings/AboutScreen.swift`（改）：K11 结构；identifier 见 §2.6；文案只引 `AboutCopy`/`FailureCopy`；导出按钮 `about.exportDiagnostics` → `Task { await model.exportDiagnostics() }`；结果 `about.exportDiagnostics.result`（成功/失败）。
- `Settings/SettingsModel.swift`（改）：init 增 `diagnosticsExporter: any DiagnosticsExporting`；`diagnosticsExportNote: String?`、`isExportingDiagnostics: Bool`、`exportDiagnostics()`（成功 `FailureCopy.exportDiagnosticsDone`，失败 `FailureCopy.exportDiagnosticsFailed`；导出中禁用重复点击）；`exportFavorites` 保持原样。
- `FeatureFactory.swift`（改）：`makeSettingsModel` 增末尾参数 `diagnosticsExporter: any DiagnosticsExporting`（无默认；App 唯一调用点由 lead 同步）。
- 测试（U）：`UITests/SystemSurfaceUITests.swift`（新）；`UITests/SettingsUITests.swift`（扩 About 用例，保留旧断言）。

### 2.5 App / Widget / Info.plist / pbxproj（lead 写）

- `App/JZIntents.swift`（新）：`PlayFavoritesIntent`/`StartRecognitionIntent`/`SearchMusicIntent`（`openAppWhenRun = true`；只 `await IntentInbox.shared.post(...)`；search trim 空不 post；不出现播放器/模型/URLSession 等）；登记 pbxproj（anchor `AppDelegate.swift`）。
- `App/AppDelegate.swift`（改）：`UNUserNotificationCenterDelegate`；`didFinishLaunching` 设 delegate；`willPresent` → `[.banner, .sound]`；`didReceive` → `IntentInbox.shared.post(.openDownloads)`（用 `Task`）。
- `App/JZMusicApp.swift`（改）：`if container.isPad { RootShellView(...) }`? 片 1 不做 iPad 壳：保持 `RootShellView`，新增 `initialDeepLink`（DEBUG+JZ_DEMO 读 `JZ_DEMO_DEEPLINK`）与 `JZ_DEMO_INTENT`（DEBUG+JZ_DEMO：向 `IntentInbox.shared` post）；启动 task 里 `await container.startCarAudio()`（在 `playback.start()` 之后、`.ready` 之前）。
- `App/AppContainer.swift`（改）：新增 `let carAudio: CarAudioCoordinator`、`let diagnosticsExporter: any DiagnosticsExporting`；init 构造（`CarAudioRouteMonitorLive`、`DiagnosticsExporter` 用 `diagnosticsLive`/`BundleVersionLive`/`DeviceInfoLive`/`settings`/`launchState`/`library.favorites`/`library.recentPlays`/`downloadService.items`）；`makeSettingsModel` 传 `diagnosticsExporter`；`startCarAudio()` 幂等。**不新建 `AppContainer+System.swift`**（避免 G13 新 App 文件；`AppContainer.swift` 行数 < 600、类型体 < 400 由 G06 核）。
- `App/Resources/Info.plist`（改）：加 `CFBundleURLTypes`（`jzmusic`，`CFBundleURLName=com.jz.musichelper.deeplink`）；保留现有方向/后台/文件共享/ATS/麦克风文案。
- `ios-v3/Widget/JZWidgets.swift`（重写）：只 import SwiftUI/WidgetKit/JZCore；`TimelineProvider` 7 天 entries + `.after(nextRefresh)`；`StaticConfiguration` small+medium；渲染 `WidgetPolicies.groupTitle` + 3 首（歌名+歌手）；`.widgetURL(AppLinkPolicy.widgetURL)`；不动 `Widget/Info.plist`。
- `project.pbxproj`：改 Widget bundle id 两处 → `com.jz.musichelper.widgets`；登记 `App/JZIntents.swift`、`UITests/SystemSurfaceUITests.swift`（`add_pbxproj_file_v3.py`）；`check_pbxproj_v3.py` 通过 + 新增离线断言（scheme/无 App Group/widget id/Widget 只依赖 JZCore）。

### 2.6 标识 / 文案 / 诊断 / Demo 开关

- **标识**：`deeplink.notice`、`deeplink.notice.close`；About：`screen.about`、`about.version`、`about.section.data`、`about.data.location`、`about.section.renewal`、`about.renewal.expiry`、`about.renewal.update`、`about.section.retention`、`about.retention.install/uninstall/local`、`about.section.diagnostics`、`about.diagnostics`、`about.section.feedback`、`about.feedback`、`about.exportDiagnostics`、`about.exportDiagnostics.result`、`about.copyright`；既有 `search.*`/`recognize.*`/`sheet.more.share`/`tab.*`/`player.mini`/`favorites.*`/`downloads.*` 全部沿用。
- **文案唯一源**：About/导出成功失败/提示 → `AboutCopy`/`FailureCopy`；深链提示 → `AppLinkPolicy.unknownNotice`；通知标题 → `FailureCopy.downloadDone`；Features 不写错误类字面量（G15）。
- **诊断事件（只写，不参与判断）**：`intent.route:<playFavorites|startRecognition|search|openDownloads>`、`intent.unknown:<n>`、`deeplink.route:<name>|unknown`、`car.monitor:started`、`car.autoplay:resume|restore|hot|hot-failed|ignored:<why>`、`diagnostics.export:ok:<bytes>|failed:<token>`、`notification.prepare:<authorized|denied|failed>`（既有拒绝事件名保留）、`notification.tap`。
- **Demo 开关**：`JZ_DEMO_INTENT`、`JZ_DEMO_DEEPLINK`（仅 `#if DEBUG` + `JZ_DEMO=1`；只在 `App/JZMusicApp.swift` 读；Release 不读取）。

## 3 文件归属与任务线（并行写盘不重叠）

| 线 | 写盘范围 | 交付 |
|---|---|---|
| **lead** | `docs/dev/v3-M8-plan.md`、`docs/requirements/**`、架构文档、`App/JZIntents.swift`、`App/AppDelegate.swift`、`App/JZMusicApp.swift`、`App/AppContainer.swift`、`App/Resources/Info.plist`、`ios-v3/Widget/JZWidgets.swift`、`project.pbxproj`、`tools/ios/check_pbxproj_v3.py`、`.github/workflows/ios-v3.yml`、`tools/dev/test_baseline.txt`、`evidence/v3-M8/*`（提交/CI/冻结/报告）、`FR-TRACE`、集成与 CI | 契约、装配、Widget、CI、集成、文档、提交 |
| **sys-core** | `JZCore/{IntentInbox,AppLink,AboutCopy}.swift`、`JZCore/Policies/{WidgetPolicies,CarAudioPolicies,ExportPolicies}.swift`、`JZCore/FailureCopy.swift`、`Tests/JZCoreTests/{IntentInboxTests,AppLinkPolicyTests,WidgetPoliciesTests,CarAudioRulesTests,AboutCopyTests,ExportPoliciesDiagnosticsTests,ErrorCopyAuditTests}.swift`、既有 `RecognizeRulesTests`/`SleepCopyTests` 断言同步 | JZCore 纯逻辑 + 单测 |
| **sys-domain** | `JZDomain/Settings/DiagnosticsExport{Models,Builder,Exporter}.swift`、`JZDomain/Audio/CarAudioCoordinator.swift`、`JZDomain/Download/{DownloadPorts,DownloadEngine}.swift`、`Tests/JZDomainTests/{DiagnosticsExportBuilderTests,DiagnosticsExporterTests,CarAudioCoordinatorTests}.swift`、`DownloadFakes.swift`、`DownloadEngineTests.swift`（只增） | 导出/车载协调/通知 prepare + 单测 |
| **sys-adapters** | `JZPlatform/DeviceInfoLive.swift`、`JZAudio/AudioSessionObserver.swift`（+CarAudioRouteMonitorLive）、`JZAudio/DownloadNotifierLive.swift` | 平台/音频适配器（编译以 CI 为准） |
| **sys-routing** | `JZFeatures/Shell/{AppIntentRouter,RootViewModel,RootShellView}.swift`、`JZFeatures/Discover/Home/DiscoverScreen.swift`（仅 searchEntry）、`JZFeatures/Search/{SearchModel,SearchScreen}.swift`、`JZFeatures/Recognize/{RecognizeModel,RecognizeScreen}.swift`、`UITests/SystemSurfaceUITests.swift` | Intent/深链/程序化搜索/自动开录 + UI 用例 |
| **sys-about** | `JZFeatures/Settings/{AboutScreen,SettingsModel}.swift`、`JZFeatures/FeatureFactory.swift`、`UITests/SettingsUITests.swift`（扩 About，保留旧断言） | 关于页四项/导出 CTA/模型状态 + UI 用例 |
| **sys-gates** | `tools/gates/g28_*.py`+`_test.py`、`g29_*.py`+`_test.py`、`tools/gates/run_all.py`、`tools/gates/README.md`、`tools/dev/g28_g29_system_drill.py`、`evidence/v3-M8/g28-g29-system-drill.log` | G28/G29 + 考试 + 演练 |
| **sys-evidence** | `docs/dev/v3-M8-S1-device-checklist.md`、`tools/dev/scenarios/mtc/M8_SYS_*.json`、`tools/dev/device_system_evidence.py`、`evidence/v3-M8/{judge-s1-request.md,S1-EVIDENCE-INDEX.md}`、`tools/dev/judge-v3.md`（只加 M8-S1 段） | 真机清单/场景/取证工具/裁判模板 |
| **sys-manifest** | `tools/dev/evidence_m8.py`、`tools/dev/m8_s1_evidence_selftest.py`、`evidence/v3-M8/manifest-pre-device-*.json`（最后由 lead 生成/核对） | M8 证据生成器 + selftest（新文件，**不改** `evidence_v3.py`/`m7_*`） |

**共享文件纪律**：`AppContainer.swift`/`JZMusicApp.swift`/`Project.pbxproj`/`Info.plist`/`SettingsUITests.swift`/`FeatureFactory.swift` 各自只一人写；发现契约缺口先在结果里回报 lead，不自行改冻结文件。`SettingsModel` 归 sys-about（sys-routing 不碰）；`RootShellView` 归 sys-routing（sys-about 不碰）。

## 4 新闸 G28 / G29（25 闸 + 25 考试）

- **G28 系统面单一源**：R1 Intents 只经 Inbox（`*Intent*.swift`/`: AppIntent`：只 `IntentInbox.shared.post(`；禁 `PlaybackEngine|QueueStarter|PlayerModel|RootViewModel|SearchModel|RecognizeModel|URLSession|FileManager|UserDefaults|AVAudioSession|UIApplication`；`openAppWhenRun` 为 true；只许 3 个 Intent 类型）；R2 Inbox 唯一（`IntentInbox` 声明只许 `JZCore/IntentInbox.swift`；`shared` 同行 `singleton-ok`+理由；`post(` 只许 `App/JZIntents.swift`、`AppDelegate.swift`、`App/JZMusicApp.swift`（demo）、`AppIntentRouter.swift`（不 post，仅 takeAll）；不出现第二 inbox 类型）；R3 Widget 单池只依赖 JZCore（`Widget/**/*.swift` 只 import SwiftUI/WidgetKit/JZCore；必须引用 `WidgetPolicies` 与 `AppLinkPolicy`；禁 `URLSession|UserDefaults|FileManager|group|application-groups`；`WidgetSong(`/池数组只在 `WidgetPolicies.swift`）；R4 无 App Group（`*.entitlements`/plist/pbxproj 无 `application-groups`/`group.com.jz`；Sources/App/Widget 无 `UserDefaults(suiteName:`）；R5 scheme 单一源（Info.plist `CFBundleURLSchemes` == `["jzmusic"]` 且与 `AppLinkPolicy.scheme` 一致；除 `AppLinkPolicy.swift` 外 App/Widget 源码无 `jzmusic://` 字面量；`onOpenURL` 只 `RootShellView` 一处）；R6 Car 规则复用（`CarAudioRules`/`CarAudioAction` 只在 JZCore 约定文件；Domain/Features 不出现 `AVAudioSession`（G27 已有）；不写第二套 3/8 阈值；`CarAudioRouteMonitorLive` 只在 `AudioSessionObserver.swift`）；R7 可选 iPad 外壳（本轮不做，留空/下一轮加）。逃逸 `// gate-g28-ok`；考试红/绿/逃逸/空仓；真实仓库 0 命中。
- **G29 导出诊断约束**：R1 `// diagnostics-read-ok` 只许 `PlaybackDiagnosticsModel.swift` 与 `DiagnosticsExporter.swift`，同行且带用途；R2 `DiagnosticsExportBuilder*.swift` 纯（无 `FileManager|FileStore|URLSession|UserDefaults|DiagnosticsReading|recentEntries|Date()|Date.init|UUID()|try?`）；R3 上限/目录/前缀引用 `ExportPolicies`（不得在 `DiagnosticsExport*` 写 `5_000_000`/`"诊断/"`/`"diagnostics-"` 字面量；`favoritesPrefix != diagnosticsPrefix`）；R4 `DiagnosticsExporter` 不读 `favorites-`/`FavoritesExporter`/`MigrationPaths.newFile(for: .favorites)`；不出现“诊断备份”误导；R5 诊断导出入口只在 About（`about.exportDiagnostics`），`settings.exportFavorites` 保留原处。逃逸 `// gate-g29-ok`；考试红/绿/逃逸/空仓；真实仓库 0 命中。
- 注册 `run_all.py`（GATES/TESTS 各 +2，25+25）；README 更新；`g28_g29_system_drill.py` 真实仓库副本 M1–M4 注入（G28 与 G29 各红、交叉闸保持绿、字节还原 sha 一致）→ `evidence/v3-M8/g28-g29-system-drill.log`。

## 5 相邻面与既有测试（明示）

- `RootShellView`：新增 `.onOpenURL`/Intent drain/搜索目的地/深链提示；既有 `testAllFiveTabsAreReachable`、`DiscoverUITests`（37）、`SearchFocusUITests`（3）、`PlayerUITests`（5）、`FavoritesUITests`（5）、`DownloadsUITests`（8）、`SettingsUITests`（11）、`RecognizeUITests`（12）、`HeartbeatUITests`（8）、`SleepUITests`（12）、`ImportMetadataUITests`（5）必须全绿（107 条）；发现页 `search.entry` 仍是可点按钮（`NavigationLink(value:)` 在 XCUITest 仍是 `buttons["search.entry"]`）。
- `SearchModel`：`submit(keyword:scope:)` 不改变 `submit()`/`chooseHistory`/输入防抖/`loadMore`/`statusText` 行为；`SearchFocusUITests` 逐字符焦点用例回归。
- `RecognizeModel`：自动开录只在 `requestAutoStart()` 被调用时发生；首帧不弹权限、不自动开始；既有 12 条识曲 UI 回归。
- `DownloadNotifying.prepare()`：只影响入队权限请求时机；`DownloadEngineTests`/`DownloadsUITests` 回归；通知失败/拒绝不改完成状态。
- `FailureCopy` 文案改动：同步更新 `RecognizeRulesTests`、`RecognizeEngineTests`、`SleepCopyTests` 断言；UI 文案断言搜一遍（`grep` 旧串）。
- `SettingsUITests`：About 既有断言保留并扩展（`about.version` 仍断言 `2.5.0 (1)`；本轮不 bump 版本；出包前如 bump 同步改）；存储组 11 组/4 开关/`settings.exportFavorites`/`settings.exportNote` 不动。
- `Widget`：`check_pbxproj_v3.py`；CI ipa 的 Widget 嵌入/版本检查；`ipa` job 增补 `CFBundleURLSchemes`/无 App Group 离线断言（可选，G28 已守）。
- `test_baseline.txt`：1375 → 实测新值（只增不减；0 skip）；CI UI 条数 = 107 + 新增（记入 judge/证据）。
- 旧 `ios/` 冻结：不改；`FR-TRACE` 旧冲突行（FR-PLAY-016）修正。

## 6 诚实缺口（S1 开工登记；真机段回填）

1. **Widget 真机**：添加小/中组件、3 首、跨本地零点换日、点击进 App 落发现页、无 App Group 正常——全部未验；模拟器无法加主屏 Widget；`ipa` 只证嵌入/版本/审计。
2. **快捷指令真机**：Shortcuts App 里能否看到 3 个动作、冷启动/前台/锁屏后实跑、回前台执行——未验；模拟器只验 `JZ_DEMO_INTENT` 注入路由（同一 Inbox/路由，但不是系统 Shortcuts 调用）。
3. **冷启动 Intent 同进程信箱**：`openAppWhenRun` 冷启动时 `perform` 与 App 启动是否同进程保留 `IntentInbox.shared`——推断成立，真机核；若丢，需 `NSUserActivity` 兜底（另立）。
4. **车载真机**：蓝牙音箱/车机连接触发、USB/外放/耳机反向、正在播不动、断点续播/热门、开关关闭、断开暂停——未验；且 v3 只在 acquire 时激活会话，App 存活但从未播放时 `.newDeviceAvailable` 是否到达需真机核（K7 缺口）。
5. **通知真机**：首次入队权限弹窗、允许后前台/后台完成通知、拒绝后下载仍完成、前台横幅、点击落下载页——未验；无通知权限的模拟器/恢复场景未验。
6. **导出诊断真机**：Files App「JZ 音乐 › 诊断」可见/可打开、与 `favorites-*.json` 不混、单份 <5MB、无日志也可导——未验；模拟器只能单测文件内容 + UI 提示 + CI 容器扫描（若做）。
7. **关于页/分享/G-12**：关于页四项真机截图；分享面板真机文案；两台设备独立/覆盖升级保留/第二台旧数据升级（FR-MULTI-001/002/003）——未验，G-12 不可在真机前判 PASS。
8. **`诊断` 目录与 iCloud 备份**：当前不在 `BackupPolicies.excludedDirectories`；开 iCloud 备份时诊断文件可能随系统备份——本片不改（避免动 M5 已验 FR-SET-010），登记缺口/后续决策。
9. **通知点击以外的深链**：FR-APP-012 的「通知」分支本轮只做下载完成通知点击 → 下载页；其它通知类型无。
10. **iPad（片 2）**：全部 FR-IPAD-001~009 与 G-11 未开始；`RootShellView` 仍为 iPhone 壳；见 `work/m8-ipad-recon.md`。
11. **`FR-MULTI-003` 任意 v2.4.x 设备旧数据**：本片只做通用性静态核对，真机第二台旧数据留 M9/G-12。
12. **真机段/证据成品/独立裁判**：下一段（机主接手机）。

## 7 真机前停止线（本轮终点；到点停下叫机主接手机）

1. S1 代码/测试/闸落地（判据先红后绿）；工作区 S1 范围干净、commit/push；被验 commit 后 `git diff --name-only <commit>..HEAD -- ios-v3/ ios/` 为空；
2. `bash tools/dev/verify.sh` 全绿：**25 闸 + 25 考试** + `swift test` ≥ 新基线（0 skip）+ pbxproj + 旧线冻结（本地只读核对）；
3. CI 四 job 全绿（gates/logic/simulator 含新 UI/ipa）；记录 run 号/UI 计数/IPA/包内 Widget+scheme；
4. 真机准备就绪：`docs/dev/v3-M8-S1-device-checklist.md`、`tools/dev/scenarios/mtc/M8_SYS_*.json`、`tools/dev/device_system_evidence.py`（`--selftest`）、`tools/dev/evidence_m8.py` + `m8_s1_evidence_selftest.py`、`judge-v3.md` M8-S1 段、`evidence/v3-M8/judge-s1-request.md`、`S1-EVIDENCE-INDEX.md`；
5. 文档回填：计划状态/§0.1/§6、`FR-TRACE` M8-S1 段、架构 §4.17（Widget 落点/诊断导出口径）、需求文档口径注记、预设备 manifest 无红；
6. 停下向老板报告：CI run/本机判据/清单入口/机主手动项/未验项；**等机主接手机**。

**状态（2026-12-19 20:45；S1 真机前停止线已达，等机主接手机）**：S1 契约已冻结（§2）；8 条线并行落码 + K17 冷启动执行闸（`LaunchGate`）；被验 commit `ab0d0f40`（`ab0d0f407b3159ae8194c597f6ae4379ed61f029`；`commit_time=2026-12-19T19:00:55+08:00`）；本机 `bash tools/dev/verify.sh` 全绿 = **25 闸 + 25 考试**（246.0s；gates 单项 246.0s）+ `swift test` **1495 / 0 failures / 0 skip**（基线 1375→1495；S1 增量 120）+ pbxproj **124 对象 / 3 target**；G28/G29 真实仓库 0 命中 + 演练 M1–M4 预期红（HEAD=ab0d0f40；17.1s）；CI run **#81**（id `50479271587`，attempt 1，head `ab0d0f40`）四 job 全绿：gates / logic（1495/0）/ simulator（UI **115 / 0 failed / 0 skipped**；`SystemSurfaceUITests` 8/8；`SettingsUITests` 扩 About 保留旧断言）/ ipa（`JZ-Music-v2.5.0-ab0d0f4-r81-ios-unsigned.ipa`，5,193,570 bytes，sha256 `41634212beeab500dfae73e42fe0c2e36d36dbee29f2fda7911de77d69b38369`；`ipa-audit.json` 16/16）；预设备 `manifest-pre-device-ab0d0f40.json` **8/8 全 ok**；真机前清单/场景/取证工具/selftest（44 / 63 PASS）/judge 模板就绪；**CI 过程**：run #80（`863abb7a`）gates/logic/ipa 绿，simulator 唯一失败 = 既有 `DiscoverUITests.testBannerCardOpensNeteasePlaylist` 的 4s 轮播竞态（读到第 1 张、点开 002；产品 Banner 代码零改动；8 条 `SystemSurfaceUITests` 与其余 106 条既有 UI 全过）；`ab0d0f40` 仅把该用例改单张模式（`JZ_DISCOVER_BANNER_SINGLE=1`；三卡轮播/页码仍由 `testBannerAutoAdvancesAndSingleStays` 覆盖）→ run #81 四绿；失败原始证据保留在 `evidence/v3-M8/ci/run80-failure/`。 **真机段 / 成品 manifest / 独立裁判待下一段（未写 PASS）**。

## 8 片 2（iPad）下一轮入口

- 方案/断点/文件归属/风险见 `work/m8-ipad-recon.md`（自绘 `PadShell` + `LayoutMetrics`；`twoPaneMinWidth=700`、`expandedSidebarMinWidth=1000`、`railMinWidth=360`；`PadUITests` + 新 `ipad` CI job；点行语义建议保持 D-22「点行=整列起播 + 右栏详情」；播放页建议工作区两页 + 侧栏保留；助眠入口只发现顶月亮；G-11 需 iPad 真机）。
- 下一轮开工前需拍板：1/2 分屏单列 vs 两栏阈值；点行语义；播放页形态；PadUITests 方案（新 target+scheme vs 同 target+`-only-testing`）；`JZ_PAD_TEST_WIDTH` 测试缝；`openArtist` 两端自动提交；iPad 真机与第二台设备可得性（G-11/G-12）。
- 届时需先按本计划 §0.1 K1–K17 的既有口径兼容（Widget/Intent/导出/关于/LaunchGate 在 iPad 上功能不缩水）。

## 9 关键锚点

- 侦察：`work/m8-spec-recon.md`、`work/m8-sys-recon.md`、`work/m8-ipad-recon.md`、`work/m8-infra-recon.md`。
- 旧版只读：`ios/JZWidgets/JZWidgets.swift`、`ios/JZMusicHelper/Services/{CarAudioAutoPlay,JZIntents,IntentInbox,DownloadNotifications}.swift`、`ios/JZMusicHelper/Views/RootTabView.swift:192-218`、`ios/JZMusicHelper/Models/DiscoverCatalog.swift`、`ios/JZMusicHelper/Services/DownloadFlow.swift:109-119`、`docs/ios/IOS-SYSTEM.md`、`docs/ios/IOS-SETTINGS.md`。
- v3 现状：`App/{AppContainer,JZMusicApp,AppDelegate}.swift`、`Widget/JZWidgets.swift`、`Shell/{RootShellView,RootViewModel}.swift`、`Search/{SearchModel,SearchScreen}.swift`、`Recognize/{RecognizeModel,RecognizeScreen}.swift`、`Settings/{AboutScreen,SettingsModel,SettingsSectionStorage,SettingsSectionPlayback}.swift`、`JZCore/{FailureCopy,ShareText,Playback,PlaybackRules}.swift`、`JZDomain/Settings/{FavoritesExporter,LaunchStateStore}.swift`、`JZDomain/Playback/{QueueStarter,PlaybackEngine}.swift`、`JZDomain/Download/{DownloadEngine,DownloadPorts}.swift`、`JZAudio/{AudioSessionObserver,DownloadNotifierLive}.swift`、`JZPlatform/{DiagnosticsLive,FileStoreLive,BundleVersionLive}.swift`。
- 门/工具：`tools/gates/run_all.py`、`tools/gates/README.md`、`tools/gates/g28*/g29*`、`tools/dev/verify.sh`、`tools/dev/test_baseline.txt`、`tools/dev/add_pbxproj_file_v3.py`、`tools/ios/check_pbxproj_v3.py`、`tools/dev/ci_fetch_v3.py`、`tools/dev/evidence_m8.py`、`tools/dev/m8_s1_evidence_selftest.py`、`tools/dev/device_system_evidence.py`、`tools/dev/judge-v3.md`。
