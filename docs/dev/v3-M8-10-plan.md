# v3-M8-10 计划（2026-12-25，15 项交互整改）

> 分支 `v3/m5-library`；基线 `0a70771f`（v2.5.6 build 8 / r5）。
> 需求：`docs/requirements/2026-12-25-歌单发现歌手搜索交互整改.md`。
> 状态：**最终验证完成（独立裁判 PASS，0 MUST_FIX）**：最终产品 `32ca5b53` / 2.5.7 (10)；本地 32 闸 + 32 考 64/64；verify-fast #25 success（gates/logic 1717/0/adapters 14/0）；UI targeted #25 **ALL 56 / 56 tests / 0 failures / `TEST SUCCEEDED`**；IPA #7 success（artifact 17837883420）；最终包 r7 audit 16/16 且主二进制与旧 r6/r5 不同；最终包真机 2.5.7 (10) 已安装，数据前后一致（T1/T2/T3/T5/T6/T7/T8/T9/T10/T11/T12/T13/T14 定向；T4 未重走）；旧候选 2.5.7 (9)/r6 与 UI #20 失败留档。逐项 `[x]`；独立裁判 PASS（0 MUST_FIX），verdict 见 README 头部/裁判报告。

## 0 历史查重

| 症状/需求 | 历史命中 | 归类 | 本轮差异/复用 |
|---|---|---|---|
| T1 点击反馈不全 | v2.5.6 `c29d1f8f` 去 `jzPressSubtle`；`2026-12-24` 需求只要求卡片走 `.jzPress`、行亮带在 `JZRowShell`；M8-6 T1 亮带 | 同类变体 | 老板现在明确要收藏行同款亮带覆盖所有模块；旧版 `TapFlashBand`/`RowTapFlash` 时序参数可复用，但必须做成共享单源 |
| T2 歌单广场热门/最新 | 旧版 `PlaylistSquareView.swift` FilterPill；v3 S2 lane 预载 | 新视觉需求 | 不新增数据源/不改 lane 逻辑，只重设计排序控件与排版 |
| T3 网易 30 张 | 旧版 `NeteaseDiscover.playlists(limit:30 offset:0)`；v3 S2 注释“无 total/不分页” | 旧能力未迁移 + 接口能力未验证 | 本轮实测接口 total=676、limit=100、offset 可用；补分页/缓存版本/文案，不回退旧 30 张 |
| T4 播放页歌手 | 旧版 `NowPlayingView.openCurrentArtist`：`fetchArtistProfiles` + `bestMatch` + 多歌手 chooser + 找不到搜索；v3 目前直接搜索 | 旧能力未迁移 + 需求变化（底部歌曲弹层） | 新：先查歌手大全同源→底部弹歌曲；保留旧多歌手 chooser 与搜索兜底；不改队列/起播引擎 |
| T5 键盘收起 | 旧版无全局点外收键盘；v3 仅提交/某些页面收起 | 新问题 | 用全局 UIKit 手势只负责 resignFirstResponder，不拦截按钮 |
| T6 歌手大全搜索 | 旧版 `ArtistFeed.search` + `KuwoArtist.fetchArtistProfiles`/`fetchArtists`；v3 明确“不做搜索歌手” | 旧能力未迁移 | 增加同源歌手搜索 API + 模糊评分；分类/字母保持 |
| T7 队列反馈/音波 | 旧版 `QueuePlayingBars` 动画（scaleEffect y repeatForever）；v3 改为静态 | 旧能力未迁移 | 照旧版动画；亮带铺满整行 |
| T8 歌词白底 | v2.5.6 的歌词动效仅 `isFocused` 白底；旧版无白底常显 | 旧问题复发/新样式 | 以“常显焦点行白底”为准；保留 seek/手势/4s 回位/Reduce Motion |
| T9 浅色纸底 | 旧版纸色 `#FAF8F3`；`AppearanceThemeTests` 钉值 | 新视觉需求 | 调浅色令牌并更新对比度断言；暗色不动 |
| T10 导入入口 | M8-6 老板拍板“设置→歌单→导入歌单唯一入口”；v3 注释/文案均写设置 | 需求变更 | 移到发现侧栏、设置删除；不是新增第二入口 |
| T11 发现标题 | v3 topBlock 系统 pageTitle; 旧版 `navigationTitle` | 新视觉需求 | 只改标题字体/排版，不动搜索入口标签与侧栏按钮 |
| T12 下载歌手筛选 | v3 `DownloadHeader.artistBar` 前 12 胶囊 + Menu；旧版同类 | 体验问题/新设计 | 改紧凑筛选入口 + 可搜索弹层；保留筛选事实源 `DownloadModel.selectedArtist` |
| T13/T14 搜索旧词/键盘 | v3 `RootViewModel.prepareInput` 清词但发现搜索用 NavigationLink 绕过；旧版节目化搜索自动聚焦 | 旧问题复发 | 统一经 `openSearch(keyword:nil)`，首次进入自动 focus；带词搜索不 focus |
| T15 交接 | 2026-12-24 0-A 已有交接规则；HANDOFF 需更任务化 | 流程优化 | 升级 skill §13 + 模板，任务清单逐项闭环 |

