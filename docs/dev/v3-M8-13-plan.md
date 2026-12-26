# v3-M8-13 计划（2026-12-26，9 项反馈修复）

> 基线：`fix/m811` @ `eac55b0a`（2.5.9 (12) r15 已交付；手机已装 r15）。
> 来源：老板 2026-12-26 晚 9 条反馈（见 §3 验收判据）。
> 任务台账唯一真源：本文件 §2（与 HANDOFF / DSH 台账同步）。

## 0 历史查重（0-B / 0-C）

| 症状/需求 | 历史命中 | 归类 | 差异/复用 |
|---|---|---|---|
| T25 歌手页「显示更多」偶发失败要自动重试 | T19（2026-12-26，3d5cdc0d）只给 DiscoverAdapterRunner 加 1 次瞬态重试；KB-0024 | 旧问题复发（同类：重试次数/范围不足） | 同一 RetryRunner 引擎；查本次失败是否瞬态并自动重试，403/429/cancelled 仍永不重试（红线） |
| T26 播放列表打开先头部再跳当前曲 | 旧线 `NowPlayingView.PlayerQueueSheet`（ScrollView.opacity 0 → scrollTo → 淡入）；v3 M8-12 T14 只做转场后 scrollTo | 同类变体（旧版已解决，重构丢失） | 回旧版「先定位再显示」，去掉可见滚动跳变；保留 `sheet.queue*` 标识 |
| T27 多歌手选择弹层丑 | 旧线 `NowPlayingView.artistChooserCard`（无标题头，76pt 行高，最多 4 行=320pt 自适应高度，8pt 上下内边距，暗色 24 圆角卡片）；v3 M8-11 曾回旧版但加了标题/副标题/68 行高/maxHeight 380 | 同类变体（旧版结构未完整迁移） | 按旧线结构还原，保留 `player.artist.chooser.title` 可查锚点与行标识 |
| T28 批量态「全选」移到底栏、删除所选左侧 | 旧线下载页全选在 toolbar；v3 M8-12 同样在 toolbar | 需求变更（位置+UI） | 从 toolbar 移除，放入 DownloadDeleteBar 左侧；保留 `downloads.selectAll` |
| T29 源返回歌手清洗（酷我 `//`） | 搜索/发现解析各自清洗；`SearchText.splitArtists` 只用在酷我/酷狗搜索与发现；网易/QQ 搜索与部分导入解析未统一；歌手名/别名未统一清洗 | 新问题（多源口径不统一） | 统一一个歌手清洗入口（分隔符折叠/trim/去空/全角归一），所有源解析边界复用它 |
| T30 批量删除确认后弹层不关 + 删除进度 | `DownloadModel.deleteSelected` 串行 await，确认弹层等它跑完才关 | 新问题（交互时序 + 缺进度） | 确认即关弹层；模型暴露删除进度，底栏/浮层显示进度条 |
| T31 导入本地音乐直达系统文件选择 | 现: 菜单 → ImportSheet → 再点「选择文件」→ 系统选择器 | 需求变更（减少一步） | 菜单/空态 CTA 直达系统选择器；选完才显示 ImportSheet 进度/结果 |
| T32 再点当前播放歌曲会重新加载 | 旧线 `PlaybackRules.shouldReuseCurrentSong` + `adoptQueue`（只换队列，不重解析/重头播）；CHANGELOG 2026-11-17「同一首：点正在播的这首不再重新解析/重头播」；v3 重构未迁移 | 同类变体（旧能力迁移丢失） | 在唯一 QueueStarter/PlaybackReducer 加「仅换队列」事件；Phase 失败/未加载仍按原逻辑重试 |
| T33 播完下一首要等加载（预缓存未生效） | 旧线 `AudioPlayer.maybePrefetchNext` + `PlaybackCache.prefetch` + `plannedNextForAdvance`；v3 有 `PrefetchState`/`prefetchReady` 但 advance 永远重新 resolve，预取结果被丢弃；shuffle 预取 index+1 也不是实际下一首；窗口 20–30s | 旧问题复发（预取只做了一半） | 预取结果在推进时真正消费（直接 load，不再 resolve）；shuffle 预取实际下一首；窗口改成最后 20 秒（1...20s，用户口径「最后 10-20 秒」）。心动自带预取（FR-HB-006）保留 |

KB 查重：`kb.py search` 队列/播放列表/歌手 弹层/重试/下载 批量/缓存 下一首 均无对应新卡；复用 KB-0024/0025/0022，T33/T29/T32 需新增或追加路径卡。

## 1 允许改 / 不许动 / 影响面

