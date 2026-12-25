# v3-M8-10 计划（2026-12-25，15 项交互整改）

> 分支 `v3/m5-library`；基线 `0a70771f`（v2.5.6 build 8 / r5）。
> 需求：`docs/requirements/2026-12-25-歌单发现歌手搜索交互整改.md`。
> 状态：进行中（逐项任务清单见 §1；全部 `[x]` 且验证/证据完成才交付）。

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
| T1 | 全 App 统一点击反馈亮带（JZPress 按钮/卡片 + JZRowShell 行） | 代码单源 + 静态闸 + UI/录屏；收藏/发现/下载/搜索/播放页/设置/侧栏回归 | [ ] |
| T2 | 歌单广场热门/最新重设计 + 排版 | 新分段控件，标识保留；截图/UI 断言；lane 切换/加载回归 | [ ] |
| T3 | 网易歌单全量分页 + 30 张缓存升级 + 页尾/标题计数 | 仓库/适配器测试（offset、total、page 2、缓存 v2）；UI 上滑加载；真机/演示数据 | [ ] |
| T4 | 播放页歌手：歌手大全优先 → 底部歌曲弹层；找不到→搜索；多歌手 chooser | 新歌手搜索 API + 弹层；UI 用例：单歌手/多歌手/未收录；回归播放页 | [ ] |
| T5 | 键盘点外自动收起（全局） | JZUI 手势安装 + UI 用例（搜索页点外收键盘；按钮仍触发）；不拦输入框/键盘 | [ ] |
| T6 | 歌手大全模糊搜索 | 搜索框 + 模糊规则测试 + 错误/空/加载态；分类/字母回归 | [ ] |
| T7 | 队列亮带铺满整行 + 当前音波动画 | QueueSheet 全宽行；旧版动画参数；Reduce Motion；UI 用例 | [ ] |
| T8 | 歌词焦点行白底常显（滚动/自动跟随） | `LyricLineRow`/`LyricsList` 改 `isHighlighted`；UI/真机帧；回归 seek/点选/4s 回位 | [ ] |
| T9 | 浅色米纸底色令牌 + 对比度 | `AppearanceTheme.light` 新值 + AppearanceThemeTests 更新；设置外观回归 | [ ] |
| T10 | 导入歌单移至发现侧栏、设置删除 | RootRoute/nav destination/sidebar entry；SettingsUITests 更新；文案改「发现页侧边栏」 | [ ] |
| T11 | 发现标题字体/排版重设计 | 新 Typography 令牌 + topBlock；截图/UX 回归 | [ ] |
| T12 | 下载歌手筛选入口 + 可搜索弹层 | 新 sheet + 模糊搜索 + 全选/清除；下载 UI 用例更新 | [ ] |
| T13 | 搜索页重进清空旧词 | 发现入口走 `prepareInput(nil)`；带词深链/歌手搜索不受影响；UI 用例 | [ ] |
| T14 | 搜索页自动键盘 | `SearchScreen` 首次无词 focus；提交/点外可收；UI 用例 | [ ] |
| T15 | 任务化 HANDOFF + skill §13 升级 | 更新 `private-music-dev-loop` + 交接模板；新会话承接演练/核对 | [ ] |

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
