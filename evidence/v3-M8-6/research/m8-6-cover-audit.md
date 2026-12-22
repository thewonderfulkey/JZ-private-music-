# M8.6 封面审计（只读调研）

> 范围：`D:\Projects\Private_music`，分支 `v3/m5-library`。只读旧版 `ios/JZMusicHelper`、新版 `ios-v3/`、现有真机快照/录屏/旧截图；不改产品代码、不构建、不碰手机。本文件是唯一写入。
> 取证：2026-12-21 12:39–12:44 的群录屏 `.tmp_m8_6/feedback_1221.mp4`（303s，540×1168）与 `work/m8-r2-manual/`、`work/m7-s2-recovery/`、`evidence/v3-M6/` 现有快照；只读网络测量 3 次（见 §1.3），无 403/429，已停止。
> 标注：**observed**=我直接读到/看到；**derived**=由代码或数据推算；**inferred**=推断，待补齐证据。

---

## 0. 结论（先看）

1. **《你比从前快乐》（吴宗宪）是“URL 为空”**（observed/derived）。它是网易云搜索结果：`NeteaseSearchParser` 把 `coverURL` 硬编码为 `nil`（`NeteaseSearchParser.swift:29`），而网易搜索接口本身不回 `picUrl`（只回 `album.picId`；旧版要再打 `/api/song/detail` 补封面）。随后收藏/最近/下载都只存/复制这个 `DisplayedTrack` 快照，播放页/MiniPlayer/下载行也只读它 → 全链路永久占位。旧版有 `fillCovers` + `CoverResolver` + 下载时补封面写旁车，所以旧版不这样。
2. **《两难》（加木）不是永久缺封面，是“重图首帧慢”**（observed）。录屏 `t262.0` 是加载中占位；`t264.0`、`t300.0` 已显示封面；`scan/timeline.json` 的帧差在 262.5–263.0 间跳变（约 1–2 秒）。12-21 14:20 只读测量：`al.picUrl` 存在，升级 https 后 `p1/p2.music.126.net` 均 200，但该图是 **2.47MB 的 1024×1024 PNG**（同页《伞》仅 74KB JPEG），且 URL 后缀写的是 `.jpg`。新版 `RemoteImage` 整包下载 + `UIImage(data:)` 全尺寸解码，`maxPixel` 实际未生效；加载期间只显示音符占位。
3. **酷我热歌榜：旧版有封面，新版是主动删掉的**（observed）。旧版榜单 `picURL=nil`，但行走 `SongArtwork → CoverImageCache → CoverResolver`（QQ→酷狗→网易→iTunes 严格匹配）兜底；旧截图 `work/m8-6-shots/old-2.4.229-home-charts.png` 三行均有真实封面。新版 `KuwoChartParser` 保持 nil，`DiscoverHomeChartRow` 仅在 `coverURL` 非空时才画封面（`DiscoverCards.swift:208-213`），且 M6 计划 D11 明确“酷我热歌接口无封面字段 → 行内不显示封面图、不新造 CoverResolver 搜索兜底链”（`docs/dev/v3-M6-plan.md:38`）——与 M6 设计判据里“行：官方 rank、封面 44–46”相冲突（`work/m6-design-criteria.md:272`）。这是**观感对旧版的倒退**，不是丢字段。
4. **最近播放/收藏/播放页/MiniPlayer 的其余缺图，是 1 的同型问题**（observed/derived）。快照 `work/m8-r2-manual/snap-dc-listloop.json`：下载列表为 `你比从前快乐(netease)`、`晴天(蓝心羽,kugou)`、`晴天(舟子,netease)`、`晴天(Lucky小爱,netease)`；录屏 `t006.0` 正是三首网易无图、酷狗《晴天（蓝心羽）》有图。最近卡 `t260.0` 的《你比从前快乐》《晴天（Lucky小爱）》无图，《海阔天空（Beyond）》有图；收藏页 `t158/t160`、播放页 `t158`、MiniPlayer 同因。
5. **此外还有结构性缺口**：新版**没有封面兜底引擎**（架构 §5.8 规划的 `CoverServing` 一直未落地）；**不支持本地封面路径**（`ImagePolicy.upgradedURLString` 只收 http(s)，导入写出的 `Download/Cover/*.jpg` 相对路径会被拒，故导入的内嵌封面在 UI 上是占位——推断，见 §3.3-R4）；**下载不写封面旁车、不提取内嵌封面**；`NowPlayingCenter` 另起 `URLSession.shared` 拉封面，绕开图片管线与缓存；`RemoteImage` 无下采样、无并发闸、无失败缓存。
6. **旧版解决了吗？** 基本解决（不是 100%）：旧版有“本地/旁车 → 源 picURL → QQ→酷狗→网易→iTunes→QQ baseTitle”五级兜底、坏链拉黑、URL 缓存、并发/解码闸、下载写封面临时文件；旧截图里酷我热歌/收藏/下载都有封面。但旧版仍偶发永久占位（`old-2.4.228-netease-chart.jpg` 的《愿与愁》#5、`old-2.4.227-search-results.jpg` 的《晴天》王俊凯），且代价是 100 行可放大成数百次外部搜索、坏链/串封面/内存崩溃等历史事故。
7. **方案一句话**：补上架构已规划的**唯一 `CoverServing`/`CoverResolver`**（不是再写第二套）：本地/旁车 → 已有 URL → 同平台 ID 精确补图（网易 `/api/song/detail` 批量）→ QQ→酷狗/iTunes 严格身份闸（每首最多 2 次外部查询）；**懒加载、只解析可见行、全局并发 2、成功缓存 30 天/失败缓存 24 小时**；视图统一走 `CoverImage`；**不把兜底结果回写 `DisplayedTrack`**，B 站行禁止搜索兜底（守住 FR-HOME-009）。
8. **必须老板拍板**：①是否允许为缺图歌曲发额外请求及上限；②酷我热歌是否恢复封面（要真封面/品牌占位/维持不显示）；③“宁缺毋滥”严格身份闸是否接受少量冷门歌继续占位；④兜底是否回写收藏/最近/下载记录；⑤是否内置默认封面/流派占位；⑥两难这类重图是否接受 1–2 秒占位，或允许加 CDN 缩略参数（需再 1 次只读验证）。

---

## 1. 证据与口径

### 1.1 录屏逐帧（observed）

| 帧 | 现象 | 说明 |
|---|---|---|
| `.tmp_m8_6/frames/t004.0.jpg` | 发现页最近播放三卡：第 1、3 张音符占位，第 2 张 Beyond 有图；MiniPlayer《你比从前快乐》占位 | 最近卡 1=《你比从前快乐》，3=《晴天（Lucky小爱）》；2=《海阔天空》 |
| `t260.0.jpg` | 同上，卡片下露出歌名：`你比从前快乐/吴宗宪`、`海阔天空/Beyond`、`晴天/Lucky小爱` | 直接对应 `snap-dc-listloop.json` 的最近/下载记录 |
| `t006.0.jpg` | 下载页：`晴天/Lucky小爱` 占位、`晴天/舟子` 占位、`晴天/蓝心羽` 有图；MiniPlayer《你比从前快乐》占位 | 三首《晴天》平台：后文快照确认前两首网易、蓝心羽酷狗 |
| `t012.0.jpg` | 下载页仅剩《你比从前快乐》且“文件丢失 · 重新下载”，仍占位 | 说明播放/下载记录来自同一空封面快照 |
| `t158.0.jpg` / `t160.0.jpg` | 播放页大封面占位；收藏页行占位 | 播放事实胶囊显示“网易云音乐 / MP3 320kbps”，与 `netease_157588` 一致 |
| `t262.0.jpg` | 网易热歌榜 01《两难》占位、02《伞》有图；酷我热歌榜三行**完全没有封面槽** | 酷我热歌行从 rank 直接开始 |
| `t264.0.jpg` / `t280.0.jpg` / `t300.0.jpg` | 《两难》已显示封面（同一张青绿色圆形图）；酷我热歌仍无封面槽 | 两难是加载中而非永久缺图；同页 02《伞》03《还是会想你》有图 |
| `t174.0.jpg`（sheet_4） | 发现页最近播放再次为 1、3 占位、第 2 张 Beyond 有图 | 与 `home.png`（13:39）一致 |

> 结论：老板报障的 4 个画面里，**《你比从前快乐》/最近卡/收藏/播放页/MiniPlayer 是永久空 URL**；**《两难》是首帧占位约 1–2 秒**；**酷我热歌是无封面槽（旧版有）**。

### 1.2 真机/既有快照证据（observed）

| 证据 | 内容 | 用途 |
|---|---|---|
| `work/m8-r2-manual/snap-dc-listloop.json`（及 `snap-dn-D*.json`） | 下载：`netease_157588 你比从前快乐/吴宗宪`、`netease_3465688742 晴天/Lucky小爱`、`netease_3443412579 晴天/舟子`、`kugou 晴天/蓝心羽`；近期：`晴天/Lucky小爱`、`你比从前快乐/吴宗宪`；收藏：`netease_157588`。快照条目均无 `coverURL` 字段 | 锁定“谁缺图 + 平台” |
| `work/m7-s2-recovery/state-after-play.json` | `search_history=["你比从前快乐"]`；`favorites` 1 条 `netease_157588`（album=吴尽的爱）；`favorites.raw_bytes=249`；`favorites` 项无 coverURL | 证明是搜索进入 + 收藏快照无封面 |
| `json 长度反证`（derived） | 按 `JSONFileStore` 的 `.sortedKeys`、默认日期编码、`FavoriteEntry{track,addedAt}` 复算：无 coverURL 的 `Favorites.json` = **249 B**；带任意 coverURL 至少约 269–299 B。真机 `raw_bytes=249` | 字节级证明：不是“有 URL 但加载失败”，是记录里根本没有 URL |
| `NeteaseSearchParser` fixture `Fixtures/Search/netease_search.json` | 搜索“晴天”的网易结果含 `晴天/Lucky小爱`（id 3465688742，278.961s）与 `晴天/舟子`（id 3443412579，252.76s），均只有 `album.picId`、无 `picUrl` | 与视频里两首《晴天》时长 04:39/04:13 逐秒一致 → 这两首就是网易搜索候选 |
| `KugouSearchParser.swift:21,37-45` | 酷狗 `union_cover` → `coverURL`（`{size}`→500、http→https） | 解释《晴天（蓝心羽）》为何有图（酷狗结果） |
| 旧版截图 `work/m8-6-shots/old-2.4.229-home-charts.png` | 旧版酷我热歌三行（慌啥子嘛/你有没有真的爱过我/山风山风等等我）均有封面；网易热歌也有 | 证明旧版酷我热歌**有**封面 |
| 旧版截图 `old-2.4.229-favorites.png`、`old-2.4.229-downloads.png` | 收藏 5 行、下载 4 行全部有图 | 旧版两处体验基线 |
| 旧版截图 `old-2.4.228-netease-chart.jpg`（实为 PNG） | 网易热歌整页：《两难》#3 有图；《愿与愁》#5 占位 | 旧版也有兜底失败样本；两难图片本身可加载 |
| 旧版截图 `old-2.4.227-search-results.jpg`（实为 PNG） | 搜索“晴天”：QQ/酷狗行有图；酷我《晴天》王俊凯占位 | 旧版搜索酷我也有占位（非 100%） |
| `docs/dev/SESSION-LESSONS.md:107` | 11-18 青花瓷/夜曲/凉凉：`rid_pic` 地址未验证写缓存，坏地址永久堵死后续兜底 | 历史 bug：坏 URL 不能进缓存 |
| `docs/dev/SESSION-LESSONS.md:230-240`、`:322` | 导入歌缺封面=缺专辑同源（匹配被拦）；v2.4.121 废酷我封面 API/删 rid_pic、iTunes 加地区、QQ 严格 24–25/25 | 历史根因与取舍 |
| `docs/dev/SESSION-LESSONS.md:107-112`、`CHANGELOG.md:947-978` | 封面解码并发导致 SIGKILL/崩溃；加 `CoverFetchGate=4`、`ImageDecodeGate=2`、禁止整图解码兜底 | 性能/并发红线 |

