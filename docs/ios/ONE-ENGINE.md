# 一套引擎 · 谁是谁（2026-12-10 老板立的原则）

> 老板原话：「无论何时，我们的搜索，取流，播放等公用可以通用的引擎就用一套，
> 这样不乱且不会反复出现错误，代码也更简单，这是原则。」

这份文件是**地图**：以后谁要加"一个能放歌的列表"，先在这里找该调哪一个，
不要再自己写一套。静态闸在 `tools/ios/check_engine_hygiene.py`，已进 CI。

## 一、已经有唯一入口的（照抄调用，不要新写）

| 能力 | 唯一入口 | 说明 |
|---|---|---|
| 搜索 | `SearchService.shared.search` / `searchRanked` / `suggest` | 四家并发 + 原唱标注 + 排序 + 去重全在里面；适配器在 `SearchAdapters.swift` |
| 取流 | `URLResolver` | 全仓库**只有它**引用 `SourceRegistry.all`；换源、身份验收、占位/加密闸都在里面 |
| 歌词 | `LyricsService.shared.fetch` | 播放、下载、设置清缓存都走它；`LddcLyrics` / `NeteaseLyrics` / `KwLyrics` / `LrclibLyrics` 只是"源" |
| 封面 | `CoverImageCache.image(for:)` → `CoverResolver` | iTunes 兜底与"这张图是不是这首"的规则在 `CoverFallbackRules` |
| 播放队列 | `SongListPlay`（内部 `PlaybackRules.QueueScope` + `PlayerEngine.play(queue:startAt:)`） | **点列表一行 = 这一列当队列**；点中的歌不在列表里就返回 false（由页面提示），**不再退回单曲** |
| 榜单/外部条目 → 可播 Song | `TrackSeedResolver`（`Services/TrackSeed.swift`） | 显示身份取榜单、取流身份取真源；解析失败必须报出来，不许静默跳过 |
| 音质/容器事实 | `StreamVerifier`（网络头）+ `QualityFacts`（档位判定） | 嗅探只有一份 `sniffHead`，不要另写魔数判断 |

## 二、看着像重复、其实是**不同问题**的（不要硬合并）

歌名这一层有 5 套实现。**它们回答的不是同一个问题**，硬合并会悄悄改掉身份行为
（2026-12-10 盘点结论，合并前必须先有金值断言）：

| 实现 | 回答的问题 | 为什么不能并到 `NameMatch` |
|---|---|---|
| `NameMatch`（基准）| 这两条**是不是同一条录音**？（布尔 + 证据等级）| — |
| `MetadataMatcher.titleScore` | 这条候选**有多像**？（0-1 加权分，写回导入歌的元数据）| 要的是连续分不是布尔；归一化保留括号内容（`(Live)` 要被扣分而不是被剥掉） |
| `SearchRanker.dedupeKey` | 搜索结果里这几条**要不要并成一条**？ | 用的是"只留 ASCII/CJK"的键，**故意不剥括号**：`《晴天》` 与 `《晴天 (Live)》` 必须留下两条，剥了就少一条版本 |
| `StudioPick.recordingKey` | 这几条是不是**同一首歌的不同版本**？（归组给"其他版本"用） | 键里刻意剥掉版本类，正好和上一条相反 |
| `LddcMatch.titleScore` | 网易云歌词候选**配不配这首歌**？（0-100，另一种算法）| 与身份判定无关，是歌词链内部的打分 |

另外两处 `dedupeKey`（`DiscoverMergeRules` / `SearchSuggestRules`）**已经在用
`NameMatch` 的原语**拼 key，不算新口径。

结论：**底座原语（`normTitle` / `identityKey` / `titleSimilarity` / `singerTokens` /
`versionClass`）只有 `NameMatch` 一份**；上面 5 处各自的口径是"配置"，不是"重复实现"。
以后要改"什么算同一首"，改 `NameMatch`；要改别人的分数，改那个文件，并在下面记一笔。

## 三、静态闸拦什么

`python tools/ios/check_engine_hygiene.py`（CI 的 logic-tests 里跑）：

- **R1**：`playSingle(` 只许出现在 `AudioPlayer.swift`（定义）。别处要单曲必须标
  `// queue-fallback-ok` 并说明为什么只能是单曲。
  （2026-12-11：`playSingle` 本体已删除，最后一个调用点是下载页的兜底，已改成报错。
  这条规则现在只当绊线用。）
- **R2**：`searchRanked(` 只许出现在白名单。要"从候选里挑一条歌"必须走
  `TrackSeedResolver`；只展示不进白名单就得标 `// search-pool-ok`。
- **R3**：不许新增"歌名归一化/相似度"函数。真需要新的，加进
  `NORMALIZER_OK_FILES` 并写清它回答的是哪个问题。