- 允许改：
  - 发现/重试：`JZCore/Policies/RetryPolicies.swift`、`JZDomain/Discover/**`、`JZMusicUI/.../ArtistDetailModel.swift`、`JZNetwork/Discover/DiscoverAdapters.swift`；
  - 数据清洗：`JZDomain/Search/Parsing/SearchParsingSupport.swift`、`JZDomain/Discover/Parsing/*`、`JZDomain/PlaylistImport/Parsing/*`、`JZCore/Identity.swift` 的口径不新建第二套；
  - 播放：`JZCore/Playback.swift`、`PlaybackReducer.swift`、`PlaybackRules.swift`、`Policies/PlaybackPolicies.swift`、`JZDomain/Playback/QueueStarter.swift`、`PlaybackEngine.swift`、`JZMusicUI/.../PlayerModel.swift`、`Player/QueueSheet.swift`、`Player/PlayerArtistSheet.swift`（必要时 `PlayerScreen.swift` 展开口径）；
  - 下载：`JZMusicUI/.../Download/{DownloadsScreen,DownloadSupportViews,DownloadModel,ImportSheet,LocalLibraryModel}.swift`；
  - 测试：`JZCoreKit/Tests/**`、`JZMusicAdapters/Tests/**`、`ios-v3/UITests/**`；
  - 证据/文档：`tools/gates/g36*`（新增 R14 契约+R12 测试名）、`tools/dev/test_baseline.txt`、`docs/**`、`evidence/v3-M8-13/**`、`CHANGELOG.md`、`App/Version.xcconfig`。
- 不许动：旧线 `ios/`；下载状态机/存储格式/用户数据；身份/队列既有口径（本轮只加「同曲仅换队列」与预取消费）；403/429/cancelled 永不重试；不恢复已删入口；不删既有测试标识（`sheet.queue*`/`player.artist.chooser.*`/`downloads.*`/`import.*` 除明确改位）。
- 影响面：T29 改解析公共入口 → 全源搜索/发现/歌单导入需跑全量 Core+适配器；T32/T33 改播放 reducer/engine → 全量 Core/播放相关 UI（Player/Heartbeat/SystemSurface）；T26/T27 只影响播放页弹层；T28/T30/T31 只影响下载页与导入 sheet。

## 2 任务台账

| ID | 任务 | 状态 | 改动文件 | 验证/证据 | 风险 |
|---|---|---|---|---|---|
| T25 | 歌手页「显示更多」失败自动重试 | 已实现+本地已验证（待 CI/真机） | RetryPolicies/Time/DiscoverAdapters（artistMorePolicy 2 次重试 6s×3/20s；ArtistDetailModel 不改） | Core `RetryPoliciesTests`、适配器 `RetryAdaptersTests`（503/timeout 两次后成功、429/403 不重试、三次全失败 37/0）；Core 1792/0 | 403/429/cancelled 永不重试；首屏同端点等待上限约 20s |
| T26 | 播放列表打开即显示当前曲（无跳变） | 已实现+本地已验证（待 CI/真机） | QueueSheet.swift（positioned + opacity 0 → scrollTo center → 0.12s 显现；`MotionPolicies.queueSheetRevealDuration`） | G36 R13/R14 闸+考试；UI Player/Discover/SystemSurface + 真机 | `sheet.queue*` 标识保留；中屏 detent 居中待模拟器/真机 |
| T27 | 多歌手选择弹层按旧版还原 | 已实现+本地已验证（待 CI/真机） | PlayerArtistSheet.swift（无可见标题头；ArtistChooserMetrics 76/4 行/16 内边距；卡片容器挂 `player.artist.chooser.title`） | G36 R4/R14 闸+考试；SystemSurfaceUITests + 真机 | 保留 `player.artist.chooser.title` 锚点（容器元素） |
| T28 | 批量态「全选」移到底栏删除按钮左侧 | 已实现+本地已验证（待 CI/真机） | DownloadsScreen.swift（删 toolbar selectAllButton）/ DownloadSupportViews.swift（DownloadDeleteBar 全选次级胶囊） | G36 R14 闸+考试；DownloadsUITests + 真机 | 保留 `downloads.selectAll`（44pt、删除按钮左侧、底栏） |
| T29 | 源歌手字段统一清洗（酷我 `//` 等） | 已实现+本地已验证（待 CI/真机） | 新增 JZCore/ArtistText.swift；SearchParsingSupport/DiscoverParsingSupport + 四平台搜索/发现/歌单导入解析器 | Core `ArtistTextTests`+解析测试、适配器；G36 R14 闸+考试；Core 1792/0 | 数组仅按斜杠类拆不拆 `&`；旧日缓存/已导入歌单不回溯（residual） |
| T30 | 批量删除确认即关 + 进度条 | 已实现+本地已验证（待 CI/真机） | DownloadModel.swift（DownloadDeleteProgress/deleteProgress/isDeleting）/ DownloadSupportViews.swift（进度条）/ DownloadsScreen.swift（先关确认层再异步删） | G36 R14 闸+考试；DownloadsUITests（确认层立刻消失+进度收尾）+ 真机 | 删除快时进度一闪而过（逻辑已由模型推进保证） |
| T31 | 导入本地音乐直达系统文件选择器 | 已实现+本地已验证（待 CI/真机） | LocalLibraryModel.pickFiles → FilePickOutcome；ImportSheet autoPick；DownloadsScreen 入口 `ImportSheet(model: library, autoPick: true)` | G36 R14 闸+考试；DownloadsUITests（取消系统选择器回下载页）+ 真机 | 系统选择器取消键可发现性（模拟器 UI 待验） |
| T32 | 再点当前播放歌曲不重新加载 | 已实现+本地已验证（待 CI/真机） | Playback.swift（canAdoptQueue/.adoptQueue）/ PlaybackReducer.swift / QueueStarter.swift / PlaybackEngine.swift | Core `PlaybackReducerTests`/`QueueStarterShuffleTests`/`PlaybackEngineTests` 1792/0；G36 R14；真机 | 失败/未加载/解析中仍走 startQueue；歌词在空歌词时 openPlayer 仍会重拉（residual） |
| T33 | 预取下一首并在切歌时消费（全局） | 已实现+本地已验证（待 CI/真机） | Playback.swift/PlaybackReducer.swift/PlaybackReducer+Prefetch.swift（新）/PlaybackRules.swift/PlaybackPolicies.swift（1...20）/PlaybackEngine.swift | Core 预取消费/shuffle/token 测试 + Engine 测试 1792/0；G36 R14；真机实测切歌间隔 | 心动自带预取/单曲循环不触发通用预取；非真 gapless；token 防串 |