## 1 任务清单（逐项计分卡；完成才打 x）

| ID | 任务 | 验收/证据（计划） | 状态 |
|---|---|---|---|
| T1 | 全 App 统一点击反馈亮带（JZPress 按钮/卡片 + JZRowShell 行） | 代码单源 + 静态闸 + UI/录屏；收藏/发现/下载/搜索/播放页/设置/侧栏回归 | [x] |
| T2 | 歌单广场热门/最新重设计 + 排版 | 新分段控件，标识保留；截图/UI 断言；lane 切换/加载回归 | [x] |
| T3 | 网易歌单全量分页 + 30 张缓存升级 + 页尾/标题计数 | 仓库/适配器测试（offset、total、page 2、缓存 v2）；UI 上滑加载；真机/演示数据 | [x] |
| T4 | 播放页歌手：歌手大全优先 → 底部歌曲弹层；找不到→搜索；多歌手 chooser | 新歌手搜索 API + 弹层；UI 用例：单歌手/多歌手/未收录；回归播放页 | [x] |
| T5 | 键盘点外自动收起（全局） | JZUI 手势安装 + UI 用例（搜索页点外收键盘；按钮仍触发）；不拦输入框/键盘 | [x] |
| T6 | 歌手大全模糊搜索 | 搜索框 + 模糊规则测试 + 错误/空/加载态；分类/字母回归 | [x] |
| T7 | 队列亮带铺满整行 + 当前音波动画 | QueueSheet 全宽行；旧版动画参数；Reduce Motion；UI 用例 | [x] |
| T8 | 歌词焦点行白底常显（滚动/自动跟随） | `LyricLineRow`/`LyricsList` 改 `isHighlighted`；UI/真机帧；回归 seek/点选/4s 回位 | [x] |
| T9 | 浅色米纸底色令牌 + 对比度 | `AppearanceTheme.light` 新值 + AppearanceThemeTests 更新；设置外观回归 | [x] |
| T10 | 导入歌单移至发现侧栏、设置删除 | RootRoute/nav destination/sidebar entry；SettingsUITests 更新；文案改「发现页侧边栏」 | [x] |
| T11 | 发现标题字体/排版重设计 | 新 Typography 令牌 + topBlock；截图/UX 回归 | [x] |
| T12 | 下载歌手筛选入口 + 可搜索弹层 | 新 sheet + 模糊搜索 + 全选/清除；下载 UI 用例更新 | [x] |
| T13 | 搜索页重进清空旧词 | 发现入口走 `prepareInput(nil)`；带词深链/歌手搜索不受影响；UI 用例 | [x] |
| T14 | 搜索页自动键盘 | `SearchScreen` 首次无词 focus；提交/点外可收；UI 用例 | [x] |
| T15 | 任务化 HANDOFF + skill §13 升级 | 更新 `private-music-dev-loop` + 交接模板；新会话承接演练/核对 | [x] |

## 2 分组与写入范围（避免并发抢文件）

