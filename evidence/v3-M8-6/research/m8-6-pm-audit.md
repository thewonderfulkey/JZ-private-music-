# Private_music · 旧版 vs v2.5.2 (r102, `881bdb21`) 产品经理视角体验对照审计

> 审计人：pm-audit（只读；未改产品代码/未构建/未碰手机）
> 输入：老板群录屏 `.tmp_m8_6/feedback_1221.mp4`（12:39–12:44，303s，540×1168；每 0.5–1s 抽帧存 `work/m8-6-shots/pm/`，关键帧前缀 `ev_`）、`.tmp_m8_6/home.png`、`search_open/typed/submit.png`（真机 13:39–14:15）、`docs/dev/ui-align-research/shots/old-2.4.229/`、`evidence/2.4.227/shots/`、`evidence/v3-UI-S2/simulator-r102/`、旧版 `ios/JZMusicHelper/`、v3 `ios-v3/`。
> 口径：旧版 = 冻结 `ios/`（2.4.227–2.4.231 实机截图 + 源码）；v3 = r102 录屏/真机截图/源码；推断一律标「推断」。
> 已点名 8 项（月亮/助眠首点/列表宽窄截断/点击反馈盖爱心/下载导入失败/收藏按钮太大/四平台歌单导入/无封面/搜索无联想+历史间距）不重复立项，只在需要时给根因线索。

---

## 0 一句话结论

r102 的**大骨架已经像旧版了**（深色播放页、三拍开屏、Tab 胶囊、MiniPlayer 4 键、收藏/下载 96 头图、设置 11 组、识曲舞台、P6 点行自动开播放页都已对齐）；老板这次没点名的剩余问题，主要不是「缺功能」，而是**三处核心流程的收尾没做完**（搜索提交后键盘不收、下载页路径重复/导入入口藏太深、榜单与详情的数据口径对不上），外加**发现页榜单行和平台胶囊两处共享组件退化**——它们一改就同时影响多个页面，属于 P1 级、应排在下一包最前面。

---

## 1 录屏时间线（复核用）

| 时间 | 画面 | 关键观察 |
|---|---|---|
| 0–2s | 桌面 → 开屏 | 耳机标开屏正常（不属本次问题） |
| 2–4s | 发现页顶 | 大标题/搜索胶囊/歌手大全/最近播放；月亮仍在（已点名） |
| 4–14s | 下载页（4 首）→ 左滑/删除到空 | 行内「下载完成 · 高品 · 11 MB」落到封面下方第三行；第 1 行上方 6.0–6.6s 出现珊瑚色细线（见 §5）；12s 剩 1 首显示「文件丢失 重新下载」；14s 空态无导入按钮 |
| 26–34s | 下载页「⋯」→ 导入本地音乐 | 菜单只有「导入本地音乐 / 存储自检」；空态无导入 CTA；导入页「从 App 目录导入」+ 灰态「导入所选」 |
| 34–153s | 文件选择器 → 选文件 → 返回 | 导入失败（已点名，import-audit 在查） |
| 154–168s | 下载→我的收藏→点行→播放页→返回→收藏 | 收藏行 1 首：`网易云音乐` 胶囊 + 副行「吴宗宪 · 吴...」；162s 行亮带只到时长，爱心在亮带外（已点名）；点行约 0.3s 后播放页从底部升起（P6 已对齐） |
| 158–162s | 播放页封面态 | 深色沉浸、封面/歌名 28/歌手 20/四事实胶囊/四快捷/进度带/模式+队列，结构对齐旧版 |
| 170–173s | 识曲空态 | 大标题 34、听 12 秒、麦克风舞台、第一次用提示，对齐 |
| 174–181s | 发现（刷新）→ 歌手详情（周杰伦）→ 显示更多 | 歌手页头部「共 20 首」，底部「已显示 20 / 1705」+「显示更多」自相矛盾 |
| 182–217s | 设置 11 组（外观/播放/存储/歌单/心动/歌词/播放缓存/识曲/下载/数据/关于） | 外观组「外观」标题重复；清空类有系统确认；歌单组仅说明行（已点名） |
| 218–257s | 搜索：打开 → 输入拼音 → 选「周杰伦」→ 搜索键 | 输入时仍显示「最近搜索」，无联想；历史 3 列网格间距大（已点名）；提交后键盘未收 |
| 258–302s | 发现长滚：最近/最新单曲/酷我热歌/网易热歌/B站/歌单广场 → 网易热歌整页 → 歌单广场（酷我/网易）→ 返回 | 酷我榜无封面 vs 网易/B站有封面；三榜均无播放三角；网易榜整页名次「1/2/3」；「共 100 首」重复；歌单广场 3 列卡与旧版一致度较高 |

> 真机补充截图（同一包，非录屏）：`ev_search_submit_1415.png` 显示搜索结果 + 键盘同屏；`ev_search_typed_1415.png` 输入「qing tian」仍显示历史。
> 说明：录屏为 540×1168 且画面有缩放，**尺寸判断以源码常量为准**（`Tokens.pageMargin=16`、`SongRow` 52/72 在旧版与 v3 相同）；截图仅用于相对位置/文案/层级。