### 1.3 只读网络测量（2026-12-21 14:20–14:23，顺序、单发，无 403/429）

| # | 请求 | 结果 |
|---|---|---|
| 1 | `GET https://music.163.com/api/v3/playlist/detail?id=3778678&n=100`（手机 UA + Referer，只读 1 次） | HTTP 200，100 首；#1 `两 难` `al.picUrl=http://p1.music.126.net/Qvenb5t_hL37b7hRfscjaw==/109951169686160429.jpg`；#2 `伞` `http://p1.music.126.net/nl3_xgb3EkQ8E_PBPeKxSg==/109951172477768747.jpg`；#3 `还是会想你`、#4 `海屿你` 等均有 picUrl |
| 2 | `GET https://p1.music.126.net/Qvenb5t.../109951169686160429.jpg`（两难） | HTTP 200，**2,466,803 B**，魔数 `89 50 4e 47` = **PNG**（后缀是 .jpg），System.Drawing 读得 **1024×1024**、32bpp |
| 3 | `GET https://p2.music.126.net/Qvenb5t.../109951169686160429.jpg`；`GET https://p1.music.126.net/nl3_xgb.../109951172477768747.jpg`（伞对照） | 两难 p2 同样 200/2,466,803 B；伞 200/74,537 B（JPEG）。**两难图本身有效，p1/p2 都通** |

> 说明：已做 1 次接口 + 2 个图片主机的只读测量后停止，未继续测网易搜索/detail 或 CDN 缩略参数。`al.picUrl` 12-16 的 `evidence/v3-M6/device/discover/d12/cache-section-neteaseHot.json` 里是 `p2`，12-15 raw 是 `p1`；本次 API 也回 `p1`，说明 CDN 主机 p1/p2 会轮换，两主机均可服务。
> 历史对照：`evidence/v3-M6/device/discover/s2-source/neteaseHot-raw.json` 12-16 的《两 难》`al.picUrl` 同样是 p1；`old-2.4.228` 截图说明旧版也能加载这张图。

### 1.4 口径

- `observed`：帧、快照、字节数、HTTP 状态、源码行。
- `derived`：由源码/JSON 推算（如 Favorites.json 249 B、请求次数上限）。
- `inferred`：没有直接抓到的（如 12-21 设备当天的 Favorites/Downloads JSON、两难是下载慢还是解码慢、导入本地封面在 UI 的实际表现），均在 §3.4/§7 单列。

---

## 2. 旧版封面链路（`ios/JZMusicHelper`）

### 2.1 完整链路（observed）

**视图层唯一入口**
- `SongArtwork`（`Views/Components.swift:18-90`）：先查本地旁车 `DownloadManager.localCoverURL(for:)` → `CoverImageCache.image(forFile:)`；否则 `CoverImageCache.image(for: song)`；没有图一律 `paperElevated` + `music.note` 占位（`:82-89`）。`SongRow` 用 `SongArtwork`（`:137`），`DiscoverSongRow` 用 46pt `SongArtwork`（`Views/DiscoverView.swift:947`），`MiniPlayerBar` 用 40pt `SongArtwork`（`Views/MiniPlayerBar.swift:139`）。
- 非歌曲图（歌单/歌手/Banner/新歌卡）走 `RemoteArtwork` / `CoverImageCache.image(for: URL, maxPixel:)`（`Views/DiscoverCards.swift:12-51,40,85`；`Views/DiscoverView.swift:804` 新歌卡；`Views/DiscoverBanner.swift:75,142` Banner maxPixel）。
- 播放页：`NowPlayingView.loadCover` 调 `CoverImageCache.shared.image(for: song)`（`Views/NowPlayingView.swift:168,178-190`）；锁屏 `NowPlayingCenter` 也调同一入口（`Services/NowPlayingCenter.swift:229-234`）。

**解析层 `CoverImageCache.image(for: song)`（`Services/CoverImageCache.swift:333-368`）**
1. 下载旁车（`localCoverURL`）→ `image(forFile:)`；
2. `CoverResolver.coverURL(for:)`（`Services/CoverResolver.swift:63-69`）：`song.picURL` 非空且不是“酷狗旧图床坏图”（`isLegacyDeadCover`，`:284-288`：`imgessl/singerimg/softhead`）就直接用；
3. 图片加载失败 → `markDead(url, for: song)`（`:347-349`）→ 重新走 `coverURLIgnoringOriginal`（忽略原 picURL 的搜索链）→ 再失败再 `markDead`；
4. 最后直接重试原始 `song.picURL`（`:362-366`）；
5. 全部失败返回 nil → 占位。

**搜索兜底 `CoverResolver.resolveIgnoringPic`（`:79-137`，actor，`maxConcurrent=3`、`searchLimit=10`、单次 `NetTimeouts.cover=5s`）**
- 内存+`UserDefaults` URL 缓存 `cover_qq_cache`（上限 300，key=`歌名|歌手`，`:34,290-292,341-360`）；同 key 单飞 `inFlight`（`:82,133-136`）；信号量并发 3（`:51-58,364-381`）。
- 顺序：**QQ 严格匹配**（`:97-100,197-212`）→ **酷狗严格匹配**（拒歌手头像 URL：`singerimg/softhead/imgessl`，`:101-105,153-161,178-194`）→ **网易**（`:106-110,167-175`）→ **iTunes**（`:111-116`，`ITunesCover.fetch`：tw→hk 两地区，`ITunesCover.swift:77-85`；artwork 100→600、http→https，`:32-42`）→ **QQ 按 baseTitle**（剥 Live/DJ/慢速/伴奏等后缀，`:120-126,217-232`；规则在 `CoverFallbackRules.swift:21-75`）。
- 严格匹配：`NameMatch.titleEvidence` 必须 exact/contained；`versionClass(candidate) ⊆ versionClass(source)`；歌手匹配/宽松包含/歌名内歌手提示（`CoverResolver.swift:244-271`）。
- 坏 URL 黑名单：`cover_dead_urls_v1` + `cover_dead_at_v1`，按 `歌名|歌手` 记 URL，TTL 24h（`:44-50,297-337`）。**注意：只缓存成功；全链失败不写负缓存**（下个界面/下次进入会重跑整条搜索链）。

**图片下载/缓存（`CoverImageCache.swift`）**
- 内存 `NSCache` 120 张/40MB（`:34-35`）；磁盘 `Caches/cover-images/<md5(url)>.img`，上限 600 张，启动时按 mtime 修剪（`:27,39-47,386-424`）；同 URL 单飞（`:101-157`）。
- 下载闸 `CoverFetchGate` 上限 4（`:121-133,507-535`）；请求 UA 手机 + `Referer: https://music.qq.com/`（`:137-138`），超时 `NetTimeouts.media=15s`；HTTP 2xx + 解码成功才落缓存（`:139-148`）。
- 解码：`maxDisplayPixel=300`（`:169`）；优先 ImageIO `CGImageSourceCreateThumbnailAtIndex` 下采样（`:281-294,198-203`）；失败才走受 `ImageDecodeGate=2`（`:440-459`）保护、≤16MP 的 `shrinkFullImage`（`:215-278`）；Banner 1400（`BannerRules.maxPixel`）。
- 失败后用 400ms 再试一次（`:372-377`）。

**其他入口**
- 下载完成：`DownloadManager` 取 `working.picURL` 或 `CoverResolver.coverURLIgnoringOriginal` → 拉图 → 压到 600px 写 `Download/Cover/<base>.jpg` 旁车；失败则 `markDead`（`Services/DownloadManager.swift:1192-1219`）；重新对齐/补封面时同逻辑（`:3327-3349`）。旧 `SongArtwork` 优先读这个旁车，所以下载歌离线也有图。
- 导入：读内嵌封面写旁车；缺失时进补全队列用元数据匹配（`MetadataMatcher`/`SongMetadataEditor`，`Docs/SESSION-LESSONS:230-240,239`；历史 v2.4.57 的“Ref#rain”“飞翔吧！少年”及 v2.4.64 同步内置封面）。旧版另在合并重复后 `upgradeCoversToAlbum` 回写收藏封面（`Models/LibraryStore.swift:420-439`）。
- 识曲/识曲历史：结果也是 `DisplayedTrack`/`Song`，行与播放页同样走 `SongArtwork`/`CoverImageCache`；旧版没有单独的识曲封面链。

### 2.2 旧版各场景策略

