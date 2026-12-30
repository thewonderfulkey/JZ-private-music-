# KB-0045 · 曲风标签靠左 + 标签单一：FlowLayout 按容器宽左排；外部只有 iTunes 一个来源（T83/T84）

- **类型**：bug（含口径变更）
- **领域**：播放页 / 曲风标签 / JZUI / GenreStore / 四平台适配器
- **关键词**：标签不居中, 标签靠左, 曲风居中, 标签太单一, 标签太少, 丰富多彩, 自动打标签, 四大平台, QQ音乐标签, 酷狗语种, 网易年代, FlowLayout, CoverPane, GenreLookup, GenreStore, GenreVocabulary, QQGenreLookup, KugouGenreLookup, NeteaseGenreLookup, 平台标签
- **状态**：active
- **首次发现**：2026-12-30（老板 12:41 实机反馈）
- **关联**：`ios-v3/Packages/JZMusicUI/Sources/JZUI/FlowLayout.swift`、`JZFeatures/Player/CoverPane.swift`、`JZCore/GenrePlatformTags.swift`、`JZDomain/Genre/GenreStore.swift`、`JZNetwork/Genre/PlatformGenreLookups.swift`、`App/AppContainer+Genre.swift`、需求 `docs/requirements/2026-12-30-标签与播放模式反馈.md`

## 现象（用户可观察）

- 真机播放页曲风胶囊贴在左边（`未分类` 靠左），不是标题正下方居中；多标签时每行也从左开始。
- 绝大多数歌曲只有 1–2 个标签或“未分类”，不像四大平台那样有多个类别；必须手动编辑才丰富。
- 2026-12 旧线曾修过“音质标签不居中”（v2 横向滚动 + 最小宽度居中）；v3 重写后复发，属同类变体。

## 取证（怎么确认为真）

- 真机 iPhone 15 / r45 播放页截图：`未分类` 胶囊左边缘约 x=9pt、整行未居中；见 `evidence/v3-M8-23/t83-t86/`（本轮归档）。
- 代码事实：`FlowLayout.sizeThatFits` 在 proposal 有宽度时返回 `proposal.width`，`placeSubviews` 行起点恒为 `bounds.minX` → 子项左对齐；`CoverPane` 只传了 spacing。
- 标签来源事实（T82 前）：`AppContainer+Genre` 只注入 Last.fm（无 key 零请求）与 iTunes；`GenreStore.enrich` 命中第一个来源即返回，不合并多个来源；iTunes 一条结果最多 1 个流派 + 1 个年代。
- 四平台只读探针（每平台 1 次，2026-12-30）：
  - QQ `fcg_play_single_song.fcg? songmid=0039MnYb0qxYhV` → 200，含 `genre: 1`（流行）、`language: 0`（国语）、`time_public: 2003-07-31`。
  - 网易 `/api/song/detail` → 200，含 `album.publishTime`、`album.tags`（该样本为空），无流派。
  - 酷狗 `wwwapi...play/getdata` → 返回 `err_code 20010`（参数/校验不足），未继续绕过；酷狗搜索接口自带 `trans_param.language`（国语/纯音乐）。
  - 酷我 `musicInfo` → `{"success":false,"message":"The request is illegal!"}`（需登录/风控参数），公开搜索只有 `TAG`（铃声 URL）无曲风；未绕过。
  - QQ 歌曲级 code 口径有独立抽样真值（qq-music-cli 文档：genre 1 Pop/3 Jazz/20 Dance/22 Electronica/23 Folk/33 R&B/34 Rap/36 Rock/37 Soundtrack/50 Alternative/58 Singer Songwriter；language 0 国语/1 粤语/3 日语/4 韩语/5 英语/9 纯音乐）。**不要用 QQ 歌手/专辑筛选的 genre 码表替代歌曲级码表**（两者不同）。

## 根因（为什么）

- 居中：`FlowLayout` 没有行对齐参数，容器提议宽时布局宽度被拉满，行从左边排；
- 单一：外部只接了一个“每首只返回 1 个流派 + 年份”的 iTunes，且 Store 在首个来源命中后提前返回；没有使用四平台自带的语种/曲风/发行年字段；来源展示只有单值 `externalSource`。