---

## 2 未点名问题 Top 10（按用户影响排序）

> 严重度：P0 阻断 / P1 明显问题 / P2 体验瑕疵；「结构性」= 是否共享组件/跨页口径。

### 1) 搜索提交后键盘不收起，结果被压到约 1.5 行（P1，非结构性）
- **现象**：录屏 12:41 搜索输入后；真机 `ev_search_submit_1415.png`（14:15）：点「搜索」出结果后键盘仍在，列表只露出 1 整行 + 半行，状态行/首行挤在键盘上沿；`ev_search_typed_1415.png` 输入中同样占据半屏。
- **旧版应有**：`SearchTabView.swift:253-256` 点「搜索」先 `fieldFocused = false` 再 `runSearch()`；旧版结果截图 `evidence/2.4.227/shots/05-search-results.png` 无键盘、一屏 7 行。
- **v3 事实**：`SearchHeader.swift:163-166` `submit()` 明确 `focused.wrappedValue = true`（键盘回车 `onSubmit` 也走这里）；`SearchScreen.swift` 结果态无 `.scrollDismissesKeyboard`。
- **用户影响**：搜索是最高频入口；提交后看不到结果，必须再手动划一下才能看，首屏像「没搜出来」。
- **建议**：显式提交（点「搜索」或键盘回车）后 `focused = false`；仅在清空/进入编辑时聚焦。**先查 `SearchFocusUITests` 是否断言提交后仍聚焦**（若断言则改预期，不保旧测试口径）。**需老板拍板**：是否要保留键盘方便连续改词（默认对齐旧版：收起）。

### 2) 平台胶囊用了长名（网易云音乐/QQ 音乐/酷我音乐/酷狗音乐），是「词条截断」的最大根因，且全 App 口径不一（P1，结构性·共享行）
- **现象**：录屏 156s 收藏行 `吴宗宪 · 吴...`；176s 歌手页 `周杰伦 · J III M...`、`给我一首歌的...`；276/278s 网易榜 `加木 ·...`、`还是会...`（3 字就被截）；`ev_search_submit_1415.png` 标题 `qingtian(shout...`；158s 播放页事实胶囊 `网易云音乐`。
- **旧版应有**：行内平台胶囊是短名 `QQ/网易/酷我/酷狗`（`Models/Song.swift:24-32` `shortName`；`Components.swift:234-251` `PlatformChip`）；旧版收藏 `favorites.jpg` 副行 `萧亚轩 · 萧亚轩 (...`、旧搜索 `05-search-results.png` 胶囊 `QQ/酷我/酷狗`；播放页事实胶囊也是短名（`player-cover.jpg` 显示 `网易`）。
- **v3 事实**：`Library/SongRow.swift:197-201` 用 `ShareText.displayName`（`JZCore/ShareText.swift:17-25` → `网易云音乐/QQ音乐/酷我音乐/酷狗音乐`）；`Player/CoverPane.swift:187` 同源；行尾 `.fixedSize + layoutPriority(1)`（`SongRow.swift:169-171`），胶囊从 ~36pt 涨到 ~70pt，直接把标题/副行挤没。对比：搜索状态行用短名（`SearchModel.swift:209-216`）、搜索空态用 `QQ 音乐 / 网易云 / 酷我 / 酷狗`，三套口径。
- **用户影响**：每一条列表（收藏/最近/搜索/歌手/榜单/歌单）和播放页都受影响；用户看不到完整歌名/专辑，只剩 `加木 ·...` 这种断头信息；旧版同宽度下能放全。
- **建议**：给 `MusicPlatform` 补唯一 `shortName`（或复用 `SearchModel.shortName` 并移出视图模型），行胶囊与播放页事实胶囊改短名；`ShareText` 仍保留全称（分享文案不受影响）。**非结构改动，但跨全 App**，建议列为本包第一项。**需老板拍板**：短名（对齐旧版，推荐）还是全称（若坚持全称，则必须改行布局，例如把胶囊移到副行或收窄时长/爱心，代价更大）。

### 3) 下载页空态丢了「导入本地音乐」主按钮与引导；所有本地导入入口只剩右上角无文字的「⋯」菜单（P1，可发现性）
- **现象**：录屏 14.0–16.0s 清空后空态只有「还没有下载的歌 / 在播放页或搜索结果里点下载」；26.5s 老板是点到右上角「⋯」才看到「导入本地音乐 / 存储自检」（`ev_downloads_menu_028.png`）；空态文案**完全没提可以导入本地文件**。
- **旧版应有**：`DownloadsTabView.swift:371-389` 空态 = 说明「已有的本地音乐也可以导进来」+ 主按钮「导入本地音乐」+ 提示「会打开系统文件选择器；也可以点右上角「⋯」从 JZ 音乐 文件夹导入」；`compare-01` 旧版下载空态可见该按钮；`DownloadsTabView.swift:303-347` 的「导入与整理」菜单还有 5 项。
- **v3 事实**：`Download/DownloadsScreen.swift:253-267` 空态无任何按钮/导入文案；`DownloadsScreen.swift:135-183` `moreMenu` 只有「导入本地音乐/存储自检」（补全/写回按条件出现）。
- **用户影响**：这是本地音乐 App 的核心入口（老板本次就是为了导入才打开下载页）。清空后页面直接给出死路；用户第一反应是「这 App 不能导入本地音乐」。与已点名的「选择文件导入失败」是两件事：失败可修，入口藏起来是发现不了。
- **建议**：空态恢复主按钮「导入本地音乐」+ 一句引导（对齐旧版）；非空态建议把导入提升为头部可见入口（如路径行右侧小胶囊「导入」）或在「⋯」里加文字提示。**需老板拍板**：是否允许在非空态也放一个可见「导入」入口（旧版只在空态和菜单里，但旧版菜单在左上更显眼且菜单项带完整文字）。

