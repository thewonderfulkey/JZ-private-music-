# v3-M8-26 计划（2027-01-02：T123 下载 Tab 打开延迟 + T124 同名歌曲身份两类问题 + T126 r73 切 Tab 更卡）

> 状态：进行中（T123/T124/T126 已落码；round1 双裁判 FAIL 的 must_fix 已修：定位扩窗顺序、补行剩余重算、文档数字/声明；**老板 17:5x 确认：名字规则只覆盖「写法不同」，完全不同名字（日文汉字名↔英文、译名）本轮保守保留两行，下轮做（T127，音频指纹或别名库哪个简单用哪个）**；老板 17:3x 答应录最终包真机视频；老板 15:0x 要求不出过程包，只出一个最终包）。需求来源：老板 2027-01-02 原话（T123 下载延迟；T124 同名两行 LilaS 串音 + 13:25 两类问题补充；14:5x r73 录屏「最新包2.5.28切换到tab页更卡了」+ 「先不用给我出过程包了，所有的问题台账全部做完之后给我出一个最终包即可」）。历史对照：T123 旧线 `ios/JZMusicHelper/Models/DownloadItem.swift` 的 `DownloadListPaging` + `Views/DownloadsTabView.swift`（commit `41b90e20`，v2.4.53）；T124 旧身份语义 KB-0063、KB-0051、KB-0028。

## 0 历史查重（0-B / 0-C）

- T123：KB `下载 延迟`（39 张，无下载 Tab 首屏分页卡）、`分页`（KB-0013/0023/0018/0026，KB-0018=旧能力未迁移）；`CHANGELOG.md:6148–6190 / 6208–6248`、`docs/dev/SESSION-LESSONS.md:470–486` 记录 v2.4.52/53 真机 perf（80 行 0.5–0.8s，耗时在页面插入+首屏行构建；修法 `41b90e20` = 8→80→+24 + 懒挂载 + 去 `.id`）；`git log -S "visibleLimit" -- ios-v3` 为空 → **旧问题复发 + 旧能力迁移**。
- T124：KB `身份`/`LilaS` 查 KB-0063（上一版只修实例且把别名判错，已更正）；T119/T121 只是「两行是否同一首」的误判记录，老板后来确认要按两类问题处理；`git log` 中 T124 第一轮改动（2b9fe560/66c52c39）只覆盖「不同演唱者/同标题+同专辑桥接」，漏了「跨语言别名同录音」与「专辑 live 版本」。**归类：新问题 + 一类问题（代码直接忽视两种输入形状）**。
- 差距：v3 身份引擎把「歌手是谁」与「录音是哪一版」混在一起；搜索去重另用原始歌手串、收藏只按 TrackID、缓存/补源只做单向 verdict、版本只看标题。

## 0.1 修复范围判定（KB-0064，每次修复前必写）

- **T123 = 一类问题**：不是某一首歌慢，而是 v3 下载页根本没有任何首屏窗口/分页能力；任何大下载库都会在首屏把全部行描述交给 List。**底层修**：JZCore 唯一分页策略 + 窗口渲染 + 懒挂载 + 定位扩窗 + G36 锚点/红例。
- **T124 = 一类问题**：不是给 LilaS 加特判；身份引擎缺少「同一歌手跨语言/括号别名 = 同一首」与「相似歌手/同名不同版本 = 不同录音」两类输入。凡搜索、收藏、补源、缓存、下载、封面都要按同一引擎处理；写正反例测试 + G38 锚点/红例。**禁止**硬编码 LilaS/Avid、只放宽阈值、清缓存、延迟报错或只在单个调用点加 if。
- **T126 = 一类问题**（2027-01-02 15:0x 老板 r73 录屏）：不是某一屏偶发；T124 把收藏心形判定改成逐行做完整身份（`RecordingRef` + `classifyVersion` + `identityKey` + 同录音），T123 的首屏补行（8→80，18 拍）让 `DownloadsScreen` body 连算 18 次，`listContent` 每 body 又重复 5–6 次 `displayOrdered(683)` —— 任意长列表/任意切 Tab/任意补行都会放大。**底层修**：`FavoriteIdentityIndex`（歌名核心先分桶、桶命中才做完整身份、记忆）+ listContent 每 body 只算一次排序/分组/窗口 + G38/G36 锚点。**禁止**：只放缓补行频率、按页面特判跳过心形、延迟/节流掩盖。