| 场景 | 字段/源 | 兜底 | 离线 |
|---|---|---|---|
| 酷我热歌榜 | `KuwoChart.song` 故意 `picURL=nil`（`Services/KuwoChart.swift:148`） | 每行走 `CoverResolver`（QQ→酷狗→网易→iTunes→baseTitle）；旧截图三行均有图 | 之前加载过则磁盘缓存；否则占位 |
| 网易热歌榜 | `NeteaseDiscover.song(fromTrack:)` 取 `album.picUrl`（`Services/NeteaseDiscover.swift:182-197`） | `picURL` 空 → `CoverResolver` 搜索链；旧截图《愿与愁》仍占位 | 同上 |
| 最新单曲 | `KuwoPlaylist` `picURL=nil`（`Services/KuwoPlaylist.swift:316`） | 新歌卡 `CoverImageCache.image(for: release.song)` → 搜索链 | 同上 |
| 歌单/广场/歌手 | 酷我 `img/img1`、`pic300/pic` 或 `pic`/`albumpic`（`KuwoPlaylist.swift`、`KuwoArtist.swift:253,287-299,338-366`） | `RemoteArtwork` 直接加载 + 图片缓存；空则占位 | 磁盘缓存 |
| 收藏/最近 | 存 `Song` 快照（含 `picURL`，可空） | 行 `SongArtwork` 本地旁车→源 picURL→搜索链；收藏合并后还会后台 `upgradeCoversToAlbum`（`LibraryStore.swift:420-439`） | 旁车优先；否则缓存/占位 |
| 搜索 | QQ `albummid` 拼 `y.gtimg.cn`（`SearchAdapters.swift:159-177`）；酷狗 `union_cover`（`:537-545`）；网易搜索后 `fillCovers` 批量 `/api/song/detail?ids=`（`:324-351`）；酷我 `picURL=nil`（`:508-509`） | 酷我行靠 `CoverResolver`；旧截图酷我《晴天》仍占位 | 行图缓存 |
| 下载/导入 | 下载时补封面写旁车；导入读内嵌/旁车，缺失进补全队列 | 同 `CoverResolver`；`DownloadManager` 写 `Download/Cover` 旁车 | 旁车离线可见 |
| 播放页/MiniPlayer/锁屏 | `CoverImageCache.image(for:)` 同一入口 | 同一兜底链；切歌清旧图、失败 400ms 重试、直连 picURL（`CHANGELOG.md:805-831`） | 旁车/缓存；否则占位 |

### 2.3 旧版是否解决？历史 bug 与教训

**解决的**：酷我热歌/网易热歌/收藏/最近/搜索/下载/播放页/锁屏共用一套 `CoverImageCache + CoverResolver`，绝大多数有真实封面；下载/导入有本地旁车，离线可见。旧截图 `old-2.4.229-*` 可证。

**没完全解决**：旧版也会永久占位（《愿与愁》#5、酷我搜索《晴天》王俊凯）；坏源/无匹配/版本不匹配就空着；iTunes 要 tw/hk 两地区才有效（`SESSION-LESSONS:322`）。

**历史事故/教训（均与本次设计直接相关）**：
1. **坏地址被缓存 → 后续兜底永远不试**（11-18 青花瓷/夜曲/凉凉，`SESSION-LESSONS:107`）：改法是“加载失败 → markDead + 清缓存 → 降级”。新版必须保留“失败 URL 拉黑/负缓存”，但只在验证失败后，不能把未验证 URL 写进缓存。
2. **酷我封面 API 不可靠**（v2.4.121，`SESSION-LESSONS:322`）：酷我搜索/歌单不再吃其 pic，删掉 `rid_pic`；酷狗 `singerimg/softhead` 判坏图；iTunes 加 `country=tw/hk`；QQ 严格匹配 24–25/25（仅《阿刁》因 QQ 只有 Live 落空）。→ 新版**不要复活酷我 pic/rid_pic**；候选必须拒歌手头像/旧图床。
3. **封面解码并发导致 SIGKILL/崩溃**（v2.4.193/194/197，`CHANGELOG.md:990-1127`；`SESSION-LESSONS:99`）：加 `ImageDecodeGate=2`、`CoverFetchGate=4`、禁止全尺寸兜底解码；封面缓存 actor/加锁。→ 新版 `RemoteImageLoaderLive` 有 actor+单飞，但**无全局并发闸、无解码闸**；需要补。
4. **300px 解码把 Banner 糊了**（`CHANGELOG.md:232`）：尺寸必须按用途传 `maxPixel`（Banner 1400、行 300、播放页大图另算），不能全 App 一个值。
5. **切歌不换封面/失败后不恢复**（`CHANGELOG.md:805-831`）：换歌清旧图；失败 400ms 重试一次 + 最终直连 `picURL`；封面 key 要带歌 id/coverRevision。
6. **B 站《雨爱》封面/歌名被解析结果改掉（3 次）**（`CHANGELOG.md:461-485`、`SESSION-LESSONS:464,507`）：展示身份取榜单行，解析只取流；`FR-HOME-009`。→ 任何封面兜底**绝不能**回写 `DisplayedTrack` 或使用 seed 的 cover；B 站行最稳的是只认行内 `mv_cover`。
7. **导入歌缺封面与缺专辑同源**（`SESSION-LESSONS:230-240`）：不是“专辑推断”能补，是候选身份匹配被拦；手动填专辑收益极小（0.05 分）。→ 不要用“专辑推断”造封面；要走严格身份匹配/明确 fallback。
8. **旧版全链失败的负缓存缺失**：`CoverResolver` 只存成功；全空时下次进入仍会重跑 QQ→酷狗→网易→iTunes→baseTitle。→ 新版必须加负缓存/退避，否则更糟。
9. **预算教训**：旧版每首最多 5 次外部搜索、并发 3、5s/次；100 行酷我榜理论可放大到数百请求，这就是 M6 D11 拒绝兜底链的理由（`v3-M6-plan.md:38`）。新版必须用“懒加载 + 每首 ≤2 次 + 可见行 + 负缓存”替代旧版“全量兜底”。
10. **`CoverFallbackRules` 剥版本后缀**（Live/DJ/伴奏）可能给 Live 配 Studio 封面，违反“宁缺毋滥”。新版建议不剥版本，直接 `IdentityEngine.verdict` 判不同版本为不同。

---

## 3. 新版现状、管线语义与根因

### 3.1 页面/字段现状（observed）

| 页面/位置 | 封面来源 | 现状 |
|---|---|---|
| 发现页 Banner | `BannerItem.image`（`BannerParser.swift:30`） | 有图；`RemoteImage(maxPixel: BannerRules.maxPixel)` |
| 歌手大全/歌手页 | `ArtistSummary.avatarURL`（`KuwoArtistParser.swift:32`） | 有头像；`RemoteImage` |
| 歌单广场/歌单详情/网易歌单 | `PlaylistSummary.coverURL`/`PlaylistDetail.coverURL`（`KuwoPlaylistParser.swift:54,100`；`NeteaseDiscoverParser.swift:73,133`） | 有图 |
| 最新单曲 | `DiscoverRelease.track.coverURL`，取酷我 `pic`（`DiscoverParsingSupport.swift:205-213`） | 有图（`t262` 可见） |
| 网易热歌榜 | `NeteaseDiscoverParser.track` 取 `album.picUrl`，`ImagePolicy.upgradedURLString`（`:162-177`） | 有 URL；`两难` 慢加载（见 R2） |
| 酷我热歌榜 | `KuwoChartParser` 固定 `coverURL: nil`（`:10,40`） | **无封面槽**（见 R3） |
| B 站榜 | `BiliChartParser` 只取 `mv_cover`（`:108-111`） | 有图；`t266/t280` 可见 |
| 最近播放卡/整页 | `LibraryStore.recentTracks` 快照（`LibraryStore.swift:162-171`）；卡片 `track.coverURL`（`DiscoverCards.swift:119`） | 空 URL 则永久占位（见 R1） |
| 收藏页 | `FavoriteEntry.track.coverURL`（`LibraryModels.swift:5-15`）；`SongRow`（`FavoritesScreen.swift:169-188`） | 同上 |
| 搜索/搜索历史 | `SearchCandidate.coverURL`；QQ 有、酷狗有、**网易 nil、酷我 nil**（见 §3.2） | 搜索列表/收藏/播放/下载同源受影响 |
| 播放页/MiniPlayer/Backdrop/锁屏 | `player.current?.coverURL`（`CoverPane.swift:88`；`MiniPlayerBar.swift:123`；`PlaybackEngine.swift:364`；`NowPlayingCenter.swift:79-97`） | 空 URL 则占位；锁屏另走 `URLSession.shared`（见 R5） |
| 下载页/下载面板 | `DownloadRow` 读 `item.track.coverURL`（`DownloadRow.swift:113-123`）；记录由 `DownloadModels` 复制 `track.coverURL`（`:18,121`） | 下载时若源 nil，永久占位；不写旁车/不提内嵌图 |
| 导入/本地库 | 导入时仅当文件有内嵌封面才写旁车，`coverURL=相对路径`（`ImportEngine.swift:225-240`）；自动匹配可能合并 `matched.coverURL`（`MetadataOverrides.swift:54-66`；`MetadataMatchingLive.swift:16-33`） | 本地路径不被 `RemoteImage` 接受（见 R4） |
| 识曲结果/历史 | `DisplayedTrack.coverURL`（`RecognizeResultCard.swift:18,54`；`RecognizeVersionRow.swift:69`） | 同搜索；网易/酷我候选 nil |

### 3.2 新版图片管线语义（observed）

- `ImagePolicy`（`JZCore/Policies/ImagePolicies.swift`）：
  - `upgradedURLString`：trim、无空白；**只接受 http/https**、须有 host；`http→https`；`img1.kwcdn.kuwo.cn→img1.kuwo.cn`（`:48-64`）。**拒绝 `file:`/相对路径/非 http**（单测 `ImagePolicyTests.testUpgradedURLStringRejectsEmptyAndNonHTTP` 钉住）。
  - `maxBytes=6_000_000`（`:21`）；缓存键 `MD5(url)`（`:66-69`）；魔数校验 JPEG/PNG/GIF/BMP/WebP/HEIC（`:73-88`）；`isCacheable = ≤6MB 且魔数合法`（`:90-93`）。
- `RemoteImageLoaderLive`（`JZMusicAdapters/Sources/JZPlatform/RemoteImageLoaderLive.swift`）：内存 LRU 120 条（`ImagePolicy.memoryCountLimit`）、磁盘 `Caches/Images/<md5>` 上限 300（`:156-192`）、同 URL 单飞（`:42-50`）、`TimeBudget.image=10s`（`:69`；`Time.swift:40`）、非 2xx/非图片/超 6MB → `.failed`；**失败不缓存**（`:115-128`；`inFlight` defer 清）；无全局并发闸；无 `maxPixel` 下采样（参数只进签名，注释说解码留给展示层，`:29-32`）。
- `RemoteImage`（`JZMusicUI/Sources/JZUI/RemoteImage.swift`）：`urlString` 经 `ImagePolicy.upgradedURLString` 归一化；未注入 loader / 空 URL / 非 http → `.idle` 显示占位；加载中/失败也显示占位（`Palette.surface + music.note`，`:74-84`）；成功后 `UIImage(data:)` 全尺寸解码（`:103-105`）；`.task(id: urlString)` 每次出现触发加载；失败不重试、无回调；忽略 `maxPixel`。
- `RemoteImage` 之外的封面网络路径：`NowPlayingCenter` 用 `URLSession.shared` 直接拉 `artworkURL`（`NowPlayingCenter.swift:79-97`），不经过 `RemoteImageLoaderLive`/`ImagePolicy`，会形成第二缓存（`Cache.db`）和重复请求；`artworkURL = URL(string: item.coverURL)`（`PlaybackEngine.swift:364`）。
- v3 **不存在** `CoverResolver`/`CoverImageCache`/`CoverServing`；`work/m6-v3-context.md:182` 已登记“全 v3 无 CoverEngine/CoverServing”；`v3-M6-plan.md:38` D11 明确“不新造 CoverResolver 搜索兜底链”。

