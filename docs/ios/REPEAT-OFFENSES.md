# 重复错误清单（判不过就写进这里）

> 规则（照「从零到能自己运行的验证循环」四步图的第 4 步）：
>
> 1. **判不过** → 把这条写进本清单（不改判据，不绕闸）；
> 2. **每条再铸成一道闸**：能静态判的写成 lint，能复现的写成回归测试；
> 3. **人只签判据**：人决定"什么算通过"，不参与"修 → 再判"的来回；
> 4. 清单越长，闸越多；同一个现象第二次出现，说明上一道闸没铸对。

| # | 现象（判不过时看到什么） | 根因 | 铸成的闸 | 状态 |
|---|---|---|---|---|
| 1 | 同一个网络超时值出现在 2 个以上文件：8 秒被写 7 遍（6 文件）、20 秒 3 遍、15 秒 3 遍、4 秒 2 遍、3 秒 2 遍 | 没有唯一入口，"同一件事"被抄成多份；调一处忘一处，行为会悄悄漂 | `tools/ios/check_engine_hygiene.py` **R4**（超时数值跨文件重复即红） | ✅ 已铸（2026-12-10） |
| 2 | 浅色主题打开 App 先黑再白（启动图黑、界面白） | 两个颜色源：启动图用会变色的 `Paper`，系统按"手机深色"画；界面被 `preferredColorScheme` 强制浅色 | `check_engine_hygiene.py` **R5**（启动图色名必须 == `Tokens.Palette.splashPaper`，且该 colorset 不许有 appearance 变体） | ✅ 已铸（2026-12-11） |
| 3 | 搜索框的联想面板从屏幕最上面往下滑、盖住搜索框 | 进场用了 `.move(edge: .top)`：先把面板往上挪它自己的高度，于是从屏幕顶开始落 | `check_engine_hygiene.py` **R6**（`SearchTabView` 不许出现 `.move(edge: .top)`） | ✅ 已铸（2026-12-11） |
| 4 | 开屏先出现"白耳机"、再变黑耳机 | 启动图上的 logo 图带了深/浅两套：系统按手机深浅取图，和 App 里选的主题各走各的 | `check_engine_hygiene.py` **R7**（启动图引用的图必须是资产目录里的单变体图） | ✅ 已铸（2026-12-11） |
| 5 | 点 Bilibili「查看全部」进列表时，列表往下滑一下才出现 | 首屏数据填充 `load()` 被 `withAnimation` 包住，等于给"首次出现"加了入场动画 | `check_engine_hygiene.py` **R8**（`BiliChartView.load()` 禁 `withAnimation`；切换动画留给 `apply`/`select`） | ✅ 已铸（2026-12-11） |
| 6 | 二创榜《雨爱》点一下之后封面变了（歌名/歌手也会换） | 榜单行先用榜单那份信息，等解析落地又把展示换成匹配到的歌（`resolved[...]` 覆盖画面） | `check_engine_hygiene.py` **R9**（`BiliChartView` 禁 `resolved[item.id]?.picURL` / `?.name`；展示只认榜单那份） | ✅ 已铸（2026-12-11） |
| 7 | 判据报「断言通过 323 条」并判全过，实际 `main.swift` 有 1943 条断言 / 178 个 section：进程在第 1393 行 `exit(1)` 就退了，后面 6778 行一条不跑（覆盖率 16.6%） | WSL 的 Compression 桩恒 ERROR → `krcDecrypt` 必返回 nil → `guard else` 分支里的 `exit(1)`；而 `verify.sh` 只 `grep '✗'`，不检查进程有没有跑到结果行 | `SelfTest` 两处 `exit(1)` 改成 `if let … else { check }`（跳过，不中止）+ `verify.sh` 三道闸：① 日志里必须有 `================ 结果` ② section ≥ 178 ③ 断言 ≥ 1900 | ✅ 已铸（2026-12-11） |
| 8 | R4 一直是绿的，但 `APIClient` 自己抄了 6 份 `timeout: TimeInterval = 15`；`CoverResolver` 抄了 5 份 5 秒；`SearchService` / `URLResolver` / `SourceAdapters` 各有一份 8 秒 | R4 只认 `timeoutInterval =` 和 `static let *Timeout =` 两种写法；而且把定义文件 `APIClient.swift` 整个跳过——"唯一入口"自己就能有第二真值源 | `check_engine_hygiene.py` **R4 扩三种写法**（默认参数 / 非 static 实例常量 / 定义文件不再跳过），13 处收敛到 `NetTimeouts`（新增 `request` / `cover` / `sniff` / `itunes` / `firstPlayable` / `backend`）；考试补 4 个样本（默认参数红、实例常量红、定义文件自身重复红、统一引用绿） | ✅ 已铸（2026-12-11） |
| 9 | 下载列表有时一进来就铺好 80 行、有时只显示前 8 行；同一次启动里也可能变 | `DownloadsTabView.fillStep` 的 guard 里写了 `!PerfProbe.hadLongGap`——主线程只要卡过 >150ms 就不再铺行；而"卡没卡过"由常开的 10Hz 主线程 timer 统计 | `check_engine_hygiene.py` **R10**（`hadLongGap` 全仓禁用，诊断读数不许进 `guard`/`if`）；看门狗改成只在「点下载 Tab → 页面就绪」之间跑、写完摘要就停、10 秒硬上限；`fillStep` 只看 `visibleLimit < target` | ✅ 已铸（2026-12-11） |
| 10 | 识曲主结果可能选到**最短**的那一版：指纹候选没带时长时，`closest` 的收尾比较是 `a.duration < b.duration`，等于"没有时长证据就按最短挑" | `durationOK` 在任一侧时长未知时 `return true`，于是 ±5s 的时长闸整段失效；而 `closest` 把"距离都一样"的收尾写成了挑短的——v2.4.139「《夜曲》被 1:48 剪辑顶掉」的同一个结果，换「候选缺时长」这条路又会出现 | `SelfTest` 2 条断言：① 候选没时长 → `pick` 返回 nil（不给播放键）② 同距离时保持搜索排序、不挑短的；代码上 `pick` 首行 `guard candidate.durationSec > 0`，`closest` 收尾改 `return false` | ✅ 已铸（2026-12-11） |
| 11 | 收藏指纹回填「看运气」：App 启动先 `sleep 3 秒`、服务里再 `sleep 5 秒`，每次启动只补 3 首；补到哪没有状态，补不上也没有上限 | 把"一次性迁移"写成了常驻定时任务：300 首没指纹的收藏要 **100 次启动**才补齐，中间用户一直看到重复的收藏；没有完成标记、没有进度、没有失败上限，谁也不知道它到底还差多少 | `check_engine_hygiene.py` **R11**（`JZMusicHelperApp.swift` 禁 `Task.sleep`/`asyncAfter`，启动只许等 `LaunchGate` 的真信号）+ `FavoriteBackfillRules`（待补队列 / 单轮 60 秒预算 / 连续 5 首拿不到先停 / 失败 3 次封顶 / 状态落盘可恢复）+ `SelfTest` 10 条断言 | ✅ 已铸（2026-12-11） |
| 12 | 「点一行 = 这一列当队列」手抄 16 遍，只有识曲 1 处走 `QueueScope`；而 `QueueScope.pair` 自己找不到时**安静退成单曲队列** `([tapped], 0)` | 闸只认 `playSingle(` 这个字符串：「点一首只播这一首」用完全合规的写法就能达成；识曲主结果键就是这样——`versions` 本来就不含主结果，于是「三个月报 3 次只播一首」；16 个页面还各自决定「队列用筛选前还是筛选后」（搜索页用筛后、歌手页用未筛），下一个人复制哪个模板就继承哪个口径 | `check_engine_hygiene.py` **R1c**（`QueueScope.pair(` 只许在 `SongListPlay`）+ **R1d**（`play(queue:` 只许 4 个白名单文件）+ `pair` 返回可选值（编译器强制处理 nil）+ 唯一入口 `SongListPlay.play/playAll` + `SelfTest` 5 条断言 | ✅ 已铸（2026-12-11） |
| 13 | 播放器两条起播路径（从头播 / 带进度续播）各抄了同一段 20 行状态重置；预取用「已播 ≥ 60 秒」猜时长未知；歌词重试把失败原因丢掉 | 加一个必须重置的状态只改一处，车载续播就带上一首的脏状态（「跳到别处 / 刚播就切」，极难复现）；短歌永远等不到 60 秒、90 秒的歌只剩 30 秒才预取；「明明有词显示暂无」时没人知道是网络、版权还是没词 | `check_engine_hygiene.py` **R12**（两条公开入口只许转调唯一实现 `play(...resumeAt:)`）+ `PrefetchRules.remainingSeconds`（时长未知 = 已播 × 2 估总长，算不出来就 nil）+ 预取重试只在「还有可用后端」时才重试（`DownloadResolver.hasAvailableBackend`）+ `LyricsUXRules.retryDelay/retryAttempts`（1.5 秒、只补一次）+ 最后失败把 `failureReason` 写回 `lyricsFailure` + `SelfTest` 12 条断言 | ✅ 已铸（2026-12-11） |
| 14 | 界面层三处「费手段」：每个 `SongRow` 挂一个 1×1 view 改 `delaysContentTouches`；每次键盘弹出 DFS 整棵视图树改 `keyboardDismissMode`；歌单广场的 chips 用两个变量分别决定「显示」和「能不能点」 | 全局设置被写成每行反射（长列表滚动/内存都吃亏）；点搜索框的键盘弹起要全树遍历（有卡顿）；切来源的 150ms 里 chips 看得见、点不动 | `check_engine_hygiene.py` **R13**（`delaysContentTouches` / `keyboardDismissMode` 只许在 `ScrollTouchPolicy`）+ 全局策略改成 `UIScrollView.didMoveToWindow` 装一次 + 键盘收起用原生 `.scrollDismissesKeyboard(.interactively)`（写在 `songListSurface()` 一处）+ chips 的显示/可点统一用 `shownSource` | ✅ 已铸（2026-12-11） |
| 15 | 启动顺序靠「等 N 秒」串；Tab 预热靠「假填 visited」把 5 个页面一起建起来（`sleep 2.5s` 后每 600ms 塞一个） | 冷启动 2.5 秒后 5 个页面的 `.task` / `.onAppear` 一起点火（一波并发请求）；`FirstVisitReveal` 的首见淡入在页面还藏着的时候就放完了 ——「首次进入有淡入」这个设计从此失效；1.4 秒挂车载也是猜的 | `check_engine_hygiene.py` **R14**（`RootTabView` 禁 `Task.sleep`、`visited.insert(` 只许 2 处）+ 车载挂载改等 `LaunchGate` 的真信号；切 Tab 卡的真根因（视图描述整棵重建）已由 `TabPagesContainer: Equatable` 修掉，不靠预热兜底 | ✅ 已铸（2026-12-11） |
| 16 | 模拟器上封面加载频繁时 App 崩溃（8 份 `.ips` 共享同一条 4 帧路径：`CoverImageCache.image → DownloadManager.localCoverURL → localFileURL → Dictionary._Variant.*`；分类：4 份精确同栈 setValue/SIGABRT/doesNotRecognizeSelector，1 份 lookup/SIGABRT，3 份 SIGSEGV setValue；6 份 CoverImageCache / 2 份 SongArtwork） | `localFileCache`/`localCoverCache` 是普通 Swift Dictionary：后台封面加载线程走 `localCoverURL→localFileURL` 写它，主线程 `invalidateCachesForChangedItems` 同时删它，并发写坏字典；同一路径上 `rowFacts`/`items`/`itemSongIDs` 也在后台被读 | `DownloadManager` 把缓存读写收敛到加锁访问器（cachedLocalFile / setLocalFile / cachedLocalCover / setLocalCover / remove*）；`CoverImageCache.image(for song:)` 用 `await MainActor.run` 回主线程查本地封面（唯一后台路径），`localFileURL`/`localCoverURL` 的其余调用方都在主线程；`check_engine_hygiene.py` **R15**（裸下标访问超过 4 处、或访问器没有成对加锁，都红）+ 考试三个样本（裸访问红、无锁红、带锁绿） | ✅ 已铸（2026-12-11，裁判 FAIL 后收紧） |
| 17 | B 站点一行后，**播放页封面/歌名/歌手**和榜单行不一样（12-12 新问题；12-11 只修了行本身） | 行用榜单 `item.cover/title/singer`，播放页用解析到的 `Song`——同一个事实两个展示来源 | `check_engine_hygiene.py` **R17**（`BiliChart.swift` 必须有 `displayIdentity(`、禁 `store(resolved,`）+ `BiliSongResolver.displayIdentity`（展示字段由榜单行覆盖，解析结果只留音频身份）+ UI `test11BiliRowIdentity` | ✅ 已铸（2026-12-12） |
| 18 | 连着 7 首各等 **≈22s**（22026–22410ms）说"无源"，然后每首都自动跳下一首；网恢复后同一首 0.8s 就取到（12-12 真机 trace） | 取流串行 8s→8s→6s，把三份超时叠成一次网络抖动；`handleNoSource` 不分「没网/没这首源」，一律 `advanceAfterFailure()`，用户亲手点的歌也被切走 | 取流改一条并行管线（三路同时跑、谁先过闸用谁）+ `NetworkReachability` 离线短路 + `PlaybackRules.shouldAdvanceAfterFailure`（没网/用户点歌不跳）+ `check_engine_hygiene.py` **R18** + `SelfTest`/mini 断言 | ✅ 已铸（2026-12-12） |
| 19 | 《蓄势 ~ GEAR UP ~》有时跳、有时能播；trace 里 `妖狐酷我 MP3 5300kbps / 94MB / 自称 11843s` 起播 9 秒后断流 | 探针解不出时长 → `unverified` 被当"通过"；`allowLossless` 分支把「kbps ≥ 601」都当无损，5300kbps 的 MP3 也放行 | `PlaybackSourceSanity`（MP3 384 / 有损 400 / 无损 6000 上限，自报码率 + 体积反推两条都查；`isTrueLossless` 只认无损容器/无损档）+ R18 的起播合理性闸 + mini 15 条断言 | ✅ 已铸（2026-12-12） |
| 20 | 搜索刚敲一个字母、还没回车就先出「没有找到「x」」，键盘一起消失（用户："自己开始搜索了"） | `SearchView.content` 的「没有找到」条件是 `songs.isEmpty`，输入中也会命中；内容从 `idleView` 换成 `ContentUnavailableView` 会收走键盘；联想面板用 `.scrollDismissesKeyboard(.immediately)`，布局偏移也算滑动 | 「没有找到」只在**真提交过**且当前词==提交词时出现；输入中显示「输入完按「搜索」」；清空同时清 `submittedKeyword`；面板改 `.interactively`；`check_engine_hygiene.py` **R16** + UI `test12SearchDoesNotPrefillResult` | ✅ 已铸（2026-12-12） |
| 21 | 列表页「本页搜索」敲第一个字符，键盘就收起、后面的字打不进去（2026-12-12 报障） | 清除按钮包在 `if !state.typed.isEmpty` 里：首个字符时视图被插入，`HStack` 层级变化、`TextField` 重建，第一响应者丢失 | `check_engine_hygiene.py` **R19**（`ListSearchField` 的清除按钮必须常驻，只许 `.opacity` / `.disabled` 表达，禁 `.transition`）+ 走查 | ✅ 已铸（2026-12-12） |
| 22 | 同一现象出现在「页头 + 本页搜索」的计数行：第一个字符时整行被插入，List 段头重建，焦点丢（S02 根因） | 段头是 CollectionView 的辅助视图，行一变化就重新配置；`if let …, let text = …` 让这一行时有时无；条件高度同样会重配段头 | `check_engine_hygiene.py` **R20**（`SongHeaderSearch` 里禁条件视图，计数行常驻、只改 opacity，高度恒定）+ 页头放在滚动内容第一块，不进 List 段头 | ✅ 已铸（2026-12-12） |
| 23 | R4 一直绿，但调用处直接写 `timeout: 12` 的写法它看不见：10 个文件 38 处、12 种取值（2/3/4/5/6/8/10/12/15/18/20/25） | 这种写法不产生常量，绕开"唯一超时入口"；弱网与起播时长实际由这 38 个数字各自决定，改一处不全局生效 | `check_engine_hygiene.py` **R22**（内联超时只许在 10 个适配器白名单里，总数上限 38、只许降）+ 考试三个样本（白名单外红 / 适配器内绿 / 总数上涨红） | ✅ 已铸（2026-12-12，数值统一留单独一包） |
| 24 | App **每次启动**都无条件删除 `Documents/DurationTruth.json` 和 `DurationBackup/`（2026-11-24 起，跑了约 20 个版本） | 删功能时把"清残留"写成了常驻启动任务：没有完成标记、没有条件，`try?` 吞掉所有错误；2026-12-11 剥注释又把它的说明删了，于是它变成一段无来由的永久删除 | 已整段删除（写入方 v2.4.93 已移除；这 20 个版本里跑过 App 的机器都已经清过）。口径：**一次性清理必须带完成标记，不许常驻** | ✅ 已改（2026-12-12） |
| 25 | 发现页右上角月亮 + 只有发现页能进助眠（12-21 录屏；老板口径：只留侧栏入口） | 同一入口在两处各写一份；`openSleep` 公开可绕；文案 `sleepEntryLabel` 跟着月亮走 | **G26 R10**（发现页禁 `onOpenSleep`/`sleepEntryLabel`/`discover.sleep*`/发现页 `moon.zzz*`；`discoverPath.append(.sleep)` 只许 RootViewModel 1 处且保留 `openSleepFromSidebar`）+ `SleepUITests.testSidebarEntryOpensSleepWithoutPlaceholder` | ✅ 已铸（2026-12-21） |
| 26 | 列表行 72/94 两套、长平台名挤坏词条、点心形/行尾反馈不到、心形 22pt、首页模块条件隐藏封面（12-21 录屏） | 行组件与页面各写一套 inset/高度；平台名用 `ShareText.displayName`；心形字号散落 `Typography.title`；模块行 `if let cover` 无图就缩 | **G33 R1/R2**（SongRow 必须 `PlatformText.shortName`/`TrackArtwork`/`JZRowShell`，禁 `ShareText.displayName`/`RemoteImage(`；FavoriteButton 禁 `Typography.title`；`RowLayoutPolicy` 16/16/20、content 20、module 46/60/26；模块行禁 `if let cover = track.coverURL`；Scaffold 三参数）+ `FavoritesUITests`/`DiscoverUITests`/`RecognizeUITests` 行高断言 | ✅ 已铸（2026-12-21） |
| 27 | 搜索没有联想、历史大间距、提交不收键盘、状态行报「合并/去重」（12-21 反馈 + PM） | 联想只在 `.typing` 分支、历史用格子列表、提交后又 `focused = true`、`statusText` 手拼旧口径 | **G33 R3**（历史 `FlowLayout` 禁 `LazyVGrid`；提交 `focused = false` 且 `= true` 最多 1 处；`showsSuggestions`；禁「合并/去重」/第二份 `shortName`；`SearchSuggestionPolicy.shouldSuggest` + `artistLine`；状态行走 `PlatformText.shortName`）+ `SearchFocusUITests` 7、`SearchSuggestionPolicyTests` 5、`SearchStatusTextTests` 4 | ✅ 已铸（2026-12-21） |
| 28 | 下载页导入按「打开」无回调、旧版同问题；同名覆盖/取消残留；ape/ogg 当可播（12-21 用户报障） | SwiftUI `.fileImporter` 在真机无回调；未先抢临时副本、未做唯一命名/回滚；格式表沿用旧容器枚举 | **G33 R4**（ImportSheet 禁 `.fileImporter`/直接 UIKit、必须 `pickFiles`+App 认领；DocumentPickerLive `asCopy:true`；LocalLibraryLive 安全作用域+staging；ImportEngine `source.acquire(`+`commitNew`；ape/ogg 禁映射；下载行/空态 CTA）+ `ImportEngineTests` 20 + `ImportPolicyTests` 5 + `DownloadsUITests.testEmptyDownloadsShowsImportCallToAction` + 真机 I-01–I-07 | ✅ 已铸（2026-12-21） |
| 29 | 歌单导入空架 / 旧版同能力未迁；Feature 里可能再摸文件/造第二引擎（12-21 反馈 + 老板拍板） | 旧 `MyPlaylistStore` 直接读写文件；v3 若在 Feature 层读盘/建引擎会造出第二写入口/第二份存储 | **G33 R6/R8**（Features/Discover 禁 `FileManager`/`FileStore`/`URLSession`/`PlaylistImportEngine`/UIKit/JZNetwork/JZPlatform/旧存储字面量；Network 禁落盘；`PlaylistImportEngine(` 只许 AppContainer+PlaylistImport；`my_playlists.json` 只许 LegacyLayout；`PlaylistImportEngine` 必须 `MigrationPaths`+`JSONFileStore`）+ `PlaylistImportEngineTests` 17/`Migration` 3/`Parser` 10/`Rules` 16 + 真机 P-01–P-10 | ✅ 已铸（2026-12-21） |
| 30 | 无封面（网易搜索固定 `coverURL=nil`/酷我删槽/两难 2.47MB 慢图/本地旁车不显示/锁屏不同图） | 封面兜底被删成「直读 URL」；各页各自 `RemoteImage`；没有身份闸/预算/死链/TTL；图片整图解码 | **G33 R5**（`JZDomain/Cover` 必须 `IdentityEngine`+`CoverPolicy.maxExternalLookups`；TrackArtwork 依赖 `CoverResolving`/`CoverPolicy`；五处必须接 `TrackArtwork(`；Cover live 禁 `URLSession`；RemoteImageLoaderLive 必须 ImageIO 下采样；ImagePolicies 保留本地源）+ `CoverPoliciesTests` 9 + `CoverResolverTests` 12 + `CoverMatchTests` 7（共 28）+ 真机 C-01–C-05 | ✅ 已铸（2026-12-21） |
| 31 | S2 设置「外观」标题与行内重复、路径 `JZ 音乐/Download/Music › Download/Music` 两处拼、搜索胶囊提示不强调（PM 未点名） | 同一文案在分组/行/三处页面各写一份；没有单一生成器 | **G33 R7**（`SettingsSegmentedRow(title: "外观")` 红、必须有 `title: "主题"`；下载头部/弹层/设置必须 `DownloadBreadcrumb.text(for:)`；搜索胶囊提示必须 `Palette.accent`）+ `SettingsUITests`/`DownloadsUITests` | ✅ 已铸（2026-12-21） |
| 32 | 旧版架构可能被顺手带回来（`MyPlaylistStore`/`CoverImageCache`/`CoverResolver.shared`/`PlaylistImport.shared`） | 旧文件读起来顺手，复制过来就多第二真值源 | **G33 R8**（全仓业务源码禁 4 个旧架构 token；真实仓库 0 命中）；结构与唯一源见 `work/m8-6-plan.md` | ✅ 已铸（2026-12-21） |
| 33 | 真机回访：播放页背景只铺安全区（状态栏/Home Indicator 露黑底，没占满整屏）；下载页保存位置被截成 `JZ 音乐 › Downloa…`（12-21 真机走查） | 背景挂在 `page.background` 而不是根层；路径靠自然宽度，没给最小缩放/优先级 | **G33 R9**（`PlayerScreen` 必须根层 `PlayerBackdrop(...).ignoresSafeArea()`、禁 `.background { PlayerBackdrop`；`DownloadHeader` 必须 `minimumScaleFactor(0.85)`+`layoutPriority(1)`）；r104 代码/闸/模拟器截图；老板 18:11 豁免真机补验 | ✅ 已铸（2026-12-21 r104） |
| 34 | 裁判 M1：QQ App 实际分享链接 `i.y.qq.com/n2/m/share/details/taoge.html?id=` 被拒（只认含 `playlist` 路径） | 收紧路径白名单时把旧版本来认的 `taoge.html` 一起拒了；测试/真机只覆盖桌面长链 | `PlaylistImportRulesTests`（taoge 长链/分享文案/无 id 反例）+ `PlaylistImportEngineTests`（短链 302 落地 taoge）；`ImportRules` QQ 分支允许 `taoge.html` | ✅ 已修（2026-12-21 r104）；真机补验老板豁免 |
| 35 | 裁判 M2：助眠组合“首层就绪即响”实际不成立——首层以音量 0 起播、ticker 等全部冷层结束才启动；旧测试只断言快照 `phase` 误绿 | `prepareLayer` 没启动 ticker；`prepareColdLayers` 之后才 `updateTicker` | `prepareLayer` 成功即 `updateTicker()`；`SleepEngineTests` 在慢层仍 preparing 时 `advance(0.2)` 断言首层 mixer 音量 >0 | ✅ 已修（2026-12-21 r104）；真机组合录屏老板豁免 |
| 36 | 裁判 M3：锁屏封面 provider 忽略传入 `NowPlayingItem`，助眠模式（`title=助眠模式`/`artworkURL=nil`）会借用暂停中的音乐封面 | `AppContainer+Cover` provider 只读 `playback.currentItem`；无身份匹配；无测试 | `NowPlayingArtworkPolicy`（title/artist/album/artworkURL 四元组匹配才返回当前音乐项；助眠项 nil）+ provider 先过策略 + `NowPlayingArtworkPolicyTests` 3 条 | ✅ 已修（2026-12-21 r104）；真机锁屏未验（老板豁免） |
| 37 | 裁判 M4：下载行状态条在 `JZRowButton` 外，点状态条只有延迟动作没有整行亮带 | 行壳只罩主行；状态条是兄弟层 | `JZRowShell`/`JZRowButton` 可选 footer（不进主 Button 朗读）亮带罩主行+尾注；`DownloadRow` 用 `footer: AnyView(statusLine)`；G33 R9 + 红样本 | ✅ 已修（2026-12-21 r104）；真机亮带未录（老板豁免） |
| 38 | 裁判 M5：酷我/酷狗恰好 1000 首被误报截断（收满 1000 先置 `truncated=true`） | 循环先判上限再判 total；缺 1000/1001 边界测试 | 满 1000 时 `total <= maxSongs` 不标截断；适配器测试加 Kuwo/Kugou `1000 false / 1001 true` | ✅ 已修（2026-12-21 r104/r105）；适配器测试 14 条入库，CI 待 r105 run 证 |
| 39 | 裁判 R1：适配器测试在 macOS CI 失败却被判绿（`$EXIT）` 被 bash 3.2 并入变量名 → unbound；EXIT trap 把退出码吞成 0；生成包缺 `.macOS(.v14)`；verify 只信脚本退出码） | 只在本机 WSL bash 5 验证；脚本在 macOS bash 3.2 的变量边界/trap 语义不同；失败输出重定向后未打印/上传；无「成功汇总行」校验 | `run_adapter_tests.sh` 改 `${EXIT}` + `cleanup(){ local status=$?; ... exit $status; }` + 生成包 `.macOS(.v14)` + 失败打印 tail；`verify.sh` 校验「执行 N 条适配器测试」汇总；`run_adapter_tests_selftest.sh`（999 必红）；workflow paths + 失败上传 `adapter-tests.log`；本机 14/0+自检过；**CI 14 条待 r105 run** | ✅ 已修（2026-12-21 r105）；CI 待证 |
| 40 | 裁判 R2：锁屏封面策略用原串比较，误拒本地导入旁车（空格/CJK 被 `URL(string:)` 百分号编码） | `PlaybackEngine` 生成 `artworkURL` 经 URL 编码，与原始 `coverURL` 字符串不等 | `NowPlayingArtworkPolicy` 两边 `URL(string:)` 归一比较；补本地旁车空格/CJK/`file://` 测试（1659） | ✅ 已修（2026-12-21 r105）；单测过 |
| 41 | r105 真机回访：播放页整屏修好后，**顶栏 chevron/更多与快捷行收藏/音源消失**（只有居中标题/下载/歌词/播放键在）；页面宽度被撑大 | N1 把 `PlayerBackdrop` 放成根层 ZStack 兄弟，`GeometryReader` 宽度被撑到约 2× 屏宽；两侧元素出屏，居中元素看似正常；只跑单测/像素看不出 | `PlayerBackdrop` 改挂根层 `.background(...ignoresSafeArea())`（不参与布局）；G33 R9 扩：禁 `PlayerBackdrop` 进 `page`、禁根层 `ZStack { PlayerBackdrop`；r106 真机复验 chevron/更多/收藏/音源全回 | ✅ 已修（2026-12-21 r106）；真机复验 |
| 42 | 判据偶发红：`DownloadEngineTests.testRetryFailedStartsAgain` 断言 `transport.started == 2` 却拿到 1 （同一代码单跑 5 次全绿，`verify.sh` 全量跑时红） | `execute(.resolve)` 用 `Task { await runResolve(id) }` 异步启动，`retry()` 返回时解析还没落地；测试在返回后**立即**断言传输列表 → 机器越忙越必现 | 测试改成先 `DownloadTestSupport.wait { started.count == 2 }` 再断言（断言强度不变）；口径：**凡是被 `Task {}` 异步推进的副作用，断言前必须先 wait 条件，不许 sleep、不许立即断言** | ✅ 已铸（2026-12-14，M5-S3） |
| 43 | r105 CI 暴露：`DiscoverUITests` 离线用例失败「无 IMP 时不应出现我的歌单」 | 同一 `app` 实例的 `launch()` 只累加 `launchEnvironment`，前序用例 `JZ_DEMO_PLAYLIST_IMPORT=1` 泄漏进离线用例（单跑通过、全量才红） | `launch()` 每次重置为 `{JZ_DEMO, JZ_SKIP_SPLASH}` + extras；r106 CI 149 验证 | ✅ 已修（2026-12-21 r106）；待 r106 simulator 149 |
| 44 | r105 CI：助眠预热用例期望「缓存 21.0 MB」，实际「缓存 21 MB」 | 测试按记忆写小数格式；`ByteText.megabytes` 整数不带小数（真机 r103 亦为「缓存 35 MB」） | 断言改「缓存 21 MB」/「缓存 25 MB」；r106 CI 149 验证 | ✅ 已修（2026-12-21 r106）；待 r106 simulator 149 |
| 45 | r106 CI：助眠预热用例第三处仍写「缓存 25.0 MB」，实际「缓存 25 MB」 | 同一个文件改断言只改了前两处（127/136），漏了第 146 行；`ByteText` 整数不带小数 | `SleepUITests.swift:146` 改「缓存 25 MB」；r107 CI 149 验证 | ✅ 已修（2026-12-22 r107）；待 r107 simulator |
| 46 | r106 CI：离线用例「无 IMP 时不应出现我的歌单」仍失败（env 已重置、旧进程已 terminate） | **真根因**：前序「我的歌单」demo 用例播放过 `Demo 我的歌单曲 NNN`，标题含「我的歌单」并落库 `RecentPlays`；离线页「最近播放」是合法本地模块，全局 `hasText("我的歌单")` 误命中 | 离线/模块断言改为排除最近播放区块（`ignoringRecent: true`）+ 直接断言 `discover.section.myPlaylists` / `discover.myPlaylists.card` 不存在（`DiscoverUITests.swift`） | ✅ 已修（2026-12-22 r107）；待 r107 simulator |
| 47 | r106 CI：`testBilibiliPeriodSheetSwitchesPeriod` 读 `isHittable` 抛 `Activation point invalid` | 懒加载滚动中元素 `exists=true` 但 frame 未布局（0/NaN/∞）；XCTest 对无效 frame 读 `isHittable` 直接 failure；r105 过、r106 竞态红 | 新增 `isHittableSafely`（先校验 exists + frame 宽高>0 且坐标有限再读 isHittable）；`scrollFromTopToHittable` 改用它，无效继续小步滚 | ✅ 已修（2026-12-22 r107）；待 r107 simulator |
| 48 | r107 CI：`testBilibiliPageSearchNoMatch` 在 `isHittableSafely` 读 frame 抛「No matches found」；`testShuffleDoesNotAutoOpenPlayer` 在 `revealAndTap` 读 `discover.viewAll.kuwoHot` 的 `isHittable` 抛「Activation point invalid」 | 首页底部懒加载模块（B 站榜/酷我热歌）在小步滚动中瞬态进出 AX 树；`exists` 与 `frame`/`isHittable` 是两次独立快照，中途卸载即抛异常（r106 是 Period、r107 换成 PageSearch/Shuffle，属同一测试辅助竞态类） | 新增 `stableFrame`（exists→等 0.4s→再 exists→读 frame，坐标无效返回 nil）；`isHittableSafely` 基于它；`scrollFromTopToHittable` 改「下扫→回顶→再下扫」两遍；`revealAndTap` 去掉直接 `target.frame/isHittable`，改用 `isHittableSafely`+`stableFrame` 定方向；`revealMyPlaylistsCard`/`tapArtistsChip` 同步用安全版 | ✅ 已修（2026-12-22 r108 只改 UITests）；待 r108 149 |
| 49 | r108 CI：`HeartbeatPlayRecorderTests.testOpenEventStaysInMemoryUntilTrackChangeThenClosesCompleted` 偶发红（「新曲已开 open」） | 切歌后「A 关闭事件落盘」与「B 开 open」是两段异步推进；`waitEvents(store, 1)` 只等到 A 关闭事件，随即直接读 `recorder.hasOpenEvent` 会抢在 B 开 open 之前（CI 慢 runner 实红；本机 11/11 过） | 断言前改用既有 `await hasOpen(recorder)`（waitUntil 轮询 `hasOpenEvent`）等 B open 落地；与文件其它用例一致；本机 `swift test --filter HeartbeatPlayRecorderTests` 11/11；r109 CI 验证 | ✅ 已修（2026-12-22 r109）；待 r109 CI |
| 50 | r108 CI 被 logic 偶发红挡下：simulator/ipa skipped（未跑） | 与上面 49 同一条（r108 只改 UITests；logic 偶发属既有测试等待竞态） | r109 修 49 + 顺带把 Discover 残留 `frame/isHittable` 辅助换安全版（`hittableElement`/`scrollToHittable`/`revealBySmallDrag`/`reveal`/`revealMyPlaylistsCard`）；新 run 重跑全链 | ✅ 已修（2026-12-22 r109）；待 r109 四绿 |