## 1 T123 根因（只读调查 + 旧版实测证据）

1. **主因（最高置信）**：`DownloadsScreen.listContent` 把 `model.sections` 的 681 行一次性交给 `List`（`ForEach(section.items)`）；每行 `.contextMenu`、`DownloadRow` 内 `swipeActions`、显式 `.id(item.id.rawValue)`；旧版实测 80 行已要 0.5–0.8s，681 行即秒级。`List` 的 cell body 仍懒执行，但行描述与修饰器在首帧构造，成本仍在。
2. **放大项**：`model.sections` 每次 body 至少求值两次（`isEmpty` 与 `ForEach`）；`favorites?.isFavorite` 在 body 读，收藏变化会重算整个列表（T124 改为 FavoriteModel 按身份索引查，避免每行遍历）。
3. **次要/需如实说明**：首次进入 `DownloadsScreen.task` 会再调 `model.refreshFilePresence()`；旧版实测 662 次 stat 约 0.3ms，不能证明是秒级来源，**不作为本轮主修**。
4. **非当前根因**：`records.load()` 在启动任务里完成；`enqueue`/`items()` 并发等待整次 start（KB-0049）只影响早切的条件性延迟。

## 2 T123 判据（用户可观察）

- R1：681 首下载库，冷启动后首次切到下载 Tab，**首屏只建 8 行**；首屏不出现秒级卡顿。
- R2：首屏自动分块补行到 **80 行**（每拍 +4，旧版口径）；列表底部出现「已显示 X / Y 首」+「继续加载 N 首」；滑到底自动加载或点按钮。
- R3：滑到底/点「继续加载」每次 **+24 首**（不超过总数），不重复、不丢行、不闪回顶部。
- R4：进行中组始终全部显示（不占窗口预算）；已完成 → 失败的组序不变；窗口只决定渲染哪些行。
- R5：搜索/筛选变化后窗口重置为首屏 8 并重新补行；「播放全部/随机/点行」队列、编辑全选、定位、删除快照仍用**完整筛选结果**。
- R6：定位当前曲若目标不在窗口内，先扩窗到能包含目标再滚动。
- R7：左滑/长按菜单只对露过脸的行懒挂载；已露脸的行左滑（取消/删除/重试）与长按菜单（信息/编辑/对齐）必须可用。
- R8：既有下载页行为不回归：三组/头图/搜索/多选全选/批量删除/左滑编辑/头部逐帧收缩与回顶/标题栏/空态/导入/点行播放/当前曲定位。

## 3 T123 允许改 / 未动 / 影响面

- 允许改：`JZCore/DownloadPaging.swift`、`DownloadQueries.swift`；`JZFeatures/Download/{DownloadsScreen,DownloadRow,DownloadSupportViews}.swift`；`App/{DemoDownload,AppContainer+Download}.swift`（仅 DEBUG+demo）；`UITests/DownloadsUITests.swift`；`DownloadPagingTests`；G36/G38 锚点与红例；测试基线；版本/文档/证据/KB。
- 不许动：下载主流程/状态机/记录与文件语义、组序、播放队列、旧线 `ios/`；不换 `LazyVStack`；不新增第二套排序/分组/计数口径；不改 `ShareCopy.cardHint`（下轮）。
- 影响面：下载页视图层、`DownloadRow` 可选参数（默认 true）、DEBUG demo 夹具、UI 用例。