## 无效/错误尝试（避免重走）

- 不要给 `CoverPane` 加左右 padding/Spacer 把标签“视觉推到中间”——多行/不同标签数会再次偏；必须在唯一 `FlowLayout` 支持行对齐。
- 不要为凑满 5 个猜情绪/乐器/语言；平台字段里没有的类别保持空。
- 不要批量抓全库（681 首 × 4 平台）——只在播放页按需、TTL 缓存、同会话去重，403/429 立即停。
- 不要绕过酷我需要登录的 `musicInfo`；不要用 QQ 专辑/歌手筛选码表硬套歌曲 genre（两套码不同）。
- 不要把平台标签映射散落到 UI/各适配器：统一在 `GenreVocabulary`。

## 有效解法（现在怎么做）

- `FlowLayout(spacing:alignment:)` 新增 `RowAlignment`（leading/center/trailing，默认 leading 不影响搜索历史）；`CoverPane` 传 `.center`；行内换行与行内顺序不变。
- `GenreVocabulary`（拆出 `GenrePlatformTags.swift` 满足 G06）：`qqGenre(code:)`/`qqLanguage(code:)`/`kugouLanguage(raw:)`/`year(epochMilliseconds:)`/`hasCoreCoverage(tags:)`。
- 新适配器 `QQGenreLookup`（搜索 → IdentityEngine 同录音 → 歌曲详情 genre/language/time_public）、`KugouGenreLookup`（搜索同录音 → trans_param.language）、`NeteaseGenreLookup`（搜索同录音 → 专辑 publishTime/tags）；均复用 `SearchEndpoints`/现有解析器/`HTTPTransport`，429/403 不重试。
- `GenreStore.enrich` 依次问来源并合并（外部只加不删/不覆盖锁定）；达到目标线 5 或“曲风+语种+年代”齐全即停；`GenreSource` 增加 qq/kugou/netease，`GenreRecord.externalSources` 记录实际补入来源（旧 JSON 兼容）；`GenreModel` 展示来源列表。
- `CoverPane` 按五类上色（`Palette.genreGenre/Language/Era/Mood/Instrument`），未分类保持中性白；`PlayerStyle` 增标签着色透明度令牌。

## 防再犯（闸 / 结构约束）

- 单测：`GenreVocabularyTests`（QQ/酷狗码映射只认已知值、年代毫秒、核心覆盖）、`GenreStoreTests`（多来源合并至核心覆盖即停、来源列表、锁定/不删）、`GenreLookupAdaptersTests`（QQ 搜索+详情/身份闸、酷狗语种、网易年代、429 不重试，适配器 47→52）。
- 结构：外部补全只经 `GenreStore` 与 `GenreLookupProviding`；归一化/映射只在 `GenreVocabulary`；`SettingsPolicies`/`GenrePolicies` 存阈值；标签页唯一 `FlowLayout`。
- UI 回归：`PlayerUITests.testGenreChipAndSourceDetails`（编辑/保存/来源）保持；真机截图逐像素确认居中（见 `evidence/v3-M8-23/t83-t86/`）。

## 检索提示（下次遇到什么先看这张）

- “标签靠左/不居中/标签太少/标签单一/丰富多彩/自动打标签/四大平台标签/QQ genre/language/酷狗语种/网易年代/iTunes 只给一个流派” → 先看这张。
- 旧卡：KB-0043（T82 五类受控词表/不猜/来源 TTL）；旧“不逐首抓平台标签”已被 2026-12-30 老板新口径取代（仍不批量）。

## 2026-12-30 追加 T88：标签不足用技术标签补位