### 3.3 根因逐项

**R1（永久空 URL）：网易搜索候选 `coverURL=nil` → 快照 nil → 全链路占位。**
- `NeteaseSearchParser.parse` 固定 `coverURL: nil`（`NeteaseSearchParser.swift:29`）；网易 `/api/search/get` 响应只有 `album.picId`、无 `picUrl`（fixture `Fixtures/Search/netease_search.json`；旧文档 `docs/ios/IOS-MEDIA-PIPELINE.md:67`：“网易搜索只回 id，封面再打一次 `/api/song/detail`（20 首一次）”）。旧版 `NeteaseSearchAdapter.fillCovers` 正是补这一刀（`SearchAdapters.swift:324-351`）。
- `SearchCandidate.displayedTrack` 原样带 nil（`SearchModels.swift:51-55`）；`SearchMerge` 保留（`SearchEngine.swift:48-59`）；`SearchResultRow` → `SongRow` 读 `track.coverURL`（`SearchResultRow.swift:24-31`；`SongRow.swift:112-129`）。
- 收藏：`favorites()` 存 `FavoriteEntry`，`upsertFavorite` 原样存（`LibraryStore.swift:114-118`；`LibraryModels.swift:79-85`）→ 之后 `FavoritesScreen` 行读快照（`FavoritesScreen.swift:172-178`）。
- 最近：`RecentPlayRecorder.handle` 把 `state.currentItem` 原样 `recordPlay`（`RecentPlayRecorder.swift:29-35`；`LibraryStore.swift:162-166`）→ 发现最近卡/整页读同一快照。
- 播放页/MiniPlayer：`CoverPane` 读 `model.current?.coverURL`（`CoverPane.swift:88`）；`MiniPlayerBar` 读 `track.coverURL`（`MiniPlayerBar.swift:123`）。
- 下载：`enqueue(track)` 存 `DisplayedTrack`；落盘 `picURL: item.track.coverURL`（`DownloadModels.swift:18`）；`DownloadRow` 只读 `item.track.coverURL`（`DownloadRow.swift:113-123`）；`DownloadEngine` 无任何封面补抓/旁车写入（全文件无 cover 字段）。
- **证据闭环**：
  - `work/m7-s2-recovery/state-after-play.json`：搜索历史 `你比从前快乐`；收藏 `netease_157588`；`Favorites.json` 249B（无 coverURL 的精确长度）。
  - `work/m8-r2-manual/snap-dc-listloop.json`：下载四首平台为 网易、**酷狗**、网易、网易；视频 `t006.0` 正是网易两首《晴天》+《你比从前快乐》占位、酷狗《蓝心羽》有图。
  - 网易搜索 fixture 的 `晴天/Lucky小爱`(4:39) 与 `晴天/舟子`(4:13) 与视频时长逐秒一致。
  - 故《你比从前快乐》《晴天 Lucky小爱/舟子》是 **URL 为空**，不是 URL 取错、不是图片 404、不是解码失败。

**R2（《两难》首帧占位）：重图 + 整图解码 + 占位无区分。**
- API 有 `al.picUrl`；解析升级 https（`NeteaseDiscoverParser.swift:165`）；`DiscoverCards` 只要 `coverURL` 非空就渲染 `RemoteImage`（`DiscoverCards.swift:208-213`）。
- 图片实测：2,466,803 B、1024×1024 PNG、后缀 `.jpg`；对照《伞》74,537 B JPEG（约 1/33）。
- 录屏：`t262.0` 占位；`timeline.json` 262.5 diff=0.0678、263.0 diff=0.0101（封面出现）；`t264.0` 已显示；`t280/t300` 仍在。**不是永久缺图**。
- 管线原因（derived）：`RemoteImage` 收到 Data 后 `UIImage(data:)` 全尺寸解码（`RemoteImage.swift:103-105`），`maxPixel` 未用；`RemoteImageLoaderLive` 只缓存原图字节（`:115-128`），`ImagePolicy.defaultMaxPixel=1200` 对 1024 图不缩小；加载期间只有音符占位；若用户快速滑走，`.task` 取消但 loader 的非结构化 `Task` 继续跑（`:45-50`），回来时若未完成仍占位。
- 归因限制：无法区分“2.47MB 下载慢”与“解码/主线程慢”的占比（未打点）；但网络实测 2.47MB 与帧差 1–2s 支持“首屏下载耗时为主”的推断（inferred）。

**R3（酷我热歌无封面槽）：D11 主动不做，与旧版/设计判据冲突。**
- `KuwoChartParser` `coverURL: nil`（`:10,40`）；`DiscoverHomeChartRow` 仅当 `track.coverURL` 非空才显示 44pt 图（`DiscoverCards.swift:208-213`）；`DiscoverHomeChartSection` 用 `DiscoverPagedRows`（`DiscoverHomeSections.swift:256-260`）。
- 旧版：`KuwoChart` 同样 nil，但 `DiscoverSongRow` 用 `SongArtwork`→`CoverResolver` 搜真实封面；旧截图有图。旧版 D11 的替代物不存在。
- 设计判据原本要求酷我热歌行“封面 44–46”（`work/m6-design-criteria.md:272`）；D11 以“请求预算”为由改成不显示（`v3-M6-plan.md:38`），并登记缺口。老板 12-21 报障说明这个取舍不可接受（至少需要重新拍板）。

**R4（本地/下载/导入封面不进 UI）**：
- 导入：`ImportEngine` 有内嵌封面则写 `Download/Cover/<base>.jpg`，`coverURL` 就是该**相对路径**（`ImportEngine.swift:225-240`；`LocalLibraryPolicies.swift:86-87`；`DownloadFileWriter.write` 返回 path，`:62-73`）。`README` 的 `LocalLibrary.swift:147-152` 也按非 http 路径读旁车。
- 但 UI 所有歌曲封面都走 `RemoteImage`，`ImagePolicy.upgradedURLString` 只接受 http/https（`ImagePolicies.swift:48-64`；单测 `ImagePolicyTests.swift:62`）→ **本地旁车路径直接显示占位**（inferred，代码确定；视频里导入后下载页为空，未直接看到导入歌行）。
- 下载：`DownloadEngine` 不拉封面、不写旁车、不提取内嵌封面；`DownloadRow` 只读 `item.track.coverURL`。故下载时源 nil 的歌（网易）永远占位；即使文件内嵌封面或有 `fileFacts.hasCover`，UI 也不读。旧版 `DownloadManager` 是会补封面写 `Download/Cover` 的（`DownloadManager.swift:1192-1219,3327-3349`）。

**R5（锁屏旁路）**：`PlaybackEngine.pushNowPlaying` 把 `item.coverURL` 转 `URL` 给 `NowPlayingCenter`；`NowPlayingCenter` 直接 `URLSession.shared.data`（`NowPlayingCenter.swift:79-97`），不经图片管线/缓存/大小闸；nil 时锁屏无图；非 nil 时与 `RemoteImage` 可能各拉一份（`Cache.db` 又出现，M6 已登记过）。

**R6（性能/失败处理缺口）**：`RemoteImage` 无下采样；`RemoteImageLoaderLive` 无并发闸；失败不缓存（每次行重新出现都重新请求）；`CoverImage` 不存在，无法在加载失败后通知 resolver 降级到下一源。对比旧版 `CoverFetchGate=4`、`ImageDecodeGate=2`、`markDead`、400ms 重试。

### 3.4 未确认（与结论边界）

1. 12-21 当天设备的 `Data/Favorites.json`、`Data/RecentPlays.json`、`Data/Downloads.json`、`Library/Caches/Discover/section-neteaseHot.json` **未抓到**；本报告用 12-19 快照 + 视频 + 12-16 缓存 + 代码推导。建议实施前用一次设备只读取证补上（见 §5.5）。
2. `两难` 首帧 1–2 秒中“下载”与“解码/渲染”各占多少，未打点；仅从 2.47MB 体积和帧差推断下载为主。
3. 网易 `/api/song/detail?ids=` 今日是否可用（旧版 12-11 实测可用；本次未测，遵守请求预算）；实施前需 1 次只读核对。
4. 网易 CDN `?param=WxH` 缩略是否有效、是否影响图片身份（未测；不再发请求）。
5. 视频里导入流程未落到下载列表（下载页为空，另有 import 问题在查），故“导入内嵌封面 UI 占位”是代码推断，未在真机画面直接验证。
6. 《海阔天空（Beyond）》的封面来源（QQ/酷狗搜索/本地）未追；只确认它有图。
7. 旧截图《愿与愁》占位是永久还是加载中，无法从单帧判断（旧版有加载中占位）。

---

## 4. 单套封面兜底引擎设计（只做一套）

### 4.1 原则

1. **一个能力只有一个入口**：兑现架构 §5.8 已预留的 `CoverServing`（`docs/design/2026-12-13-架构设计/iOS重写-架构设计.md:832-837`），不新增第二套；规则只在 `CoverPolicy` 一份；视图只走一个 `CoverImage`；字节只走现有 `RemoteImageLoading`/`ImagePolicy`。
2. **源封面优先、兜底只补空**：已有 `coverURL` 先加载；只有“为空”或“加载失败并判死”才进入解析链；绝不因搜索而替换一个能加载的源封面。
3. **懒加载、按可见**：只为当前可见行/当前页解析；不预取、不后台全量补 100 行；`DiscoverPagedRows` 必须把“当前页”传给行（避免 `TabView` 预建 7 页导致 21 行同时发请求）。
4. **宁缺毋滥、身份闸必经**：每条候选过 `IdentityEngine.verdict`（复用唯一身份引擎，不新写相似度）；不过闸不贴图；失败留占位。
5. **不动展示身份**：兜底结果不写回 `DisplayedTrack.coverURL`、不写回队列/收藏/最近/下载记录；B 站行完全不走搜索兜底；解析 seed 永不参与封面。
6. **缓存可丢、记录不动**：URL 解析缓存/负缓存/图片缓存全在 `Library/Caches/Covers|Images`，清缓存不影响记录；下载旁车是文件资产，可随文件保留。

### 4.2 组件与职责（建议命名/位置）