## 4 T124 身份两类问题（2027-01-02 13:25 老板更正后）

### 4.1 问题与证据

- 老板 11:0x 报：两首看起来几乎一样的歌（86 系 Avid/LilaS 一带）概率性播放/收藏/下载成同一份音频；怀疑歌曲文件校验。
- 13:08 确认对象是收藏里两行 LilaS（QQ / 网易）；13:25 补充：QQ 那行播的是动漫原声（音色偏细），另一个版本是「LilaS」from SawanoHiroyuki Billboard Live 2023（声音更饱满、非动漫原生）；网易云搜索 Honoka 的是动漫原声、网易云是准的；并强调这是例子：**歌手类似但不是一首歌（只是相同封面/同名）** 与 **同一歌手换名（日语/英文）但同一首歌** 是两类问题。
- 真实平台只读元数据（本会话 QQ/网易各 ≤2 次，`.tmp-m826/t124-real/`）：QQ 原版 LilaS = SawanoHiroyuki[nZk]/たかはしほのか/《LilaS》/245s；网易云原版 = SawanoHiroyuki[nZk]/Honoka Takahashi/《LilaS》/246.294s；另见 instrumental 246s、澤野弘之/SennaRin《PIANOUTA》256s。两平台原版是同一录音的两种歌手写法；Billboard Live 2023 是不同版本（公开来源：Sony 原曲信息、官方 Live 页面、Shazam Live credits）。
- 根因：
  1. `singerMatches` 曾用「任意共享 token」→ 共享企划名的不同演唱者被并；后一版改为集合相等/子集又漏掉跨语言别名（たかはしほのか ↔ Honoka Takahashi）和括号别名（瑞葵(mizuki)）。
  2. `classifyVersion` 只看标题，现场专辑里歌名没有 Live 就判 studio；`verdict` 单向允许 live 源接受 studio 候选。
  3. 搜索去重用原始歌手串 hash、收藏只按 TrackID 去重；同歌手别名同录音漏合并。
  4. `bridgedByTitleAndAlbum` 同标题+同专辑可跨歌手桥接。
- 上一版 T124 修法（2b9fe560/66c52c39）把两行 LilaS 的别名当不同录音，属于按实例误判；已推翻并重做（KB-0063 有更正记录）。

### 4.2 T124 判据

- R1 **不同录音**：不同歌手，或歌手类似/同名同封面但版本不同（studio/live/instrumental/remix/cover…）→ `.different` / `sameRecording=false`；搜索和收藏保留各自行；不得跨平台补源、缓存复用、下载选档、封面回填换用另一版本。
- R2 **同一首**：同一歌手的跨语言/括号别名（たかはしほのか ↔ Honoka Takahashi、瑞葵(mizuki) ↔ mizuki）且同一录音 → 搜索合并为一条（另条进 alternates）、收藏不重复/心形同步、可跨源补源与复用缓存、下载落到该录音。
- R3 版本类按歌名+专辑判断（`SawanoHiroyuki Billboard Live 2023` → live）；搜索/收藏去重用严格同名核心 + 版本类 + 歌手别名 + 时长；缓存/补源/下载用对称 `sameRecording`（live↔studio 双向拒绝）。
- R4 既有合法匹配不回归：合唱署名 vs 单人署名（子集）、单 token 罗马音包含（jaychou ↔ jay，≥3 字符）、繁→简、同歌手同名跨平台。
- R5 禁止按歌名/歌手硬编码特判、放宽时长/重试、清缓存、症状掩盖；所有面走唯一 `IdentityEngine`；正反例测试 + G38 锚点/红例。

### 4.3 T124 允许改 / 未动 / 影响面