### 4) 下载页保存位置显示重复路径「JZ 音乐/Download/Music › Download/Music」，保存位置弹层却只写「Download/Music」（P1，错误/不一致）
- **现象**：录屏 6.0–12.0s 头部路径行：`📁 JZ 音乐/Download/Music › Download/Music` + 右侧「编辑」；`ev_downloads_006.jpg`。
- **旧版应有**：`DownloadsTabView.swift:1063-1074`：`📁 文件 › JZ 音乐 › Download/Music · Music · Lyrics · Cover`（单一路径，不重复）；`DownloadLocation.swift:183-187`。
- **v3 事实**：`DownloadRow.swift:413-431` 同时渲染 `saveLocation.displayName`（按钮）与 `saveLocation.path`（文本）；默认 `DownloadFileWriter.swift:241-251` 里 `displayName = "JZ 音乐/" + "Download/Music"`、`path = "Download/Music"` → 必然拼出 `A › A` 尾段重复。保存位置弹层 `DownloadPanel.swift:366` 只显示 `path`（"Download/Music"），与头部按钮又不是同一串。
- **用户影响**：文件保存位置是本地 App 的信任核心；「A › A」像 bug，且弹层里又变成另一个路径，用户不知道文件到底在哪、改保存位置时是否改对了目录。
- **建议**：默认 `displayName` 改「JZ 音乐」（自定义时用目录名），头部渲染 `JZ 音乐 › Download/Music`（或单行 breadcrumb）；弹层同样显示完整相对路径；三处（下载头部、保存位置弹层、设置「保存位置」）统一由同一个 breadcrumb 函数生成。**无需拍板**。

### 5) 发现页榜单行三处退化：酷我热歌榜无封面槽（与网易/B 站不对齐）、三榜都无播放三角、标题字重由 medium 变 regular（P1/P2，结构性·榜单共享行）
- **现象**：录屏 262.5s/263.5s：酷我「01 慌啥子嘛」直接接歌名（无封面）；同屏网易「01 [封面] 两难」有 44pt 封面；B 站行也有封面 + 热度。三榜行都没有旧版右侧 `▶` 播放图标。发现页榜单行歌名看着比旧版「细」。
- **旧版应有**：`DiscoverView.swift:921-987` `DiscoverSongRow`（酷我/网易共用）：`%02d` 名次 → `SongArtwork(song:size:46)` **始终占位** → 歌名 `.body.weight(.medium)` → 歌手 → 右侧 `play.fill` 三角（`:969-971`）；`586/633` 两榜都走同一行；`evidence/2.4.227/shots/03-scroll-tab-discover.png` 可见 B 站行右侧灰三角与 46 封面（**推断**：旧版酷我榜若也无封面，会显示 46 占位槽，而不会整格消失；2.4.229 截图未拍到酷我榜段，无法逐像素对照）。
- **v3 事实**：`Discover/Home/DiscoverCards.swift:189-237` `DiscoverHomeChartRow`：封面 `if let cover, cover != ""` 才渲染（`:208-213`）→ 酷我无 coverURL 时整格消失，网易有图时保留，列不齐（**推断**：酷我榜数据未带封面 URL；录屏 262.5s 酷我 3 行均无槽）；无 `play.fill`；标题 `Typography.body` 常规字重（`:215-217`）。旧版字重与播放三角均无对应。
- **用户影响**：首页 3 个榜单模块（每次刷新都在首屏下方）视觉节奏断掉：酷我行文字左移、网易/B 站右移 44pt；缺播放三角让「整行可点即播」的可发现性下降；字重变细后三榜标题不如旧版醒目。
- **建议**：共享行始终预留 44/46 封面槽（无图走占位，不删槽）；非 B 站行右侧补 `play.fill`（B 站行若要保留热度，可二选一或热度+三角并存，见拍板）；标题恢复 `.medium`。**需老板拍板**：B 站行右侧保留「万热」还是恢复播放三角（或两者都放）；其余按旧版无需拍板。

