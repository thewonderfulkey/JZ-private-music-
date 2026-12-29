# v3-M8-21 计划（2026-12-29：下载弹窗 UI / 无损核对与下载跨平台取档 / 下载 Tab 展示时机）

> 基线：`fix/m811` @ `10c66fcb`（v2.5.20 (23) r36 已交付）。
> 老板原话与录屏：`docs/requirements/2026-12-29-下载弹窗与无损及下载列表反馈.md`；录屏 `tools/notify/inbox/12-29_100003_2197953687.mov.mov`（9.0s，540×1168，270 帧；代表帧 `.tmp-m821/frames/f_000_000.jpg`（播放页 128kbps）、`f_002_075.jpg`（下载弹窗浮卡）、`f_006_195.jpg`（下载 Tab「进行中」出现未确认的歌））。

## 0 历史查重（0-B / 0-C）

| 症状/需求 | 历史命中 | 归类 | 差异/复用 |
|---|---|---|---|
| 下载弹窗浮卡、半透明遮罩 | U60/U68（`e990a095`，v2.5.2）把下载面板做成自绘底部浮卡（`Radius.sheet` 圆角、左右/底部 16 留白、遮罩 `Color.black.opacity(0.45)`）；T35/T41（v2.5.11/5.12）多歌手选择弹层已定为**全宽贴底 + 仅上圆角 + 完全不透明 + 背景控件不透** | **旧口径被体验推翻**（U60/U68 的浮卡被老板否） | 复用 T35/T41 的贴底/不透明写法；下载面板改成整屏不透明背板 + 全宽贴底（顶部 20 圆角、底色铺到屏幕底边）；旧 U60 口径在需求/文档标 SUPERSEDED |
| 《别离开》只有标准、找不到无损 | v2.4.19（2026-11-19，旧线）《연애의 조건》同类：旧版已修（`QualityFacts` 601kbps 门槛、`downloadPlatformRank` 下载跨平台换源、无损优先平台序）；v3 重写后 `StreamEngine` 只在**本平台完全无源**时才 `SearchRescue`（`resolveParallel` 成功即返回），`DownloadEngine` 只走 `StreamEngine.resolve(quality:)` → 无「档位不足再跨平台」；KB-0024（补源 alternates/验真/重试）、KB-0032（同曲换源） | **旧问题在 v3 重写丢失（同类变体）** | 旧修法概念复用（下载链跨平台找同一档），但落点是 v3 唯一引擎 `StreamEngine`：仅下载 `quality:` 重载在平台档位 < 所选档时触发 `SearchRescue`，并行解析补源候选、`QualityPicker` 择优；不改在线播放口径（D-03） |
| 未开始下载的歌出现在下载 Tab「进行中」 | FR-DL-008 三组口径（`DownloadGroup.group(for:)` 把 `queued/resolving/awaitingConfirmation/downloading/verifying` 全归 `.active`）；角标 `DownloadModel.activeCount` 用 `status.isActive`；`DownloadsScreen` 空态用 `model.items.isEmpty` | **新问题**（v3 M5 实现把「进行中」当成「active 状态」；旧版 DownloadManager 列表只列落盘/传输中记录） | 单源收紧：`DownloadGroup.group(for:)` 仅 `downloading/verifying` 归 `.active`；`DownloadListQuery.activeCount` 与分组同口径；空态改看「有可展示记录」；failed 仍展示（FR-DL-004/009/014 要可重试） |