- 允许改：`JZCore/Identity.swift`（singerMatches 别名归一、classifyVersion 标题+专辑、sameRecording/sameRecordingExactTitle、去 bridge）、`IdentityBaseTitle.swift`（拆文件满足 G06）、`Policies/IdentityPolicies.swift`（SearchDedupePolicy 委托 sameRecordingExactTitle）、`JZDomain/Search/SearchEngine.swift`、`JZDomain/Library/{LibraryModels,LibraryStore}.swift`、`JZFeatures/Library/FavoriteModel.swift`、相关 UI 心形调用点（改为传曲目）、`JZDomain/Stream/{SearchRescue,StreamEngine}.swift`、`JZDomain/Cover/CoverRules.swift`、对应测试、G38 + README/run_all、需求/计划/KB/证据。
- 不许动：播放队列/播放 reducer 语义、下载文件与记录格式、识曲单向 verdict 候选口径、旧线 `ios/`、第三方新依赖、搜索范围/排序/完整度择优口径。
- 影响面：搜索去重（同录音别名合并）、收藏写入/读盘/心形（按身份去重，保留不同版本）、跨平台补源/缓存/下载选档（live↔studio 双向严格）、封面回填（标题+专辑版本）、识曲歌手别名匹配（更准，不收紧单向候选）。保留原有合法匹配测试。

### 4.4 实现顺序

1. 身份原语：别名组（转写/换序/括号别名/角色词过滤/子集覆盖）；genre 版本（标题+专辑）；对称 sameRecording；严格 sameRecordingExactTitle；移除桥接。
2. 消费面：SearchMerge 按歌名核心分桶 + 引擎分组；SearchRescue 双向 verdict；StreamEngine 缓存 sameRecording；CoverRules 版本用标题+专辑；Library 收藏与 FavoriteModel 心性按身份；LocalDedupe 用 sameRecording。
3. 性能：SearchMerge 先歌名核心分桶；收藏按轻量标题串预筛/建桶；FavoriteModel 一次建索引；禁止对 2000 首收藏每对调用完整身份（避免 O(n²) 转写）。
4. 测试：IdentityEngine（别名同录音、Live 专辑不同、括号别名、专辑版本）；SearchEngine（别名合并、Live 分开）；SearchRescue（别名接受、Live 双向拒绝）；StreamEngine（别名缓存、Live 双向拒绝）；LibraryFavorites（别名去重/Live 保留/读盘折叠）；IdentityPolicies（SearchDedupePolicy 两类）。
5. 闸：G38（身份两类契约）+ 考试；更新测试基线。

## 4.5 T126（2027-01-02 15:0x 老板 r73 录屏：切 Tab 更卡）

### 4.5.1 现象与证据

- 老板 14:5x 在交付群发 r73（2.5.28 (35)，产品提交 0c2c60e2）录屏 `om_x100b7cbda619c8a0b06041feb90e594`（65.43s，540×1168，sha256 `c570ae80…62c2`）：「最新包2.5.28切换到tab页更卡了」；随后：「先不用给我出过程包了，所有的问题台账全部做完之后给我出一个最终包即可」。
- 逐帧：00:03.50–00:03.77「发现 → 下载」交叉淡变**冻结在叠加帧 0.27s**（连续 8 帧帧差 ≈0.01），3.77s 直接跳到完成态；下载列表滚动期间掉帧。核对：`evidence/v3-M8-26/device/r73-manual-verification.md`、`evidence/v3-M8-26/t126/`。
- r73 同时验证了 T124 的别名合并（收藏只剩一条 LilaS 04:05、搜 `lilas` 原版一条 + 其它版本/歌手保留、播放 QQ 原版 たかはしほのか）；r73 是候选包，**不再交付**。

### 4.5.2 归类（KB-0064）