## 已铸闸的验收口径

| 闸 | 判什么 | 红了怎么办 | 谁能放行 |
|---|---|---|---|
| R1 `playSingle` | 点列表一行必须整列当队列 | 改走 `QueueScope`；确实只能单曲 → 标 `// queue-fallback-ok` 写原因 | 评审看原因 |
| R1b `play(queue: [一首])` | 同上，另一种写法 | 先播它、其余 append → 标 `// queue-first-then-append-ok` | 评审看原因 |
| R1c `QueueScope.pair` | 只有 `SongListPlay` 能调；找不到歌就返回 `nil`，不许退单曲 | 页面改用 `SongListPlay.play(list, tapped:on:)`；确实要自己算范围 → 进 `QUEUE_PAIR_OK_FILES` 并写清为什么 | 评审看原因 |
| R1d `play(queue:)` | 「点一列歌」只有一个入口（4 个白名单文件之外一律红） | 改用 `SongListPlay.play` / `playAll`；特殊队列（B 站分批 append / 车载续播）→ 进 `QUEUE_PLAY_OK_FILES` 并写清为什么 | 评审看原因 |
| R12 起播状态重置 | 从头播 / 带进度续播只许转调唯一实现 `play(...resumeAt:)` | 把重置写回唯一实现，入口只做转发；不许再抄第二份 | 无逃逸口（重置必须一份） |
| R13 滚动/键盘策略 | `delaysContentTouches` / `keyboardDismissMode` 只许在 `Services/ScrollTouchPolicy.swift` 设置 | 页面里用原生 `.scrollDismissesKeyboard(...)`；按下即时反馈由全局策略装一次 | 无逃逸口（全局策略只许一份） |
| R14 Tab 预热 | Tab 页面只许真的点开才建：`RootTabView` 禁 `Task.sleep`，`visited.insert(` 只许 2 处 | 删掉预热循环；觉得慢就修「切页时重建视图描述」，不是假造访问 | 无逃逸口（假访问会让首见淡入失效） |
| R15 缓存加锁 | `DownloadManager` 的 localFileCache/localCoverCache 只许走加锁访问器（cachedLocalFile/setLocalFile/cachedLocalCover/setLocalCover/remove*） | 加读写方法；裸下标一律红 | 无逃逸口（并发写坏字典会直接崩） |
| R16 联想面板收键盘 | `SearchTabView` 只许 `.scrollDismissesKeyboard(.interactively)`；`.immediately` 会把布局偏移也算成滑动 | 改成 `.interactively`；不许给面板加"内容一变就收键盘" | 无逃逸口（键盘在自己搜索是硬伤） |
| R17 B 站播放身份 | 播放用的 `Song` 展示字段必须来自榜单行（`displayIdentity`）；禁 `store(resolved,` | 在 `BiliSongResolver` 里覆盖展示字段；解析结果只留音频身份 | 无逃逸口（老板要"加载出来始终如一"） |
| R18 失败不替用户跳歌 | 无源必须走 `shouldAdvanceAfterFailure`（没网/用户点歌不跳）；起播必须有 `PlaybackSourceSanity` | 把 `PlaybackFailureKind` 传进策略；离线走退避重试；伪源在 `isUsable` 里拒 | 无逃逸口（"明明有歌却跳了"是老板原话） |
| R19 清除按钮 | 本页搜索框的清除按钮必须常驻，只许 `.opacity` / `.disabled`，禁 `.transition` | 改回常驻；条件插入会让 `TextField` 在第一个字符就丢焦点 | 无逃逸口（键盘消失是硬伤） |
| R20 段头形状 | `SongHeaderSearch` 里不许条件视图：计数行常驻、只改透明度，高度恒定 | 把 `if` 换成 `.opacity`；页头要跟着滚走就放滚动内容第一块 | 无逃逸口（段头一重配就丢焦点） |
| R22 内联超时 | 调用处 `timeout: 数字` 只许在 10 个适配器白名单里，总数 ≤ 38 | 引用 `NetTimeouts`；确实要单独预算 → 进 `INLINE_TIMEOUT_OK_FILES` 并写清为什么；总数只许降 | 评审看原因 |
| R2 `searchRanked` | 从候选里挑歌必须走 `TrackSeedResolver` | 改调 `TrackSeedResolver`；只展示 → 进白名单并标 `// search-pool-ok` | 评审看原因 |
| R3 归一化函数 | 不许新增"歌名归一化/相似度" | 用 `NameMatch`；另有语义 → 进 `NORMALIZER_OK_FILES` 并写清是哪个问题 | 评审看原因 |
| R4 超时数值 | 同一个值不许跨 2+ 文件写死；默认参数、非 static 的 `let`、定义文件自己的字面量都算 | 引用 `NetTimeouts`（`Services/APIClient.swift` 顶部）；确实要单独值 → 标 `// timeout-dup-ok` 写清为什么 | 评审看原因 |
| R5 启动图/开屏颜色 | 启动图（系统画）和开屏（App 画）必须是同一个固定颜色 | 把 colorset 的 dark 变体删掉；开屏改 `splashPaper`；启动图色名与 `splashPaper` 对齐 | 无逃逸口（2026-12-11 老板定：启动图只能固定一种颜色） |
| R6 联想面板进场 | 不许 `.move(edge: .top)`，参照系是搜索框不是屏幕顶 | 改 `.scale(scale:anchor: .top)` 或纯 `.opacity`；确实要整屏滑落 → 标 `// entry-from-screen-top-ok` 写原因 | 评审看原因 |
| R7 启动图上的图 | 必须是资产目录里的单变体图（不许有深/浅两套） | 给启动图单独做一套颜色的 imageset（如 `LaunchMarkSolid`），不要复用带 appearance 变体的图 | 无逃逸口（启动图只能有一套颜色） |
| R8 首屏数据 | `BiliChartView.load()` 不许 `withAnimation` | 首屏直接赋值；切换动画放 `apply` / `select`；确实要入场动画 → 标 `// first-load-animated-ok` 写原因 | 评审看原因 |
| R9 榜单行展示 | 封面/歌名/歌手只认榜单那一份 | 行里直接用 `item.title` / `item.cover` / `subtitle(item)`；解析结果（`resolved`）只用于播放与定位 | 无逃逸口（老板要求"加载出来始终如一"） |
| R10 诊断参与判断 | 诊断读数不许出现在 `guard` / `if` 里（`hadLongGap` 直接禁用） | 判断改回只看数据本身；诊断只写日志、只在调试界面显示 | 无逃逸口（诊断不许改行为） |
| R11 启动固定延时 | `JZMusicHelperApp.swift` 里不许用 `Task.sleep` / `asyncAfter` 排序启动动作 | 改成 `await LaunchGate.shared.waitForSplash()`（等开屏这个真信号）；迁移/回填自己带状态（完成标记 + 进度 + 失败上限） | 无逃逸口（启动顺序不许用秒数猜） |
| 识曲时长（断言） | 候选没时长 → `pick` 必须返回 nil；同距离时保持搜索排序、不挑短的 | 恢复"按证据选"；确实要放宽，先在 `SelfTest` 改断言并在这里写理由 | 评审看原因 |
| 收藏指纹迁移（断言） | 待补队列只收「没指纹且失败 < 3 次」的；全部补上或放弃后必须标记完成，不许每次启动都重跑 | 恢复"有状态迁移"；确实要放宽，先在 `SelfTest` 改断言并在这里写理由 | 评审看原因 |
| 预取剩余时间（断言） | 时长未知时按「已播 × 2」估总长；算不出来就不预取；重试只在还有可用后端时发生 | 恢复"用真时长"；确实要改估算口径，先在 `SelfTest` 改断言并在这里写理由 | 评审看原因 |

