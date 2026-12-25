# KB-0022 · SwiftUI 连续弹层竞态：透明解析弹层在展示动画中 dismiss 会吞掉后续详情弹层（标识也别挂在 NavigationStack 上）

- **类型**：bug
- **领域**：播放页 / 歌手弹层 / SwiftUI 弹层转场
- **关键词**：更多, 查看歌手, 歌手弹层, 没弹出来, 没反应, player.artist.sheet, SystemSurfaceUITests, testOpenArtistOpensArtistSongSheet, 透明弹层, presentationBackground, dismiss, onDismiss, 连续 sheet, 展示动画, NavigationStack, accessibilityIdentifier, 演示态, 真机正常
- **状态**：active
- **首次发现**：2026-12-25
- **关联**：产品修复提交 `5c796aec`；UI run `51798604949`（head `717d7b1e`，44 tests / 1 failure）；`ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/PlayerArtistSheet.swift`、`PlayerScreen.swift`、`ios-v3/UITests/SystemSurfaceUITests.swift`、`tools/gates/g36_m8_10_contracts.py`（R4）；旧线 `ios/JZMusicHelper/Views/NowPlayingView.swift`（`openCurrentArtist` / `openPendingArtist`）；证据 `evidence/v3-M8-11/ci/ui-targeted-final-*`、`evidence/v3-M8-11/device/final/t5-more-artist2.png`

## 现象（用户可观察）

- CI UI targeted（head `717d7b1e`，6 类 44 条）只失败 1 条：`SystemSurfaceUITests.testOpenArtistOpensArtistSongSheet` —— 播放页「更多 → 查看歌手」后等 15s 没有出现歌手页（`player.artist.sheet`），一次断言失败（76.148s；断言失败不触发环境重试）。
- 真机 r11 同一路径正常：更多 → 查看歌手 → 陈壹千完整歌手页（88 首 · 53 张专辑，`device/final/t5-more-artist2.png`）。只有模拟器 + 演示数据稳定失败，肉眼看着像「点了没反应」。

## 取证（怎么确认为真）

- UI 日志：`evidence/v3-M8-11/ci/ui-targeted-final-logs/.../6_UI 测试（受影响子集；环境失败自动重试一次）.txt` → `Executed 44 tests, with 1 failure`、`** TEST FAILED **`、失败点 `SystemSurfaceUITests.swift:170`；同 run Downloads 11 / Discover / Favorites 3 / Player 5 / SearchFocus 5 / SystemSurface 其余 6 全绿；重试只在环境失败时触发，这次是断言失败。
- 同一 run 的 `PlayerUITests.testEveryPanelOpens` 通过（含「更多 → 音源详情」的 onDismiss → present sheet）→ 排除「更多弹层 onDismiss 里不能再弹 sheet」。
- 真机复现（r11，`MoreMenu` → `查看歌手`，y≈0.726）：`t5-more-artist2.png` 正常打开完整歌手页；真机走网络，解析耗时比展示动画长。
- 代码对照旧线 `ios/JZMusicHelper/Views/NowPlayingView.swift` L486-534：单歌手先 `await resolveArtist`，拿到结果才 `artistTarget = row.artist`（直接弹完整歌手页），**没有中间透明弹层**；多歌手才先 `showArtistChooser = true`，选人后 `onDismiss: openPendingArtist` 再弹详情。
- M8-11 实现（`85f76164` / `717d7b1e`）把单歌手也塞进 `PlayerArtistSheet`：先弹 `.presentationBackground(.clear)` 的全屏透明 sheet，在 `.task` 里 `loadArtistSearch` 查完立刻 `onFound` + `dismiss()`，再靠 `onDismiss` 弹详情 sheet。

## 根因（为什么）

- 演示仓库 `DemoDiscoverSource.artistSearch` 内存即时返回，远快于 SwiftUI sheet 的展示动画：解析结果在「透明解析弹层还在展示动画里」时到达，`finish(with:)` 立刻 `dismiss()`，`onDismiss` 里再设置下一个 sheet（`artistDetail`），第二个 sheet 的呈现被吞掉 —— 看不见的透明 sheet 已关，详情没弹出。
- 真机走网络，解析耗时 ≥ 展示动画，透明弹层已经展示完再 dismiss，所以真机路径正常 —— 时序隐藏了 bug。
- 另一隐患：`player.artist.sheet` 标识挂在 `NavigationStack` 本体上，XCUITest 容器可见性不稳（旧 M8-10 用例能过是因为标识挂在普通 VStack 上）；本次一并挪到 ZStack 普通容器。
- 归类：同类变体（SwiftUI 弹层/转场时序），非旧线问题（旧线没有中间透明弹层）。

## 无效/错误尝试（避免重走）

- 以为是「更多 → 新 sheet」的 onDismiss 转场不成立：同 run 的「更多 → 音源详情」用例通过，推翻。
- 只挪标识、不改流程：即时解析竞态仍在，演示态/快网络仍会吞详情，不算修好。
- 靠加 sleep/延时等弹层动画：临时方案，网络快慢都会变；必须从结构上不产生「弹层展示中 dismiss 再弹下一个」。

## 有效解法（现在怎么做）

- 单歌手回到旧版口径：不弹任何解析弹层，`PlayerScreen.openArtist` 静默 `await PlayerArtistResolver.resolve(name:repository:)`；找到 → `artistDetail = match` 直接弹完整歌手页；查不到 → 关播放页回搜索兜底。`@State isResolvingArtist` 防重入（对应旧版 `openingArtist`）。
- 多歌手仍先弹旧式暗色 chooser（`PlayerArtistSheet`），选中已收录歌手 → `onFound` + `dismiss()` → `onDismiss` 后 `artistDetail = artist`（旧版 `openPendingArtist` 口径；此时弹层已完全展示/关闭，不存在展示动画中 dismiss）。
- 解析只有一份实现：`PlayerArtistResolver.resolve`（`loadArtistSearch` + `DiscoverArtistSearchRank.bestMatch`），单/多歌手共用。
- `player.artist.sheet` 标识移到包住 NavigationStack 的 ZStack 普通容器。

## 防再犯（闸 / 结构约束）

- G36 R4 新增要求：`PlayerScreen.swift` 必须含 `PlayerArtistResolver.resolve` 与 `isResolvingArtist`；`PlayerArtistSheet.swift` 必须含 `enum PlayerArtistResolver` 与 `func resolve(name: String,`（`tools/gates/g36_m8_10_contracts.py`）；考试红例「R4 单歌手又走透明解析弹层」「R4 解析又分裂成第二份实现」（`g36_m8_10_contracts_test.py`）。
- G36 `TEST_NAMES` 新登记 `testMultiArtistChooserPicksFoundArtistAndOpensDetail`；回归用例：`testOpenArtistOpensArtistSongSheet`（更多→查看歌手→详情）、`testMultiArtistChooserMissingFallsBackToSearch`（未收录→搜索）、新增 `testMultiArtistChooserPicksFoundArtistAndOpensDetail`（多歌手选已收录→详情）。
- 结构约束：单歌手路径不经过任何 sheet 解析层；解析函数只有一个入口。

## 检索提示（下次遇到什么先看这张）

- 「点查看歌手没反应 / 歌手弹层没出来 / 透明 sheet / onDismiss 里弹下一个 sheet / XCUITest 找不到 NavigationStack 上的标识 / UI 用例只在演示数据下失败而真机正常」→ 先看这张。