### 6) 歌手页头部「共 20 首」与底部「已显示 20 / 1705」自相矛盾；网易榜详情「共 100 首」重复两次（P1/P2，结构性·列表骨架）
- **现象**：录屏 176s 周杰伦页头部「共 20 首」，180s 底部「已显示 20 / 1705」+「显示更多」；278s 网易热歌榜副标题「共 100 首 · 网易官方榜 · 每日更新」下方又一行「共 100 首」。
- **旧版应有**：`ArtistDetailView.swift:49-63, 208-234` 头部**没有**「共 N 首」，只有「热门歌曲」+ 底部 `ArtistPaging.progressText`（`ArtistPaging.swift:24-29`，「已显示 20 / 1,705」）；`NeteaseChartSongsView.swift:53-69` 头部只写一次「共 100 首 · 网易官方榜 · 每日更新」，且带 96pt 网易品牌标。
- **v3 事实**：`Discover/Shared/DiscoverListScaffold.swift:148-156` `countRow` 固定显示 `DiscoverCopy.listCount(shown: visible.count, total: tracks.count)`；`DiscoverPolicies.swift:456-458`；歌手页 `tracks` 只是已加载的 20 首 →「共 20 首」；榜单页 `tracks`=100 且 header 已写「共 100 首」→ 重复。旧版 96 品牌标未做（`v3-UI-ALIGN-INVENTORY.md` 已记 U26 未做）。
- **用户影响**：歌迷看周杰伦页会以为只有 20 首（实际 1705），头部与底部两个数字打架；榜单/歌单页的「共 N 首」重复一行白占高度。
- **建议**：`countRow` 改为由页面传入口径：歌手页用总曲数（`ArtistDetailModel.progressTotal`）或显示「已加载 20 / 1705」，或直接隐藏让底部进度承担；榜单/歌单页在 header caption 已有「共 N 首」时不再显示 countRow；搜索筛选时保留「共 N 首（筛选后 · 全部 M 首）」。**无需拍板**；品牌标属视觉对齐，可同包/下一包。

### 7) 下载行把质量/体积/「下载完成」挪到封面下方第三行；右列只剩状态点+时长，「下载完成 · 」在已完成分组里每条重复（P2，视觉层级）
- **现象**：录屏 6.0s/8.0s/10.0s：`晴天 / Lucky小爱 · 晴天 / ● 04:39`，下一行左对齐「下载完成 · 高品 · 11 MB」；行高目测 3 行、封面下方有一行小字；原「无损 FLAC · 25 MB」这种一眼能比音质/体积的信息被拆散。
- **旧版应有**：`DownloadsTabView.swift:1422-1477`：左 48 封面 + 标题/「歌手 · 专辑」；右列 VStack 两行 = [状态点 + 时长] / [音质·体积]（`qualityLine`，`caption2` 三级色），行高 72；`downloads.jpg` 可见 `● 03:30` 下方 `无损 FLAC · 25 MB` 右对齐；且已完成行不带「下载完成」字样。
- **v3 事实**：`Download/DownloadRow.swift:64-79`（主行+兄弟状态行）、`:94-111`（主行 52 + 状态行预留 20）、`:155-172`（右列只剩状态点+时长）、`:186-211`（状态行整行）、`:249-274`（`FailureCopy.downloadDone + " · " + quality + " · " + bytes` = 「下载完成 · 高品 · 11 MB」）。设计注释说为保留 R4 命中区/独立标识把状态行放下面。
- **用户影响**：下载页最常见的两种操作是「找歌播」和「看占了多大/什么音质」；现在音质/体积在左侧第三行、与时长拆开，扫读变慢；「下载完成」在「已完成」分组下是废话；右列出现大片空白，行显得松散。
- **建议**：右列恢复两行（状态点+时长 / 音质·体积），状态行仍保留独立命中区（可用透明/覆盖实现，不拆视觉）；已完成行文案去掉「下载完成 · 」，只留「高品 · 11 MB」（导入文件保留「本地 · 」）。**需确认 R4 命中区与 `downloads.row.status` 测试断言**；不改变数据。
- **需老板拍板**：行内信息位置按旧版（右列两行）还是保留当前（下方一行）。

### 8) 搜索状态行塞入内部口径「合并 80 条 · 去重 7 条」，丢平台名层级（P2，文案/信息架构）
- **现象**：`ev_search_submit_1415.png`：`QQ 20 · 网易 20 · 酷我 20 · 酷狗 20 · 合并 80 条 · 去重 7 条`，整行同色小字。
- **旧版应有**：`evidence/2.4.227/shots/05-search-results.png`：`QQ 19 · 网易 10 · 酷我 7 · 酷狗 17`；`Components.swift` `PlatformStatusRow` 平台名 `.caption.weight(.semibold)` 主色、条数次色、失败橙三角+「超时」、无结果写「暂无」；无「合并/去重」。
- **v3 事实**：`Search/SearchModel.swift:197-207` 在四家计数后追加 `合并 \(mergedCount) 条 · 去重 \(dedupedCount) 条`；`SearchHistoryChips.swift:4-13` 整行一个 `Text` + `caption` 次色。
- **用户影响**：「合并 80 条、去重 7 条」是内部去重算法口径；用户不知道 80 是去重前还是后、7 是删了还是剩 7 条，反而怀疑结果不对；同色小字也扫不出哪家挂了（「超时/暂无」不显眼）。
- **建议**：状态行只保留四家短名 + 条数（失败/空显式标出，与旧版同构）；若要给总数，写「共 N 首」且用 `rows.count` 口径，不暴露合并/去重过程值。**无需拍板**。