| 层 | 组件 | 职责 |
|---|---|---|
| `JZCore` | `CoverPolicies.swift`（新，纯函数/常量） | `CoverRequest{track: DisplayedTrack, localHint: CoverLocalHint?}`、`CoverSource{.local(path), .remote(url), .none}`、`CoverResolution`；`CoverPolicy`：源顺序、身份闸准入、`maxExternalLookups=2`、单 leg 4s/总 8s、并发 2、每分 20 次、成功 TTL 30d、硬失败 24h、瞬态退避 5m→30m、离线短路、B 站 `allowsFallback=false`、坏图 URL 规则（`singerimg/softhead/imgessl`、`starheads`）；`CoverKey = TrackID + identityKey(title/artists/album/duration)`（禁止旧版 name|singer 单键） |
| `JZDomain` | `CoverServing.swift`（协议，对应架构 `CoverServing`） | `func cover(for request: CoverRequest) async -> CoverResolution`；`func reportImageFailure(url: String, for request: CoverRequest) async`；`func enrich(_ tracks: [DisplayedTrack]) async -> [TrackID: String]`（可选批量，用于搜索结果/下载落盘） |
| `JZDomain` | `CoverResolver.swift`（actor，唯一实现） | 编排：本地→已有 URL→缓存→同平台 ID→跨平台搜索；单飞（按 `CoverKey`）；全局并发闸 2；负缓存/退避；持久化 URL 解析缓存（`JSONFileStore`，`Library/Caches/Covers/resolutions.json`，**不用 UserDefaults**）；只返回 `CoverSource`，不碰 UI、不改 track |
| `JZDomain` | 端口（窄） | `CoverSourceFetching`：`samePlatformCover(track, deadline)`、`searchCover(query, platform, deadline)`；`CoverBatchFilling`（网易搜索批量）；`CoverLocalLocating`（下载旁车/导入旁车路径/内嵌封面是否已落盘）；`NetworkStatusPort`（已有） |
| `JZMusicAdapters` | `NeteaseCoverLookup.swift`（新） | `/api/song/detail?ids=[id]`（或批量 ≤20）；把 `album.picUrl` 转 `ImagePolicy.upgradedURLString`；单首缺失封面、以及搜索页批量补源都用它 |
| `JZMusicAdapters` | `ITunesCoverLookup.swift`（新，移植旧 `ITunesCover` 口径） | `term=title artist`、`country=tw`→`hk`、`artworkUrl100→600x600`、http→https；只在 QQ/酷狗失败后按预算调用 |
| `JZMusicAdapters` | `CoverCandidateAdapters.swift`（新/薄） | QQ/酷狗复用现有 `QQSearchAdapter`/`KugouSearchAdapter`（`SearchAdapting`，`recordHistory=false` 不写历史）；解析 `SearchCandidate.coverURL`；不复制搜索解析器 |
| `JZMusicAdapters` | `CoverLocalLocatorLive.swift`（新） | 通过 `DownloadFilePort`/`DownloadEngine.record` 查旁车路径；只读存在性/读字节；不联网 |
| `JZMusicAdapters` | `RemoteImageLoaderLive`（改） | 保留内存/磁盘/单飞/大小/魔数；**新增全局抓取并发闸 4**；**失败不缓存**（由 resolver 记负缓存）；**支持 `CoverSource.local` 读取路径**（同一内存缓存，键 `local:<path>`，不进网络）；缓存键仍按 URL 归一化 |
| `JZUI` | `ImageDecoder.swift`（新，小工具） | ImageIO `CGImageSourceCreateThumbnailAtIndex` 按 `maxPixel` 下采样；非主线程解码；替换 `UIImage(data:)`；旧版同款思路（`CoverImageCache.swift:281-294`） |
| `JZUI` | `CoverImage.swift`（新，唯一歌曲封面视图） | 读环境 `coverResolver`；`task(id: trackKey)` 调 `cover(for:)`；`.remote` → `RemoteImage`；`.local` → 本地图（经 `LocalImageLoading` 端口/loader）；图片加载失败回调 `reportImageFailure`；统一占位 `Palette.surface + music.note`；A11y 隐藏占位；保留 `player.cover`/`player.mini.cover` 标识；不再让业务层直接 `RemoteImage(track.coverURL)` |
| `JZUI` | `RemoteImage`（改） | 增加可选 `onFailure: (() -> Void)?`；`maxPixel` 真正传入 `ImageDecoder`；保持非歌曲图（Banner/头像/歌单）用法不变 |

**"只有一套"的边界**：`RemoteImage` 继续做“所有远程图片的字节加载/展示”；`CoverImage` 只做“歌曲封面的来源解析 + 失败降级”；`CoverResolver` 是唯一会发封面搜索/详情请求的地方；`NeteaseSearchAdapter`/`SearchEngine` 的批量补源只是“补齐源字段”，不重复实现兜底策略。禁止在 `SearchModel`/`DiscoverModel`/各页面自建兜底、自拼搜索词、自判同歌。

### 4.3 解析顺序、预算、缓存、失败策略（建议默认值，待拍板）

**顺序（从便宜到贵，命中即停）**
1. **本地**：下载旁车 `Download/Cover/<base>.jpg`、导入旁车、`DownloadItem.fileFacts.hasCover`（已落盘/已提取）→ 0 网络。导入的内嵌封面应在导入时已落旁车；下载完成时应落旁车（§4.4）。本地读不到才继续。
2. **已有源 URL**：`track.coverURL`（http/https，经 `ImagePolicy.upgradedURLString`）→ 仅 1 次图片 GET，不搜索。只有图片加载失败（非 2xx/非图片/超 6MB/解码失败）才 `reportImageFailure` 判死并降级。
3. **已解析 URL 缓存**：按 `CoverKey` 命中 → 直接用。
4. **同平台 ID 精确补图**（只对 `platform == .netease` 且 `platformID` 为数字）：`GET /api/song/detail?ids=[id]` → `album.picUrl`；**1 次请求、身份 100% 同 ID**；这是《你比从前快乐》《晴天 Lucky小爱/舟子》的最短路径；也是旧版 `fillCovers` 的单首版。
   - 搜索页批量：`NeteaseSearchAdapter` 在搜索返回后对缺封面项 1 次 `/api/song/detail?ids=[≤20]` 补齐（1 次/页，旧版同款），避免逐行 20 次；由 `CoverBatchFilling` → `NeteaseCoverLookup` 实现。**此请求算“补源字段”，不算兜底**；不做时则退化为每行 1 次同 ID 请求，成本更高。
5. **QQ 搜索**：`QQSearchAdapter`（`title + artist`，limit 10，不写历史）→ 取 `coverURL`；候选必须过身份闸；同曲加一次“歌手提示/版本类”判断。旧版 24–25/25，命中率最高。
6. **酷狗搜索** 或 **iTunes**（二选一，按预算）：酷狗 `union_cover`（注意拒歌手头像/旧图床，仍走身份闸）；iTunes `tw`/`hk` + `600x600`（旧版验证对华语有效）。**按顺序取腿，最多 2 次外部查询**：若走了同平台 detail，则最多再走 1 次 QQ；若没有同平台 detail，则 QQ + 酷狗/iTunes 共 2 次。默认 `maxExternalLookups=2`；如要更高覆盖可改 3（见 §6）。
7. 全失败 → `.none` → 占位；写负缓存。

**取消旧版 `baseTitle` 宽兜底**：旧 `CoverFallbackRules` 会把 `(Live)/(DJ)/伴奏` 剥掉后配 Studio 封面，属于“可能贴错图”；新版默认不做。若老板要覆盖率，可单独拍板“仅当两边版本类相同且歌手/歌名一致时允许去括号”，但不能跨版本。

**预算（默认）**

| 项 | 默认 | 理由 |
|---|---|---|
| 每首外部解析请求 | ≤2 次（同平台 detail 算 1；QQ + 酷狗/iTunes 中最多 1） | 旧版最多 5 次；QQ 典型 1 次命中 |
| 单 leg 超时 / 单首总超时 | 4s / 8s | 旧版 5s；搜索预算 8s（`Time.swift:32`） |
| 全局解析并发 | 2（图片抓取并发 4） | 旧版 `CoverResolver.maxConcurrent=3`、`CoverFetchGate=4`；新版解析更重，先 2 |
| 可见性 | 只解析当前可见行/当前页；`onDisappear` 取消未开始的解析；`DiscoverPagedRows` 把 activePage 传行 | 防 TabView 7 页 ×3 行同时 21 路 |
| 每分 / 每次启动上限 | 20 次 / 60 次外部解析（达到后本次只占位，下一分钟/下次启动再试） | 防异常滚动/循环 |
| 成功 URL 缓存 | 30 天（按 `CoverKey`；图片字节仍按 `ImagePolicy` 120/300） | 榜单天天变但歌 ID 稳定；缓存命中零请求 |
| 硬失败（无匹配/全部源失败） | 24h 后重试；瞬态（超时/离线）5m→30m 退避 | 旧版无负缓存（教训 8） |
| 坏 URL 黑名单 | 24h（按 URL；被 `reportImageFailure` 判死后） | 旧版 `deadTTL=24h` |
| 离线 | `NetworkStatusPort.isOffline` 为真 → 不发起任何解析/详情/搜索；只用本地/已有图片缓存 | 防断网风暴 |
| B 站行 | `allowsFallback=false`：仅行内 `mv_cover`；失败/空 → 占位 | FR-HOME-009；不拿解析 seed 封面 |

**失败与重试**：每个候选 URL 只尝试 1 次（不做旧版 400ms 立即重试）；失败 → 判死/负缓存 → 找下一源；同一 `CoverKey` 单飞；同一 URL 并发只发 1 次（`RemoteImageLoaderLive` 单飞）。负缓存/退避期内行重新出现不发请求。**不无限重试**。

**磁盘/记录**：URL 解析缓存写 `Library/Caches/Covers/resolutions.json`（`JSONFileStore` 信封+schema；损坏按 miss；容量上限如 500 条 LRU；设置清缓存/存储自检可清）；图片缓存沿用 `Caches/Images`（可考虑 300→600 条，按存储自检）；**不写 UserDefaults**（避免旧版第二真值源）。

### 4.4 接入点