- 根 Agent（lead）：核心契约/共享文件（JZCore Discover 端口/仓库/解析/策略、JZNetwork Discover 适配器、RootShellView、RootViewModel、AppContainer、JZUI ButtonStyles/DesignTokens、文档/skill、集成与最终验证）。根 Agent 不等待 UI 子任务卡住时停手，先完成核心层。
- 子任务 A（Netease 分页 UI）：`NeteasePlaylistSquareModel.swift`、`PlaylistSquareScreen.swift`、`PlaylistSquareModel.swift`（只改排序控件/页尾相关）——核心合并后再做。
- 子任务 B（歌手大全 + 播放页歌手弹层）：`ArtistDirectoryModel/Screen`、新增 `PlayerArtistSheet*`、`PlayerScreen`/`CoverPane` 相关调用点。
- 子任务 C（下载歌手筛选）：`DownloadHeader/DownloadsScreen/DownloadModel` + 相关测试。
- 子任务 D（搜索/键盘/发现标题/侧栏/导入/歌词/主题/队列）由根 Agent 或拆分执行，涉及共享文件先串行。

## 3 验证计划

1. 本地：`python tools/gates/run_all.py`（+新增闸）、WSL `swift test --package-path ios-v3/Packages/JZCoreKit`、适配器测试 `tools/dev/run_adapter_tests.sh`、`tools/ios/check_pbxproj_v3.py`、UI 卫生。
2. CI：verify-fast（gates+logic+adapters）、ui-targeted（新增/受影响用例）、ipa（版本 2.5.7/9）。
3. 真机（如 USB 在线）：按 T1–T14 验收清单逐项取证；不在线则如实登记并优先让老板/下一轮补真机。
4. 证据包 `evidence/v3-M8-10/` + manifest + 独立裁判（JZ-DEV 5 STAR）PASS 后才交付。
5. 交接：上下文 >80% 前必须暂停 goal、写 `docs/dev/HANDOFF.md`、开新会话；HANDOFF 内必须带 §1 任务清单逐项状态（未完成项不得省略）。

## 4 状态行