### 9) 榜单/歌单详情名次退化为「1 / 2 / 3」，发现页模块仍是「01 / 02 / 03」，同一 App 两套名次格式（P2）
- **现象**：录屏 278s 网易热歌榜整页：`1 两难 / 2 伞 / 3 还是会... / 4 海屿你`；同录屏 262.5s 发现页模块：`01 / 02 / 03`；旧版歌单详情 `playlist-detail.jpg`：`01 / 02 / 03 / 04 / 05`。
- **旧版应有**：`Components.swift:129` `leadingRank` 统一 `String(format: "%02d", rank)`，宽 26、右对齐；旧版榜单整页（`NeteaseChartSongsView.swift:94`）、歌单详情（`NeteasePlaylistView.swift:84`、`MyPlaylistViews.swift:391`）全走这一个行组件。
- **v3 事实**：`SongRow.swift:102-110` 详情行 `Text("\(rank)")`、`minWidth` 左对齐；发现页模块 `DiscoverCards.swift:202` 仍是 `%02d`。
- **用户影响**：榜单页是「第几名」的页面，缺零后名次列宽/对齐变化（1 位 vs 2 位），与模块列表不一致；快速扫榜时视觉跳。
- **建议**：`SongRow.rankLabel` 改 `String(format: "%02d", rank)` 并右对齐/固定宽（对齐旧版 26）；同时校 `DiscoverListMetrics.rankColumnWidth` 与模块行一致。**无需拍板**。

### 10) 「最新单曲」标题前 3 个叠放小圆头像没了；300×100 卡片由「模糊封面底 + 播放三角」变成纯色面板、无播放提示（P2）
- **现象**：录屏 260.0s/262.5s：「最新单曲 / 酷我每日新歌 · 每日更新」直接两行文字，无头像；卡片左侧封面 + 右侧深灰面板（`新单曲` 珊瑚胶囊 / 歌名 / 歌手 / 专辑），无 `▶`。
- **旧版应有**：`DiscoverView.swift:515-523` `newSongsAvatars`：标题前 3 个 22pt 圆封面叠放（-8 间距、纸色描边）；`:833-875` `NewReleaseCard`：右面板是封面自身模糊 16 + 黑 42% 遮罩 + 白字，右下角 `play.fill`（`:868-871`）；`:481-538` 头部「最新单曲 · 每日更新」在同一行。
- **v3 事实**：`DiscoverHomeSections.swift:176-180` 用通用 `DiscoverHomeHeader`（标题在上、来源在下，两行）；`:193` 无头像；`DiscoverCards.swift:139-184` 右面板 `Palette.surface` 纯色、无播放三角。
- **用户影响**：发现页唯一「编辑感」的宽卡现在和普通列表卡片同质；缺播放三角使「点卡即播」不如旧版明确；少 3 个头像让模块标题行更平。属观感/可发现性，不阻断。
- **建议**：`DiscoverHomeNewReleasesSection` 头部加 `newSongsAvatars`（复用最近播放封面，前 3 首）；卡片右下角补 `play.fill`，面板可恢复封面模糊底（注意深色对比度）；「最新单曲」meta 可回到标题同行「每日更新」以对齐旧版节奏。**无需拍板**（若老板喜欢纯色面板可保留）。

---

## 3 次优先 / 建议下一轮（P2，未点名）

