# v3-M8-26 计划（2027-01-02：T123 下载 Tab 打开延迟 + T124 同名歌曲身份两类问题）

> 状态：进行中（T123 已落码 + UI 用例待最终绿；T124 已按老板 13:25 两类问题重做，待最终 CI/证据）。需求来源：老板 2027-01-02 原话（T123 下载延迟；T124 同名两行 LilaS 串音 + 13:25 两类问题补充）。历史对照：T123 旧线 `ios/JZMusicHelper/Models/DownloadItem.swift` 的 `DownloadListPaging` + `Views/DownloadsTabView.swift`（commit `41b90e20`，v2.4.53）；T124 旧身份语义 KB-0063、KB-0051、KB-0028。

## 0 历史查重（0-B / 0-C）

- T123：KB `下载 延迟`（39 张，无下载 Tab 首屏分页卡）、`分页`（KB-0013/0023/0018/0026，KB-0018=旧能力未迁移）；`CHANGELOG.md:6148–6190 / 6208–6248`、`docs/dev/SESSION-LESSONS.md:470–486` 记录 v2.4.52/53 真机 perf（80 行 0.5–0.8s，耗时在页面插入+首屏行构建；修法 `41b90e20` = 8→80→+24 + 懒挂载 + 去 `.id`）；`git log -S "visibleLimit" -- ios-v3` 为空 → **旧问题复发 + 旧能力迁移**。
- T124：KB `身份`/`LilaS` 查 KB-0063（上一版只修实例且把别名判错，已更正）；T119/T121 只是「两行是否同一首」的误判记录，老板后来确认要按两类问题处理；`git log` 中 T124 第一轮改动（2b9fe560/66c52c39）只覆盖「不同演唱者/同标题+同专辑桥接」，漏了「跨语言别名同录音」与「专辑 live 版本」。**归类：新问题 + 一类问题（代码直接忽视两种输入形状）**。
- 差距：v3 身份引擎把「歌手是谁」与「录音是哪一版」混在一起；搜索去重另用原始歌手串、收藏只按 TrackID、缓存/补源只做单向 verdict、版本只看标题。

## 0.1 修复范围判定（KB-0064，每次修复前必写）

- **T123 = 一类问题**：不是某一首歌慢，而是 v3 下载页根本没有任何首屏窗口/分页能力；任何大下载库都会在首屏把全部行描述交给 List。**底层修**：JZCore 唯一分页策略 + 窗口渲染 + 懒挂载 + 定位扩窗 + G36 锚点/红例。
- **T124 = 一类问题**：不是给 LilaS 加特判；身份引擎缺少「同一歌手跨语言/括号别名 = 同一首」与「相似歌手/同名不同版本 = 不同录音」两类输入。凡搜索、收藏、补源、缓存、下载、封面都要按同一引擎处理；写正反例测试 + G38 锚点/红例。**禁止**硬编码 LilaS/Avid、只放宽阈值、清缓存、延迟报错或只在单个调用点加 if。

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

## 5 验证与交付计划

- 本地：WSL `swift test --package-path ios-v3/Packages/JZCoreKit` → **2038 tests / 0 failures**（通过后回填最终值）；`python tools/gates/run_all.py`（**34 道闸 + 34 场考试 = 68 项**，含 G36 T123 + G38 T124）；`python tools/dev/kb.py check` **64 张**。
- CI：最终产品提交后 verify-fast（logic 2038/0）、ui-targeted（T123 单用例 UI + 受影响的 Favorites/Downloads/Player 类）、fast-ipa（r73 = 2.5.28 (35)）——先前 15786916/r72 的 T124 代码已被更正，r72 作废不出交付。
- 证据：`evidence/v3-M8-26/`（README、manifest 脚本、CI run/jobs、local 日志、身份只读元数据 `identity/`、device、delivery、judge）；双裁判（证据对账 + 功能）PASS。
- 真机：r73 发给老板验证（T123：681 首切下载 Tab 无延迟/滑到底加载；T124：两行 LilaS 各自取流/下载不再互相串用，T124 的两类规则随包验证）。
- Release：最终通过后 GitHub Release v2.5.28（唯一 r73 IPA）、push main、飞书交付群、台账 T123/T124 done。

## 6 KB 本轮

- **KB-0062**（T123 下载 Tab 首屏分页）+ **KB-0063**（2027-01-02 更正：歌手身份两类问题，上一版把别名当不同录音的无效尝试已记入）+ **KB-0064**（新增：修复前先定范围——小范围实例问题 vs 一类问题；老板 2027-01-02 13:46 指示，同步 AGENTS §0-H 与 skill）。
- `docs/knowledge/index.json` **64 张**，`kb.py check` 通过。

## 7 待确认 / 风险

- T123 UI 单用例（681 首）在旧 code 的 run 因 runner 启动极慢；需要最终 head 上确认 16 条 DownloadsUITests 有 PASS；若红按测试滚动/断言竞态修（footer 一露脸自动 +24 移走，不能断言 footer 存在）。
- T124 的 Live 2023 版本在不同平台的标题/歌手写法可能不同；当前规则用「歌手别名归一 + 版本类（标题+专辑）+ 严格同名核心」处理，宁可不合并/不补源也不串音；真机需验证两行 LilaS 各自独立、以及同歌手别名同录音只出现一条。
- 真实平台搜索只读元数据只取到原版与 Live 相关收录；未对 Live 版做下载/播放请求（遵守低频红线）。
- T123 性能在真机上需老板装 r73 实测；UI 用例会打印 `T123_TAB_SWITCH_SECONDS` 作参考，不能替代真机。