## 已知失败（环境限制，不算判不过；CI 上要真绿）

| 现象 | 为什么 | 谁放行 |
|---|---|---|
| 本机自测 8 条 `✗`：`zlib 解压底座可用` / `裸 deflate 可用` / `真实 KRC 解密成功` / `合成 KRC 解密成功` / `合成 QRC 解密成功` / `真实 KRC 样本能解密` / `SearchSong 查询串逐字节一致` / `Lyric 查询串逐字节一致` | 前 6 条是 WSL 的 `.build/swiftcheck/mod` 里 Compression 桩 `init` 恒失败；后 2 条是 CryptoKit 桩把 MD5 算成 `000…0`（期望 `cfeaa7ca…` / `64b79f29…`） | `tools/dev/verify.sh` 里 `KNOWN_FAIL` 白名单（按精确名字）；**CI 上是真 zlib / 真 CryptoKit，必须 0 条**。这 8 条以前看不见，是因为进程在第 1393 行就 `exit(1)` 了（见上表第 7 条） |
| Swift 编译**不可复现**：同一份源码编两次 sha256 不同（`204cffc0` vs `298dc11e`） | 编译器/链接器有非确定性；本机 `-j 16` 并行更明显 | **二进制 sha256 不能当判据**。验收改用：编译通过 + 断言全过 + `nm` 符号表逐行一致（删注释那轮 20125 行 diff=0） |
| WSL 每 15 分钟左右被外部强制关一次（`system.journal corrupted or uncleanly shut down`） | 宿主机内存/电源管理 | 长任务拆开跑；`run-selftest.sh` 加 `-j 16` 后全量编译 51 秒，能在窗口内跑完 |
| GitHub Actions 的 macOS runner 偶发卡在「检出代码」40+ 分钟（timeout 都不生效） | runner 池故障 | 等它自己超时或重推；这期间改用本地判据（编译+断言+符号表），截图证据挂起 |

