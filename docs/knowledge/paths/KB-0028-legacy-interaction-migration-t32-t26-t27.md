# KB-0028 · 重构丢失旧线交互能力：同曲再点重新加载 / 队列弹层先露头部再跳 / 多歌手选择卡走样

- **类型**：bug
- **领域**：播放页 / 播放队列 / 多歌手选择 / 旧能力迁移
- **关键词**：再点当前歌曲重新加载, 同曲重启, 从头播, adoptQueue, shouldReuseCurrentSong, 播放列表跳动, 先头部再跳当前曲, 队列定位, 多歌手选择丑, 选择歌手弹层, artistChooserCard, 76pt, 旧版交互, 重构丢失
- **状态**：active
- **首次发现**：2026-12-26（模式与 KB-0018 同类）
- **关联**：`docs/dev/v3-M8-13-plan.md` T26/T27/T32；`JZCore/Playback.swift`（canAdoptQueue/.adoptQueue）、`PlaybackReducer.swift`、`JZDomain/Playback/QueueStarter.swift`、`PlaybackEngine.swift`；`JZMusicUI/.../Player/QueueSheet.swift`、`PlayerArtistSheet.swift`；旧线 `ios/JZMusicHelper/Services/PlaybackRules.swift`（shouldReuseCurrentSong）、`AudioPlayer.swift`（adoptQueue）、`Views/NowPlayingView.swift`（PlayerQueueSheet / artistChooserCard）、`Services/LayoutRules.swift`（ArtistChooserLayout）；闸 G36 R4/R13/R14；测试 `PlaybackReducerTests`、`PlaybackEngineTests`、`QueueStarterShuffleTests`、`SystemSurfaceUITests`；KB-0018（旧能力迁移）

## 现象（用户可观察）

1. 列表里再点「正在播放/暂停的当前这首歌」——现在会重新取流/重新从头加载；期望只是打开播放页。
2. 播放页点「播放列表」——先显示歌曲列表头部，再跳/滚到当前播放歌曲，明显闪动；期望弹层第一帧就在当前曲。
3. 播放页点多歌手歌曲的歌手名——弹出的选择小页面比重构前丑（多了「选择歌手/这是合唱歌曲…」标题、行高与卡片高度不同）；期望参考旧版暗色底部卡片。

## 取证（怎么确认为真）

- 旧线证据：
  - `PlaybackRules.shouldReuseCurrentSong`：`currentID == targetID && hasLoadedItem && !hasError` → `play(queue:startAt:)` 走 `adoptQueue`（只换队列，不改当前音频/进度）。
  - `PlayerQueueSheet`：`@State positioned`，ScrollView `.opacity(positioned ? 1 : 0)`，`.onAppear { position(proxy) }` → 主线程 `scrollTo(current, anchor: .center)` → `withAnimation(.easeOut(0.12)) { positioned = true }`。
  - `artistChooserCard`：无标题头；`ArtistChooserLayout` = rowHeight 76 / maxVisibleRows 4 / verticalPadding 16（高度 320 封顶、超出可滚）；暗色 24 圆角 + 0.5pt 白 8% 描边。
- v3 修复前：
  - `QueueStarter.play` 永远发 `.startQueue` → reducer 必 `resolve` 并重置 position=0（重新加载）。
  - `QueueSheet` 只在 `jzOnTransitionCompleted` 里 `scrollTo`，转场前队列已可见 → 先露出头部再跳。
  - `PlayerArtistSheet` 多了标题头/副标题、行高 68、固定 `maxHeight: 380`。
- 用户 2026-12-26 反馈原话分别对应上述三条；CHANGELOG 2026-11-17「同一首：点正在播的这首不再重新解析/重头播」。

## 根因（为什么）

- 重构 v3 重写了播放内核/播放页弹层，只迁了「能播」，漏迁旧线已经修好的三条交互口径（同曲复用、定位后再显现、旧版选择卡尺寸）；旧线 `ios/` 冻结后不再作为运行时路径，缺陷在 v3 里重新长出来。

## 有效解法（现在怎么做）