- **R4**：同一个网络超时数值不许在 2 个以上文件里各写一遍（2026-12-10 盘点：8 秒被
  写了 7 遍、20 秒 3 遍、15 秒 3 遍）。统一引用 `Services/APIClient.swift` 顶部的
  `NetTimeouts.standard / api / media / probe / search / request / cover / sniff /
  itunes / firstPlayable / backend`；确实要单独值就标 `// timeout-dup-ok` 并写清为什么。
  2026-12-11 补了三种以前漏掉的写法：默认参数 `timeout: TimeInterval = 15`、非 static 的
  实例常量 `let timeout: TimeInterval = 5`、以及**定义文件自己的字面量**（以前整文件跳过）。

判不过的每一次都记进 `docs/ios/REPEAT-OFFENSES.md`：**判不过 → 写进清单 → 铸成新闸**，
人只签"什么算通过"，不参与修 → 再判的来回。本机一键判据：`bash tools/dev/verify.sh`。

闸的规则号一路加到 **R22**（队列唯一入口、入口画面固定色、联想面板进场、启动图单变体、
首屏不套动画、榜单行展示只认榜单、诊断不许决定产品行为、启动不许用固定延时、缓存加锁、
清除按钮常驻、段头形状、内联超时），逐条判定口径见 `REPEAT-OFFENSES.md` 的
「已铸闸的验收口径」表；规则的全部清单和理由在 `tools/ios/check_engine_hygiene.py` 文件头。

## 四、加一个新模块时的自检（照这个顺序问自己）

1. 我拿到的列表，条目是 `Song` 吗？
   - 是 → 点行调 `SongListPlay.play(list, tapped:on:)`（整列当队列）；「播放全部」调
     `SongListPlay.playAll(list, on:)`。**不许自己拼 `player.play(queue:)`**（R1d 会红）。
   - 不是 → 先把条目做成 `TrackSeed`，交给 `TrackSeedResolver`；**界面上显示什么，
     就用什么去搜**，解析结果按"显示取榜单、取流取真源"改写。
2. 我是不是在拼搜索词？→ 用 `Song.searchKeyword` / `SearchQueryVariants`。
3. 我是不是在判"是不是同一首"？→ 用 `NameMatch`；不确定就回来看第二节。
4. 我是不是在拼流地址？→ 用 `URLResolver`，不要直连 CDN。
5. 我是不是又在某处写了个超时/阈值？→ 先找现成的那个常量（网络超时统一在
   `NetTimeouts`，`Services/APIClient.swift` 顶部）。
6. 跑一遍 `python tools/ios/check_engine_hygiene.py`。

## 五、还没做的（留档，别忘）

- **列表页骨架**：`ArtistDetailView` / `ChartSongsView` / `NeteaseChartSongsView` /
  `NewSongsView` / `PlaylistDetailView` / `NeteasePlaylistView` / `MyPlaylistViews` /
  `LibraryView` / `BiliChartView` 各自拼"播放全部 + 随机 + 本页搜索 + 计数"。
  这是**界面**重复，按"一次只动一类风险"排在网络修复之后的单独一包
  （改完要验左滑、点击反馈、滚动、吸顶）。

## 六、数据特判登记（写 `if` 之前先来这里）

代码里有三处"按数据特判"。都不许再随手加；要加先登记，写清为什么和怎么复查。

| 特判 | 在哪 | 为什么 | 复查 |
|---|---|---|---|
| 酷狗封面旧地址判死：URL 含 `imgessl` / `singerimg` / `softhead` 就当死链 | `Services/CoverResolver.swift` · `isLegacyDeadCover` | 酷狗 CDN 对旧地址返回 HTTP 200 + 固定黑胶默认图，状态码判不出来 | 酷狗换域名/图床时抽查；新域名先进这张表，再改代码 |
| 发现页冷启动种子（约 40 首固定歌单） | `Models/DiscoverCatalog.swift` | 首屏没网时给"能看的内容"，不是实时数据 | 换季复查；别处不许再抄一份 |
| 歌手 → 风格标签内置映射 | `Services/HeartbeatRules.swift` | 未收录歌手用歌种标签兜底，避免"猜你喜欢"空池 | 同上；"未收录"是正常状态，不是 bug |

## 七、删掉注释后，这几条理由只在这（时序 / 并发）

代码里不许写解释（`verify.sh` 的注释闸会红），但下面三条**改之前必须知道**：

| 位置 | 约定 | 改错会怎样 |
|---|---|---|
| `RootTabView` 首次建页 `asyncAfter(0.10)` | 底栏胶囊的 `response` 是 0.36s，前 100ms 走掉约 60% 的距离；晚 100ms 建页 = "栏先滑完、页面随后出现" | 去掉它回到"栏卡住、页面啪地跳出来"（2026-12-10 21:49 老板报障） |
| `AudioPlayer` 三条取流腿 | 三路**同时**跑；`isUsable` 这类"判一下"必须留在非隔离上下文，不许 `await` 跳主线程 | 三条腿被主线程串起来，一次网络抖动重新放大成 22 秒（2026-12-12 真机） |
| toast 1.4s / 行高亮 1.6s | 是手感时长，不是"等数据"的兜底 | 当兜底加长会拖慢反馈；删掉会闪一下就没了 |