- **T126 = 一类问题**：不是某一屏偶发。T124 把 `FavoriteModel.isFavorite(_ track:)` 从 `state.contains(id)`（O(1)）改成逐行构造 `RecordingRef`（`classifyVersion` 扫标题+专辑 → `identityKey` → `sameRecordingExactTitle`）；T123 首屏补行 8→80（每拍 +4，18 拍）让 `DownloadsScreen` body 连算 18 次，`listContent` 每个 body 又读 5–6 次 `sortedVisibleItems`（每次 `displayOrdered` 重排 683 首 + 分组）。任何长列表/切 Tab/补行都会放大。
- 微基准（WSL release，683 首 + 21 条收藏）：逐行 `isFavorite` 补行 8→80 共 792 次 = **46.79 ms**（改前便宜路径 ≈0.03ms）；一个 body 6 次 `displayOrdered(683)` = 6.91 ms。修复后 `FavoriteIdentityIndex` 同名场景 = **0.43 ms**；单次 `displayOrdered` = 1.25 ms。证据 `evidence/v3-M8-26/t126/perf-before-after.log`。

### 4.5.3 判据（用户可观察）

- R1：切到下载 Tab 的首屏过渡（发现→下载）不再冻结/掉帧；首屏仍先出 8 行并自动补到 80（T123 口径不变）。
- R2：补行/滚动期间不出现「合成帧卡住 0.27s + 突然跳完」的观感；原有分页/触底 +24/搜索/全选/定位/删除/左滑长按全部不回归。
- R3：收藏心形与 T124 口径完全不变：同歌手别名同录音亮心、studio/live 不同版本不亮、不同歌手不亮（正反例测试 + 真机 r73 录屏）。
- R4：其它列表（搜索/发现/收藏/最近播放）切 Tab 与滚动同样受益，不得只修下载页。
- R5：禁止 symptom 掩盖与临时方案（只放缓补行频率、按页面特判跳过心形、延迟/节流、把问题推给用户）。

### 4.5.4 修法（产品提交）

- 新增 `JZCore/FavoriteIdentityIndex.swift`：按 `IdentityEngine.identityKey(title:)` 先分桶；桶命中才构造 `RecordingRef` 并走唯一 `IdentityEngine.sameRecordingExactTitle`；TrackID + 元数据指纹记忆（收藏变化重建索引）。
- `FavoriteModel.isFavorite(_ track:)`：`state.contains(id)` 快路径 → `favoriteIndex.matches(track)`；不在 FavoriteModel 逐行构造 `RecordingRef` / 算 identityKey。
- `DownloadsScreen.listContent`：每 body 只算一次 `ordered = sortedVisibleItems` / `paged` / `sections` / `hasMore`；`scheduleFill` 只用常量做前置闸；`fillStep` 按完整筛选结果算一次目标。
- 闸/测试：`FavoriteIdentityIndexTests` 7 条；G38 增锚点/红例；G36 R16 增锚点/红例。

### 4.5.5 T126 允许改 / 未动 / 影响面

- 允许改：`JZCore/FavoriteIdentityIndex.swift`（新增）、`JZFeatures/Library/FavoriteModel.swift`、`JZFeatures/Download/DownloadsScreen.swift`、`JZCoreTests/FavoriteIdentityIndexTests.swift`、G36/G38/考试、测试基线、需求/计划/KB/证据。
- 未动：T124 身份判定规则（IdentityEngine/sameRecording*/别名/版本类）、收藏存储格式、下载状态机/记录/文件语义、播放队列、分页口径（8/80/+4/+24）、旧线 `ios/`。
- 影响面：所有用 `FavoriteModel.isFavorite(track)` 的列表/心形（下载、收藏、搜索、发现、最近播放、迷你条、播放页动作、识曲结果）——只改查询热路径，结果口径由 `FavoriteIdentityIndexTests` 与既有 G38/收藏测试钉住；下载页 body 计算次数。

## 5 验证与交付计划