1. **同曲仅换队列**：`PlaybackState.canAdoptQueue(for:)`（当前曲 == tapped + `resolved != nil` + phase playing/paused + 无失败）作为唯一判定，QueueStarter 与 reducer 共用；QueueStarter 满足则发 `.adoptQueue(queue, index:)`，reducer 只替换 queue/index、保持 phase/position/duration/resolved/generation，清预取 + 重建 shuffle 顺序，发 `.updateNowPlaying`/`.persistSnapshot`，**不发 resolve/load/play**；失败/未加载/解析中仍走原 `.startQueue`。
2. **先定位后显现**：QueueSheet 回到旧版结构——`positioned` 控制队列区 `.opacity(0)`，`onAppear` 后主线程下一帧两次 `scrollTo(current, anchor: .center)` 再淡入（时长进 `MotionPolicies.queueSheetRevealDuration`）；`onDisappear` 重置；不再依赖 `jzOnTransitionCompleted`。
3. **旧版多歌手选择卡**：删除可见标题/副标题；`ArtistChooserMetrics`（rowHeight 76 / maxVisibleRows 4 / verticalPadding 16）按行数自适应高度、>4 行才内滚；行内 52 圆头像 + 名字 + 副行（… / 未收录 / N 首 / 歌手）+ 右侧进度/箭头；`player.artist.chooser.title` 标识挂卡片容器（`.accessibilityElement(children: .contain)`），不占视觉。

## 无效/错误尝试（避免重走）

- 继续用 `jzOnTransitionCompleted` + 转场后 `scrollTo`：用户已经能看到头部再跳（T14 上一轮即如此）。
- 只把多歌手卡片配色换掉、保留标题头：用户说的是「丑」，旧版结构才是参照。
- 同曲判断写在视图层（比较 `model.current?.id == tapped` 然后跳过 starter）：会绕开队列替换（下一首还是旧列）且形成第二套口径；正确做法在唯一 QueueStarter/reducer。

## 防再犯（闸 / 结构约束）

- G36：R13 队列要求 `positioned` / `.opacity(positioned ? 1 : 0)` / `.onAppear { position(proxy) }` / `anchor: .center`，禁止 `jzOnTransitionCompleted`；R4 要求 `ArtistChooserMetrics` + `.accessibilityElement(children: .contain)` + `player.artist.chooser.title/choice.N`，禁止 `Text("选择歌手")` / `Text("这是合唱歌曲")`；R14 要求 `Playback.swift` 的 `canAdoptQueue`/`.adoptQueue`/`prefetchPlanSeq`、`QueueStarter` 的 `snapshot().canAdoptQueue(for:)` + `.adoptQueue(`、`PlaybackReducer` 的 `case .adoptQueue`；红例覆盖：队列不居中、恢复可见标题头、同曲又走 startQueue。
- 单测：`PlaybackReducerTests.testAdoptQueueReplacesWholeQueueAndKeepsCurrentPlayback`（含 shuffle 重建、失败/未加载忽略、预取取消）、`QueueStarterShuffleTests.testPlayOnCurrentPlayingSongSendsAdoptQueueOnly`、`PlaybackEngineTests.testTappingCurrentSongAdoptsNewQueueWithoutReloading`（resolve 仍只 1 次、audio.load 不增加）；UI `DownloadsUITests`/`PlayerUITests`/`SystemSurfaceUITests` 保持 `sheet.queue*`/`player.artist.*` 标识。

## 追加（2026-12-27 · T35：多歌手选择弹层全宽贴底 + 提高不透明度）

- 现象：r17 真机截屏显示弹层仍是悬浮圆角卡片：左右各 16pt、底部留 24pt，底色 `Palette.floatingDarkSurface = black 0.86`；背后的播放控件（心形、下载、歌词、音源、进度时间、播放键）透出来，很丑。
- 有效解法：`PlayerArtistSheet.artistChooserCard` 改全宽贴底——去掉 `.padding(.horizontal, 16)` 与 `.padding(.bottom, 24)`；背景用 `UnevenRoundedRectangle` 只保留顶部 24pt 圆角（`ArtistChooserMetrics.topCornerRadius`），并 `.ignoresSafeArea(edges: .bottom)` 让底色铺到屏幕底边；容器显式 `.frame(maxWidth: .infinity)` 钉死全宽（不只依赖父层撑满）；内容仍保留上下 8pt 内边距；`floatingDarkSurface` 0.86 → **0.97**；点外部关闭与 `player.artist.chooser.title` 容器标识保留。
- 结构要点：不是只调颜色——先去掉“悬浮卡”的留白结构（不再像盖在页面上的浮窗），再用上圆角 + 底部安全区延展做成真正的底部面板；不能恢复 `.padding(.horizontal, 16)` / `.padding(.bottom, 24)`。
- 防再犯：G36 R15/T35 要求 `UnevenRoundedRectangle`、`ignoresSafeArea(edges: .bottom)`、`topCornerRadius`，禁止旧留白，并要求 `floatingDarkSurface = Color.black.opacity(0.97)`；红例覆盖恢复底部留白与回退 0.86。