- 老板追加：“标签可以多一些，起码比原来的多，要不然显得很空，如果实在找不到可以打标的内容可以放一些之前的技术标比如多少k的”。
- 实现：播放页标签行当内容标签（含“未分类”）不足 `GenrePolicies.targetMinimumTags`（5）时，按顺序补现有技术事实：容器（FLAC/MP3/M4A）、实测码率（`n kbps`）、平台短名（QQ/网易/酷我/酷狗/本地/B站）、品质（无损/320k 档/实测 n kbps）、已下载；取不到就省略、不写假值。技术标签中性白，内容标签五类配色。
- 唯一实现：`JZFeatures/Player/PlayerTechnicalFacts.swift`（`SourceSheet` 品质文案与播放页补位共用；旧 `CoverPane.factChips` 迁回）；不新增网络请求。

## 2026-12-30 追加 T89/T90：标签全自动只读 + 后台预取缓存（推翻「不批量」口径）

- 老板原话（19:16）：播放页标签“可以点击且修改……没必要人为进行修改，可以完全交给后台自动化”；标签“我想要内置，而不是每次加载歌曲都让标签有一个加载的过程”；随后选“后台预取缓存（逐首受控/403·429 立即停）”。
- 口径变更：
  - **只读全自动**：删除 `GenreSheet`、播放页胶囊不再可点、音源详情去「编辑曲风」；`GenreStore.setUserGenres/clearUserLock` 删除；加载迁移一次性丢弃 `locked` 或 `source == .user` 的旧记录（回到本地 GENRE / 自动）。
  - **内置 = 后台预取缓存**：新增唯一队列 `GenrePrefetchEngine`（`JZDomain/Genre/GenrePrefetchEngine.swift`），目标由 `GenrePrefetchTargetProviding` 提供＝收藏 + 最近播放 + 已完成下载（按 TrackID 去重）；启动后 `start()` 非阻塞；唯一外部补全入口 `GenreStore.enrichIfNeeded`；`GenreLookupOutcome.rateLimited` 回报 403/429 → 立即停整批并记录 `genre.prefetch:rate-limited`，停批要唤醒排队等待者；查不到写 `.auto` 记录 + `externalCheckedAt`（TTL 内不重打）；当前曲/新歌插队到队首。
  - 播放页先 `cachedGenres` 立即显示缓存；进入 playing/paused 后交后台队列，处理完静默刷新（`GenreModel.prefetchTask`，不阻塞视图加载）。
- 推翻旧卡「不要批量抓全库」：老板 2026-12-30 19:29 已确认后台预取缓存（仍受控逐首、403/429 立即停）；其余（不猜标签、不绕登录、映射只在 `GenreVocabulary`）保留。
- 防再犯：`GenreLookupProviding` 增加 `lookupOutcome` 默认兼容测试替身；iTunes/Last.fm/QQ/酷狗/网易适配器 HTTP 403/429 与 `AppFailure.httpStatus(403/429)` 都回报 `rateLimited`；单测 `GenreStoreTests`（旧手动记录迁移/限流停后续来源/无结果 TTL）、`GenrePrefetchEngineTests`（逐首串行/停批并唤醒/当前曲插队/解析空闲等待/同曲去重）、`GenreLookupAdaptersTests`（429/403）；UI `PlayerUITests.testGenreChipAndSourceDetails` 改为只读断言（无 `sheet.genre`、无 `sheet.source.genre.edit`）。
- **2026-12-30 真机 r53/r54 复核**：r53 验证只读（点标签不弹编辑、音源详情无编辑入口）与迁移（3 条注入旧记录 → `genre-store:manual-migrated:3`，全部变自动）；r54 验证后台预取覆盖下载库（70s 52→105 条 / local 74，首条下载曲自动补 `[流行,日语,2020年代]`），并在 `done=131` 时因 iTunes HTTP 429 触发 `genre.prefetch:rate-limited:stopped:done=131`（整批立即停、无后续标签请求，红线按设计生效）。**残留**：429 后本次运行不再后台查询；同一 429 曲未写 `externalCheckedAt`，下次启动会在该曲再次停批；全库单次会话未补完。真机发现并修复了下载目标缺失的 `DownloadEngine` 启动重入竞态（KB-0049）。证据 `evidence/v3-M8-23/t89-t91/`。