- 本地：WSL `swift test --package-path ios-v3/Packages/JZCoreKit` → **2046 tests / 0 failures**（T126 + 补充 1；T123/T124 时 2038、T126 首版 2045）；`gates` 34 道 + 34 场考试 = 68 项全绿（含 G36 T123/T126 + G38 T124/T126 + round1 must_fix 新锚点）；`python tools/dev/kb.py check` **65 张**。日志见 `evidence/v3-M8-26/local/`。
- CI（head `f3d2e756`）：verify-fast **#127 success**（run 53267417699，logic **2045/0**）；fast-ipa **#74 success**（run 53267422731）→ **最终包 r74**（10,798,985 B，sha256 `feb49524…33a5`，audit 17/17）；ui-targeted **#115**（run 53267427441，scope DownloadsUITests FavoritesUITests）**success**（第 1 次 19/1 为 `downloads.edit` 上 `kAXErrorCannotComplete` 环境失败，自动重试；第 2 次 20/0、TEST SUCCEEDED；DownloadsUITests 16/16 含 681 首分页用例 445.7s，FavoritesUITests 4/4）。
- 证据：`evidence/v3-M8-26/`（README、manifest 脚本、CI run/jobs、local 日志、t126 基准、identity 只读元数据、device、delivery、judge）；round1 双裁判 FAIL 的 must_fix 已修，待 round2 双裁判 PASS。
- 交付方式（老板 15:0x）：**不出过程包**；所有台账问题完成并验证后只发一个最终包。
- Release：最终通过后 GitHub Release v2.5.28（唯一最终 IPA）、push main、飞书交付群、台账 T123/T124/T126 done。

## 6 KB 本轮

- **KB-0062**（T123 下载 Tab 首屏分页；追加 T126 补行放大说明）+ **KB-0063**（2027-01-02 更正：歌手身份两类问题；上一版把别名当不同录音的无效尝试已记入）+ **KB-0064**（新增：修复前先定范围——小范围实例问题 vs 一类问题；老板 2027-01-02 13:46 指示，同步 AGENTS §0-H 与 skill）+ **KB-0065**（新增：列表心形热路径不得逐行做完整身份判定；T126 r73 切 Tab 更卡 → FavoriteIdentityIndex + body 单次排序 + 闸）。
- `docs/knowledge/index.json` **65 张**，`kb.py check` 通过。

## 7 待确认 / 风险

- T123 UI：head f3d2e756 上 ui-targeted #115 success（20/0；第 1 次 19/1 为环境失败自动重试；含 681 首分页用例 445.7s）；round2 新 head 需重跑确认。
- T124 的 Live 2023 版本在不同平台的标题/歌手写法可能不同；当前规则用「歌手别名归一 + 版本类（标题+专辑）+ 严格同名核心」处理，宁可不合并/不补源也不串音；r73 录屏已验证收藏/搜索/播放的别名合并，Live 版播放/下载未复测。
- 真实平台搜索只读元数据只取到原版与 Live 相关收录；未对 Live 版做下载/播放请求（遵守低频红线）。
- T123/T126 性能：WSL 微基准 + r73 录屏帧差已量化；功能裁判 round1 要求最终包真机同路径证据（老板 17:3x 已答应录最终包视频）。
- T126 round2（裁判 must_fix）：定位扩窗改用 `displayOrdered`（原来 `sortedAll` 的 failed 顺序会错位）+ 补行上限改不排序 `restCount(visible:)`；`DownloadPagingTests` 新增 1 条（共 7）。
- T124 范围（老板 17:5x 确认）：名字规则只覆盖「写法不同」（假名↔罗马音、括号别名、繁简/标点/空格）；完全不同的名字（日文汉字名↔英文罗马音、中文译名）本轮保守保留两行、不串音，下轮做音频指纹或别名库（T127；MusicBrainz 探测 1 次 HTTP 503，按红线未重试）。
- 最终包产品提交在与 T123/T124 同一版本 `2.5.28 (35)` 上重建（版本未发布过）；旧 r72（15786916，T124 第一轮错误方向）与 r73（0c2c60e2，T126 前候选）均不作交付。