## 追加（2027-01-02 · T120：多歌手弹层未收录/无头像歌手头像兜底）

- **现象**：老板 2027-01-02 00:37 截图 `IMG_5492`：播放页多歌手选择卡里已收录的 `SawanoHiroyuki[nZk]` 有头像，未收录的 `Honoka Takahashi` 只有灰字母 H；旧版会显示该歌手的图，不能空着/字母占位。
- **根因**：v3 迁移多歌手选择卡只迁了「有档案头像 / 首字占位」，漏迁旧版 `NowPlayingView.resolveArtist` 的头像兜底链：有档案 → `best.picURL` →（空）`fetchArtistCoverURL(artistID:)` →（空）`songCover`（当前播放歌曲封面）；未收录 → `fetchArtistSongCover(name:)`（按歌手名搜歌 → `ArtistSearchRules.songCover(records:artistName:)`：**只认确实挂他名字的记录**、solo 记录优先于合唱）→（没有）当前播放歌曲封面 → 名字首字（旧版 v2.4.163 口径，CHANGELOG 有据）。
- **有效解法**：
  - 规则（JZDomain 扩展 JZCore `ArtistSearchRules`，`Sources/JZDomain/Search/ArtistCoverFallback.swift`）：`songCover(from:artistName:)` 按唯一 `fold`/`uniqueNames` 判挂名，solo 优先、合唱兜底，封面 URL 过 `CoverMatch.acceptableRemoteURL`（拒歌手头像/无效图）；`ArtistCoverLookup` 实现 Domain 端口 `ArtistCoverServing.coverURL(artistName:)`：走唯一搜索入口 `SearchServing`（`SearchRequest(text: 歌手名, scope: .all, page: 1, recordHistory: false)`，复用 `displayCoverURLs` 回填），不另写搜索请求、不污染搜索历史。
  - 视图（`PlayerArtistSheet`）：头像优先级 = 歌手自己档案头像 → 按歌手名搜到的挂名歌曲专辑封面（`coverFallbackURL`）→ 当前播放歌曲封面（`songCoverURL`）→ 首字占位；仅无头像（未收录/档案缺图）时才发起查封面。`PlayerScreen` 传 `model.current?.coverURL`；`ArtistCoverServing` 端口由 App 组合根（`AppContainer.artistCover = ArtistCoverLookup(search:)`）装配，经 `RootShellView` 透传。
  - **G25 闸教训**：`JZFeatures/Player/**` 不许直接出现 `SearchServing`（心动第二源闸 R2）；不要加 `// gate-g25-ok` 逃逸，正确做法是定义 Domain 端口（`ArtistCoverServing`）+ 唯一实现（`ArtistCoverLookup`）+ 组合根装配，视图只依赖端口。
- **与旧版差异**：v3 无 `fetchArtistCoverURL(artistID:)` 这一步（档案缺图时直接走搜歌封面）；单歌手静默路径不弹选择卡，歌手详情页头图仍只显示档案头像（不在本次范围）。
- **防再犯**：单测 `ArtistCoverFallbackTests`（solo 优先 / 合唱兜底 / 不挂名 nil / 繁简 fold / 无效封面跳过 / `recordHistory=false` / 空名不发请求 / `displayCoverURLs` 回填）；UI 回归 `SystemSurfaceUITests` 多歌手 chooser 用例（未收录行文案不变）；老板口径：头像是「该歌手的专辑封面」，不能空/字母。

## 检索提示（下次遇到什么先看这张）

- 「再点正在播的歌又重头加载 / 同曲重启 / 播放列表先显示顶部再跳 / 队列不居中 / 多歌手选择弹层难看 / 旧版是什么样 / 歌手弹层露底 / 选择卡不透明度」→ 先看这张 + 上面的 T35 追加；模式同 KB-0018。
- 迁移旧能力时优先把旧线对应的规则/常量整体搬进 v3 唯一引擎/策略，不凭印象重画。