- 开工查 KB：`python tools/dev/kb.py search 下载`（KB-0026/0034/0010/0005/0035…）、`kb.py search 跨源`（KB-0031）、`kb.py search 换源`（KB-0032/0024）、`kb.py search 只有标准`（无命中）、`kb.py search 进行中`（KB-0010 不相关）→ 已读 KB-0024、KB-0032。
- 历史查重命令：`git log -S` / `Select-String CHANGELOG.md` / `docs/dev/*` / `ios/`（旧线 `URLResolver.DownloadResolver.plan`、`SourcePicker`）；《别离开》在历史文档无记录（新歌/新反馈）。
- 实测取证（2026-12-29 10:20–10:33）：
  - 网易搜索「别离开 HENRY刘宪华」→ `1462631921`，248,768ms；gdstudio `source=netease&id=1462631921&br=740` → `https://m801.music.126.net/...6d48c4326.flac`，`br=2778`、`size=86414121`；Range 头 `fLaC`（`664c6143000000220400040000003c00`）→ **真无损**；
  - 酷狗搜索 → hash `9037dd971182e6a310f410fa5387c632`（248s，过身份闸）；星海酷狗 `quality=flac` 当时 `code=502 upstream HTTP 403`；
  - 酷我搜索无原唱（仅 cover / 同名不同歌 132110 别离开-刘冲）；ikun 403；星海酷我 502；
  - QQ 搜索（关键词「别离开 刘宪华」）→ mid `002hwtIV2QWZNl`，248s；QQ 两条腿（luoyue/cyapi）当次超时/连接被重置（与录屏 QQ 128kbps 一致，录屏时只取到 QQ 标准档）。
  - 结论：**存在反例（网易网真 FLAC）→ 是我们的 bug**；不只是这一首，整个「平台档位不足就收工」的下载取档链都有问题。

## 1 允许改 / 不许动 / 影响面

- **允许改**：
  - `ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadEntry.swift`（整屏不透明背板 + 贴底容器）；
  - `ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadPanel.swift`（全宽、上圆角、底部不透明铺满安全区）；
  - `ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadsScreen.swift`（空态判定改「有可展示记录」）；
  - `ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadModel.swift`（`activeCount` 改同口径投影）；
  - `ios-v3/Packages/JZCoreKit/Sources/JZCore/Download.swift`（`DownloadGroup.group(for:)` 展示口径）；
  - `ios-v3/Packages/JZCoreKit/Sources/JZCore/DownloadQueries.swift`（`activeCount`/`hasListed` 纯查询）；
  - `ios-v3/Packages/JZCoreKit/Sources/JZCore/StreamRules.swift`（`QualityPicker.satisfies`/`best` 纯规则）；
  - `ios-v3/Packages/JZCoreKit/Sources/JZCore/Time.swift`（`downloadResolve` 预算）；
  - `ios-v3/Packages/JZCoreKit/Sources/JZDomain/Stream/StreamEngine.swift`（下载 `quality:` 重载档位不足时跨平台补源；播放路径不变）；
  - `ios-v3/Packages/JZCoreKit/Sources/JZDomain/Download/DownloadEngine.swift`（下载解析 deadline 用 `downloadResolve`）；
  - 测试：`JZCoreKit/Tests/JZCoreTests/StreamRulesTests.swift`、新 `DownloadQueriesTests.swift`、`JZCoreKit/Tests/JZDomainTests/StreamEngineTests.swift`、`DownloadEngineTests.swift`；`ios-v3/UITests/PlayerUITests.swift`（如加面板断言）、`ios-v3/App/DemoDownload.swift`（如加 awaiting demo 场景）；
  - `tools/gates/g36_m8_10_contracts.py` + `_test.py`（新锚点 + 红例）；
  - `ios-v3/App/Version.xcconfig`（2.5.20/23 → 2.5.21/24）、`docs/**`、`CHANGELOG.md`、`evidence/v3-M8-21/**`。
- **不许动**：在线播放取流口径/预取/缓存（D-03）、`PlaybackReducer`、`SearchRescue` 身份与排序规则、`IdentityEngine`、搜索/网络/歌词/导入引擎、下载状态机迁移（`isActive`）、失败不自动重试、后台下载/通知、旧线 `ios/`、`android/`、`desktop/`、用户 680 首库。
- **影响面**：下载面板 4 入口外观；下载 Tab 分组/角标/空态；下载解析链（仅 `DownloadEngine` 走的 `quality:` 重载）；播放链零改动（有测试锁定）。