| # | 问题 | 旧版 / v3 证据 | 影响 | 建议 |
|---|---|---|---|---|
| S1 | 下载页没有「定位当前播放」（旧版有） | 旧 `DownloadsTabView.swift:685-686, 818-870`；v3 `DownloadsScreen.swift` 无 locate（`grep locate` 只命中收藏/搜索/详情） | 下载 687 首时找当前曲只能手滚 | 收藏页已有 `favorites.locate`，复用同一按钮+高亮/Toast 到下载页，范围限已完成 |
| S2 | 设置「外观」组标题与行内标签重复「外观」 | 录屏 182s；`SettingsSectionPlayback.swift:15-17`（group title 外观 + row title 外观）；旧 `SettingsView.swift:40-46` Picker("外观") 在 Form 里不显示重复行标题 | 小冗余，显得没收拾 | 去掉行内「外观」标题或改「主题」 |
| S3 | 发现页搜索胶囊右侧「四家一起找」由珊瑚色强调变次色灰 | 旧 `discover.jpg` / `03-scroll-tab-discover.png` 珊瑚色；v3 `DiscoverScreen.swift:127-130` `Palette.secondaryText` | 搜索入口少了一个旧版的视觉落点 | 改 `Palette.accent`（或与「查看全部」同色） |
| S4 | 侧栏仍是直角纯白/纯色面板，未做旧版圆角 20/阴影/纸浮底 | `evidence/v3-UI-S2/simulator-r102/sleep/sidebar.png`；旧 `sidebar.jpg`；`v3-UI-ALIGN-INVENTORY.md` U23 未做 | 侧栏是旧版辨识度很高的面板，现在是普通抽屉 | 按 U23 补圆角 20 + 阴影 + 纸浮底；文案可保留 v3「84 种环境音 · 定时淡出」 |
| S5 | 写回入口过深：普通态「⋯」无写回，编辑态底栏只有「删除」；需先编辑多选 → 再点右上角「⋯」→「写回所选 N 首」 | v3 `DownloadsScreen.swift:58-65, 162-175, 342-381`；旧 `DownloadsTabView.swift:337-342` 菜单常显「把歌曲信息写进音频文件…」 | 用户几乎发现不了「写回」；M5 能力白做 | 编辑态底栏加「写回(N)」次按钮，或普通态「⋯」加「写回全部…（进入选择）」；**需拍板**是否保留「先选再写」流程 |
| S6 | 搜索历史：标题「最近搜索」由 20pt 区块标题降为 13pt 次色小字；胶囊由 15pt 流式换行变 3 列网格（`adaptive(minimum: 88)`） | 旧 `SearchTabView.swift:360-384`（`SectionHeader` + `FlowLayout` + subheadline 15）；v3 `SearchHistoryChips.swift:20-28, 43` | 正是老板点名的「历史间距大」根因；同时层级被削平 | 恢复 `FlowLayout` 式流式胶囊 + `sectionTitle` 标题；胶囊字号 15；不改 `search.history.*` 标识 |
| S7 | 下载列表首行上方偶发珊瑚色细线 | 录屏 6.0–6.6s、12.0–12.7s（`crop_t006.0_row.png`、`dl_12.0.png`）；5.4s/7.0s/11.4s 无；源码未见 accent 分隔线 | 可能是 List 分隔线/行亮带残留；目前无法归因 | 列「待复现」，不作为已确认 bug；见 §5 |
| S8 | 识曲/助眠/关于/侧栏未在录屏中打开 | 仅模拟器 r102 截图 + 源码走查；`sleep/sidebar.png`、`system/about.png`、`recognize.jpg` 对照基本对齐 | 不能据录屏判断实时体验/首点耗时 | 由 sleep-audit / 真机走查补；本报告不重复定性 |

---

## 4 已对齐、不必动（避免误改）

| 项 | 证据 |
|---|---|
| 5 Tab（发现/收藏/识曲/下载/设置）+ 顺序 + 选中胶囊/仅选中显字 | 录屏 4s/156s/172s/6s/182s；旧 `discover.jpg`；`v3-UI-ALIGN-INVENTORY.md` K01 |
| 发现模块顺序：Banner→歌手大全→最近播放→最新单曲→酷我热歌→网易热歌→B站→歌单广场（缺「我的歌单」随 IMP，已点名） | 录屏 4s→260s；旧 `DiscoverView.swift:44-...`；K02 |
| 发现页大标题 34 + 搜索胶囊含「四家一起找」+ 无侧栏入口（☰ 在左、助眠在月亮/侧栏——月亮按老板要求移除，助眠只留侧栏） | `ev_home_1339.png`；旧 `discover.jpg`；注意：月亮移除是已点名决定，不在本报告反对 |
| 播放页封面态/歌词态结构：深色沉浸、28/20 标题歌手、四事实胶囊、四快捷（已收藏/下载/歌词/音源）、4pt 进度带+拖动预览、模式/队列、双击封面看歌词提示；歌词居中/当前粗白/其他灰、慢一点-归零-快一点、偏移/字号 | 录屏 158s；`simulator-r102/player-cover.png`、`player-lyrics.png`；旧 `player-cover.jpg`、`player-lyrics.jpg` |
| P6 点行自动开播放页（旧版 A 已拍板） | 录屏 162.0s 点行亮带 → 164.0s 播放页底部升起；`FavoritesScreen.swift:173-178` + `RootShellView` onSelect；无需再改 |
| 收藏页：大标题「我的收藏」+ 96 渐变心形头图 +「我喜欢的音乐」+「N 首 · 收藏即得」+ 播放全部/随机/定位 + 搜索 + 滚动记忆 + 定位高亮/Toast | 录屏 156s；`FavoritesScreen.swift:57-118, 169-199`；旧 `favorites.jpg` |
| 收藏/最近行基础尺寸：16pt 页边距 + 52 封面 + 72 最小行高与旧版一致（**「列表变窄」不成立**；显窄来自长平台胶囊，见 Top 2） | 旧 `Tokens.swift:40,59`、`Components.swift:190-193`；v3 `SongRow.swift:69,97,115`、`FavoritesScreen.swift:179`；`VisualPolicies.swift:228-233` |
| 下载页头部：96 渐变头图 +「我的下载」+「N 首 · 时长 · 体积」+ 播放全部/随机 + 歌手胶囊条 + 本地搜索 + 未解决清单入口 + 编辑多选/滑动删除/确认 | 录屏 6s/8–13s；`DownloadRow.swift:293-576`；旧 `downloads.jpg` |
| 下载页：保存位置可点、编辑/多选/删除确认、未解决清单、文件状态点 5 态、失败态/重试、导入页从 App 目录导入列表、存储自检入口 | 录屏 6s/12s/28s/30s；`DownloadsScreen.swift:85-183`；`DownloadRow.swift:215-247`；导入失败本身由 import-audit 查 |
| 设置 11 组顺序与内容、外观三档、歌词字号三档、心动熟悉度滑杆、缓存数量步进、清空类系统确认（v3 比旧版更好：旧版数据清空无确认）、歌单组说明行（IM P 未做已点名） | 录屏 182–217s；`SettingsSection*.swift`；旧 `SettingsView.swift:40-240` |
| 识曲空态：大标题 34、右上「听 12 秒」、舞台、提示、「第一次用」、最近识过；三拍舞台/触觉已移植 | 录屏 170–173s；`simulator-r102/recognize/*`；旧 `recognize.jpg` |
| 开屏三拍 + 图标/启动屏/纸墨朱砂 + 播放页/列表字体层级（旧 SongRow 也是 17 regular，**列表歌名常规字重本身没错**；只有发现页榜单行旧版是 medium，见 Top 5） | `simulator-r102/launch/splash.png`；旧 `Tokens.swift:136-140`、`Components.swift:142`；`DiscoverView.swift:951` |
| 清空歌词缓存/数据确认弹窗、危险色、Toast、定位高亮、Tab 保活、MiniPlayer 4 键+底部进度线 | 录屏 204s；`SearchScreen.swift:49`；`RootShellView.swift:306+`；`ev_home_1339.png` |