| 位置 | 改法 |
|---|---|
| `SongRow`（`SongRow.swift:112-129`） | 用 `CoverImage(track: track, artworkURL: artworkURL, maxPixel: 300)`；其余布局/标识/无障碍不动 |
| 发现最近卡（`DiscoverCards.swift:119`） | `CoverImage(track: track, maxPixel: 300)` |
| 发现榜单行（`DiscoverCards.swift:186-237`） | **始终保留 44×44 槽**（酷我热歌也补槽）；`CoverImage(track: track, maxPixel: 300)`；`DiscoverHomeChartSection` 把当前页/可见信号传行；网易热歌保持行内 `al.picUrl` 优先 |
| `DiscoverPagedRows`（`DiscoverPagedRows.swift:52-94`） | 暴露 activePage（如 `content(index, isActive)` 或 environment）；非当前页行不触发解析（可仍显示本地/缓存） |
| 搜索（`SearchResultRow`、`SearchModel`） | 行用 `SongRow`→`CoverImage`；`NeteaseSearchAdapter` 补 1 次批量详情使 `SearchCandidate.coverURL` 非空（推荐）；搜索历史不因封面请求增长（`recordHistory=false`，E7） |
| 收藏/最近（`FavoritesScreen.swift:169-188`、`RecentPlaysScreen.swift:104-124`） | `SongRow`→`CoverImage`；记录不改；一致性靠共享 resolver 缓存 + 源 URL 优先 |
| 播放页/Mini/Backdrop（`CoverPane.swift:88`、`MiniPlayerBar.swift:123`、`PlayerBackdrop.swift:16-17`） | `CoverImage(track: player.current, …)`；保留 `player.cover`/`player.mini.cover`/双击/无障碍；背景模糊图同样走 CoverImage |
| 锁屏（`PlaybackEngine.swift:359-372`、`NowPlayingCenter.swift:79-97`） | `PlaybackEngine` 通过 `CoverServing` 取当前曲 `CoverSource`（异步、不阻塞起播）；`NowPlayingCenter` 改为经 `RemoteImageLoading`/本地读到 bytes，删除 `URLSession.shared` 直连；nil 时清空旧图 |
| 下载（`DownloadEngine`、`DownloadRow.swift:113-123`） | 行用 `CoverImage(track: item.track)`；下载完成/验真后：若 `item.track.coverURL` 为空且非 B 站，调 `CoverServing` 取 URL → 拉图 → 压 ≤600px 写 `Download/Cover/<base>.jpg`；B 站行只复制行 `mv_cover` 或已有图；旁车写失败只记诊断、不失败下载；本地定位器让离线也能读旁车 |
| 导入（`ImportEngine`、`LocalLibrary`） | 有内嵌封面 → 原样落旁车（已有）；`CoverImage` 支持本地路径 → 立即显示；无内嵌 → 元数据匹配（已有）+ 统一 resolver 兜底；写回/编辑封面后旁车更新，`CoverImage` 按本地路径刷新（key 含存在性/mtime 或 coverRevision） |
| 识曲（`RecognizeResultCard`、`RecognizeVersionRow`、历史） | 行/结果卡用 `CoverImage`；历史快照不改；resolver 懒补 |
| 非歌曲图（Banner/歌手/歌单） | 继续 `RemoteImage`（不走 resolver；保持 `BannerRules.maxPixel=1400`） |
| 图片管线（`RemoteImage`/`RemoteImageLoaderLive`） | `ImageDecoder` 按 `maxPixel` 下采样；抓取并发闸 4；`onFailure` 回调；本地源读取；`ImagePolicy` 保留 http(s) 语义，不把本地路径混进 `upgradedURLString`（本地在 `CoverResolver`/`CoverImage` 层分流） |

### 4.5 不改变现有封面身份口径（FR-HOME-009）

- **B 站行**：`DisplayedTrack` 来自 `BiliRowRules.track`，封面只认行 `mv_cover`；`CoverPolicy` 对 `track.isBilibiliChartRow` 设 `allowsFallback=false`；`CoverResolver` 不读 `PlaybackTarget.seed`，也不接收 seed/解析结果；`PlaybackEngine`/锁屏若解析封面，也只解析行身份。故行/队列/播放页/MiniPlayer/收藏/最近/下载仍逐字段同源。
- **不修改展示快照**：`CoverResolution` 只被视图消费，不写回 `DisplayedTrack`；`Favorites`/`Recent`/`Downloads` 记录保持原样（除非老板拍板回写，见 §6）。这从结构上保证“解析/兜底不能改封面身份”。
- **已有 URL 优先**：源封面能加载就不搜索；搜索只补空/死链。不会出现“点一下封面变了”。
- **一致性的实现**：同一 `CoverKey` 共享解析缓存；同一 TrackID 在搜索/收藏/最近/播放/下载拿到同一 `CoverSource`（或同一 URL 的本地旁车）；不同平台同名歌不被强制合并。
- **兜底不是身份**：`CoverSource` 是图片选择，不进入 `DisplayedTrack`、不进入 `ShareText`/队列/记录；失败只是占位，不改歌名/歌手/平台。
- **对 `FR-FAV-007`**：验收用同一首歌在搜索/收藏/最近/播放/下载五处比对；若“旧记录 nil + 新列表有源 URL”极端场景出现，以源 URL 为准并刷新解析缓存，不为一致性去篡改记录。

### 4.6 请求成本（derived，按默认预算）

| 场景 | 典型 | 最坏 | 缓存后 |
|---|---|---|---|
| 已有源封面（网易热歌/新歌/歌单/B站/QQ/Kugou 搜索） | 0 次封面搜索；1 次图片 GET | 同 | 图片磁盘命中 0 网络 |
| 网易搜索 1 页（20 首，缺封面） | **1 次**批量 `/api/song/detail`（≤20 IDs；若不加批量则最多 20 次） | 1 次失败 → 可退回逐行 detail（≤20） | 结果进 `DisplayedTrack`，后续 0 |
| 《你比从前快乐》/旧网易记录 | 1 次 detail（同 ID） | 1 次 detail；失败时最多再 1 次跨平台（总计 2） | 30 天内 0 次解析 |
| 酷我热歌首页当前页 3 行 | 3 次 QQ（多数命中） | 3×2 = 6 次 | 同 TrackID 再进 0 次 |
| 酷我热歌 7 页全部翻完（21 首） | 21 次 | 42 次（分散在用户翻页时；并发 2、≤20/min） | 次日同榜 0；换榜只补新行 |
| 酷我热歌整页 100 行 | 只对可见行，滚动逐步加载（如 15–20 次） | 100×2（受 20/min、60/启动限制，必然截断为占位） | 后续 0 |
| 收藏/最近旧记录（3 首缺 2 首） | 2 次 detail（网易） | 每首 ≤2，共 ≤4 | 0 |
| 下载（4 首网易/酷狗） | 下载时各 1 次补封面写旁车 | 每首 ≤2 | 离线用旁车 |
| 酷我搜索 20 行 | 每行 1 次 QQ（可见行） | 20×2（建议同样限 20/min） | 0 |

> 对比旧版：旧版酷我 21 行典型 21–42 次、最坏 5×21=105 次，且无负缓存；新版在同覆盖下把预算压到“每首 ≤2、只可见、负缓存”，但仍比 D11 的 0 次多。**酷我热歌补封面的成本必须老板拍板**。

### 4.7 分阶段（建议，不改变“一套”）

- **P0（不新增外部请求也能修一部分）**：`CoverImage` + 本地路径支持 + 网易搜索批量 detail + 下载旁车 + `ImageDecoder` 下采样 + `NowPlayingCenter` 收口 + 负缓存/预算框架；修《你比从前快乐》《晴天》系、导入/下载离线、锁屏、两难首帧。
- **P1（需拍板）**：酷我热歌恢复 44pt 封面槽 + QQ 兜底；酷我搜索行补兜底；`DiscoverPagedRows` 可见性门控；真机取证。
- **P2（闸/证据）**：静态闸禁止业务视图直接 `RemoteImage(track.coverURL)`/自拼封面 URL；`CoverResolver` 单测 + 身份错配夹具；真机请求计数/离线/滚动性能。

---

## 5. 可执行验收判据

> 类型：**L**=逻辑单测/夹具；**G**=静态闸；**U**=模拟器 UI；**D**=真机取证。未验必须写“未验”。

### 5.1 必须有封面 / 占位 / 无障碍

1. **源字段完整页**：网易热歌榜（含《两难》）、B 站榜、最新单曲、歌单广场/详情、歌手页/头像、Banner：在线首屏均显示真实封面/头像；B 站行封面与行 `mv_cover` 逐字节/裁剪 hash 一致；禁止占位替代（除真正的空字段）。【U/D】
2. **网易搜索/网易记录**：《你比从前快乐》（netease_157588）、《晴天》（Lucky小爱 3465688742、舟子 3443412579）在**搜索、收藏、最近卡、最近整页、播放页、MiniPlayer、下载页**均有同一张封面；不再出现音符占位（在线首次解析后）。【L/D】
3. **酷我热歌**（若拍板补）：首页当前页 3 行与整页可见行在有身份匹配时显示真实封面；无匹配时保留 44×44 占位，**行高/rank/歌名位置不变**；不出现 21 行同时请求。【U/D】
4. **酷我搜索**：有匹配时显示；无匹配占位；不得出现歌手头像/旧图床坏图。【L/D】
5. **下载**：四首（你比从前快乐/晴天×3）全部显示封面；酷狗《晴天（蓝心羽）》保持有图；下载完成后 `Download/Cover` 有对应旁车；**飞行模式**下已完成下载的行仍显示封面（本地旁车），不发起网络。【D】
6. **导入**：带内嵌封面的文件导入后，行/播放页显示本地封面（`CoverImage` 读旁车），不依赖网络；无封面文件按拍板显示占位或兜底结果；写回/编辑封面后立即刷新；删文件/清缓存后不崩。【L/D】
7. **占位与无障碍**：加载中/失败占位统一 `Palette.surface + music.note`，占位符号 `accessibilityHidden`；行朗读仍只有歌名/歌手/平台/时长；`player.cover` 仍为 button + label「封面，双击看歌词」；`player.mini.cover` 标识保留；不新增“无封面”噪音文案；Reduce Motion/Dynamic Type 不回归。【U/D】
8. **B 站身份**：行/队列/播放页/MiniPlayer/收藏/最近/下载封面完全一致；解析完成/失败均不改变封面；`mv_cover` 为空时占位，**不拿 seed/搜索结果封面补**（除非老板另行拍板）。【L/G/D，FR-HOME-009】

### 5.2 缓存命中、离线、失败不重试风暴