## 闸自身的缺陷（发现即记，别让它假装在守）

| # | 缺陷 | 影响 | 处理 |
|---|---|---|---|
| G1 | `.build/swiftcheck/run-selftest.sh` 的退出码恒为 1：它 `grep "FAIL"`，但日志里用的是 `✗`，grep 永远匹配不到 → 最后一条命令失败 → exit 1 | 这道"闸"红绿都不代表测试结果，谁拿它当判据都会被骗 | `tools/dev/verify.sh` 不再用它的退出码，自己解析日志：编译必须 `BUILD_EXIT=0`，`✗` 只放行白名单 |
| G2 | 两个验证进程同时跑会互相踩：`run-selftest.sh` 每次 `rm -rf selftest-flat` 重建，另一个进程报 `input file ... was modified during the build` | 并行跑验证会得到假失败 | 一次只跑一个验证；`verify.sh` 开头不加锁（暂以流程约束） |
| G3 | 日志合并导致失败计数翻倍：`run-selftest.sh` 的 `tail -4` 和程序全文各出现一遍 `✗`，4 条被数成 8 条 | 数字失真，看起来"变差了" | `verify.sh` 用 `sort -u` 去重；`evidence.py` 用 set 去重 |
| G4 | `verify.sh` 不检查测试进程有没有跑到底：`exit(1)` 提前退出时，"只跑了 323 条"和"跑完 1943 条"都显示 `✔ 测试`（2026-12-11 发现，实际只跑了 16.6%） | 判据把"没跑"当成"通过"——比没有闸更危险 | 见第 7 条的三道闸（结果行 / section 数 / 断言数） |

## 待铸（还没变成闸的）

- **两套判据（部分已收口）**：本机 `tools/dev/verify.sh` 和 CI 的 logic-tests 各有一份
  "lint → 测试"命令；但**文件清单已经机械同源**——`run-selftest.sh` 用
  `tools/dev/ci_swift_files.py` 直接解析 CI 的 `swiftc` 段（2026-11-27 起；上一版手写漏了
  3 个新文件，本地绿、CI 红在 `cannot find X in scope`）。仍然重复的是**命令本身**：CI 跑在
  macOS、用真 Compression，本机 WSL 用 `.build/swiftcheck/mod` 桩，所以还不能直接调
  `verify.sh`。下一步：给 `verify.sh` 加环境分支，让 CI 只调它。
- 识曲页"只播这一首"曾经绕过队列口径（已在 R1 覆盖，但**没有回归测试**证明它不会复发）。
- 视图层重复拼「播放全部 / 随机 / 本页搜索 / 计数」9 个页面（`docs/ios/ONE-ENGINE.md` §五），属界面重复，暂无法静态判。