---

## 5 证据不足 / 需真机确认（不要写死结论）

1. **下载列表首行上方珊瑚色细线**（录屏 6.0–6.6s、12.0–12.7s；`work/m8-6-shots/pm/crop_t006.0_row.png`、`dl_12.0.png`）：5.4s/7.0s/11.4s 无；`RowButton` 亮带是 18% 主文字色块，不是 accent 线；`List` 无 accent 分隔线设置。可能是 iOS 26 List 分区分隔线/行焦点/删除动画残留，**无法从源码归因**；需真机复现（进入下载页、滑一下、删一行）并抓 `List` 相邻元素。**推断**：非产品设计意图，若是系统分隔线可忽略；若是行高亮残留则与已点名「点击反馈」一并修。
2. **搜索无联想的根因**（已点名，仅给线索不立项）：`Search/SearchModel.swift:169-173` 仅在 `phase.showsOutcome`（results/empty/failed）时切 `.typing`；首次进入 `phase == .idle`，输入后仍停在 `.idle`，`SearchScreen.swift:76-80` 于是继续渲染 `idleContent`（历史），`suggestions` 虽被拉取但 `typingContent` 永不出现——录屏 228–256s 与 `ev_search_typed_1415.png` 均吻合；「输入完按『搜索』」提示同样不出现。**推断（代码路径明确）**；修时同时让 `phase = .typing` 在 idle 也生效，并注意 `SearchFocusUITests`。
3. **搜索提交后键盘行为**：`SearchFocusUITests` 是否明确要求提交后保持焦点需先读测试；旧版「点按钮」收起、键盘回车未显式收（`SearchTabView.swift:228`）。若测试要求保持焦点，应改测试预期而不是保留坏体验。**推断**：无障碍/连续改词不是保留键盘的充分理由。
4. **收藏/最近「列表宽度」**：素材不支持「行变窄」（旧/新均 16pt 边距 + 52 封面 + 72 行高）；真正差异是平台胶囊长名 + 行内间距 12（旧 8）+ 行尾三件套固定宽。若老板指的是「整行内容占屏比例」，需同一台机同屏并排截图再量；**当前结论：先改平台胶囊，不要动边距/封面**。
5. **「最新单曲」播放三角/模糊底**：旧版有，v3 无；是否属于老板想要的「观感」需拍板（纯色面板在深色下更干净，但少了旧版层次）。**不阻断**。
6. **助眠/侧栏/关于/设置深层（播放诊断/导出诊断）**：录屏未打开，仅静态截图与源码；助眠首点耗时（已点名）本报告未测；导出诊断/关于页在 `simulator-r102/system/about.png` 看起来对齐，但「已导出到… diagnostics-…json」文案是导出后才出现，未走流程。
7. **搜索状态行失败态**：v3 `FailureCopy.platformStatus` 具体文案未展开，只确认 statusText 追加了「合并/去重」；若失败时整行过长可能换行/截断，需真机断网确认。
8. **歌单广场/网易歌单**：录屏只到 3 列卡与酷我/网易来源 chips，未点进歌单详情；`NeteasePlaylistView` 的「10 首 · 网易歌单」对齐度只由源码推断，未真机确认。
9. **下载页「未解决清单 1」在 0 首时仍显示**（14s/16s）：无列表内容可核，无法判断是真有 1 条未解决记录还是计数残留；归 import/writeback 审计，不在此下结论。

---

## 6 给其他审计的交叉线索（不重复立项）