9. **同日第二次冷启**：封面解析缓存命中 → 0 次封面检索/detail 请求；图片内存/磁盘命中 → 0 次图片 GET（可读诊断计数/抓包）。【D】
10. **离线冷启/断网**：不发任何封面搜索/detail/图片请求；已完成下载显示旁车；非本地仅显示已有图片缓存或占位；无 spinner 卡死/崩溃；恢复网络后仅对仍可见缺图行各解析 1 次。【D】
11. **失败不重试**：构造全失败（搜索源超时/无匹配/图片 404）→ 每首 ≤2 次外部解析、每 URL 1 次图片 GET；行上下滚动 5 次/切 Tab 返回，负缓存期内请求数不增加；24h 后/清缓存后才重试；瞬态失败按 5m→30m 退避；同一 URL 并发只发 1 次（NFR-PERF-007）。【L/D】
12. **离线短路**：`NetworkStatusPort.isOffline` 为真时，resolver 直接返回本地/缓存/`.none`，无网络等待。【L】
13. **清缓存**：设置清缓存/存储自检后，图片缓存+解析缓存+负缓存被清；记录/旁车不受影响；再进页面按新解析。【U/D】

### 5.3 不串封面（身份校验）

14. **身份闸夹具**（L）：
    - B 站行 cover A + seed cover B → 显示 A，播放/队列/记录全 A；
    - 同名不同歌手 → 拒绝；
    - 源 Studio vs 候选 Live/伴奏/DJ/Remix → 拒绝（版本闸）；
    - 歌名包含但版本不同（如《阿刁》vs《阿刁 (Live)》）→ 拒绝（或按拍板规则，默认拒绝）；
    - 歌手头像 URL（酷狗 `singerimg/softhead/imgessl`、酷我 `/starheads/`）→ 拒绝；
    - 候选标题相同但 duration 差 > 阈值（两边都有时长时）→ 拒绝；
    - 候选通过则只返回 `CoverSource`，`DisplayedTrack` 全字段不变。
15. **跨屏一致性**（L/U/D）：同 TrackID 在搜索/收藏/最近/播放页/MiniPlayer/下载拿到同一解析结果；裁剪图 hash 一致；`FR-FAV-007` 回归。
16. **不把兜底写进记录**：`Favorites.json`/`RecentPlays.json`/`Downloads.json` 的 `coverURL` 字段不被 resolver 写入（若拍板回写则按回写判据）；B 站文件保持行字段。【L】
17. **来源校验**：任何新外部源/新域名必须先登记数据特判表（如 kwcdn→kuwo、酷狗旧图床），并走身份闸；不得复活酷我 `rid_pic`/封面 API（历史教训）。【G】

### 5.4 性能 / 预算 / 静态闸

18. **可见性**：`DiscoverPagedRows` 非当前页/屏外行不发起解析；首页 21 行榜单初次出现只允许当前页 3 行最多 6 次解析；滚动到第 2 页才新增 ≤6 次。【L/U/D】
19. **并发/预算**：同时进行的外部解析 ≤2；图片抓取 ≤4；解码 ≤2；每首 ≤2 次；每分 ≤20；启动 ≤60；超过即占位并记诊断；同一封面 URL 并发请求 = 1。【L/D/G】
20. **主线程/内存**：`RemoteImage` 解码在后台、按 `maxPixel` 下采样（行 300、播放页按尺寸、Banner 1400）；1024×1024 PNG 在 300pt 行不按全尺寸解码；快速滚动 100 行不卡顿/不崩/无内存暴涨；两难首帧 ≤3s 出图（在线），暖缓存 ≤100ms。【D/L】
21. **静态闸**：①Features 禁止 `RemoteImage(urlString: track.coverURL)`（歌曲封面必须 `CoverImage`）；②Features/Domain 禁止自拼封面搜索词/自判同歌/直接 URLSession；③`CoverResolver` 之外不得出现封面搜索请求；④`CoverFallback` 不得写 `coverURL`；⑤B 站行 `allowsFallback=false` 断言；⑥`NowPlayingCenter` 禁 `URLSession.shared` 图片直连。纳入 G02/G12/G23 或新增 G24 + 考试。【G】

### 5.5 真机取证清单（D）

前置：设备 `Data/Favorites.json`、`Data/RecentPlays.json`、`Data/Downloads.json`、`Library/Caches/Discover/section-neteaseHot.json`、`Library/Caches/Covers/resolutions.json`、`Download/Cover/` 文件清单；诊断/trace 日志（含 cover 解析/图片请求事件）；录屏或逐帧截图；图片裁剪 hash（同曲跨屏）。

| # | 场景 | 期望 | 取证 |
|---|---|---|---|
| D1 | 清缓存冷启 → 发现页最近卡/整页 | 你比从前快乐、晴天 Lucky小爱 出图；海阔天空不变；无闪烁错图 | 前后截图；最近 JSON；trace 计数 |
| D2 | 发现页网易热歌榜（首屏/滚动到两难） | 两难 3s 内出图（首帧可占位）；记录首帧→出图耗时；请求字节 2.47MB（或优化后） | 连续帧；`section-neteaseHot.json` 确认 coverURL；网络/诊断 |
| D3 | 酷我热歌首页 3 行 → 翻页 7 页 → 查看全部滚动 | 若拍板补：有匹配出图、无匹配占位；仅可见行请求；计数 ≤预算；行高不跳 | 逐页截图；trace 请求计数；耗时 |
| D4 | 搜索“你比从前快乐”“晴天” | 网易行出图；酷狗行不变；搜索历史不因封面请求增加 | 搜索页截图；`SearchHistory.json` before/after；trace |
| D5 | 播放页/MiniPlayer/锁屏 | 三处封面与列表一致；`player.cover`/`player.mini.cover` 正常；锁屏有图 | 截图；锁屏截图；crop hash |
| D6 | 收藏/最近/下载同曲四处对比 | 逐字段一致（封面 hash、标题、歌手、专辑、时长、平台） | 4 处截图；`FR-FAV-007` 记录 |
| D7 | 下载完成 → 飞行模式 | 4 首均有图；`Download/Cover` 旁车存在；离线不请求 | 文件列表；离线截图；trace |
| D8 | 导入（带内嵌封面/无封面） | 带封面立即显示；无封面按拍板；元数据匹配后一致 | 导入行/播放页截图；`Import` 记录 |
| D9 | 断网冷启 + 反复进出页面 | 无封面请求；占位稳定；无重试风暴；恢复网络后最多各 1 次 | trace 计数；前后截图 |
| D10 | 身份/防串 | B 站《雨爱》或当季行：行/播放页/队列/Mini/收藏/下载封面逐像素一致；解析前后不变 | 裁剪 hash；录屏 |
| D11 | 缓存/跨天/清缓存 | 同日第二启 0 解析请求；清缓存后重取；跨天只补新行 | trace；缓存 mtime/sha；存储自检 |
| D12 | 回归 | 5 Tab/搜索焦点/播放/下载编辑/设置清缓存/深浅色/VoiceOver/Reduce Motion | 截图/日志；既有 136 条 UI + 新增用例 |

### 5.6 自动化测试建议（L/U/G）

- `JZCoreTests`：`CoverPolicyTests`（源顺序、B 站禁兜底、预算常量、TTL、封面 key 稳定性、URL 归一化、坏图规则）；`CoverIdentityTests`（与 `IdentityEngine.verdict` 的同/异版本/歌手/时长夹具）。
- `JZDomainTests`：`CoverResolverTests`（本地→URL→缓存→detail→QQ→第二腿；单飞；并发=2；失败负缓存/退避；离线短路；不写历史；B 站不查询；不修改 track；批量 detail 1 次/20）；`NeteaseCoverLookupTests`（picUrl/http→https/空/坏包）；`ITunesCoverTests`（country tw→hk、600x600、匹配/拒绝）。
- `JZDomainTests`：`Favorites`/`Recent`/`Downloads` 回归（resolver 不写记录；下载旁车写入；导入本地 path）。
- `UITests`：`DiscoverUITests` 增加“网易热歌/酷我热歌封面占位→出图/无匹配占位/行高不跳”；`FavoritesUITests`/`SearchFocusUITests`/`DownloadsUITests` 加封面截图或标识；`PlayerUITests` 断言 `player.cover` 与 `player.mini.cover` 存在且封面来源一致。
- 静态闸 G24（或扩展 G02/G23）：上述 §5.4-21 六条；考试样本红/绿各 1；`test_baseline.txt` 抬高。

---

## 6. 待老板拍板

| # | 决策点 | 选项（推荐在前） | 代价/影响 |
|---|---|---|---|
| **P1** | **是否为缺图歌发额外请求及预算** | **A（推荐）**：只对可见缺图行；每首最多 2 次外部查询（按序取腿：同平台 detail → QQ → 酷狗/iTunes，用满 2 次即停）；并发 2；4s/腿、8s/首；20 次/分、60 次/启动；成功缓存 30d、失败缓存 24h。**B**：更省：每首最多 1 次（仅同平台 detail 或 QQ），覆盖率低一些。**C**：完全不发（只修本地/已有字段），缺图保持占位。 | A 能修绝大多数；酷我热歌/旧记录首次进入有请求与约 1–2s 延迟；C 简单但《你比从前快乐》等仍无图（除非只加网易批量 detail，也属额外请求）。 |
| **P2** | **酷我热歌榜是否恢复封面** | **A（推荐）**：恢复 44pt 槽 + 统一兜底（QQ 优先），最多 2 次/首、仅当前页；无匹配占位。**B**：维持 D11 不显示封面（现状），仅补“有图才显示”的其他列表。**C**：不发搜索请求，统一用内置榜单品牌图/平台色占位。 | A 对齐旧版（旧截图有图）和老板报障，但 21 首会新增最多 42 次外部查询（分散翻页、有缓存）；B 零请求但观感继续和旧版不一致；C 零请求但可能被当成“假封面”，且用户仍看不到真封面。 |
| **P3** | **宁缺毋滥的严格度** | **A（推荐）**：只收 `IdentityEngine.verdict.isSame`，版本不同/歌手不符/时长差大/歌手头像一律拒绝；不剥 Live/DJ/伴奏后缀，不用 baseTitle 宽兜底。**B**：允许“同歌名+同歌手”跨版本或去括号兜底。 | A 可能仍有少数冷门/多版本歌占位（如旧版《阿刁》）；B 覆盖率更高但可能把 Live 配成 Studio、DJ 配原版——历史“贴错图”红线。 |
| **P4** | **B 站行是否允许搜索兜底** | **A（推荐）**：不允许；只认行 `mv_cover`，缺失就占位（守住 FR-HOME-009）。**B**：仅当 `mv_cover` 为空时按行身份搜索补图（不使用 seed）。 | A 最安全，不会重演“雨爱封面变 3 次”；B 封面更满，但 B 站行封面身份=视频封面，换图仍有争议。 |
| **P5** | **兜底结果是否回写收藏/最近/下载记录** | **A（推荐）**：不回写 `DisplayedTrack`；显示时解析 + 缓存；下载完成另写**本地封面旁车**（不写记录字段）。**B**：解析成功后回写记录（旧版 `upgradeCoversToAlbum` 那样），下次/离线记录自带封面。 | A 保持“记录=展示身份快照”，结构最干净，B 站零风险；B 离线更稳、旧数据可自愈，但要处理 B 站例外、记录变更/迁移/一致性，改动面大。 |
| **P6** | **默认占位/内置封面** | **A（推荐）**：保持旧版纸面 + 音符占位（不假装是封面）。**B**：加内置默认封面（App 品牌/平台色/流派图）。**C**：按平台生成字母/色块占位（非专辑图）。 | A 最省、不误导；B/C 视觉更“满”，但可能让用户以为有封面/涉及版权素材，且要设计暗色/浅色与无障碍。 |
| **P7** | **网易搜索结果是否加 1 次批量 detail 补源** | **A（推荐）**：搜索页 1 次 `/api/song/detail?ids=[≤20]`，把源封面补进 `coverURL`（旧版同款），后续列表/收藏/下载/播放直接有图、0 兜底。**B**：不改搜索，改为逐行懒兜底（可见行 1 次/首）。 | A 每页搜索多 1 次请求、可能增加 NetEase 返回耗时（需限时/失败不影响搜索）；B 不增搜索延迟，但 20 行可能 20 次请求，且下载记录仍可能 nil。 |
| **P8** | **两难类重图是否接受 1–2s 占位** | **A（推荐）**：接受首帧占位，验收“在线 3s 内出图”；同时用 `ImageDecoder` 下采样，并**先验证**网易 CDN 缩略参数（再发 1 次只读请求）后决定是否加 `?param=…`。**B**：要求首屏立刻有图 → 必须走缩略参数/预取/服务端降尺寸，成本和不确定性更高。 | A 改动小、修复真实问题；B 体验更极致，但依赖未验证的 CDN 参数或额外预取。 |