## 2 任务台账

| ID | 任务 | 状态 | 改动文件 | 验证/证据 |
|---|---|---|---|---|
| T67 | 下载弹窗（v1，已被老板否）：整屏不透明背板 + 全宽贴底 + 原三块大按钮 | 被推翻 | DownloadEntry.swift、DownloadPanel.swift、FailureCopy.swift | 真机 r28（`evidence/v3-M8-21/device/r28-03-panel-tiers.png`）：老板 11:2x 反馈「依旧很丑」→ 见 T70 |
| T70 | 下载弹窗 v2 + 三档重排：对齐多歌手选择弹层（0.45 半遮盖 + 全宽贴底不透明面板）+「选择音质」分组列表（128K/320K/FLAC 徽标 + 名称 + 说明 + 下载箭头） | 完成（r30 真机） | DownloadEntry.swift、DownloadPanel.swift、FailureCopy.swift | 提交 `891a33f2`；G36 T67 锚点+红例；r30 真机 `r30-03-panel-v2.png`（0.45 半遮盖+贴底不透明+分组列表）、`r30-04/06/07` 三条关闭路径、`r30-05` 重开；KB-0026 v2 更正（旧整屏不透明段落 SUPERSEDED） |
| T68 | 无损：下载选档取所选档（复用 SearchRescue/IdentityEngine/QualityPicker；仅下载链；15s 总预算、8s 补源搜索；不复用低档缓存；前 3 候选未达所选档继续验剩余） | 完成（r32 真机） | StreamRules.swift、StreamEngine.swift、Time.swift、DownloadEngine.swift、StreamEngineTests.swift | `78521f5e`（缓存档位+8s）→ `e1241f1b`（requireSatisfying + 3 单测 + G36 锚点/红例 + 基线 1841）；r30 真机仍「只有高品」→ 诊断/探针定位第 3 根因；r32 真机《别离开》无损完成（`device-downloads-r32-lossless-completed.json`：backend=netease.gdstudio、container=flac、86,414,121 B；`r32-flac-verify.txt`：fLaC + sha256 `ac05a3ac…`；`r32-06-diag-viewer.png`：stage=rescue backend=netease.gdstudio kbps=2779） |
| T69 | 下载 Tab：未开始下载不展示；角标同口径；空态不误报；失败仍可见 | 完成（r30 真机） | Download.swift、DownloadQueries.swift、DownloadModel.swift、DownloadsScreen.swift | 提交 `cb23c00b`；新 DownloadQueriesTests 3 条；G36 T69 锚点+红例；r30 真机 `r30-13`（awaiting 不显示/无角标/681 首）、`r30-19/20`（继续下载→进行中+角标 1）、`r30-21/22`（左滑删除清理回 681） |
| T71 | 版本/闸/CI：2.5.21 (28) r34；verify-fast / ipa / ui-targeted；真机三项验证 + 证据归档 | 完成（真机/verify/ipa/ui 完成） | Version.xcconfig、g36*.py、.github/workflows/ios-v3-ipa.yml、ios-v3-fast-ipa.yml、StreamEngine.swift、StreamEngineTests.swift、evidence/v3-M8-21/device/** | `4ce077c8`（最终）：verify-fast #75（run 52457218435）success（gates 66/66、logic 1842/0、adapters 39/0）；ipa #34（run 52457218287）success → r34（6,983,910 B / sha256 `6fc55871…` / audit 16/16 / main binary 23,145,488 B `1153eddc…`）；ui-targeted #77（run 52449424568，head `c2712b01`，UI 代码同 `4ce077c8`）success：DownloadsUITests 15/0 + PlayerUITests/testEveryPanelOpens = 16 条 TEST SUCCEEDED；历史 r31 ipa #31 CRLF 失败（已修）、r32 `c2712b01` verify #73/ipa #32（真机 FLAC 通过，被 F1 取代）、r33 `36b1613e` gates G06 失败（已修）；真机 r30（A/C）+ r32（B）+ r34（上游 521 记录 + 清理）齐 |
| T72 | 证据包 + CHANGELOG/README/plan + KB + 双裁判 | 完成（双裁判 PASS） | evidence/v3-M8-21/**、docs/** | `evidence/v3-M8-21/README.md`/`manifest.json`（279 files）/`judge/*`；README/QUICKSTART/RELEASE/FAQ/CHANGELOG/plan/需求切 2.5.21 (28) r34/4ce077c8；KB-0037/0038 新增、KB-0026/KB-0024/KB-0017 更新（38 张；`local/kb-check.log` 重跑）；功能裁判 PASS round4（`judge/verdict-functional.json`，历史 round1 F1、round2 F2/F3、round3 F4/F5 均修并归档）；证据裁判 PASS round2（`judge/verdict-evidence.json`，历史 round1 E1–E6 已修并归档） |
| T73 | 最终交付：docs/evidence 提交 push main → Release v2.5.21（仅 r34 IPA）→ 飞书群发最终包 + 复核 → 终态 HANDOFF | 完成 | — | Release **`v2.5.21`**（id `501947023`，仅资产 `JZ-Music-v2.5.21-4ce077c-r34-ios-unsigned.ipa` 6,983,910 B / sha256 `6fc55871…`）+ About；飞书群消息 `om_x100b7c00a516c4a4dc255a9fb3d4483`、`lark_fetch_verified=true`（`delivery/lark-send.json`、`lark-fetch-after-send.txt`）；首提交 `b682366a` 已 push main；终态 docs-only 提交在其上 |

## 3 验收判据

见需求 §3 R1–R3；逐条对应：
- R1：真机播放页点下载截图（全宽/贴底/不透明、看不到背后）；关闭/拖拽/点外部路径回归。
- R2：《别离开》下载选无损 → 拿到 FLAC（真机文件头 fLaC、约 86MB）且不再「只有标准」；其它歌下载回归；播放在线不变。
- R3：未确认的《只有标准》不进下载 Tab / 角标；点「继续下载」后进入「进行中」；完成进「已完成」；失败仍可重试。

## 4 测试计划

- 本地：`python tools/gates/run_all.py`（G36 含新锚点/红例）；`kb.py check`；JZCoreKit 测试（WSL Linux Swift，若环境可用；CI verify-fast 为准）。
- CI：verify-fast（gates + logic + adapters）；ui-targeted（PlayerUITests/DownloadsUITests 受影响方法）；fast-ipa。
- 真机：iPhone 15 / iOS 27.2.1（USB，全能签）：安装 r37 后 ① 播放页下载弹窗截图/录屏；② 搜《别离开》→ 播放页下载 → 无损 → 等下载完成 → 检查 `Download/Music/...flac` 文件头/体积；③ 找一首跨源无无损的歌（如 QQ 搜「别离开 (DJ 阿若版)」或在库歌）→ 无损 → 只有标准 → 去下载 Tab 断言不出现/无角标 → 回播放页继续下载 → 出现「进行中」；④ 失败行/已完成行/左滑回归。

## 5 KB 判定

- 开工查：KB-0024、KB-0032、KB-0034/0035、KB-0010、KB-0012、KB-0031。
- **本轮结论：已更新 KB-0037（新增：下载选档跨平台补源/缓存档位/前 3 候选截断）、KB-0038（新增：下载 Tab 只展示真正开始下载）；更新 KB-0026（弹窗 v2 口径，旧整屏不透明段落 SUPERSEDED）、KB-0024（下载选档「前 3 条成功但未达所选档」继续验剩余）、KB-0017（Version.xcconfig CRLF 同型第 2 次 → 工作流剥离 `\r`）。** `kb.py check` 38 张通过。
- 真机复验发现的两个新根因（缓存低档复用、前 3 候选完成顺序截断）均已同轮入库，未留待下一轮。