- **无封面（cover-audit）**：本录屏中缺封面的曲目集中在「你比从前快乐 / 晴天（Lucky小爱/舟子）/ 海屿你」等；发现页/收藏/播放页/下载/mini 同时缺，怀疑是曲目级 `coverURL` 空 + 无兜底，不是单页问题；另酷我榜单行不是「缺图」而是「无槽」（见 Top 5），两者别混。
- **列表宽窄/词条截断（list-audit）**：主因是平台胶囊长名（Top 2）；次因是 网易榜行 `加木 ·...` 这类「专辑为空/极短仍拼 ` · `」——`SongRow.subtitle`（`:217-223`）在 album 非空但被截时留下悬空 `·`，可考虑截断时优先保歌手、或短名+省略号策略。
- **导入（import-audit）**：选择文件→返回后列表未增（录屏 149–153s）；同时注意空态无导入入口（Top 3）与「从 App 目录导入」的「导入所选」按钮禁用态对比度极低（30s 帧）——这是独立于失败原因的可发现性/可读性问题。
- **歌单导入（playlist-import-audit）**：设置页「导入歌单 / 歌单导入功能上线后可用」与老板点名一致；未发现额外问题。
- **助眠（sleep-audit）**：录屏未进助眠；仅确认发现页月亮（已点名移除）与侧栏助眠卡「84 种环境音 · 定时淡出」文案/圆角差异（S4）。
- **收藏按钮太大（fav/layout）**：已点名；另外行亮带不盖爱心（已点名）与 Top 2 的长胶囊叠加，会让 156s 那种单曲行显得「右边一坨、左边截断」，建议一起改。

---

## 7 需老板拍板（按影响排序）

1. **搜索提交后键盘**：A 对齐旧版，提交即收（推荐）；B 保留键盘方便连改（代价：首屏只见 1.5 行结果，且要改 `SearchFocusUITests`）。
2. **B 站榜模块行右侧**：A 旧版播放三角；B 保留「万热」热度（信息更多，但三榜不统一）；C 三角+热度都放（最挤，需缩字号）。
3. **下载页导入入口位置**：A 只恢复空态主按钮（对齐旧版，推荐）；B 非空态头部也加可见「导入」；C 保持只在「⋯」（当前，不推荐）。
4. **写回流程**：A 保留 v3「先编辑多选 → ⋯ → 写回所选」，但编辑底栏加「写回(N)」（推荐）；B 恢复旧版「⋯ 菜单常显写回全部…」；C 不动。
5. **下载行信息布局**：A 右列两行（旧版，推荐）；B 保留下方状态行（当前）。同时定「已完成」行是否去掉「下载完成 · 」。
6. **平台胶囊**：A 短名 QQ/网易/酷我/酷狗（旧版，推荐）；B 全称（需另调行宽/移胶囊，代价大）。
7. **「最新单曲」卡片**：A 恢复模糊封面底 + 播放三角 + 3 头像（旧版，推荐）；B 保留纯色面板，只补播放三角/头像。

---

## 8 关键引用

**旧版**：`ios/JZMusicHelper/Views/{DiscoverView,Components,SearchTabView,DownloadsTabView,NeteaseChartSongsView,ArtistDetailView,SettingsView,Tokens}.swift`、`Models/Song.swift`、`Services/{DownloadLocation,ArtistPaging,SongListFilter}.swift`；截图 `docs/dev/ui-align-research/shots/old-2.4.229/{discover,search,favorites,downloads,player-cover,player-lyrics,playlist-detail,sidebar,settings-top}.jpg`、`evidence/2.4.227/shots/{03-scroll-tab-discover,05-search-results}.png`。
**v3**：`ios-v3/Packages/JZMusicUI/Sources/JZFeatures/{Search/SearchHeader,Search/SearchModel,Search/SearchResultRow,Search/SearchHistoryChips,Search/SearchScreen,Library/SongRow,Library/FavoritesScreen,Library/RecentPlaysScreen,Download/DownloadRow,Download/DownloadsScreen,Download/DownloadPanel,Discover/Home/DiscoverCards,Discover/Home/DiscoverHomeSections,Discover/Home/DiscoverBilibiliSection,Discover/Home/DiscoverScreen,Discover/Shared/DiscoverListScaffold,Discover/Detail/ArtistDetailScreen,Player/CoverPane,Settings/SettingsSectionPlayback,Settings/SettingsScreen}.swift`；`JZCoreKit/Sources/JZCore/{ShareText,Polices/DiscoverPolicies,Polices/VisualPolicies}.swift`、`JZMusicAdapters/Sources/JZAudio/DownloadFileWriter.swift`；截图 `evidence/v3-UI-S2/simulator-r102/{player-cover,player-lyrics,sleep/sidebar,system/about,launch/splash,discover/dark-s2}.png`。
**抽帧**：`work/m8-6-shots/pm/`（`ev_*.png/jpg` 关键帧；`f*.png` 1s/0.5s 抽帧；`crop_*.png` 局部放大；`_scripts/` 抽帧/裁剪脚本）。
**只读遵守**：未改 `ios/`、`ios-v3/`、tests、计划/需求文档；未构建；未操作手机；未改其他审计的 5 个文件；仅写 `work/m8-6-pm-audit.md` 与 `work/m8-6-shots/pm/`。