- 2026-12-25 10:32：需求/任务清单落档；接口实测 676 张/单页 100；开始核心层（JZCore/JZNetwork）与共享 UI 改造。
- 2026-12-25 10:57：核心层 + UI 首版推分支 `e6336ee9`；本地 WSL Core 1717/0、适配器 14/0；新增 G36 闸（32 闸+32 考全绿，`6d8176f5`）；WIP 分支 CI verify-fast #17 三 job 绿。
- 2026-12-25 11:06：Release 演示歌手文件加 `#if DEBUG`、全按钮亮带覆盖（歌词/来源 tab 也改 `.jzPress`）、交接模板落档，推 `74fe7af6`；verify-fast #19 三 job 绿。
- 2026-12-25 11:12：fast IPA #17 编出 `DiscoverListControls` 缺 `JZDomain` import（`PlaylistSquareSort`）；补 import + 点击亮带 overlay 简化，推 `94fc503a`；本地 Core 1717/0、32 闸+32 考全绿（日志 `evidence/v3-M8-10/local/`）。UI targeted #16 已通过模拟器编译，正在跑全量 UI 测试；fast IPA #18 编译中。待办：UI 测试/Release 编译结果、证据包、独立裁判、最终包、CHANGELOG/HANDOFF。
- 2026-12-25 11:28：独立只读复核 5 条：① 亮带固定 12pt 圆角不贴胶囊 → 改按控件高度自动 Capsule/卡片圆角（`JZPressShapePolicy`）；② 歌手上搜索缺拼音/全角 + 服务端候选被本地过滤丢空 → 加拼音/首字母/全角/繁简归一化 + 服务端 fallback；③ 清空搜索可能被全局收键盘抢焦点 → 清空后下一主循环重聚焦；④ 歌手弹层无防重入 → 加 guard；多歌手按解析 id 去重；⑤ 启动图仍旧纸色 → LaunchScreen/LaunchPaper 同步 #F4EFE5。
- 2026-12-25 11:29：fast IPA #18 实际 **BUILD SUCCEEDED**，失败只在出包闸：PowerShell 写 `Version.xcconfig` 用 CRLF，CI grep 带 `\r` 导致 `2.5.7 != 2.5.7`；已改回 LF（2.5.7/9）。Core 仍 1717/0（新增拼音测试并入既有用例）。待推送后重跑 verify-fast/UI/fast IPA 最终结果。
- 2026-12-25 11:41：本地全闸发现 G09 把 `widthNormalized` 当第二套身份/归一化函数（闸有效），改名 `halfwidthForm`；G30 启动纸色仍是旧 #FAF8F3，已同步 #F4EFE5 并更新 G30/G36 闸与考试。全闸 **32 闸 + 32 考 64/64 绿**、Core 1717/0、适配器 14/0（日志 `evidence/v3-M8-10/local/`）。
- 2026-12-25 11:44：最终代码 `d5c01080`；verify-fast #24 gates/logic/adapters 三 job 绿；fast IPA #19（`cb6db98a`，仅差一次内部函数改名）出包成功，确认 LF 版本与出包闸通过；UI targeted #18 在排；已手动派发 `ios-v3-ipa` 最终包候选。待办：UI #18 结果、最终 IPA 产物/audit/真机（手机离线）、证据包、独立裁判、CHANGELOG/HANDOFF。
- 2026-12-25 13:15：老板接入手机；旧候选包 2.5.7 (9) r6 经全能签安装；T1–T14 定向真机验证证据见 `evidence/v3-M8-10/device/online/`；旧包数据 Music/Cover 680、Lyrics 662、Records 680、backup 690 / 27,376,735,176 B 前后一致。**旧包后续因 UI 回归作废，真机证据降级为 historical。**
- 2026-12-25 15:02：**UI #20（run 51728757657，head `d3f3481e`）失败**：43/56 executed、4 failures、13 条未跑；测试步骤在 SleepUITests 首条被 120 分钟 job 超时取消。失败：Discover 两条「加载中保留旧卡」不再 hittable；Heartbeat 找不到 `player.heartbeat.reason`；Recognize 倒计时首值 19（期望 20）。M8-9 49/0 全过；M8-10 `cb6db98a` 首次把 `JZPressSurface` 的亮带 overlay 包进 `GeometryReader`，且 UI #16/#17 被 arm64 容量取消，这是全量 UI 首次真正跑到。
- 2026-12-25 15:16：诊断分支 `diag/m810-ui` @ `022e8ed1`（亮带改背景测量 + 普通 overlay；Discover 断言带诊断信息）派发 UI #21 / `51745603243`；修复分支 `fix/m810-overlay` @ `ae16cfda`（仅亮带修复，不带诊断）派发 UI #22 / `51745975379`，scope `HeartbeatUITests RecognizeUITests`。两 run 在 Intel 跑；结果未回填前不判绿。
- 2026-12-25 15:20：main 已单独落 CI-only `4ae77d23`：UI job timeout 120→240 分钟（#20 在 Intel 106 分钟只跑完 43/56）；产品修复待诊断绿后 cherry-pick。
- 2026-12-25 15:39：老板决定修复轮最终版本升到 **2.5.7 (10)**；旧 2.5.7 (9) / r6 与旧真机证据全部降级为历史。最终提交需 bump `Version.xcconfig`，并清楚区分旧 9 / 新 10。
- 2026-12-25 15:51：run #22（`51745975379`，head `ae16cfda`，Heartbeat+Recognize 3 条）**completed failure**：Heartbeat **passed**（165.96s），说明 reason 缺失也是亮带 overlay 回归；Recognize 仍首值 19。`fix/m810-overlay` 加 `23cfd3e9`（仅测试钩子 tick 8s→30s，产品断言不变），派发 run #23 / `51750559267`（RecognizeUITests 2 条）。
- 2026-12-25 15:54：main `4ae77d23`（UI timeout 240）已在 origin；run #21（Discover 13 条）仍在 Intel 跑。等待 #21/#23 绿后做最终提交：亮带修复 + Recognize tick + bump 2.5.7 (10)。
- 2026-12-25 16:03：run #21（Discover 13 条）**completed failure**（仍 2 条），但诊断 message 显示：来源慢加载失败时 `meta=115 张 · 网易歌单`、`hotExists=false`（目标已加载提交）；排序失败时 `sortNew=true`（最新已加载）。**真因是测试夹具慢窗口 10s 在 Intel 上被点击前跑完，不是产品/亮带回归。**
- 2026-12-25 16:08：`fix/m810-discover-fixture` @ `8cc0bd59`：`slowSquareLaneNanoseconds` 10s→60s；两条慢加载用例目标等待 20s→90s、网易 meta 等待 10s→60s（仅 DEBUG 夹具/测试，产品逻辑不变）。派发 run #24 / `51752313397`（Discover 13 条）复验。run #23（Recognize 30s tick）与 #24 并行。
- 2026-12-25 16:18：只读检查手机再次离线（usbmux 空、全能签未发现）；最终 2.5.7 (10) 真机安装待老板重新接 USB+开无线传输。已告知老板。
- 2026-12-25 16:22：run #23（Recognize 2 条）**completed success**：2 tests / 0 failures / `TEST SUCCEEDED`（30s tick 解决）；日志已存 `ci/ui-targeted-23-attempt1-*`。run #24（Discover 13 条）测试进行中。
- 2026-12-25 16:23：最终分支本地准备完成 `final/m810-v10` @ `32ca5b53`：亮带修复 `6ac04eda` + Recognize tick `cd1bbfd9` + Discover 夹具 `02ae2a67` + bump 2.5.7 (10) `32ca5b53`；等 #24 绿后 push `v3/m5-library`。
- 2026-12-25 16:41：老板重新接上手机；USB iPhone15,4 / iOS 27.2.1；全能签 `http://192.168.2.246:8080`。最终 2.5.7 (10) 包出来后可安装/取数。
- 2026-12-25 16:56：run #24（Discover 13 条，60s 夹具）**success**：13 tests / 0 failures / `TEST SUCCEEDED`（31.2 分钟）；日志已存 `ci/ui-targeted-24-attempt1-*`。
- 2026-12-25 16:57：push `v3/m5-library` → `32ca5b53`。最终 CI：UI targeted #25 / `51758996249`（ALL 56，240 分钟）；verify-fast #25 / `51758996305`；IPA #7 / `51759029680`（手动 dispatch）。后台轮询保存 `*-final` 日志/JSON；等待结果。
- 2026-12-25 17:01：verify-fast #25 success（head 32ca5b53）：gates/logic 1717/0/adapters 14/0。
- 2026-12-25 17:05：IPA #7 success（head 32ca5b53）；artifact 17837883420；最终包 2.5.7 (10) r7，6,808,516 B，sha `dd5e8245…`；audit 16/16；主二进制 `d68c3b52…` 22,718,896 B。
- 2026-12-25 17:11：最终包 2.5.7 (10) 经全能签安装成功；数据 Music/Cover 680、Lyrics 662、Records 680、backup 690 / 27,376,735,176 B 装前/装后/最终一致；T1/T2/T3/T5/T6/T7/T8/T9/T10/T11/T12/T13/T14 最终包真机定向，T4 未重走（当前曲无 artistKeyword）；证据 `device/v10/`。
- 2026-12-25 17:25：追加 UI #26 预检 13 条未跑用例（Sleep/Splash/SystemSurface/Tuning，head 8cc0bd59），不影响最终 UI #25。最终 UI #25 仍测试中。
- 2026-12-25 17:57：预检 UI #26 **completed success：13 tests / 0 failures / TEST SUCCEEDED**（Sleep 3 + Splash 2 + SystemSurface 7 + Tuning 1）；日志 `ci/ui-targeted-precheck-untested-*`。最终 UI #25 仍跑测试。
- 2026-12-25 17:30：最终工作树本地全闸重跑 **32 闸 + 32 考 64/64**（135.9s）；日志 `local-gates-final.log`。
- 2026-12-25 19:10：最终 UI targeted #25 **completed success：ALL 56，56 tests / 0 failures，TEST SUCCEEDED**（测试 5802.87s，job 240 分钟内）；日志 `ci/ui-targeted-final-*`，`ui-targeted-final.log`。最终包/verify-fast/真机/预检证据已齐；接下来独立裁判 + 证据 README/CHANGELOG/FR-TRACE/HANDOFF/manifest 提交。
- 2026-12-25 19:20：独立只读裁判复核 **PASS（0 MUST_FIX）**；上轮 2 项证据/文档 MUST_FIX（旧候选来源文件、FR-TRACE 预修复日志引用）已独立复核闭合；报告/verdict `evidence/v3-M8-10/judge/`。