## 3 验收判据（用户可观察）

1. T25：歌手页点「显示更多」遇到瞬态网络失败——页面保持加载中自动重试并最终加载出后续歌曲，不再立刻出现「刚才没取到，点重试」；403/429/cancelled 不重试；重试耗尽才显示失败+重试。
2. T26：播放页点播放列表——弹层出现的第一帧当前播放歌曲就在视区中间，不再先显示头部再滚动。
3. T27：多歌手点击后的选择弹层与旧版一致（暗色底部卡片、无多余标题/副标题、76pt 行高、最多显示 4 行超出可滚、卡片高度自适应），行内头像/名字/曲数/未收录/待解析状态正常，标识仍在。
4. T28：批量态工具栏不再有全选；底栏「删除所选」左侧有全选/取消全选按钮（样式协调、44pt 命中），点按行为与旧全选一致。
5. T29：任一来源（酷我/酷狗/QQ/网易/歌单导入）歌手中出现 `A//B`、`A///B`、`A / / B`、全角 `／` 等时，解析结果歌手数组无空项、显示为 `A/B`，不出现 `//`；歌手档案名/别名同样清洗。
6. T30：批量删除点确认后确认弹层立刻关闭，页面显示删除进度（进度条/「正在删除 x/y」），删除完成自动退出批量态且行消失。
7. T31：下载页菜单「导入本地音乐」/空态 CTA 点一下直接弹系统文件选择器；选完文件直接进入导入进度/结果；取消选择返回原页面且不报错误。
8. T32：正在播放/暂停的歌曲在任意列表再次点击——直接进播放页，不重新取流/不重头播、进度不重置；队列替换为当前列表；失败态/未加载时仍重试。
9. T33：歌曲播到最后 20 秒内自动预取下一首；自然播完/下一首切歌直接使用预取结果（不再发取流 resolve、不等解析），实测切歌等待明显缩短；shuffle 预取的就是随机顺序里的下一首；预取失败自动回退原 resolve；403/429 不重试。

## 4 状态行

- 2026-12-26 21:40：新会话接单（上一轮已交付 r15，旧 goal 无）；本轮 9 条反馈落计划，按模块并行落码中。
- 2026-12-26 22:20：T25–T33 全部落码并合入检查；本地 Core **1792/0**、适配器 **37/0**（基线 1740→1792 / 31→37）、**33 闸 + 33 考 66/66**、pbxproj、旧线冻结、KB 29 张通过；G01/G06/G36 契约同步（G36 R4/R13 改口径 + R14 新契约与红例，TEST_NAMES 加适配器测试根）；版本 bump 2.5.10 (13)。下一步：提交推送 → CI（verify-fast / UI targeted / IPA）→ 真机证据 → 裁判 → 交付。