---

## 7. 未确认与限制（落地前需补）

1. **12-21 真机当天数据未取**：`Data/Favorites.json`、`Data/RecentPlays.json`、`Data/Downloads.json`、`section-neteaseHot.json`、`Library/Caches/Images`、`Download/Cover`。本报告的“你比从前快乐/晴天用网易搜索 nil”依据 12-19 快照 + 视频 + 代码 + 12-16 缓存；建议真机按 §5.5 补一次只读快照，特别是确认 12-21 `section-neteaseHot.json` 中《两难》的 `coverURL` 与 `p1/p2` 主机。
2. **网易 `/api/song/detail?ids=` 今日可用性**未测（旧版 12-11 实测可用；本次已用完 1 次接口测量，不再打）。
3. **网易 CDN `?param=WxH`** 未测；是否影响图片/身份需 1 次只读验证。
4. **两难首帧耗时的分解**（下载 vs 解码）未打点；`CDN` 实际速度因网络而异。
5. **导入本地封面 UI 表现**：代码推导为“相对路径被 `ImagePolicy` 拒”；视频中导入后下载页为空，未直接看到导入歌行；落地前用带内嵌封面文件真机验证。
6. **旧截图《愿与愁》/酷我搜索《晴天》** 是单帧，无法判定当时是加载中还是永久失败。
7. **《海阔天空（Beyond）》** 来源未追（QQ/酷狗/本地）；仅确认有图。
8. **图片缓存上限/磁盘占用**：v3 `ImagePolicy` 120 条/300 文件；旧版 120/600。若加兜底后封面量上升，需要评估是否调到 600 或统一 `MediaCache` 口径（架构 §6.5 期望）。
9. **锁屏封面路径**：`NowPlayingCenter` 收口会触及 `PlaybackEngine`/`NowPlayingPort` 接口与测试，需单列影响面（不夹带进 UI 包）。
10. **请求计数取证手段**：项目无现成抓包；建议在 `CoverResolver`/`RemoteImageLoaderLive` 加诊断计数（`cover.resolve.*`/`image.load-*`），用 `诊断/trace.log` + 只读快照核对；是否接受该诊断开销需确认。

---

## 附录 A：关键文件:行号索引

**旧版**
- `ios/JZMusicHelper/Services/CoverResolver.swift:30-137`（链/缓存/单飞/并发）；`:153-232`（酷狗/网易/QQ/QQ baseTitle）；`:244-288`（严格匹配/坏图）；`:297-337`（坏 URL 24h）；`:341-381`（URL 缓存/信号量）
- `ios/JZMusicHelper/Services/CoverImageCache.swift:16-55`（内存/盘/解码闸）；`:97-158`（下载+单飞+抓取闸）；`:169,210-244,281-294`（300px/downsample）；`:333-377`（本地→解析→重试→markDead→ignoring→直连）；`:440-459`（解码闸 2）；`:507-535`（抓取闸 4）
- `ios/JZMusicHelper/Services/CoverFallbackRules.swift:21-75`；`Services/ITunesCover.swift:22-85`
- `ios/JZMusicHelper/Services/SearchAdapters.swift:159-177`（QQ 封面）；`:189-229,324-351`（网易搜索+fillCovers）；`:480-515`（酷我 nil）；`:520-548`（酷狗 union_cover）
- `ios/JZMusicHelper/Services/KuwoChart.swift:137-150`（榜单 picURL=nil）；`Services/KuwoPlaylist.swift:316`；`Services/NeteaseDiscover.swift:182-197`
- `ios/JZMusicHelper/Views/Components.swift:18-90,137`；`Views/DiscoverView.swift:553-640,780-831,921-987,1063-1112`；`Views/DiscoverCards.swift:12-51,93-142`；`Views/MiniPlayerBar.swift:139`；`Views/NowPlayingView.swift:168,178-190`；`Services/NowPlayingCenter.swift:229-234`
- `ios/JZMusicHelper/Services/DownloadManager.swift:612-642,1192-1219,3327-3349`；`Models/LibraryStore.swift:420-439`
- `docs/ios/IOS-MEDIA-PIPELINE.md:105-123`（旧链路；注意 `rid_pic` 已在 v2.4.121 删除，文档滞后）；`docs/dev/SESSION-LESSONS.md:107,230-240,322`；`CHANGELOG.md:232,805-831,947-978,1075-1127`

**新版**
- `ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/ImagePolicies.swift:19-94`
- `ios-v3/Packages/JZCoreKit/Sources/JZCore/Time.swift:31-52`
- `ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform/RemoteImageLoaderLive.swift:7-78,115-128,156-192,265-269`
- `ios-v3/Packages/JZMusicUI/Sources/JZUI/RemoteImage.swift:26-120`
- `ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Library/SongRow.swift:112-129`
- `ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/CoverPane.swift:83-105`；`MiniPlayerBar.swift:118-130`；`PlayerBackdrop.swift:10-17`
- `ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Discover/Home/DiscoverCards.swift:112-135,186-237`；`DiscoverHomeSections.swift:209-287`；`DiscoverPagedRows.swift:52-94`
- `ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Discover/Shared/DiscoverListScaffold.swift:202-229`
- `ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Search/SearchResultRow.swift:24-31`
- `ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Library/FavoritesScreen.swift:169-188`；`RecentPlaysScreen.swift:104-124`
- `ios-v3/Packages/JZCoreKit/Sources/JZDomain/Search/Parsing/NeteaseSearchParser.swift:20-31`；`KuwoSearchParser.swift:15-24`；`QQSearchParser.swift:20-33`；`KugouSearchParser.swift:21-45`
- `ios-v3/Packages/JZCoreKit/Sources/JZDomain/Discover/Parsing/NeteaseDiscoverParser.swift:152-177`；`KuwoChartParser.swift:26-45`；`BiliChartParser.swift:105-111`
- `ios-v3/Packages/JZCoreKit/Sources/JZDomain/Library/LibraryStore.swift:114-137,162-171`；`LibraryModels.swift:5-15,79-114`；`RecentPlayRecorder.swift:29-35`
- `ios-v3/Packages/JZCoreKit/Sources/JZDomain/Download/DownloadModels.swift:7-42,110-123`；`DownloadEngine.swift:250-345`；`DownloadRow.swift:113-123`
- `ios-v3/Packages/JZCoreKit/Sources/JZDomain/LocalLibrary/ImportEngine.swift:225-240,261-262`；`LocalLibrary.swift:147-152,191-193`；`LocalLibraryPolicies.swift:86-87`；`DownloadFileWriter.swift:62-73`；`MetadataMatchingLive.swift:16-33`；`MetadataOverrides.swift:54-66`
- `ios-v3/Packages/JZCoreKit/Sources/JZDomain/Playback/PlaybackEngine.swift:359-372`；`JZMusicAdapters/Sources/JZAudio/NowPlayingCenter.swift:38-60,79-97`
- `docs/dev/v3-M6-plan.md:38,240`；`work/m6-design-criteria.md:272`；`work/m6-v3-context.md:182`
- `docs/design/2026-12-13-架构设计/iOS重写-架构设计.md:832-837,1075-1081`；`docs/requirements/2026-12-12-iOS重写-需求文档.md:442,550,725-726,745,762,871`

## 附录 B：本次只读测量命令要点（可复核）

- 网易榜：`GET https://music.163.com/api/v3/playlist/detail?id=3778678&n=100`，头 `Referer: https://music.163.com/` + iPhone UA；200，254,050 B，100 首；#1 `两 难` `al.picUrl=http://p1.music.126.net/Qvenb5t_hL37b7hRfscjaw==/109951169686160429.jpg`。
- 图片：`GET` 上述 URL（p1、p2 各一次）→ 200，2,466,803 B，PNG，1024×1024；对照 `伞` p1 → 200，74,537 B，JPEG。
- 未再发其他外部请求；不写缓存/不进测试数据；未碰手机/证书/profile。

## 附录 C：本次新增结论与既知文档的差异（需同步）

1. `work/m6-legacy-research.md:20` 与 `docs/ios/IOS-MEDIA-PIPELINE.md` 记录的旧链已核对；`rid_pic` 已删、不要复活；`docs/ios` 的 300 张内存/60MB 与代码 120 张/40MB 有漂移（以代码为准）。
2. `v3-M6-plan.md` D11 的“不造 CoverResolver”是本次要重开的口径；建议改成“仅在 1 个 `CoverServing` 内做有预算兜底，B 站行除外”，并在 FR-TRACE/M6 计划登记变更原因（老板 12-21 报障）。
3. `v3-M6-plan.md:240` 的“播放页/MiniPlayer 封面仍占位”已由 S2-6 落码部分接上；但当前仍是 `RemoteImage(row.coverURL)`，没有兜底/本地/负缓存，缺的是“封面来源引擎”，不是“没接视图”。
4. 旧版 `CoverFallbackRules` 的“baseTitle 去版本后缀”不建议 1:1 继承（与“宁缺毋滥/版本闸”冲突）。
