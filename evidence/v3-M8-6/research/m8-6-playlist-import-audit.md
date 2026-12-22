# M8-6 歌单导入（IMP）只读审计与 v3 落地方案

- 日期：2026-12-21（Asia/Shanghai）
- 分支 / HEAD：`v3/m5-library` @ `812304d2`
- 性质：**只读调研**。不改产品代码、测试、既有文档、不构建、不碰手机；只新增本文件、只读探针脚本与探针记录。
- 探针：3 个目标，每目标 1 次 GET，串行，无 Cookie/账号态，不重试，403/429 立即停；见 §5 与 `work/m8-6-playlist-import-probe.json`。
- 置信标签：`[实测]` 本轮只读探针；`[旧代码]` 旧版源码；`[v3 代码]` 当前 HEAD 源码；`[文档]` 需求/架构/计划/历史文档；`[推断]` 基于代码/文档推导、未实跑；`[未验]` 本轮未取得证据。

---

## 0. 结论先行

1. **旧版已经做成完整闭环**（不是“只差一个入口”）：四家分享链接/分享文案 → 链接识别/短链 302 → 平台接口 → `[Song]` 快照 → `Documents/my_playlists.json` → 发现页“我的歌单”模块 + 整页 + 详情 + 设置页导入/删除/清空；详情零网络；同平台同歌单重复导入替换；旧版还接入了播放、收藏、搜索、定位、心动第五路、元数据回写联动。`[旧代码]` `ios/JZMusicHelper/Services/PlaylistImport.swift:30-656`、`Models/MyPlaylistStore.swift:14-109`、`Views/MyPlaylistViews.swift:19-535`、`Views/DiscoverView.swift:436-470`、`Views/SettingsView.swift:105-120`。
2. **v3 当前只有“预留位”，没有 IMP 本体**：`myPlaylists` 的 D-09 顺序、隐藏策略、`QueueOrigin.myPlaylists`、队列来源文案、`DiscoverLimits.myPlaylistCoverSide`、迁移路径 `Data/ImportedPlaylists.json`、心动第五路只读口都已存在；但**没有** `PlaylistImportEngine`、四平台适配器、`DiscoverSectionContent.myPlaylists`、导入/我的歌单 UI，设置页仍是“歌单导入功能上线后可用”。`[v3 代码]` `DiscoverPolicies.swift:42-52,185-187,249,349`、`Playback.swift:4-19`、`QueueSheet.swift:193`、`DiscoverModels.swift:257-268`、`SettingsSectionStorage.swift:79-96`。
3. **主接口当前可用（高置信），但并非全部复测**：本轮只读探针 2026-12-21 验证 QQ 歌单接口（102 首）、酷狗数字 `specialid` 歌单（83 首）、酷狗 `gcid` H5 页（抠出 `specialid=8268942`）全部 HTTP 200、无 403/429；网易 v3 歌单详情与酷我 `playListInfo` 由 2026-12-16 M6-S2 真机证据覆盖。**未复测**：网易旧版导入用的 `api/v6/playlist/detail`（n=1000）与 `api/song/detail` 批量补歌、酷狗 `special/info`、所有短链（`163cn.tv` / `c6.y.qq.com` / `t1.kugou.com`）、403/429 行为。`[实测]` / `[文档]` `evidence/v3-M6/S2-EVIDENCE-INDEX.md:23-24,47-56`。
4. **方案必须“一套引擎”**：新增唯一 `PlaylistImportEngine`（JZDomain，唯一写 `Data/ImportedPlaylists.json`）+ 纯规则 `ImportRules`/`ImportPolicies`（JZCore）+ 四个 `PlaylistImportAdapting` 适配器（JZNetwork）+ 唯一导入/我的歌单 UI（JZFeatures/Library）；**复用**现有 `PlaylistSnapshot` 数据格式（迁移/心动已在读，只把它统一命名为 `ImportedPlaylist` 并保留 alias）、`JSONFileStore`（原子写 + `.bak`）、`QueueStarter`、`DiscoverListScaffold`、`FavoriteModel`、`RemoteImage`/`ImagePolicy`、`SearchText`/`DiscoverText`、`IdentityEngine`（仅共用，不另造）。**不新增**第二套队列/封面/身份/收藏/缓存；不复活旧 `CoverResolver`、旧 `CoverImageCache`、旧 `MyPlaylistStore`。
5. **最大风险不是“接口挂了”，而是三件事**：① 旧版 `Documents/my_playlists.json` 的迁移**没有接到 v3 启动**，而迁移器把旧 `importedAt`（2001 纪元秒）原样写入，心动读取却按 Unix 纪元秒解释，升级后旧歌单既看不见、时间也错约 31–32 年；② 短链展开与酷狗 gcid H5 是本方案最脆弱的两段，且短链本轮未验；③ 部分失败/重复导入的旧语义（静默部分成功）会把完整快照替换成残缺快照，v3 必须明确失败策略。详见 §3.3、§5、§6。
6. **工作量（推断，含单测/夹具，不含真机排队与外部接口返工）**：总计约 **9–13 人日**；其中基座+存储/引擎 2.5–3.5、UI 2.0–2.5、QQ 0.5–0.75、酷我 0.5、网易 1.0–1.5、酷狗 1.0–1.5、短链 0.5–1.0、集成/闸/真机证据/裁判 1.5–2.5。多 Agent 并行日历约 2–3 天。
7. **建议一次做一个 IMP 片、一次交付四平台**；内部按“基座 → 酷我（复用最多）→ QQ（最简单）→ 网易（trackIds 最绕）→ 酷狗（H5 最脆）→ 短链”落，**不要单独给老板发只支持 2 平台的半成品包**（老板 12-21 明确要四平台）。若老板明确接受分批，可先交 QQ+酷我，但设置页/说明必须如实只写两平台。
8. **必须老板拍板的点**（完整选项见 §6）：入口位置、导入后是否自动播放、分享文案/短链范围、失败是否保留部分、旧版 `my_playlists.json` 迁移时机、无登录/cookie 边界、四平台是否接受分批、酷狗 gcid 是否归一为数字 ID、列表删除入口、封面缺失是否另开封面链、随机按钮连点语义。

---

## 1. 诉求、既有口径与范围

### 1.1 老板原话（12-21，当前会话）

来自 `session-11fd9e01-50c4-4437-9808-cf523bd06a65` 第 1 轮用户消息（`ceo_read_session` 只读）：

> “第七，导入歌单的功能还没有做好，要支持酷狗，酷我，qq，网易四平台的分享链接，可以参考旧版”
>
> 同一条还要求：“在我们的架构上进行优化而不是再次回到了旧版的垃圾架构”“可以先列出详细的需要完善的点，其次列判据，然后开始找问题，找方案，不懂需求或者遇到冲突的及时问我”。

### 1.2 旧会话口径

- `session-2112ee9c-f698-4168-9b53-80191b76953c`（11-19，评估歌单导入可行性并新增我的歌单模块）：老板要“主页最近播放和最新单曲之间加一个‘我的歌单’模块……点进歌单样式和热门音乐查看全部一样，可以加载一次后写死，往后不再加载，UI 样式和最新单曲一样，右上角留一个查看全部”。见 `docs/dev/SESSION-LESSONS.md:146-150`、`docs/ios/IOS-PLAYLIST-IMPORT.md:3-6`。
- 11-20 追加：① 网易“我喜欢的音乐”只导 6 首的 bug（随后修成 `trackIds` 批量补歌）；② “我的歌单的信息也加缓存机制……导入后点击进入自动加载一次，缓存封面/标题/歌手，退出后台再打开不用再请求”。见 `docs/dev/SESSION-LESSONS.md:152-155`、`docs/ios/IOS-PLAYLIST-IMPORT.md:102-122`。
- `session-33e0f9de-c2b3-4de8-b78d-4a53a75ce0cf`（11-24，随机按钮）：与导入歌单相关的不是“导入”，而是“随机按钮连点必须换歌、且只重抽不出播放页”；旧版最终在 `AudioPlayer.replaceQueue` 用 `ShuffleStart` 排除了当前曲。见 `docs/dev/SESSION-LESSONS.md:287-288`、`ios/JZMusicHelper/Services/PlaybackRules.swift:653-668`、`AudioPlayer.swift:775-786`。**v3 的 `QueueStarter.shuffleAll` 并未排除当前曲**（见 §3.4），导入歌单详情若直接复用它，会继承这个相邻缺口——必须单独处理，不能在导入页另写随机。

### 1.3 需求、架构、计划原始口径

| 来源 | 原文/要点 | 行号 |
|---|---|---|
| 需求 §5.11 IMP | FR-IMP-001 四家公开歌单分享链接/整段分享文案；FR-IMP-002 本地快照、详情与播放零请求；FR-IMP-003 同平台同歌单重复导入=替换；FR-IMP-004 单歌单上限 1000、大歌单进度、失败明确原因、不假装成功；FR-IMP-005 导入列表/删除/清空、发现页入口、详情播放全部/随机/本页搜索/定位；FR-IMP-006 走同一条取流链、无源/VIP 照常提示 | `docs/requirements/2026-12-12-iOS重写-需求文档.md:586-595` |
| FR-HOME-012 | “我的歌单”模块只在有导入歌单时渲染；没有不占位 | 同上 `:445` |
| D-09 / D-15 | 模块顺序含“我的歌单”在最近播放后、最新单曲前；个性化模块无数据隐藏 | 同上 `:975,981` |
| FR-HB-002 | 心动五路信号含“导入歌单” | 同上 `:602` |
| FR-DATA-001 | 迁移含导入歌单；必须读任意 v2.4.x 旧数据 | 同上 `:263,659` |
| 架构 §4.13 | `PlaylistImportEngine`：链接识别 → 拉取（适配器）→ 生成快照 → 按“平台+歌单 id”替换；零请求详情；上限 1000/进度/明确失败；依赖 `ImportAdapter×4`、`JZCore/ImportRules` | `docs/design/2026-12-13-架构设计/iOS重写-架构设计.md:553-563` |
| 架构 §3.1 / §6.2 / §9.2 | 模块 13（预算 1,400 行）；`Data/ImportedPlaylists.json` 属不可丢记录；`PlaylistImportAdapting` 四家注册于 `AdapterRegistry.imports` | 同上 `:326,1012,1355` |
| M5 计划 | 歌单导入 IMP 属独立后续片；设置页只放说明行、不放占位入口（12-14 拍板） | `docs/dev/v3-M5-plan.md:32,47,128,134` |
| M6 计划 | “我的歌单（按 IMP 状态；未就绪只验隐藏）”；不读迁移文件、不造假 store；IMP 另立片 | `docs/dev/v3-M6-plan.md:18,34,94-95,234` |
| FR-TRACE | 设置页歌单组、`myPlaylists` 隐藏口径已 PASS；“导入后出现”登记 S 级缺口；心动导入通道真机缺口（IMP 未落地） | `docs/requirements/FR-TRACE.md:265,278,300,348,454` |

**范围边界（本审计口径）**：

- “导入歌单”= IMP（网络歌单分享链接 → 本地快照）；**不是** M5-S3 的本地音频文件导入（`JZDomain/LocalLibrary/ImportEngine.swift:14` 的 `ImportEngine`、`ImportSheet`、`ImportMetadataUITests`）。新引擎必须叫 `PlaylistImportEngine`，不要扩展/改名本地 `ImportEngine`，避免两个“导入”混淆。
- 不回到旧架构：不建第二套 `MyPlaylistStore` 单例、不恢复旧 `CoverResolver`/`CoverImageCache`、不在 Discover 层直接读文件、不在视图里解析链接/发请求。
- 不碰账号：四家均匿名公开接口；**不使用、不读取、不保存任何用户 cookie/token**；私密歌单不支持；不做登录。
- 旧版 `ios/` 冻结只读，只抄交互/解析口径，不把旧实现带回来。

---

## 2. 旧版实现取证（iOS v2.4.x）

> 以下除非特别标注，均为 `[旧代码]` 直接读取；旧文档与旧代码有出入的地方单独列出（§2.2.4、§2.6）。

### 2.1 入口、展示面与数据流

| 位置 | 旧版事实 | 证据 |
|---|---|---|
| 设置 → 导入歌单 | 唯一导入/管理入口；未导入时右侧写“QQ / 网易 / 酷我 / 酷狗”，已导入写“已导入 N 个”；`NavigationLink` 进 `ImportPlaylistView` | `ios/JZMusicHelper/Views/SettingsView.swift:105-120` |
| 导入页 | `Form`：粘贴框（URL 键盘、3–6 行）+“从剪贴板粘贴”+“导入”；进度 `StatusLine`“正在读取歌单…大歌单要十几秒”；错误/成功 `StatusLine`；支持范围说明；“已导入（N 个）”列表（`.onDelete` 左滑删）+“清空已导入歌单”二次确认 | `Views/MyPlaylistViews.swift:418-535` |
| 发现页模块 | `myPlaylistsSection` **只在 `playlists` 非空时渲染**；位于 `recentSection` 与 `newSongsSection` 之间；标题“我的歌单”+“N 个”+“查看全部”→`MyPlaylistsView`；横滑 `MyPlaylistCard`（300×100，左封面 + 右同图糊底 + 平台徽标/名称/创建者/“N 首 · 平台”） | `Views/DiscoverView.swift:42-66,436-470`；`Views/MyPlaylistViews.swift:19-144` |
| 我的歌单整页 | `ScrollView+LazyVStack`；空态“还没有导入歌单 / 在「设置 → 导入歌单」里粘贴分享链接”；行 52 封面+名称+`N 首 · 平台[ · 创建者]`+chevron；**无删除/无长按**；点行进详情 | `Views/MyPlaylistViews.swift:148-220` |
| 歌单详情 | `ScrollViewReader`；头图 96（空则首曲封面）+名称+meta；播放全部/随机；本页搜索；定位；行 `SongRow`（收藏心、名次 `index+1`）；点行以当前可见列为队列；**零网络/零 loading**；右上垃圾桶→确认删除→dismiss；歌单不存在空态 | `Views/MyPlaylistViews.swift:227-414` |
| 侧栏 | 只有“助眠模式”一个入口；**没有**我的歌单/导入入口；旧版“更多入口陆续搬进来”是页脚文案 | `Views/DiscoverSidebar.swift:55-82` |
| 心动 | 导入歌单是第五路信号（权重 0.70 / 半衰期 30 天）；`for playlist in MyPlaylistStore.shared.playlists`；候选池按 `song.id` 跨歌单去重、首见歌单名保留、理由“来自你导入的《…》”；旧 `HeartbeatRules` 权重表 | `Services/HeartbeatEngine.swift:371-377,492-519`；`docs/ios/IOS-HEARTBEAT.md:15-68` |
| 元数据回写 | 旧 `MetadataWriter.apply` 同时更新 `DownloadManager`、`LibraryStore`、`MyPlaylistStore`、`AudioPlayer` 并发通知；`MyPlaylistStore.applySongMetadata` 按 `song.id` 替换快照内歌曲 | `Services/MetadataWriter.swift:26-30`；`Models/MyPlaylistStore.swift:66-83` |
| 其他联动 | 随机起播走 `replaceQueue`（2.4.100 后 `ShuffleStart` 排除当前曲）；本页搜索走 `SongListFilter`（身份键）；定位走统一 `SongLocator`；收藏走 `LibraryStore.isFavorite/toggleFavorite` | `Views/MyPlaylistViews.swift:377-413`；`Services/PlaybackRules.swift:653-668`；`Services/SongListFilter.swift:21-73`；`docs/dev/SESSION-LESSONS.md:166,287-288` |

**旧文档漂移（以实际代码为准）**：

| 旧文档写法 | 实际代码（HEAD 旧线） | 影响 |
|---|---|---|
| `IOS-PLAYLIST-IMPORT.md:67` 整页“长按可删” | `MyPlaylistsView` **没有**长按/contextMenu/onDelete；删除只在详情工具栏和导入页 `.onDelete`（`MyPlaylistViews.swift:148-186,327-354,489-510`）；12-07 `27f583d3` 已全局下线长按 | v3 不应按文档恢复长按；列表是否加删除要单独拍板 |
| `IOS-PLAYLIST-IMPORT.md:80` 酷我“rid 去 `MUSIC_` 前缀” | `KuwoPlaylist.release` 直接 `platformID: rid`（`KuwoPlaylist.swift:309-317`），未剥；v3 取流侧 `StreamEndpoints.kuwoRID` 才剥（`StreamEndpoints.swift:104-110`） | 快照存原始 rid 即可；不要照文档在解析层乱改 ID |
| `IOS-PLAYLIST-IMPORT.md:60` “一次最多 1000 首” | QQ `parseQQ` 没有截断（`PlaylistImport.swift:273-304`）；Netease/Kuwo/Kugou 有 | v3 必须在引擎统一截断到 1000，不能只靠适配器 |
| `MyPlaylistViews.swift:468` 文案“私密歌单和「我喜欢的音乐」读不到” | §5.1 已修：公开的“我喜欢的音乐”可通过 `trackIds` 补歌；实际公开歌单可读、私密才行不通 | v3 文案不要照抄这句；应写“仅公开歌单；私密歌单不支持” |
| `IOS-PLAYLIST-IMPORT.md:46-48` “整份存本机、之后不再联网” | 详情/列表零歌单请求成立；**播放仍走既有取流适配器**（旧文档 §5.6 也写明） | FR-IMP-002 的“零请求”限定为歌单列表/详情；播放/封面仍按现有管线 |

### 2.2 链接形态与识别算法

#### 2.2.1 旧版支持的形态（链接样例已脱敏）

| 平台 | 形态 | 样例 | 旧版结果 | 证据 |
|---|---|---|---|---|
| QQ | 微信/i2 分享页（query `id`） | `https://i2.y.qq.com/n3/other/pages/details/playlist.html?hosteuin=***&id=8887675900&appversion=200908&ADTAG=wxfshare&appshare=iphone_wx` | `.qq`, `8887675900` | `SelfTest/main.swift:4226-4232`；`PlaylistImport.swift:145-148` |
| QQ | 网页版路径 | `https://y.qq.com/n/ryqq/playlist/8887675900` | `.qq`, `8887675900` | `SelfTest:4233-4235`；`PlaylistImport.swift:149-151` |
| QQ | 短链（不带 id） | `https://c6.y.qq.com/base/fcgi-bin/u?__=***` | `detect` 返回 nil，交给 `resolve` 跟 302 后从落地 URL 再认 | `SelfTest:4259-4260`；`docs/ios/IOS-PLAYLIST-IMPORT.md:33-34`；`PlaylistImport.swift:196-224` |
| 网易 | 网页 query | `https://music.163.com/playlist?id=3778678` | `.netease`, `3778678` | `SelfTest:4236-4238` |
| 网易 | 网页 hash 路由 | `https://music.163.com/#/playlist?id=3778678` | `.netease`, `3778678`（参数在 `#` 后） | `SelfTest:4239-4241`；`PlaylistImport.swift:137-143` |
| 网易 | App 分享 | `https://y.music.163.com/m/playlist?id=3778678&userid=***` | `.netease`, `3778678` | `SelfTest:4242-4244` |
| 网易 | 短链 | `https://163cn.tv/***` | `detect` nil；`resolve` 302 后从落地 URL 再认（旧文档实测落 `y.music.163.com/m/playlist?id=7547299268&userid=***`） | `docs/ios/IOS-PLAYLIST-IMPORT.md:33-34,102-107`；`SelfTest` 无短链断言（`[旧文档+旧代码]`，未独立复测） |
| 酷我 | 网页详情 | `https://www.kuwo.cn/playlist_detail/1082685104` | `.kuwo`, `1082685104` | `SelfTest:4245-4247` |
| 酷我 | 移动 H5 详情 | `https://m.kuwo.cn/newh5app/playlist_detail/1082685104?f=wx` | `.kuwo`, `1082685104` | `SelfTest:4248-4250` |
| 酷我 | 短链 | 旧代码/旧文档未列出酷我专属短链；只要是 `*.kuwo.cn` 且能识别出 `playlist_detail`/`playlist`/`pid`/`id` 即认 | 无独立短链样例（`[未验]`） | `PlaylistImport.swift:166-174,206-213` |
| 酷狗 | 新版 gcid 分享页 | `https://m.kugou.com/songlist/gcid_3z9vj1svz2yz0c4/?src_cid=3z9vj1svz2yz0c4` | `.kugou`, `gcid_3z9vj1svz2yz0c4`；拉取时再从 H5 抠数字 `specialid` | `SelfTest:4251-4253`；`PlaylistImport.swift:176-179,507-523` |
| 酷狗 | 老版数字页 | `https://www.kugou.com/yy/special/single/5988470.html` | `.kugou`, `5988470` | `SelfTest:4254-4256`；`PlaylistImport.swift:180-185` |
| 酷狗 | 短链 | `https://t1.kugou.com/***` | 旧文档列为短链；`detect` nil，`resolve` 跟 302 后从落地 URL 再认 | `docs/ios/IOS-PLAYLIST-IMPORT.md:33-34`；无旧测试样例（`[旧文档+旧代码]`，未独立复测） |
| 分享文案 | 任意前后文本包着链接 | `【QQ音乐】2001-2010 https://i2.y.qq.com/...&id=8887675900 复制打开`；`看这个 https://music.163.com/playlist?id=3778678.` | 抠第一个 `http` 链接；切中文标点/空白；去句末英文标点 | `SelfTest:4231-4232,4263-4265`；`PlaylistImport.swift:96-110` |

**反例（旧版会拒绝）**：`https://y.qq.com/n/ryqq/songDetail/003UkWuI0E8U0l`（单曲页，无 `playlist` 路径/query）→ nil；纯文字/空串 → nil（`SelfTest:4257-4262`）。  
**旧版没有覆盖、但代码实际会误认的反例（`[推断]`，直接由旧 `detect` 逻辑推出）**：`https://music.163.com/song?id=123` 会被当成网易歌单 `123`（host 后缀 163.com + 任意 query `id`，`PlaylistImport.swift:155-163`）；`https://y.qq.com/n/ryqq/songDetail?id=123` 会被当成 QQ 歌单 `123`（`:145-148`）；`https://www.kuwo.cn/play_detail/123?id=123` 若带 `id` 同样会误认（`:166-168`）。**v3 必须做路径白名单，不能照抄这种“任意 host+id”规则**（见 §4.4）。

#### 2.2.2 旧版解析算法（逐步）

1. **提取 URL**：`trim` 后找第一个 `"http"` 子串；从该处截断；遇空白或 `，。；、）】「」"'<>` 终止；再去掉末尾 `, . ! ? ; :`。`PlaylistImport.swift:96-110`。局限：只认小写 `http`；不把 `] ) }` 等列终止符（靠后续数字前缀兜底）；整串 `removingPercentEncoding` 可能把 `%26` 解成 `&`（`:124`）——v3 建议用 `https?://` 正则 + URLComponents，不整串解码。
2. **主机归一**：host 小写，去一个 `www.` 前缀；`hasSuffix("." + family)` 判家族；QQ 认 `qq.com`，网易认 `163.com`/`163cn.tv`，酷我认 `kuwo.cn`，酷狗认 `kugou.com`。`PlaylistImport.swift:125-128,145-187,206-213`。
3. **合并 query 与 hash 参数**：`comps.queryItems` 全部小写 key 进字典；若 `fragment` 含 `?`，把 fragment 当前缀 `/` 再做 `URLComponents`，query 也 absorb，并拼 path。`PlaylistImport.swift:130-143`。
4. **按平台取 ID**：
   - QQ：`query[id|disstid|songlistid]` 取数字前缀；否则 path 中 `playlist/<id>` 的数字前缀。
   - 网易：`query[id]` 取数字前缀；否则 path 中 `playlist/<id>`。
   - 酷我：`query[pid|id]`；否则 path 中 `playlist_detail/<pid>` 或 `playlist/<pid>`。
   - 酷狗：任一 path 组件以 `gcid_` 开头 → 整个组件作 `sourceID`；否则 `query[specialid|listid]`；否则 path 中 `single/<id>`。
   - `digits()` 只取字符串开头的连续数字；`numberAfter()` 找精确 path 段。`PlaylistImport.swift:145-187,228-239`。
5. **短链展开**：`resolve(_:)` 先 `detect`；认不出且原 host 是已知家族时，`followRedirect(url)`：用移动 UA GET 该 URL，`URLSession` 自动跟 302，要求最终 HTTP 状态 `200..<400`，取 `response.url`（最终落地 URL），再 `detect(final.absoluteString)`。旧版只取一次链路（URLSession 内部可跟多跳），超时 `NetTimeouts.media = 15s`。`PlaylistImport.swift:196-224`；`APIClient.swift:9-32,45-46`。
6. **失败**：认不出 → `PlaylistImportError.unrecognized`；歌单空 → `.empty`；私密/失效/接口打不开 → `.blocked(原因)`；网络错误直接由底层 `APIError` 抛到页面。`PlaylistImport.swift:53-71,243-270,331-365,460-486,501-565`。

#### 2.2.3 旧版没有验证的部分

- 短链展开在旧 SelfTest 里**只有** `detect(short) == nil`（`SelfTest:4259-4260`），没有“302 后识别成功”的自动断言；`163cn.tv/blnw8qCg` 的成功来自旧文档真机记录（`IOS-PLAYLIST-IMPORT.md:104-107`）。
- 旧代码 `followRedirect` 不校验最终 host（`detect` 只认已知家族，所以未知 host 会返回 nil）；不限制协议/内网；v3 应显式校验最终 URL 必须 `https` 且 host 在白名单。

### 2.3 四平台接口、分页与字段映射（旧版）

**通用**：全部匿名 HTTPS GET，无签名、无 cookie；UA 为移动 Safari（`APIClient.mobileUA`，`APIClient.swift:45-46`）；旧 `APIClient` 默认 `Referer: https://music.qq.com/`（`:83`），需要平台 Referer 的调用处显式覆盖。旧版超时常量：`request=15s`、`api=20s`、`media=15s`（`APIClient.swift:9-32`）；导入调用点分别显式传 25/20/15/25s，见下。

#### 2.3.1 QQ 音乐

- 请求：`GET https://c.y.qq.com/qzone/fcg-bin/fcg_ucc_getcdinfo_byids_cp.fcg?type=1&json=1&utf8=1&onlysong=0&new_format=1&format=json&disstid=<id>`，`Referer: https://y.qq.com/`，旧超时 25s。`PlaylistImport.swift:255-270`；旧文档 `IOS-PLAYLIST-IMPORT.md:17`。
- 分页：**无分页、单次请求**；旧代码不按 `songnum` 截断，也不套 `maxSongs`。`PlaylistImport.swift:84-89,273-304`。
- 元信息：`cdlist[0].dissname`（名）、`nickname`/`nick`（创建者）、`logo`（封面，http→https）。`PlaylistImport.swift:295-303`。
- 曲目映射：`songlist[]`：
  - 丢弃：缺 `mid`、缺 `name`、重复 `mid`（按 `Song.id` 去重只留第一次）。
  - `platformID = mid`；`singer = singer[].name` 用 `/` 连接；`album = album.name`；
  - 封面：`album.mid` 非空 → `https://y.gtimg.cn/music/photo_new/T002R300x300M000{albumMid}.jpg`；
  - 时长：`interval` 秒。
  `PlaylistImport.swift:273-304`；`SelfTest:4270-4323`。
- 失败：`getJSON` 抛错；`parseQQ` 找不到 `cdlist[0]` 或去重后为空 → `.empty`。没有 `code/subcode` 判定（v3 应显式判 `code == 0`；实测 `code=0, subcode=0`）。
- 旧版实测：2026-11-19 返回 102 首；本轮探针 2026-12-21 仍返回 `songnum=102, songlist_count=102`（§5）。

#### 2.3.2 网易云音乐

- 主请求：`GET https://music.163.com/api/v6/playlist/detail?id=<id>&n=1000&s=8`，`Referer: https://music.163.com/`，旧超时 25s。`PlaylistImport.swift:321-336`；旧文档 `IOS-PLAYLIST-IMPORT.md:18`。
- `n` 上限 1000；旧版 `trackIDs.prefix(1000)`；`maxSongs` 同。`PlaylistImport.swift:341,426-438`。
- 元信息：`code` 若存在必须 200；`playlist.name`、`creator.nickname`、`coverImgUrl`（http→https）。`PlaylistImport.swift:393-402`。
- 曲目映射（详情 `tracks[]` 与补歌 `songs[]` 两套字段都认）：
  - `platformID = id`（字符串/数字都收，`0`/空丢弃）；`name`；
  - 歌手：`ar[].name` 或 `artists[].name`（逐项）用 `/` 连接；
  - 专辑：`al.name` 或 `album.name`；封面：`al.picUrl` 或 `album.picUrl`（http→https）；
  - 时长：`dt` 毫秒优先，`duration` 毫秒兜底，`/1000.0`。
  `PlaylistImport.swift:405-422`；`SelfTest:4326-4427`。
- **“我喜欢的音乐”截断补歌**：
  - `trackIds` 是歌单全量顺序来源；详情 `tracks` 在 `specialType=5` 匿名访问时可能只回 6 首（旧文档实测 729 首只回 6）。
  - `trackIDs.count > primary.count` 时，把 `trackIds` 里不在 `primary` 的 id 分批，每批 **200** 个，`GET https://music.163.com/api/song/detail?ids=[...]`（方括号/逗号百分号编码），`Referer: https://music.163.com/`，旧超时 25s；500 个会回空数组，所以用 200。
  - `mergeNetease` 按 `trackIds` 顺序合并；`trackIds` 里取不到的 id 跳过；`trackIds` 为空退回 `primary` 原序。
  - 补歌失败用 `try?` 静默跳过，仍可能以“成功”收尾（**旧版缺陷**）。`PlaylistImport.swift:319-375,426-438`；旧文档 `IOS-PLAYLIST-IMPORT.md:102-122`；`SelfTest:4380-4451`。
- 失败：`code != 200` 或没有 `playlist` → `.blocked("网易云歌单打不开（私密歌单或链接已失效）")`；合并后无歌 → `.empty`。`PlaylistImport.swift:331-365`。
- 旧版未做：`privacy` 显式判定、`trackCount` 与实得数不一致的提示、补歌失败提示。

#### 2.3.3 酷我音乐

- 请求：复用 `KuwoPlaylist.fetchDetail(pid:page:)`：`GET https://wapi.kuwo.cn/api/www/playlist/playListInfo?pid=<pid>&pn=<page>&rn=100&httpsStatus=1`，`Referer: https://www.kuwo.cn/`，旧超时 20s。`KuwoPlaylist.swift:107-110,168-181`；`PlaylistImport.swift:460-486`。
- 分页：`pn` **0-based**；每页 100；最多 10 页（`maxPages=10`）；循环停止条件：第 0 页失败 → `.blocked("酷我歌单打不开（私密歌单或链接已失效）")`；后续页失败 → `break` 保留已取部分；`releases.count < pageSize` 或已取 ≥1000 → 停。`PlaylistImport.swift:460-486`。
- 元信息：`data.name`、`data.img`（http→https）、`data.userName`/`uname`；`id = pid`。`KuwoPlaylist.swift:276-290`；`PlaylistImport.swift:477-485`。
- 曲目映射：复用 `KuwoPlaylist.release(from:)`：
  - `platformID = rid`（丢弃空/`"0"`）；不剥 `MUSIC_`（见 §2.1 漂移；v3 取流侧会剥）；
  - `name`、`artist` 整串（`&` 等保留；旧 `Song.singer` 不拆）、`album`；
  - 时长：`duration` 秒 + `songTimeMinutes`（mm:ss）取“更可信”的一个：`duration<=0` 用 mm:ss；`mm:ss>0` 且差 >5 秒用 mm:ss；否则用秒；
  - 旧版 `Song.picURL = nil`（2.4.121 起酷我封面链被删；歌单头图仍用 `data.img`）；v3 现有 `KuwoPlaylistParser` 会读 `pic`（`DiscoverSongRow.parse(item, coverKeys: ["pic"])`），**新旧不一致，见 §2.6**。
  - 旧 `rawReleases` 会过 `JunkAudioRules.filterReleases`（删 DJ/变速/鬼畜等行），**旧导入实际也受此影响**；旧文档未提。`KuwoPlaylist.swift:194-206,298-338`。
- 去重：按 `Song.id` 只留第一次（`PlaylistImport.swift:476,603-606`）；保留接口顺序（`parseDetail` 不排序；排序只用于“最新单曲”`ordered`）。`KuwoPlaylist.swift:276-290,344-357`。
- 旧版未做：`total` 与实得数不一致提示；后续页失败提示。

#### 2.3.4 酷狗音乐

- **数字 `specialid`**（老链接）：
  - 曲目：`GET https://mobiles.kugou.com/api/v3/special/song?specialid=<id>&page=<1..>&pagesize=100&version=8000&plat=0`，`Referer: https://m.kugou.com/`，旧超时 20s；`page` **1-based**；每页 100；最多 10 页；`data.info[]`、`data.total`；停：`list.count < 100` 或 `songs.count >= total` 或 ≥1000；每页失败 → `break`（保留部分）；最终无歌 → `.blocked("酷狗歌单里没读到歌曲（私密歌单或链接已失效）")`。`PlaylistImport.swift:496-499,538-555`。
  - 元信息（可选）：`GET https://mobiles.kugou.com/api/v3/special/info?specialid=<id>&version=8000&plat=0`，`Referer: https://m.kugou.com/`，旧超时 15s；`data.specialname`、`data.nickname`、`data.imgurl`/`data.cover`；**失败用 `try?` 忽略**，保留 H5/默认名，不失败。`PlaylistImport.swift:492-494,526-536`。
  - 曲目映射：`platformID = hash`；丢弃缺 `hash`/缺 `filename`；`filename` 按第一个 `" - "` 切“歌手 - 歌名”（没分隔符整条当歌名；`\/` 先还原为 `/`）；`album = ""`；时长 `duration` 秒；封面 `trans_param.union_cover`：`{size}`→400、`\/`→`/`、http→https。`PlaylistImport.swift:569-598`；`SelfTest:4454-4486`。
- **`gcid_xxx`**（新版分享页）：
  - 先 `GET https://m.kugou.com/songlist/<gcid>/`（含 `gcid_` 前缀），`Referer: https://m.kugou.com/`，旧超时 20s；从 HTML 内联 state 正则 `"specialid"\s*:\s*"?(\d+)"?` 抠数字 id；再可选抠 `"name"`、`"cover"`；抠不到 → `.blocked("这个酷狗歌单链接解析不出歌单 id（可能已失效）")`；之后走上面数字 id 的 info + 分页。`PlaylistImport.swift:507-555`。
  - 源 ID：旧版把 `gcid_xxx` 当 `sourceID`（与数字链接的同一歌单会变成两条），是旧文档明确登记的已知边界（`IOS-PLAYLIST-IMPORT.md:57-59`）。
  - 本轮探针：H5 页 200、5.4s、内联 `specialid=8268942`、name 是 `\uXXXX` 转义串、cover 存在（§5）。旧 `TextClean.text` 会解 `\uXXXX`；v3 必须用带 `\uXXXX` 解码的清洗（`DiscoverText.clean` 会；`SearchText.decodeEntities` 不会）。

#### 2.3.5 旧版转成 `Song` 的统一口径

- `Song.make` 做 `TextClean.text` 清洗（解 `\uXXXX` + HTML 实体 + NBSP/零宽 + trim）；`Song.id = "\(platform.rawValue)_\(platformID)"`。`Models/Song.swift:84-127,213-246,318-331`；`SelfTest:4318-4320,4479-4486`。
- 字段：`platform`（四家枚举）、`platformID`（QQ mid / 网易 id / 酷我 rid / 酷狗 hash）、`name`、`singer`（多歌手 `/` 连接）、`album`、`duration`（秒）、`picURL`（尽量 https；酷我旧版为 nil）、`meta=nil`、`original=nil`。
- 去重：**只看 `Song.id`（平台 + 平台 ID）**，不跑 `NameMatch`/相似度；同歌单内同 ID 留第一次；跨平台同一首歌不去重；跨歌单不去重（心动候选池另行按 `song.id` 去重）。`PlaylistImport.swift:603-606`；`HeartbeatEngine.swift:371-377`。
- 这个 ID 直接作为后续播放/取流/收藏/下载/最近播放的身份：`Song.id` 与 v3 `TrackID.key` 同构（平台 raw + `_` + 平台 ID），因此导入后不需要再搜索、再判身份。`Models/Song.swift:231`、`SelfTest:4320`。

### 2.4 入库、替换、上限、失败、刷新、删除

| 项 | 旧版事实 | 证据 |
|---|---|---|
| 模型 | `ImportedPlaylist { platform, sourceID, name, creator, cover: String, songs: [Song], importedAt: Date }`；`id = "\(platform)_\(sourceID)"`；`metaLine = "N 首 · 平台显示名[ · 创建者]"` | `PlaylistImport.swift:30-49` |
| 落盘 | `Documents/my_playlists.json`，`JSONEncoder().encode(playlists)` 直接写（`.atomic`）；无信封/无版本/无 `.bak`；读坏 `try?` 静默空 | `MyPlaylistStore.swift:22-25,97-108` |
| 写入时机 | 先网络取完整快照，再 `add`（替换/插入 0）并 `save`；取失败不改已有 | `MyPlaylistStore.swift:46-61`；`PlaylistImport.swift:243-251` |
| 重复导入 | `replacing(existing, fresh)`：先过滤掉同 `id`，再把 fresh 插到 0；`importedAt` 换新；同平台同歌单号即替换；酷狗 gcid/数字两形态例外 | `PlaylistImport.swift:616-621`；`MyPlaylistStore.swift:58-61`；`SelfTest:4507-4529`；旧文档 `:51-59` |
| 顺序 | 新导入最前；旧数据保持数组顺序；详情行号 `index+1` | `MyPlaylistStore.swift:58-61`；`MyPlaylistViews.swift:377-391` |
| 上限 | 常量 `pageSize=100 / maxSongs=1000 / maxPages=10`；Netease/Kuwo/Kugou 执行；**QQ 没执行** | `PlaylistImport.swift:84-89,276-294,341,472,546` |
| 进度 | 只有静态文案“正在读取歌单…大歌单要十几秒”；无数字进度、无取消 | `MyPlaylistViews.swift:452-455` |
| 刷新 | **没有刷新**；导入后是历史快照；发现页下拉刷新也不重取；要更新只能重新导入同链接（替换） | `docs/ios/IOS-PLAYLIST-IMPORT.md:91-94`；`MyPlaylistViews.swift:227-414` |
| 删除 | 详情右上垃圾桶→`confirmationDialog`“删除「X」？”→`store.remove(id)`→dismiss；导入页列表 `.onDelete` 单删、底部清空二次确认；整页/发现模块无删除；删除不影响收藏/下载/当前播放队列（快照独立） | `MyPlaylistViews.swift:327-354,473-511`；`MyPlaylistStore.swift:85-93` |
| 失败 | `.unrecognized/.empty/.blocked` 给用户；**部分失败静默保留部分**（Netease 补歌 `try?`；Kuwo/Kugou 后续页失败 `break`）；保存失败 `try?` 静默；重新导入部分成功会**替换**旧完整快照 | `PlaylistImport.swift:348-355,464-474,540-550`；`MyPlaylistStore.swift:97-100` |
| 重入/损坏 | 读坏文件静默当空；旧版无诊断/无备份恢复 | `MyPlaylistStore.swift:102-108` |

### 2.5 旧版展示、播放、收藏、心动、元数据的完整链

1. **发现页模块**：非空才出现；横滑全部歌单；点卡进详情；“查看全部”进整页；旧版“未导入时发现页保持原样、不占位、不留标题、无引导”（`DiscoverView.swift:436-470`、`IOS-PLAYLIST-IMPORT.md:3-6,71-72`）。
2. **整页/详情**：整页无删除/无长按；详情零网络；播放全部 = `play(visibleSongs, at: 0)`；随机 = `replaceQueue(visibleSongs, shuffle: true)`；点行 = `play(visibleSongs, at: index)`，队列是当前可见列（本页搜索后为筛后列），**不是单曲**；`library.recordPlayed(songs[index])`；`router.showPlayer = true`。`MyPlaylistViews.swift:291-293,377-413`；`SongListPlay.swift:4-18`；`PlaybackRules.swift:853-858`。
3. **收藏**：行内 `SongRow` 心形，`LibraryStore.isFavorite(song)`/`toggleFavorite`；依赖 `Song.id`；不写回歌单快照。`MyPlaylistViews.swift:382-390`。
4. **本页搜索/定位**：`SongListFilter` 用 `NameMatch.identityKey` 做包含匹配；定位走统一 `SongLocator`/`LocateNowPlayingButton`（旧版 2.4.34 起）；`MyPlaylistViews.swift:250-259,337-342`。
5. **随机连点**：2.4.100 起 `replaceQueue(shuffle:)` 用 `ShuffleStart.index` 排除当前曲；2.4.101 起随机不弹播放页（与 `playAll` 区分）。`AudioPlayer.swift:775-786`；`PlaybackRules.swift:653-668`；`SESSION-LESSONS.md:287-288`。
6. **心动**：导入快照是第五路信号（`importedAt` 参与时间衰减，半衰期 30 天）；候选池来自各导入歌单，先按 `Song.id` 去重、首见歌单名保留；理由含歌单名；`HeartbeatEngine.swift:371-377,492-519`；`HeartbeatPolicies.swift` 对应 v3 同参数（权重 0.70 / knee 120 / 30 天，`JZCore/Policies/HeartbeatPolicies.swift:8-24`）。
7. **元数据回写联动**：旧 `MetadataWriter.apply` 同步更新已下载记录、收藏/最近、导入快照、正在播放，并发通知；`MetadataWriter.swift:26-30`；`MyPlaylistStore.swift:66-83`。
8. **封面**：卡片/行/详情优先用歌单 `cover`，空则首曲 `picURL`；行封面走 `SongRow`/`CoverImageCache`；旧 `Song.picURL` 对酷我为空时靠 `CoverResolver` 兜底（旧版独有）。`MyPlaylistViews.swift:134-143,193-196,365-368`；`docs/ios/IOS-PLAYLIST-IMPORT.md:76-83`；`work/m6-legacy-research.md:20`。

### 2.6 旧版缺陷、边界与“不要照抄”的清单

| # | 旧版行为 | 问题 | v3 建议 |
|---|---|---|---|
| 1 | 网易补歌失败 `try?`、Kuwo/Kugou 后续页失败 `break` | 静默部分成功；重新导入时可能把完整旧快照替换成残缺新快照 | 见 §6-4：默认整次失败不落盘（原子）；任何部分结果必须显式可见 |
| 2 | `MyPlaylistStore.save` `try?` | 写盘失败仍提示成功，重启后丢失 | 保存失败必须上抛、不改内存状态、不提示成功（G03） |
| 3 | `load` `try?` 静默空 | 文件损坏无声丢歌单 | 走 `JSONFileStore`：主文件→`.bak`→诊断；不可恢复时明确提示，不静默覆盖 |
| 4 | QQ 不套 `maxSongs` | 违反 FR-IMP-004 上限 1000 | `ImportPolicies.maxSongs` 在引擎/统一截断层执行；所有平台一致 |
| 5 | 酷狗 gcid 与数字链接各自为 ID | 同一歌单两种链接会存两条 | 新导入统一把 `specialid` 数字作为 `sourceID`；旧迁移 gcid 残留登记已知边界（§6-8） |
| 6 | `detect` 任意 `*.163.com`/`*.qq.com` + 任意 `id` | 单曲/专辑页可能被误认成歌单 | 路径白名单（§4.4）；只用 URLComponents，不整串 percent-decode |
| 7 | 网易 `tracks` 截断只补 `trackIds` | `trackIds` 缺失/接口改版时仍可能只导 6 首 | 支持两套字段；`trackIds` 补歌；补歌失败不假装成功；`reportedTotal` 与实得数不一致时明确提示/失败 |
| 8 | 酷我旧导入套 `JunkAudioRules` 删行；v3 现有解析不删 | 同一平台旧/新行为不一致；删行会少歌 | 推荐保留全部有效行（与 v3 Discover/FR-IMP-002 快照语义一致）；如老板坚持旧过滤，必须登记且不得静默（`work/m6-legacy-research.md:310`） |
| 9 | 酷我旧导入 `picURL=nil`；v3 `KuwoPlaylistParser` 读 `pic` | 新旧封面口径不一致 | 复用 v3 现有 `KuwoPlaylistParser`（读 `pic`，`ImagePolicy` 升 https）；这是“抓源封面”，不是新封面引擎 |
| 10 | 酷狗 `info` 失败静默、gcid H5 依赖页面结构 | 歌单名/作者退默认；H5 改版即失败 | `info` 失败可降级但记诊断；gcid H5 失败明确报错；H5 只此一处、加夹具与真机证据 |
| 11 | 旧文案“我喜欢的音乐读不到” | 与 5.1 修复矛盾 | 新文案只承诺公开歌单；公开“我喜欢的音乐”尽力按 trackIds 读取；私密不支持 |
| 12 | 旧文档写整页长按删除，实际没有 | 按文档做会恢复已被 12-07 下线的长按 | 以实际代码为准；列表删除入口待拍板 |
| 13 | 旧 `importedAt` 为 2001 纪元秒，v3 迁移原样拷贝、心动按 Unix 秒读 | 远旧数据时间错约 31–32 年，心动导入通道权重≈0 | 统一时间基准（§3.3、§4.9），必须修 |
| 14 | 旧元数据回写会同步快照，v3 只有下载记录更新 | 歌单内展示与下载/编辑后不一致 | 不在 IMP 内私造同步；登记为相邻缺口/待拍板（§6-11） |
| 15 | 旧随机连点排除当前曲，v3 `QueueStarter.shuffleAll` 未排除 | 导入歌单“随机”可能连点不换或概率重复 | 修共享 `QueueStarter`（不是导入页）；见 §3.4、§6-10 |

### 2.7 旧版测试与提交证据

- 纯逻辑断言：`ios/SelfTest/main.swift:4223-4265`（链接识别 14 条）、`:4267-4504`（四家解析/去重/请求串/网易补歌/酷狗文件名等）、`:4507-4529`（替换）；文档 `docs/ios/IOS-PLAYLIST-IMPORT.md:124-129`。
- 提交：`77359f02`（首版导入+我的歌单，1514 insertions）、`7091be65`（网易 `trackIds` 补歌，+271）、`e3ad2997`（替换纯函数+断言）、`c9c6a5ce`/`3cbf61e5`（心动第五路/用户说明）、`8461f21d`/`e0fc7f22`（我的歌单 UI 后续对齐/搜索）；`27f583d3`（12-07 全局下线长按）。
- 真机历史反馈：`IOS-PLAYLIST-IMPORT.md:102-122`（“我喜欢的音乐”729 首只进 6 首 → 修）；`SESSION-LESSONS.md:152-155`（2.4.33 出包）；`SESSION-LESSONS.md:287-288`（随机连点）；`IOS-BACKGROUND-ADVANCE.md:173-198`（导入歌单已被旧版当作“内存+磁盘永不刷新快照”，不用改）。

---

## 3. v3 现状取证（HEAD `812304d2`）

### 3.1 已预埋的部分（可直接复用/必须接上）

| 已有件 | 事实 | 证据 |
|---|---|---|
| 模块顺序与隐藏策略 | `DiscoverSectionID.myPlaylists` 在 `recentPlays` 后、`newReleases` 前；`sectionOrder = allCases`；规则 `loading/empty/failure = hidden`、`cachesDaily=false`；标题常量“我的歌单”；`myPlaylistCoverSide=96` | `JZCore/Policies/DiscoverPolicies.swift:42-52,162,185-187,249,349` |
| 本地 section 加载机制 | `DiscoverFeedEngine` 对 `cachesDaily=false` 的 section 每次自动重读/刷新重读；有现成 `recentPlays` loader + `onRecentCleared → model.retry(.recentPlays)` 模式 | `DiscoverFeedEngine.swift:8-11,192-205`；`AppContainer+Discover.swift:73-87`；`DiscoverScreen.swift:163-180` |
| 队列来源 | `QueueOrigin.myPlaylists` 已存在；`QueueSheet` 已把它显示为“来自我的歌单” | `JZCore/Playback.swift:4-19`；`JZFeatures/Player/QueueSheet.swift:183-199` |
| 迁移模型/路径 | `LegacyLayout.importedPlaylists = "Documents/my_playlists.json"`；`MigrationPaths.newFile(.importedPlaylists) = "Data/ImportedPlaylists.json"`；`PlaylistSnapshot` 字段与旧 `ImportedPlaylist` 对应；`MigrationEngine` 有 `.importedPlaylists` 分支写入新文件 | `JZCore/LegacyLayout.swift:9,27-33`；`MigrationModels.swift:8-19`；`LegacyModels.swift:18-48`；`MigrationEngine.swift:147-159,218-219,259-269`；测试 `MigrationEngineTests.swift:79-81` |
| 心动第五路只读口 | `ImportedPlaylistSnapshotReader` 已按 `Data/ImportedPlaylists.json`（`JSONFileStore` 信封 + `[PlaylistSnapshot]`）读取；无文件→空、坏文件→空+诊断、跨歌单按 `TrackID` 去重；已注入 `AppContainer+Heartbeat` | `HeartbeatSignalCollector.swift:62-109`；`AppContainer+Heartbeat.swift:44-51`；测试 `HeartbeatSignalStoreTests.swift:207-223,298-346` |
| 现有四平台基础设施 | `HTTPTransport`/`URLSessionHTTPClient`（Deadline、无缓存）、`SearchEngine`/`SearchAdapters`、`DiscoverEndpoints`、`KuwoPlaylistParser`、`NeteaseDiscoverParser`/`NeteaseDetailFallback`、`ImagePolicy`、`RemoteImage`/`RemoteImageLoaderLive`、`JSONFileStore`、`QueueStarter`、`DiscoverListScaffold`、`FavoriteModel` | 见 §3.4 |
| 现有测试门 | `SettingsUITests` 明确钉住“歌单组只放说明行、不应有入口”；`DiscoverUITests`/`DiscoverFeedEngineTests` 钉住“无 IMP 时我的歌单不出现” | `SettingsUITests.swift:84-91`；`DiscoverUITests.swift:18-19,81-88,219,2475-2483`；`DiscoverFeedEngineTests.swift:971-990` |

### 3.2 缺失清单（IMP 本体全部缺失）

1. **JZCore**：无 `ImportRules`/`ImportPolicies`/`ImportCopy`/`ImportFailureCode`；`TimeBudget` 无导入预算；`FailureCopy` 无导入错误文案。
2. **JZDomain**：无 `PlaylistImportEngine`、无 `PlaylistImportAdapting`/`PlaylistImportServing` 端口、无四家解析器、无导入进度/结果类型、无 `ImportedPlaylist` 展示投影、无导入 Store/写入口。
3. **JZNetwork**：无 `PlaylistImportAdapterRegistry`、无 QQ/酷狗/网易导入适配器、无酷我导入适配器（可复用现有端点/解析）；`HTTPResponse` 无 `finalURL`，短链展开拿不到落地 URL（见 §4.4）。
4. **JZFeatures**：无 `PlaylistImportModel`；无 `ImportPlaylistScreen`；无 `MyPlaylistsScreen`/`ImportedPlaylistDetailScreen`；无发现页卡片/模块；`SettingsPlaylistSection` 仍是说明行。
5. **App**：无引擎/模型装配、无 `discoverLoaderIDs` 的 `.myPlaylists`、无剪贴板读取端口；`RootShellView`/`JZMusicApp` 无 `playlistImport` 注入；`AppContainer` 无导入 engine/model。
6. **迁移接线**：`MigrationEngine` 只在 Domain/测试里；`AppContainer`/`JZMusicApp` 没有调用 `MigrationEngine`、没有迁移完成提示；生产环境 `Data/ImportedPlaylists.json` 目前不会由 App 生成（`AppContainer.swift:87-374` 无相关代码；`startLibraryTasks` 只启收藏+最近，`:385-391`）。
7. **v3 没有 `CoverResolver`**：架构 §5.8 写过 `CoverServing`，但当前代码没有这个类型/协议/实现；实际封面链是“解析时把 `coverURL` 带进 `DisplayedTrack` → `RemoteImage` → `RemoteImageLoaderLive` + `ImagePolicy`”。**不要把旧 `CoverResolver` 当现成引擎引用**。

### 3.3 数据模型与迁移的阻塞缺陷（必须知道）

#### 3.3.1 旧文件 → 新文件字段对照

| 旧 `ImportedPlaylist`（`PlaylistImport.swift:30-49`） | v3 `PlaylistSnapshot`（`LegacyModels.swift:18-48`） | 兼容性 |
|---|---|---|
| `platform: MusicPlatform`（raw：qq/netease/kuwo/kugou） | `platform: String` | 可解；旧只可能是四家（旧 `fetch` 拒绝 `.local`） |
| `sourceID: String` | `sourceID: String` | 一致；酷狗旧 gcid 会带 `gcid_` 前缀 |
| `name/creator: String` | 同 | 一致 |
| `cover: String`（可空串） | `cover: String?` | 可解；空串要当 nil |
| `songs: [Song]` | `songs: [Track]` | 字段名基本一致：`platform/platformID/name/singer/album/duration/picURL/meta/original`；旧 `meta`（`MetaProvenance`，`source` 枚举 raw/`locked` 枚举 raw）与 `TrackMeta`（String/[String]）可解；旧 `original` 与 v3 `OriginalInfo` 同名同型（`mark: Int`、`form` raw）。**本轮未用真实旧文件逐字节验证**（`[推断]` + 旧研究 `work/m6-legacy-research.md:266`） |
| `importedAt: Date` | `importedAt: Double` | **时间基准不一致，见 3.3.2** |

#### 3.3.2 `importedAt` 时间基准错误（P0 级发现）

- 旧 `MyPlaylistStore.save` 直接 `JSONEncoder().encode(playlists)`，**没有设置 `dateEncodingStrategy`**（`ios/JZMusicHelper/Models/MyPlaylistStore.swift:97-99`）；Swift `JSONEncoder` 默认 `.deferredToDate`，`Date` 编码为 **2001-01-01 起的秒数**（reference date），不是 Unix 纪元秒。旧版研究已记录：`work/m6-legacy-research.md:264`（“Swift 默认编码为 2001 纪元秒 Double”）。
- v3 `PlaylistSnapshot.importedAt` 是裸 `Double`（`LegacyModels.swift:25,46`）；`MigrationEngine.readPlaylists` 直接 `JSONDecoder().decode([PlaylistSnapshot].self)` 再原样写新文件（`MigrationEngine.swift:259-269,147-159`），**不转换时间基准**。
- v3 心跳只读口注释与实现都按 **Unix 纪元秒**：`HeartbeatSignalCollector.swift:67,100`（`Date(timeIntervalSince1970: snapshot.importedAt)`）；测试 fixture 用 `1_700_000_000`（`:214,221,305-309`）。
- 迁移测试 fixture 却用了 `780000000`（`MigrationEngineTests.swift:79-81`）：它按 2001 纪元解释是 **2025-09-19**，按 Unix 纪元解释是 **1994-09-19**（`[推断]` 计算：2001-01-01 UTC + 780,000,000s；Unix 1970-01-01 + 780,000,000s）。
- 后果（`[推断]`，基于心动权重公式）：旧快照迁移后，若被心动按 Unix 秒读，年龄约 31–32 年，半衰期 30 天 → 时间衰减 ≈ `0.5^(31*365/30)` ≈ 0；导入歌单第五路几乎失效；若未来 UI 显示导入时间也会错。歌单排序/展示不依赖 `importedAt`，所以界面列表本身不会因它错位，但心动第五路和任何时间语义会错。
- 另一个断层：**迁移没接线**（§3.2-6）。因此目前即使 v3 有心跳只读口，生产中也读不到旧迁移文件；`FR-TRACE.md:454` 已登记“IMP 未落地/迁移才写”缺口；`work/m7-hb-context.md:38` 也记录了“迁移尚未接线”。

**建议修法（唯一口径，不是补丁）**：

1. 在 JZCore 新增纯函数 `ImportRules.normalizedImportedAt(_ raw: Double) -> Double`（常量进 `ImportPolicies`）：`raw > 0 && raw < 1_000_000_000` 视为旧 2001 纪元，加 `978_307_200`；否则原样。阈值只在这里出现一次（G01 放 Policies）。
2. 新引擎写入一律 `now.timeIntervalSince1970`（Unix 秒），与 `HeartbeatSignalCollector` 文档口径一致。
3. `MigrationEngine.readPlaylists` 在写新文件前映射规范化；`ImportedPlaylistSnapshotReader.signals` 读入时也规范化（防旧构建已写的裸值）；这样迁移/已写文件/新导入三条路径同一口径。
4. 迁移测试断言 `780000000` 写出后为 `1_758_307_200`，心跳测试覆盖旧值；M9 真机迁移必须核对 `importedAt` 年龄/心动导入理由。

#### 3.3.3 迁移未接线与旧歌单可见性

- 旧版数据文件仍在旧位置 `Documents/my_playlists.json`；v3 读新位置 `Data/ImportedPlaylists.json`；当前 App **没有运行迁移**，所以升级后旧歌单不会出现在 v3 任何界面（除非重新导入）。原 M6 决策明确“不读迁移文件、不造假 store”（`docs/dev/v3-M6-plan.md:34,94-95`；`FR-TRACE.md:300,348`）；本次 IMP 落地必须决定是否仍沿用（见 §6-5）。
- 若只做 IMP、不接线迁移：新导入/新写入的新文件能被 `ImportedPlaylistSnapshotReader` 读到，心动第五路对新导入生效；旧歌单要等 M9 迁移，或让用户重新导入。
- 若为 IMP 额外写“从旧文件引导”的旁路：**不要**。会形成旧/新两套迁移写路径，且 M9 全量迁移后续可能用旧文件覆盖新文件里用户新导入的歌单。要提前迁移，就应正式接线 `MigrationEngine`（或按类迁移 + 标记），由迁移器统一负责，而不是 IMP 另开一路。

### 3.4 可复用能力与“v3 实际有什么/没有什么”

| 能力 | v3 真实落点 | 导入怎么用 | 注意 |
|---|---|---|---|
| 搜索 | `SearchEngine`/`SearchServing`（`JZDomain/Search/SearchEngine.swift:66-101`；协议 `SearchModels.swift:145-148`） | **导入本身不需要搜索**；若未来缺封面/缺元数据，不要用搜索逐首兜底（1000 首会放大请求）；用现有搜索链的入口由独立需求决定 | 架构/老板口中的 `SearchService` 在 v3 叫 `SearchEngine`/`SearchServing`；没有 `SearchService` 类型 |
| 身份 | `IdentityEngine`（`JZCore/Identity.swift:61-189`） | 本页搜索复用它（`DiscoverListSearchPolicy` → `IdentityEngine.identityKey`，`DiscoverPolicies.swift:277-300`）；歌单内去重只用 `TrackID` 精确匹配，**不要**用 `IdentityEngine.verdict` 删歌单行（会删版本/破坏歌单） | G09 禁止另造相似度/归一化 |
| 队列/起播 | `QueueStarter`（`QueueStarter.swift:6-41`）、`QueueFactory`（`Playback.swift:49-77`）、`PlayerModel.play/playAll/shuffleAll` | 详情用 `DiscoverListScaffold` 或直接 `player.play/playAll/shuffleAll`，传当前可见列，`origin: .myPlaylists` | **相邻缺口**：`shuffleAll` 不排除当前曲（见下） |
| 列表模板 | `DiscoverListScaffold`（`Discover/Shared/DiscoverListScaffold.swift:3-15,102-126,171-228,294-324`）、`PlaylistDetailHero`（`:12-64`）、`SongRow` | 导入歌单详情直接复用：播放全部/随机/本页搜索/定位/心形/行点击整列；仅传 `origin: .myPlaylists` | 旧版名次是“可见列 index+1”；模板 `ranks` 是原序/官方名次，需决定/小改（见 §4.7） |
| 收藏 | `FavoriteModel`/`LibraryStore`（`LibraryStore.swift:88-158`） | 行心形原样复用；收藏不写歌单快照 | 与旧版一致 |
| 封面 | `DisplayedTrack.coverURL` + `ImagePolicy`（`ImagePolicies.swift:19-94`）+ `RemoteImage`（`JZUI/RemoteImage.swift:25-33`）+ `RemoteImageLoaderLive`（`JZPlatform/RemoteImageLoaderLive.swift:5-7`） | 导入解析时把源封面写进 `coverURL`；歌单头图/卡封面用歌单 `cover`，空则首曲 `coverURL`；缺失显示占位 | **没有 `CoverResolver`**；不要为每首歌新增封面搜索/第二套缓存。若老板要求“缺封面自动补”，另立封面链需求（会触碰现有 `ImagePolicy`/搜索预算） |
| 取流/播放 | `PlaybackEngine` → `StreamEngine`（`StreamAdapters`） | 导入歌曲带真实 `platform+platformID`，走同一条取流链；VIP/无源用统一失败文案，不特殊处理 | `StreamEndpoints.kuwoRID` 会剥 `MUSIC_`（`StreamEndpoints.swift:104-110`）；酷狗 hash 校验（`:112-117`） |
| 持久化 | `FileStore`（`Ports.swift:43-47`）、`FileStoreLive`（`:14-42`）、`JSONFileStore`（`:25-112`） | 引擎唯一写 `Data/ImportedPlaylists.json`；信封 + 原子写 + `.bak` 恢复 + 坏文件诊断 | 旧 `MyPlaylistStore.save/load` 的 `try?` 不能继承 |
| 剪贴板 | 只有 `ClipboardWriting`（`SettingsAdminPorts.swift:62-64`）/`PasteboardClipboardLive`（`:6-14`） | 要保留旧版“从剪贴板粘贴”，需新增 `ClipboardReading` 端口 + `PasteboardClipboardLive` 读取实现（Features 不能 `import UIKit`，G02） | 小改，但必须走端口 |
| 短链落地 URL | `HTTPResponse` 只有 `status/headers/body`（`Ports.swift:23-37`）；`URLSessionHTTPClient` 丢弃了 `http.url`（`:26-41`） | 给 `HTTPResponse` 增加可选 `finalURL: URL?`（默认 nil，兼容所有现有构造点），`URLSessionHTTPClient` 填 `http.url`；这是**同一条网络链**的最小扩展 | 不新建第二套 URLSession/重定向解析器 |

**相邻缺口：`shuffleAll` 连点语义**（`[v3 代码]` + `[推断]`）：

- 旧版 2.4.100/2.4.101：`replaceQueue(shuffle: true)` 用 `ShuffleStart.index(ids:currentID:)` **排除当前曲**，连点必换；随机不自动开播放页（`ios/.../AudioPlayer.swift:775-786`、`PlaybackRules.swift:653-668`；`SESSION-LESSONS.md:287-288`）。
- v3 `QueueStarter.shuffleAll`：`QueueFactory.shuffled(visible, seed:)` → `PlaybackShuffle.shuffled` 内部 `order(count:current:-1, seed:)`，**没有传当前曲**，然后固定从 index 0 起播（`QueueStarter.swift:28-35`、`Playback.swift:61-66`、`PlaybackRules.swift:36-57`）。`PlaybackShuffle.order` 本身已有 `current` 参数（`:43-57`），但 `shuffled`/`QueueFactory`/`QueueStarter` 没接上。
- 导入歌单详情若复用 `PlayerModel.shuffleAll(origin: .myPlaylists)`，连点可能仍落在当前曲（概率约 1/N；N 小更明显），与旧版行为不一致。**建议在共享 `QueueStarter`/`QueueFactory` 修一次并加断言，而不是在导入页写第二套随机**；这属于“复用共享引擎时发现的相邻面”，应进 IMP 判据/回归或单开小修。

### 3.5 需求/UI 测试与当前实现的冲突点

| 现有测试/口径 | 当前断言 | IMP 落地时必须怎么处理 |
|---|---|---|
| `SettingsUITests.swift:84-91` | `settings.playlistNote` 存在且含“上线后可用”；`导入歌单` 按钮数=0 | 必改：入口行存在、说明行删除/改文案；不要保留占位与入口并存 |
| `DiscoverUITests.swift:81-88,219,2475-2483` | 无 IMP 时无“我的歌单”标题/section | **默认无导入时仍应成立**；不要因加 loader 就恒显示。Demo 中若带导入夹具，需用独立场景，避免破坏既有“无 IMP 隐藏”用例 |
| `DiscoverFeedEngineTests.swift:971-990` | S2 全量 8 个 loader 时无 `myPlaylists` | 保留“无 loader 不出现”语义；另加“有 myPlaylists loader 且非空/空/失败”测试；App 的 `discoverLoaderIDs` 从 8→9 |
| `FR-TRACE.md:265,278,300,348,454` | 设置页说明行、隐藏口径 PASS，导入后出现=缺口 | IMP 后更新为实际证据；`FR-HOME-012` 从“缺口（部分）”转 PASS；`FR-HB-002` 导入通道真机缺口补上 |
| `docs/dev/v3-M6-plan.md:34,94-95` | 不读迁移文件、不造假 store | IMP 仍应通过引擎/Store 读新文件，不在 Discover 层直接读；迁移是否接线另拍板 |
| `docs/dev/ui-align-research/*` | 设置占位 `settings.playlistNote` 曾被指与 FR-APP-010“无占位入口”冲突；U30/U67 登记 IMP 另立片 | IMP 落地同时收掉该占位；UI 对齐片不重复实现 |

---

## 4. v3 落地方案（在现有架构内，一套引擎）

### 4.1 “一套引擎”边界

| 能力 | 唯一归属 | 复用/新增 | 明确禁止 |
|---|---|---|---|
| 链接识别/分享文案抠 URL/短链候选/平台 ID 归一/时间归一/替换与截断规则、文案 | JZCore：`ImportRules` + `Policies/ImportPolicies` + `ImportCopy` + `FailureCopy` 新增错误码 | **新增（唯一纯规则）** | 视图/适配器/引擎各自写 host、`specialid`、正则、上限、文案 |
| 短链展开（网络重定向）、导入编排、四平台拉取调度、进度、原子落盘、替换/删除/清空 | JZDomain：`PlaylistImportEngine`（actor） | **新增（唯一写入口）** | Features 构造引擎/读文件；Network 读写文件；适配器直接写快照；第二份 `ImportedPlaylists` 文件；启动时后台刷新/重试 |
| 四家取数与字段解析 | JZNetwork（取数适配器） + JZDomain（纯解析器，沿用现有“解析在 Domain、取数在 Network”） | 新增 `PlaylistImportAdapters` + `PlaylistImport/Parsing`；**酷我复用 `DiscoverEndpoints.kuwoPlaylist` + `KuwoPlaylistParser`**；网易复用现有行解析口径/端点常量；QQ/酷狗新增解析 | 把导入逻辑塞进 `DiscoverRepository`/`NeteaseDiscoverAdapter`（会带 100 首上限/日缓存/第二数据源）；用搜索逐首补歌 |
| 数据模型/落盘 | JZDomain：`ImportedPlaylist`（单一类型；建议由 `PlaylistSnapshot` 更名并保留 alias） + `JSONFileStore` | **复用格式与存储** | 新建第二套 `MyPlaylistStore`/第二份 JSON；在 `Data/` 外再落一份；把导入歌单当收藏 |
| 数据库/展示/详情/播放队列 | 现有 `Discover`（`DiscoverSectionContent` + loader + `DiscoverHomeModuleView`）、`DiscoverListScaffold`、`QueueStarter`/`PlayerModel`、`FavoriteModel`、`RemoteImage` | 新增模块卡片/列表/详情/导入页；**详情直接复用 `DiscoverListScaffold`**；队列走 `origin: .myPlaylists` | 第二套队列（`playSingle`/自建 `PlayQueue`）、第二套行/搜索/定位、第二套封面缓存、把导入歌单做成独立播放器 |
| 心动第五路 | 现有 `ImportedPlaylistSnapshotReader`（读同一文件） | **复用**；仅共享时间归一化修复 | 另建导入歌单内存源/另写心动权重 |
| 封面 | 现有 `DisplayedTrack.coverURL` + `ImagePolicy` + `RemoteImage` | 导入时填源封面；空则歌单封面/占位 | 恢复旧 `CoverResolver`/`CoverImageCache`；逐首联网补封面 |
| 身份 | `TrackID` 精确去重 + `IdentityEngine`（仅本页搜索/其他既有场景） | 复用 | 用歌名包含/相似度去重歌单行；自建 `normTitle`（G09） |

**新增的“唯一引擎”只有两个**：① `PlaylistImportEngine`（编排+存储）；② 纯规则 `ImportRules`/`ImportPolicies`（可测试、可被闸守）。四家适配器是插件，不是第二引擎；酷我/网易解析尽量复用现有代码。

### 4.2 建议文件落点（按现有目录约定）

> 只列落点与职责；实现阶段按“判据先红→实现→证据→裁判”推进。文件大小注意 G06：建议拆到 <600 行/类型 <400 行。

**JZCore（纯逻辑）**

- `Sources/JZCore/Policies/ImportPolicies.swift`（新）：`maxSongs=1000`、`pageSize=100`、`neteaseSongBatch=200`、`maxPages=10`、`legacyImportDateCutoff=1_000_000_000`、`legacyImportDateOffset=978_307_200`、`maxShortLinkHops`/允许 host 清单若不放规则；`ImportFailureCode` 常量。
- `Sources/JZCore/ImportRules.swift`（新）：`PlaylistLink`、URL 提取、分享文案、host/path 白名单、短链候选、落地 URL 再识别、`gcid` 形态（是否保留为 sourceID 由适配器决定）、`splitKugouFilename`、`replacing`、`dedupe`（按 `TrackID`）、`capped`、`normalizedImportedAt`、`canonicalSourceID` 规则、`isAllowedFinalHost`。
- `Sources/JZCore/ImportCopy.swift`（新）：正常态文案（标题/按钮/提示/支持范围/进度/成功文案）；G15 不扫 JZCore，但放这里保持“文案单一源”。
- `Sources/JZCore/FailureCopy.swift`（改）：新增 `ImportFailureCode` 对应文案（未识别/打不开/空/酷狗 H5 解析失败/忙/存储不可读等；如选部分保留再加 partial）；`message(for:)` 统一路由。
- `Sources/JZCore/Time.swift`（改）：`playlistLinkResolve`、`playlistMetadata`、`playlistPage`、`playlistSongBatch`、`playlistImportTotal`（建议值见 §4.6）。
- `JZCore/ImportFailureCode` 可并入 `ImportPolicies`/`ImportRules`，不新建第二个枚举文件。

**JZDomain（模型/引擎/解析）**

- `Sources/JZDomain/PlaylistImport/PlaylistImportModels.swift`（新）：`ImportedPlaylist`（**由 `PlaylistSnapshot` 更名；`LegacyModels.swift` 保留 `public typealias PlaylistSnapshot = ImportedPlaylist`，迁移/心跳/测试零改动**）、`ImportedPlaylistSummary`（读投影，不是第二真值）、`PlaylistImportDraft`、`PlaylistImportResult`（含 `reportedTotal`/`truncated`）、`PlaylistImportProgress`；计算属性 `id`、`displayTracks`（调用现有 `DownloadRecordCodec.displayTrack(from:)`）、`effectiveCoverURL`、`metaLine`（文案走 `ImportCopy`）。
- `Sources/JZDomain/PlaylistImport/PlaylistImportPorts.swift`（新）：`PlaylistImportAdapting`、`PlaylistImportServing`、`PlaylistImportStoreReading`（若需要窄口）。
- `Sources/JZDomain/PlaylistImport/PlaylistImportEngine.swift`（新）：actor；唯一写 `Data/ImportedPlaylists.json`；`start`、`playlists`、`summaries`、`playlist(id:)`、`updates`、`importProgress`、`importLink`、`cancelImport`、`remove`、`removeAll`；短链 GET 用注入的 `HTTPTransport`；调用适配器；截断/去重/替换；保存成功后才发布；错误映射。
- `Sources/JZDomain/PlaylistImport/Parsing/QQPlaylistParser.swift`（新）
- `Sources/JZDomain/PlaylistImport/Parsing/NeteasePlaylistParser.swift`（新；行映射复用/抽出 `NeteaseDiscoverParser` 的共享 `track(from:)`，避免两份字段口径）
- `Sources/JZDomain/PlaylistImport/Parsing/KugouPlaylistParser.swift`（新；numeric songs / info / gcid HTML，`DiscoverText.clean` 解码 `\uXXXX`）
- 酷我：**不新增解析器**；直接复用 `Discover/Parsing/KuwoPlaylistParser.swift` 与 `Discover/DiscoverEndpoints.swift`（`kuwoPlaylist`，pn 0-based、rn 上限 100）。若担心耦合，可把酷我端点/parser 的公共入口保持现状，导入适配器调用；不要复制一份。
- `ImportedPlaylistSnapshotReader`（改）：`Date(timeIntervalSince1970: ImportRules.normalizedImportedAt(snapshot.importedAt))`；测试补旧值。

**JZNetwork（取数适配器）**

- `Sources/JZNetwork/PlaylistImport/PlaylistImportAdapters.swift`（新）：四家结构 + `PlaylistImportAdapterRegistry`（`byPlatform`）；每家用同一个 `HTTPTransport`；只做取数与错误映射，解析调用 JZDomain；Referer/UA 复用现有常量（`SearchHTTP.userAgent`/`StreamEndpoints` 的 referer；同 target 内可访问；不要复制第三份 UA）。
- 若单文件逼近 600 行，按平台拆 `QQImportAdapter.swift` 等；`Registry` 单独。
- `URLSessionHTTPClient.swift`（改）：`HTTPResponse` 加 `finalURL`；`send` 填 `http.url`；其余不变。
- `Sources/JZDomain/Ports.swift`（改）：`HTTPResponse` 增 `public let finalURL: URL?`，init 尾参默认 nil（兼容 `NowPlayingCenter.swift:85`、所有测试 fake）。

**JZFeatures（模型/UI）**

- `Sources/JZMusicUI/Sources/JZFeatures/Library/PlaylistImportModel.swift`（新）：`@MainActor @Observable`；订阅 `updates()`/`importProgress()`；`playlists`、`summaries`、`isImporting`、`progress`、`errorText`、`successText`、`alertText`；`start`、`pasteFromClipboard`、`importLink`、`remove`、`removeAll`；只拿 `any PlaylistImportServing` + `any ClipboardReading`（不构造引擎、不读文件）。
- `.../Library/ImportPlaylistScreen.swift`（新）：粘贴框、从剪贴板粘贴、导入按钮、进度/错误/成功、已导入列表（滑动删/清空确认）、支持范围说明。
- `.../Library/MyPlaylistsScreen.swift`（新）：全部歌单列表/空态；点进详情；`onChanged` 回调由 Discover 模块传入。
- `.../Library/ImportedPlaylistDetailScreen.swift`（新）：复用 `DiscoverListScaffold` + `PlaylistDetailHero`；`origin: .myPlaylists`；删除确认；`onChanged`。
- `.../Discover/Home/DiscoverHomeMyPlaylistsSection.swift`（新）：模块标题+“N 个”+“查看全部”+横滑卡（300×100）；`onChanged` 回调；identifier。
- `.../Discover/Home/DiscoverHomeSections.swift`（改）：`DiscoverHomeModuleView` 增 `case .myPlaylists`；传入 `playlistImport`/`onChanged`。
- `.../Discover/Home/DiscoverScreen.swift`（改）：init 增 `playlistImport`；`contentBlock` 传 `onChanged: { Task { await model.retry(.myPlaylists) } }`（照抄 `onRecentCleared` 模式）。
- `.../Settings/SettingsSectionStorage.swift`（改）：`SettingsPlaylistSection` 从说明行改为 `NavigationLink`/按钮行（副标题未导入“QQ / 网易 / 酷我 / 酷狗”，已导入“已导入 N 个”）；`SettingsScreen.swift` 传 model。
- `.../FeatureFactory.swift`（改）：`makePlaylistImportModel(serving:clipboard:)`。
- `.../Shell/RootShellView.swift`（改）：init 增 `playlistImport`；传 `DiscoverScreen`/`SettingsScreen`；`syncTabOnReentry(.discover)` 已会 `discoverModel.start()` → 本地 section 重读。
- `JZUI`：不需要新增组件；沿用现有 `RemoteImage`/`JZListLocator` 等；不新建卡片/行系统。

**App（组合根）**

- `App/AppContainer+PlaylistImport.swift`（新，拆文件避免超 600）：构造 `PlaylistImportAdapterRegistry(transport:)`、`PlaylistImportEngine(files:transport:adapters:diagnostics:now:)`、`PlaylistImportModel`；注入 `FeatureFactory`。
- `App/AppContainer.swift`（改）：属性 `playlistImport`/`playlistImportModel`；在 discover engine 构造前创建 engine，传给 `makeDiscoverLoaders`；`AppContainer+Discover.swift` 的 `discoverLoaderIDs` 加 `.myPlaylists`，`makeDiscoverLoaders` 加 `playlists` 参数；`AppContainer+Heartbeat` 保持 reader（时间归一化后）。
- `App/JZMusicApp.swift`（改）：把 `container.playlistImportModel` 传 `RootShellView`；在 `AppContainer.startLibraryTasks()` 里 `await playlistImportModel.start()`（幂等，读盘+订阅一次；不阻塞发现页 loader 的引擎懒加载）。
- `Packages/JZMusicAdapters/Sources/JZPlatform/PasteboardClipboardLive.swift`（改）：实现 `ClipboardReading`（`readText`），与 `ClipboardWriting` 同一 live 类；不新建第二个剪贴板实现。

> **命名注意**：`JZDomain/LocalLibrary/ImportEngine.swift` 的 `public actor ImportEngine` 是本地文件导入引擎；新引擎叫 `PlaylistImportEngine`（文件 `PlaylistImportEngine.swift`），两者互不替代。`FeatureFactory` 注释/闸 G20 的 `…ImportEngine(` 规则已能防止 Features 现场造引擎。

### 4.3 单一数据模型与存储

**模型结论**：**只有一个持久化类型**。当前 `PlaylistSnapshot` 已经承担“迁移目标 + 心动只读 + 新格式”的角色；建议：

1. 将 `LegacyModels.swift:18-48` 的 `PlaylistSnapshot` 更名为 `ImportedPlaylist`，放到 `JZDomain/PlaylistImport/PlaylistImportModels.swift`；在 `LegacyModels.swift` 或新文件保留 `public typealias PlaylistSnapshot = ImportedPlaylist`。迁移、心跳、测试、旧格式解析继续用 alias 零改动；**不新增第二个同名字段结构**。
2. 字段保持与旧格式 1:1（`platform/sourceID/name/creator/cover/songs/importedAt`），不新增持久字段（避免迁移/心跳/回滚格式分叉）；成功消息需要的 `reportedTotal`/`truncated` 放在 `PlaylistImportResult` 返回给 UI，不落盘。
3. 计算属性（不落盘）：
   - `var id: String { "\(platform)_\(sourceID)" }`（与旧版一致；`TrackID` 同构）；
   - `var effectiveCoverURL: String?`：`cover` 非空取 `ImagePolicy.upgradedURLString(cover)`，否则取 `playlistSongs.first?.picURL`（旧版卡片/行/详情同款回退）；
   - `var displayTracks: [DisplayedTrack]`：**调用现有 `DownloadRecordCodec.displayTrack(from:)`**（`JZDomain/Download/DownloadModels.swift:110-123`），不要另写 song→displayed 映射；平台合法性在解析/加载时校验；
   - `var metaLine: String` / `playlistCountLabel` 用 `ImportCopy`。
4. `ImportedPlaylistSummary`（值投影，不落盘）：`{id, platform, name, creator, coverURL, songCount}`，供 Discover section 载荷和列表行用，避免把 1000 首快照塞进 `DiscoverFeedSnapshot`/缓存；由 `ImportedPlaylist.summary` 生成，**唯一来源仍是引擎**。

**存储**：

- 路径：`Data/ImportedPlaylists.json`，从 `MigrationPaths.newFile(for: .importedPlaylists)` 取（不手写第二份字面量；`MigrateModels.swift:8-19`）。
- 格式：`Envelope<[ImportedPlaylist]>`（`JSONFileStore`，`schema=1`、`savedAt`、`payload`）；与迁移写入及 `ImportedPlaylistSnapshotReader` 完全同型。
- 写：只用 `JSONFileStore.save`（写前旧主→`.bak`；原子写；保存失败上抛；**先 save 成功，再改内存/发布**）。`MyPlaylistStore.save` 的 `try?` 不继承。
- 读：`JSONFileStore.load`：
  - `.loaded/.recoveredFromBackup`：规范化 `importedAt`；过滤/诊断无效平台条目（若旧数据含 `local`/未知，不静默 `.qq` 映射；保留原文件不删除，展示时跳过并记诊断——或按表确定策略）；按文件顺序。
  - `.empty`：空；可导入。
  - `.unrecoverable`：**不要静默当空后覆盖**。引擎进入“存储不可读”状态：`summaries()` 返回空 + 诊断；`importLink`/`remove` 返回 `.failure(.unknown(ImportFailureCode.storeUnreadable))`，提示用户先处理/重试；只有明确的“修复/重置”操作才可覆盖。旧版静默空+覆盖是丢数据风险，v3 应更保守（如老板不想加“修复”按钮，至少先保留坏文件到 `Data/Backup` 再允许覆盖；这需要拍板/实现决定）。
- 顺序/替换：`ImportRules.replacing(existing, fresh)`：过滤同 `id` → 插到 0；`importedAt = now.timeIntervalSince1970`；新导入最新在前。旧文件顺序不改写（除非发生新导入/删除）。
- 上限：`maxSongs=1000` 在引擎最终统一截断（`ImportRules.capped`），适配器也应早停省流量；`maxPages=10` 每平台；QQ 单次结果也按 1000 截断。歌单数量不设新上限（旧版没有；架构估算 ≤20）；不做自动淘汰。
- 删除/清空：`remove(id)`/`removeAll()` 先算新数组→save 成功→发布；save 失败返回错误、保持旧状态（不假装删除）。
- 并发：actor 串行；同一时刻只允许一个 import；重复点击/重入返回 `.failure(.unknown(ImportFailureCode.busy))` 或 UI 直接禁用；不并发拉四家。
- 进程崩溃一致性：`JSONFileStore` 原子写 + `.bak`；导入中不写半成品（全部拉完才 save）；因此不会出现“部分歌单”文件。
- 存储安全：`Data/ImportedPlaylists.json` 是用户数据，不可被 `StorageAudit` 当垃圾清（当前 `StorageAudit` 只扫媒体/暂存/废纸篓/备份，不扫 `Data/*.json`，无需改；`BackupExclusion` 只排除下载/导入音乐，不改 `Data`）。若未来加清理入口，必须明确“删除歌单”才删。

**迁移与 `importedAt`**：

- 新引擎只读写新文件，**不读旧 `Documents/my_playlists.json`**（避免第二来源/第二迁移路径）。
- 迁移器修时间基准（§3.3.2）；`ImportedPlaylistSnapshotReader` 同时防御旧裸值。
- 旧歌单是否在 IMP 片可见：走拍板（§6-5）。若本片不接迁移，则旧歌单要等 M9；老板必须知道并接受；若必须可见，建议正式接线迁移（优先按类迁移 `.importedPlaylists` 或完整迁移，且 M9 跳过已完成类），不要让 IMP 私自读旧文件。
- 旧酷狗 `gcid_...` 快照：迁移保留原 `sourceID`；新导入统一数字 `specialid`。若老板要求旧 gcid 与新数字自动合并，需要迁移时联网解析（不可接受：迁移不能联网/慢）或另存别名；建议登记已知边界，不为此加第二 ID 字段。

### 4.4 链接识别与短链展开（纯规则 + 最小网络扩展）

**识别顺序（唯一实现，JZCore `ImportRules`）**：

1. 从输入文本提取候选 URL：用 `https?://` 匹配（大小写不敏感），取第一个**能识别**的 URL；终止符覆盖空白、中英文标点/括号/引号/`<>`/`，。；、）】」』》`，并去掉尾部 `.,!?;:`/`)`/`]`/`}`。若文本中有多个 URL：先对每个（最多前 2 个）做纯 `detect`，取第一个可识别；都没有再对第一个已知短链 host 做一次解析；不并发、不多次试错。
2. `detect`（长链）：先 `URLComponents` 解析；host 小写去 `www.`；只接受以下**路径白名单**：
   - QQ：`*.qq.com` 且：path 有 `playlist/<数字>`（如 `/n/ryqq/playlist/8887675900`），或 path 为 `/n3/other/pages/details/playlist.html`（或包含 `playlist.html` 的分享页）且 query 有 `id|disstid|songlistid`；也接受 query `disstid|songlistid` 出现在明确含 `playlist` 的路径。**不能**只凭任意 `qq.com` + `id`。
   - 网易：`music.163.com`/`y.music.163.com`（以及 `*.163.com` 但仅 path 含 `playlist`）且 path 为 `/playlist`、`/m/playlist`、`/playlist/<数字>`（含 fragment 的 `#/playlist?id=`）；query `id`；**拒绝** `/song`、`/album`、`/artist`、`/dj` 等。
   - 酷我：`*.kuwo.cn` 且 path 含 `playlist_detail/<数字>`、`/newh5app/playlist_detail/<数字>`、`/playlist/<数字>`，或 path 含 `playlist` 且 query `pid|id`；**拒绝** `play_detail` 等单曲页。
   - 酷狗：`*.kugou.com` 且 path 组件 `gcid_[A-Za-z0-9]+`（`m.kugou.com/songlist/gcid_xxx/`），或 path `single/<数字>`（`/yy/special/single/5988470.html`），或 path 含 `special`/`songlist` 且 query `specialid|listid`；**拒绝** `/song/...`。
   - query 合并：query + fragment 内 query（旧版 `#/playlist?id=`）；key 小写；fragment 的 path 仅作补充；不整串 percent-decode（URLComponents 已解 query）。
   - 取 ID：`digits` 数字前缀（兼容 `5988470.html`）；`gcid` 整段保留。
3. `shortLinkCandidate`：仅当 host 属于**明确短链白名单**：`c6.y.qq.com`（`/base/fcgi-bin/u?__=` 或 `/base/fcgi-bin/u`）、`163cn.tv`（任意非空 path）、`t1.kugou.com`（非空 path，且不是明显单曲页）→ 返回 URL；其他“认不出的已知域名”**不跟**（避免旧版 `song?id=` 被跟到后再误认）。
4. **短链展开**：`PlaylistImportEngine` 用注入的 `HTTPTransport` 发一次 GET（移动 UA、`Accept: text/html`、无 Cookie），预算 `TimeBudget.playlistLinkResolve`；读 `HTTPResponse.finalURL`（新增字段，`URLSessionHTTPClient` 填 `response.url`）；要求：
   - 最终 URL 为 `https`，host 在长链 host 白名单（不能跳到内网/未知域）；
   - 最终 URL 再用 `detect` 识别；识别不到 → `.linkUnrecognized`（或 `.shortLinkUnresolved`）；
   - 遇到 403/429 → 立即失败，不重试；遇到 3xx 循环/超时 → 失败；
   - 若响应是 200 HTML 但 `finalURL` 未变（JS/meta 跳转，非 HTTP 302），旧版同样拿不到；给明确失败，不猜 ID；后续如真机遇到再按真实页面加解析（不预先写猜测）。
   - 只展开一次；不把短链落盘；不缓存短期映射（避免第二份 URL 数据）。
5. **酷狗 gcid**：不算“短链”；`detect` 返回 `.kugou` + `sourceID=gcid_...`；由酷狗适配器拉 H5 抠 `specialid`，并把 `sourceID` 归一为数字 `specialid`（新导入）；H5 失败 → `ImportFailureCode.kugouGcidUnresolved`。

**测试（纯规则，JZCoreTests）**：旧版 14 条 link 断言 + 新反例（song/album/artist 单曲页、`id` 误认）、分享文案多标点/多 URL/大小写、fragment、percent、gcid、数字 `single/*.html`、短链候选只认白名单、最终 host 校验、时间归一化、替换/截断/去重。**短链网络**在 JZDomain 用 fake transport 测（`finalURL`/302/403/429/未知 host）；真实短链真机验（见 §4.10）。

### 4.5 四平台适配器（各自独立、失败隔离）

**协议（JZDomain）**：

```swift
public protocol PlaylistImportAdapting: Sendable {
    var platform: MusicPlatform { get }
    func fetch(_ link: PlaylistLink,
               before deadline: Deadline,
               progress: @escaping @Sendable (PlaylistImportProgress) -> Void)
        async -> Result<PlaylistImportDraft, AppFailure>
}

public struct PlaylistImportDraft: Sendable, Equatable {
    public let platform: MusicPlatform
    public let sourceID: String        // 酷狗：归一后的数字 specialid
    public let name: String
    public let creator: String
    public let coverURL: String?
    public let tracks: [Track]         // 已映射到 Track；引擎再统一截断/校验
    public let reportedTotal: Int?     // 平台自报总数（QQ songnum / 网易 trackCount / 酷我 total / 酷狗 total）
    public let truncated: Bool         // 触到 maxSongs/记录上限
}
```

- 引擎按 `link.platform` 从 `[MusicPlatform: any PlaylistImportAdapting]` 取适配器；缺失/异常 → `ImportFailureCode.unsupported`；单平台失败不影响其他平台（但一次导入只选一个平台）。
- 进度：适配器按页/批调用 `progress(.tracks(loaded:expected:))`；QQ 只有一次请求，先 `.metadata`、完成后 `.tracks(loaded:count)`；引擎在开始/保存时发 `.resolving/.saving`。
- 错误映射：网络 `AppFailure`（offline/timeout/cancelled/httpStatus/decodeFailed）；业务失败用 `ImportFailureCode.*` 走 `.unknown`；**不吞错**（禁 `try?`/空 catch；G03）。
- 请求头：统一移动 UA（复用 `SearchHTTP.userAgent`，不复制第三份）；Referer 按平台：QQ `https://y.qq.com/`、网易 `https://music.163.com/`、酷我 `https://www.kuwo.cn/`、酷狗 `https://m.kugou.com/`；无 Cookie/无签名。
- 封面：用 `ImagePolicy.upgradedURLString`（或解析器里等价规则）统一升 https/归一；**不**在导入时下载图片；`RemoteImage` 展示时走现有缓存。QQ 专辑图拼 `T002R300x300M000{mid}.jpg`；网易 `picUrl`；酷我 `pic`（v3 现有口径）；酷狗 `union_cover` `{size}`→400/500。

#### 4.5.1 QQ 适配器

- 请求：`GET PlaylistImportEndpoints.qq(disstid)`（与旧版同 URL；`PlaylistImportEndpoints` 新文件；参数 `type=1&json=1&utf8=1&onlysong=0&new_format=1&format=json&disstid=`）；`Referer https://y.qq.com/`；预算 `playlistMetadata`（20s 内；总 deadline 封顶）。
- 解析：`code == 0`（`subcode` 非 0 也按失败/不可用映射）；`cdlist[0]`；`dissname`/`nickname`/`nick`/`logo`；`songlist[]`；行映射见 §2.3.1（`mid`、`name`、`singer[].name` 数组、`album.name`、`album.mid` 封面、`interval` 秒）；丢弃无 mid/无歌名/重复 mid；`reportedTotal = songnum`；`truncated` 由引擎按 1000 判断；若 `songlist` 实得数 < `songnum` 且不是上限截断，记录 `reportedTotal`（UI 可提示“已导入 X 首 / 歌单显示 Y 首”，默认不失败——是否要严格失败见 §6-4）。
- 失败：网络/超时/httpStatus → 上抛；`code != 0` 或 `cdlist` 空 → `.unknown(ImportFailureCode.unavailable)`；去重后空 → `.empty`。
- 复用：`SearchText`/新 `QQPlaylistParser`；不调用 `SearchEngine`。

#### 4.5.2 酷我适配器（最少新代码）

- 请求：直接调用 `DiscoverEndpoints.kuwoPlaylist(pid:pn:rn:)`（`pn` 从 0；`rn=100`；`httpsStatus=1`；已含 https 与上限 clamp）；`Referer https://www.kuwo.cn/`；每页预算 `playlistPage`，总 deadline 封顶。
- 解析：直接调用 `KuwoPlaylistParser.parseDetail(data, requestedID: pid)`（`Discover/Parsing/KuwoPlaylistParser.swift:76-113`）：
  - 第 0 页给 `name/creator/coverURL/totalSongCount`；后续页也返回 metadata（取第 0 页为准，或更新为最新 total）；
  - `songs` 为 `DisplayedTrack`（v3 现有，含 `pic` 封面、`ImagePolicy` 升 https）；需把 `DisplayedTrack` 转 `Track` 存入快照——**单一转换**：新增 `TrackProjection.track(from: DisplayedTrack)`（与 `DownloadRecordCodec.displayTrack` 互逆，或放在 `PlaylistImportModels` 的 codec）并测试 roundtrip；不要在每个平台各写一份。若不想新增转换，可让 `KuwoPlaylistParser` 的解析结果直接保留 `DisplayedTrack` 再统一映射；设计上只允许一处 `DisplayedTrack → Track` 投影，供四家共用（`artists.joined(separator:"/")`、`singer` 等）。
  - 分页：`pn=0..`，每页 100；停：`songs.count < 100` 或累计 ≥ `total`（`total>0`）或累计 ≥ 1000；`page` 上限 10。第 0 页失败 → `.unavailable`/网络错误；后续页失败 → 按 §6-4（推荐整次失败）。
  - 保留接口顺序；不套旧 `JunkAudioRules`（见 §2.6-8/§4.5.2；这是旧/新行为差异，按“保留全部有效行”建议执行，若老板坚持旧过滤需另登记）；`reportedTotal = data.total`。
  - 注意：`parseDetail` 无歌（`kuwo-detail-empty`）时返回 `.failure(.unknown("kuwo-detail-empty"))`；引擎在 page 0 映射到 `.empty`/`.unavailable`（按错误码归一，不把内部 token 给用户）；page>0 若空则视为结束页而非失败（`musicList` 空 = 没有更多）——需在适配器里显式区分；`KuwoPlaylistParser.parseDetail` 目前把空 `musicList` 当 failure，所以导入适配器对 `page>0` 的空/`kuwo-detail-empty` 可按“结束”处理并保留已得；或扩展 parser 区分 `.empty`（小改，测试钉住）。这是复用现有 parser 时要注意的细节。
- 封面：v3 `KuwoPlaylistParser` 吃 `pic`（`DiscoverParsingTests.swift:338-339`），与旧版 `picURL=nil` 不同；按 v3 现有口径（`ImagePolicy` 升 https）以保持与发现页一致；若老板要旧版“酷我封面交兜底链”，另议（见 §6-11）。

#### 4.5.3 酷狗适配器

- **数字 `specialid`**：
  - `special/info`（可选）：`PlaylistImportEndpoints.kugouInfo`；`Referer https://m.kugou.com/`；`data.specialname`/`nickname`/`imgurl|cover`；失败**不致命**（记诊断，使用 H5/默认名），但不得静默吞错：明确 `do/catch` 记录，继续。
  - `special/song`：`PlaylistImportEndpoints.kugouSongs(specialid,page)`；`page` 1-based；`pagesize=100`；`Referer https://m.kugou.com/`；`status==1`（`errcode==0`）；`data.info[]`、`data.total`；停：`info.count < 100` 或累计 ≥ total 或 ≥ 1000；page 上限 10；后续页失败按 §6-4。**不要依赖 `Content-Type`**（本轮实测 JSON 响应的 Content-Type 是 `text/html; charset=utf-8`）。
  - 行映射：`hash` → platformID；`filename` 第一个 `" - "` 切歌手/歌名（无分隔符整条歌名；`\/`→`/`）；`duration` 秒；`album=""`；`trans_param.union_cover` `{size}`→400、http→https；清洗 `\uXXXX`/实体用 `DiscoverText.clean`；丢弃无 hash/无歌名/重复 hash；`reportedTotal = total`。
- **`gcid_xxx`**：
  - H5 `GET PlaylistImportEndpoints.kugouGcidPage(sourceID)`（`https://m.kugou.com/songlist/<gcid>/`）；`Referer https://m.kugou.com/`；预算 `playlistMetadata`（H5 实测 5.4s，建议 15s）；正则 `"specialid"\s*:\s*"?(\d+)"?`；可选抠 `"name"`/`"cover"`；**必须解码 inline 的 `\uXXXX` 与 `\/`**（本轮探针 name 为 `2026\u4f24...`）；用 `DiscoverText.clean` + `kugouCover`（`{size}`→400、http→https）。
  - 抠不到 `specialid` → `.unknown(ImportFailureCode.kugouGcidUnresolved)`；拿到后 `canonicalSourceID = specialid`；继续 info/song；若 H5 内联 name/cover 与 info 冲突，info 优先。
  - H5 的 `specialid` 必须为纯数字；gcid 正则/HTML 解析只放 `KugouPlaylistParser` 一处，别散落。
- 失败：H5/info/song 网络错误映射 `AppFailure`；`status != 1`/空 → `.unavailable`；最终空 → `.empty`；`gcid` 解析失败专用错误码。
- 风险：H5 依赖页面结构（最高风险项）；真机要同时测数字链接 + gcid 链接；如页面改版，只有 gcid 类失败，数字链接仍可用（旧文档 §5.4 同结论）。

#### 4.5.4 网易适配器

- 主请求（导入专用，不复用发现页 100 首上限/日缓存）：
  - 首选旧版验证过的 `GET https://music.163.com/api/v6/playlist/detail?id=<id>&n=1000&s=8`（`Referer https://music.163.com/`）；[旧代码+旧文档] 证明；[未复测]。
  - 若主腿失败（非 offline/cancelled；同 `NeteaseDetailFallback` 语义），可回退 `GET https://music.163.com/api/v3/playlist/detail?id=<id>&n=1000`（v3 发现页主腿在 12-16 真机验证可用；`n=1000` 属于本轮未验推断；`DiscoverEndpoints.neteasePlaylistDetail` 目前 clamp 100，导入不要用它的 clamp，另在 `PlaylistImportEndpoints` 构造 n=1000）；两次共享一个总 deadline，失败类型按 `NeteaseDetailFallback` 规则映射（取消优先/硬失败优先/软失败取主腿）。**这是建议，不是已证事实**：首次真机若 v6 正常则只需主腿；若 v6 失效，v3 回退给一层保险。
- 解析（`NeteasePlaylistParser`）：
  - 元信息：`code` 若存在必须 200；`playlist` 或 `result`；`name`、`coverImgUrl`（https）、`creator.nickname`、`trackCount`、`specialType`（仅诊断/不强制）、`privacy`（若明确非 0，可映射 `.unavailable`，但旧版没做，先按空/失败处理，避免误判）；`reportedTotal = trackCount`。
  - `tracks` 行：`id>0`、`name` 非空；`ar|artists`、`al|album`、`dt|duration` ms→s；封面 `ImagePolicy`；逐项保留 artists 数组；`Track` 里 join `/`（现有格式）。
  - `trackIds`：按顺序、去重、`id != 0`、截前 1000；`tracks` 不够时（`trackIDs.count > primary.count` 或 primary 为空）缺的 id 每 200 个一批请求 `GET https://music.163.com/api/song/detail?ids=%5B...%5D`（`Referer` 同上）；每批预算 `playlistSongBatch`；总 deadline；按 `trackIds` 顺序合并；`tracks` 中不在 `trackIds` 的按旧版语义不保留（`trackIds` 为空/缺失时退回 primary 原序）。
  - 行映射复用：把 `NeteaseDiscoverParser.track(from:)` 的字段映射抽成共享 `NeteaseTrackMapper`（`Discover/Parsing` 内 internal，供发现页与导入两处调用）；两套字段名（`ar/al/dt` 与 `artists/album/duration`）都能认，避免在导入 parser 再抄一遍。
  - 批量补歌失败：**不再 `try?` 静默**；按 §6-4（推荐整次失败；若选部分保留，必须显式结果/提示且不得冒充完整）。
  - 缺失 id：`trackIds` 里取不到的歌按旧版跳过；若与 `reportedTotal` 差异明显，成功文案提示“已导入 X 首（歌单显示 Y 首）”；是否视为失败见 §6-4。
- 失败：`code != 200`/无 `playlist` → `.unavailable`；合并后空 → `.empty`；私密（privacy 非 0 或服务端空）→ 明确失败，不提示成功。
- 端点事实：v3 `NeteaseDiscoverAdapter` 已用 `api/v3/playlist/detail` + v1 fallback，`n≤100`（`DiscoverEndpoints.swift:80-92`、`NeteaseDiscoverAdapter.swift:28-94`）；M6 真机 12-16 验证；导入用自己的 `n=1000`，不污染发现缓存。

### 4.6 请求预算、超时、重试、限流

**原则**：导入是低频、用户触发的串行任务；不预取、不并发四家、不后台刷新、不自动重试；请求数只随分页/补歌批次增长，全部有上限与总预算。

| 项 | 建议值/规则 | 落点 |
|---|---|---|
| 单次导入总预算 | `TimeBudget.playlistImportTotal = 60s`（从用户点“导入”到保存；后续可调，常量只在一处） | `Time.swift` |
| 短链展开 | `playlistLinkResolve = 10s`；最多 1 次 GET；最终 URL 校验；不重试 | `Time.swift` |
| 元信息/首包 | `playlistMetadata = 15s`（QQ 单请求、酷狗 H5/info、网易详情、酷我第 0 页）；网易主+回退共用总 deadline | `Time.swift` |
| 单页曲目 | `playlistPage = 15s`（酷我/酷狗每页；Kugou H5 实测 5.4s 留余量） | `Time.swift` |
| 网易补歌批 | `playlistSongBatch = 15s`（200 id/批；旧实测约 4s/620KB） | `Time.swift` |
| 每请求 deadline | `Deadline.after(step).capped(by: totalDeadline)`；传给 `HTTPTransport`；适配器不传秒数（架构 §5.1）；到总预算时后续页停止并失败 | 引擎/适配器 |
| 并发 | 1 个导入/进程；同一时刻 1 个 HTTP 请求；不同平台不并跑；重复点击 disabled/busy | 引擎+model |
| 页数/条数 | 100/页；Netease 补歌 200/批；单歌单 1000 首；每平台 ≤10 页 | `ImportPolicies` |
| 重试 | **无自动重试**（含 403/429/5xx/超时/解码失败）；用户手动再点一次；部分失败不续跑（若选失败不落盘） | 引擎/UI |
| 403/429 | 立即停止当前导入；映射 `httpStatus` + 普通人话（建议对 429/403 给“平台暂时限制了请求，过一会儿再试”，需同步 `FailureCopy` 测试）；不换 UA/Referer、不绕、不换 IP、不重试 | 适配器/FailureCopy |
| 限流保护 | 无登录、无 cookie、无签名；不并发；不循环重拉；导入后不刷新；不使用发现页缓存/预热；同一链接连续导入由用户手动触发；不做批量导入链接 | 引擎 |
| 取消（可选） | 不属 FR-IMP 必需；若做，`cancelImport()` 置取消+取消 task，不写盘；适配器/传输响应取消；无取消也不影响验收 | 引擎/UI |
| 进度 | `.resolvingLink` → `.metadata` → `.tracks(loaded, expected?)` → `.saving`；UI 显示“正在读取歌单… 已读取 X 首”；大歌单/分页/补歌可见；QQ 单包只能显示“正在读取” | 引擎/UI |

**说明**：旧版单步超时 15–25s 且无总预算，最坏情况可能几十秒到几分钟；v3 用总预算封顶，避免“卡住不动”。总预算 60s 是**推断初值**（1000 首网易 5 批约 20–25s；酷狗 10 页约 30s+；留余量），真机后按实测调（只改 `TimeBudget` 一处）。

### 4.7 UI 与导航（入口、模块、列表、详情、导入）

#### 4.7.1 入口：推荐按旧版（设置唯一入口；发现模块只读）

- **设置 → 歌单 → 导入歌单**：`SettingsPlaylistSection` 从说明行改为可点入口；未导入副标题“QQ / 网易 / 酷我 / 酷狗”，已导入“已导入 N 个”；`NavigationLink` 进 `ImportPlaylistScreen`。
- **发现页“我的歌单”模块**：只在有导入时显示（D-09 位置已定）；模块只读：点卡进详情，“查看全部”进 `MyPlaylistsScreen`；不放入口/空态引导（旧版约定：未导入保持原样）。
- **侧栏**：不加入口（旧版只有助眠；v3 侧栏已收干净；避免和助眠/发现入口冲突）。
- 若老板要“发现页直接导入”：见 §6-1 Option B；实现上在模块标题加“导入”按钮或在空态放“去导入”，需要额外处理 Discover 刷新/导航，且会改变“未导入不占位”的旧约定。**推荐 A**。

#### 4.7.2 导入页 `ImportPlaylistScreen`

- 交互对齐旧版：粘贴框（URL 键盘、不自动大写/纠错）、从剪贴板粘贴（新 `ClipboardReading` 端口）、导入按钮（进行中禁用/转圈）、进度行、错误/成功 `StatusLine`、支持范围说明、已导入列表（单删/清空二次确认）。
- 文案按 v3 风格（`SettingsGroup`/`SettingsRow`/`SettingsNote` 或 `List`；与设置页 11 组一致）；不照抄旧版技术口吻；不写“我喜欢的音乐读不到”；写“只支持公开歌单；私密歌单不支持；App 不登录、不读取账号”。
- 导入成功：`ImportCopy.imported(name, count, reportedTotal?)`；若 `truncated`/`reportedTotal > count`，文案如实说明（如“已导入《X》1000 首（歌单共 1200 首，只导入前 1000 首）”，具体措辞待定）；不自动播放（见 §6-2）。
- 删除/清空：先 `save` 成功再更新 UI；失败显示 `FailureCopy`，不假删。
- 状态/标识符示例：`screen.playlistImport`、`playlistImport.input`、`playlistImport.paste`、`playlistImport.submit`、`playlistImport.progress`、`playlistImport.error`、`playlistImport.success`、`playlistImport.list`、`playlistImport.clear`、`settings.playlist.import`。

#### 4.7.3 我的歌单整页 `MyPlaylistsScreen`

- 复用现有列表视觉（`ScrollView+LazyVStack` 或 `List`；与收藏/下载行一致）；行：52 封面（`effectiveCoverURL`/`RemoteImage`）+ 名称 + `N 首 · 平台全名[ · 创建者]` + chevron；空态“还没有导入歌单 / 在「设置 → 导入歌单」里粘贴分享链接”；点行进详情。
- 列表删除：旧版实际没有；建议保持（删除在详情/导入页）；若老板要列表左滑删，按现有下载行 `swipeActions` 风格加，属于额外确认（§6-9）。
- 传 `onChanged` 给详情/导入（若从模块进入或以后有模块入口），变更后刷新 Discover 的 `myPlaylists`；从设置进入时，切回发现 Tab 会走 `syncTabOnReentry → discoverModel.start()` 本地重读（`RootShellView.swift:401-405`、`DiscoverFeedEngine.swift:192-205`）。

#### 4.7.4 详情 `ImportedPlaylistDetailScreen`（最大复用）

- 直接使用 `DiscoverListScaffold`（`DiscoverListScaffold.swift:3-15`）：
  - `hero`：`PlaylistDetailHero(name: playlist.name, metaText: "N 首 · 平台全名[ · 创建者]", coverURL: playlist.effectiveCoverURL, playCountText: nil, loadedNote: nil, screenIdentifier: "screen.myPlaylistDetail", ...)`；
  - `phase: .ready`、`tracks: playlist.displayTracks`、`favorites`、`player`、`origin: .myPlaylists`；
  - 播放全部/随机/本页搜索/定位/心形/行点击整列全部自动复用；不另写列表/队列/搜索/定位；
  - 行号：`DiscoverListScaffold` 用 `ranks` 映射；旧版是“可见列 index+1”。若要完全对齐旧版，给 scaffold 加一个极小的 `rankStyle`/`visibleOrdinal` 参数（默认保持原行为，不影响其他页面），或本轮先不显示名次（导入歌单详情旧版有名次，建议对齐）。**不要**自建一套列表来改名次。
  - 删除：外层 `.toolbar` 右上垃圾桶 + `confirmationDialog("删除「X」？")`；确认后 `await model.remove(id:)`；成功 `onChanged()` + `dismiss()`；失败弹 `FailureCopy`；删除不停止当前播放队列、不删收藏/下载。
  - 歌单不存在（被删/旧 ID）：空态“这个歌单已经不在了 / 回设置里重新导入一次”；可与 scaffold 的空态参数结合，或外层 fallback；文案进 `FailureCopy`/`ImportCopy`。
  - 零刷新：`onRefresh: {}`（无 `.refreshable` 需求；scaffold 自带 `.refreshable` 会是无操作，可接受；若要彻底无下拉，另给 scaffold 加开关，避免影响其他页）。
- 起播：`PlayerModel.play` 会打开播放页（P6 旧版同款）；`shuffleAll` 不自动开（旧版 2.4.101 同款）；`playAll` 打开播放页；`QueueOrigin.myPlaylists` 让队列面板显示“来自我的歌单”（已实现）。
- 收藏：`FavoriteModel` 按 `TrackID`；导入歌曲与搜索/榜单同一身份；`SongRow` 默认用 `track.coverURL`；无封面用纸面占位。

#### 4.7.5 发现页模块

- `DiscoverSectionContent.myPlaylists([ImportedPlaylistSummary])`；`SectionID/.kind/.isEmpty` 增 case；`AnyPayload`/Codable 增 case（本 section 永不写缓存，`cachesDaily=false`；仍保持 Codable 完整，避免运行期 encode 崩溃）。
- `AppContainer+Discover.discoverLoaderIDs` 加 `.myPlaylists`（放在 `.recentPlays` 后、`.newReleases` 前）；`makeDiscoverLoaders` 加 `playlists` 参数：`.myPlaylists` loader 返回 `.success(.myPlaylists(await playlists.summaries()))`；读取失败时返回 `.failure`（策略 hidden，不造标题/占位），或返回空（同样 hidden）；推荐 `.failure` + 诊断，语义真实。
- `DiscoverHomeModuleView` 增 case → `DiscoverHomeMyPlaylistsSection`（新文件，避免 `DiscoverHomeSections` 超 400 行）：
  - `DiscoverHomeHeader(title: DiscoverCopy.myPlaylistsTitle, meta: ImportCopy.count(n), viewAllIdentifier: "discover.viewAll.myPlaylists") { MyPlaylistsScreen(...) }`；
  - 横滑 `ForEach(summaries)` → `NavigationLink { ImportedPlaylistDetailScreen(playlistID: ..., ...) }`；卡片 300×100（复用 `DiscoverHomeMetrics` 的 300×100 或新增；封面 `RemoteImage`；平台徽标/名称/创建者/首数）；identifier `discover.myPlaylists.card`；
  - `onChanged` 回调：在 `DiscoverScreen.contentBlock` 传 `{ Task { await model.retry(.myPlaylists) } }`（照抄 `onRecentCleared`），删除/导入后立即刷新；从设置返回由 `syncTabOnReentry` 的 `start()` 重读；
  - 不自己判空/显隐（G22 R3）；空数组的 section 不会被显示，因为策略表已 hidden。
- 旧版卡片有模糊底图；v3 可先用现有卡片风格（封面 + 文字），是否做 blur 属视觉对齐，不影响引擎；若要完全旧版观感，在卡片内用 `RemoteImage` 做底层 + 遮罩（仍是同一图片管线）。
- 图标/平台徽标：旧版有平台徽标；v3 已有平台显示名 `ShareText.displayName`（`ShareText.swift`）；若需品牌图形，沿用现有 `ChartPlatformMark` 或文字胶囊，不新增图片资源（G30 资产闸）——视觉片决定。

### 4.8 与现有管线接入（逐项）

| 管线 | 接入方式 | 禁止 |
|---|---|---|
| Track/Song | 快照 `songs: [Track]`；`platform` 四家 raw；`TrackID` = 平台+平台 ID；`displayTracks` 复用 `DownloadRecordCodec.displayTrack`；`singer` 按现有 `Track` 约定 join `/` | 另建 `ImportedSong` 身份；把平台 ID 改成搜索后的新 ID（会改变身份/取流/收藏） |
| 当前播放队列 | `QueueStarter.play/playAll/shuffleAll`，`origin: .myPlaylists`；点行=当前可见列；搜索后队列=筛后列 | `playSingle`/自建 `PlayQueue`；把“点中的一首”当队列（G16） |
| 详情列表 | `DiscoverListScaffold` + `PlaylistDetailHero`；行 `SongRow`；定位 `[JZListLocator]`；本页搜索 `DiscoverListFilter` | 自建第二套行/搜索/定位 |
| 收藏 | `FavoriteModel`/`LibraryStore`；行心形；`TrackID` | 在歌单里另存收藏状态；导入时自动收藏（旧版没有） |
| 封面 | 解析填 `picURL`；歌单 `cover` 空则首曲；`RemoteImage` + `ImagePolicy` | 逐首 `CoverResolver`/搜索兜底；第二套图片缓存 |
| 下载/本地 | 导入歌曲可照常从播放/搜索/下载入口进入现有 `DownloadFlow`；不复制文件；不另存列表 | 导入时自动下载；另建下载/本地映射 |
| 心动 | 现有 `ImportedPlaylistSnapshotReader` 读同一文件；时间归一化后自动作为第五路；候选去重/理由已有 | 另建导入歌单推荐池；在导入页改权重/参数 |
| 最近播放/历史 | 播放后由现有播放记录管线写入；详情不改 | 导入时写最近；清空历史时删歌单 |
| 迁移 | 复用 `PlaylistSnapshot` 格式与路径；迁移器修时间归一化；是否接线见 §6-5 | 把旧 `Documents/my_playlists.json` 当第二真值源长期读 |
| 元数据编辑 | 旧版会同步快照；v3 目前只更新下载记录；**IMP 不新增同步**，登记为缺口/待拍板（§6-11） | 在导入模块里私造一套元数据回写 |
| 存储自检/备份 | 不把 `Data/ImportedPlaylists.json` 当缓存/垃圾；不排除出备份；不自动清理 | 用“清理缓存”删歌单 |

### 4.9 迁移与旧数据落地选项（建议）

IMP 片只负责新格式；旧数据可见性有两个干净选项，需老板选：

- **Option A（推荐，范围最小）**：IMP 不接线迁移，只读写 `Data/ImportedPlaylists.json`；升级后旧 `Documents/my_playlists.json` 在 M9 迁移前不显示；用户可重新导入旧歌单。同时本片**必须**修好 `importedAt` 归一化（否则 M9 后心动第五路错），并在交付说明中如实写“旧版已导入歌单需等 M9 迁移或重新导入”。代价：老板升级后看不到旧歌单，可能体感“没做好”；但不动 M1/M9 迁移边界，风险可控。
- **Option B（若老板要求“升级就能看到旧歌单”）**：正式接线迁移（至少 `.importedPlaylists` 类；最好在启动/首次进入“我的歌单”前运行；标记按类落盘，M9 跳过已完成类；或完整 `MigrationEngine.run()` 提前到本片）。代价：动启动顺序、迁移 UI/提示、所有数据类型；超出 IMP 单模块风险，需单列判据。
- **Option C（不推荐）**：IMP 自己读旧文件/写新文件做“隐式迁移”。会形成第二迁移路径，后续 M9 全量迁移可能用旧文件覆盖新导入；否决。
- 无论 A/B：`MigrationEngine.readPlaylists` + `ImportedPlaylistSnapshotReader` 的时间归一化都应修，测试用 `780000000` 验证；这是 M9 迁移正确性的前置，不因选项而变。

### 4.10 测试、闸与证据方案

#### 4.10.1 分片判据草案（先红后绿）

| # | 判据 | 验证方式 | FR |
|---|---|---|---|
| IMP-01 | 四家长链 + 分享文案抠 URL；旧版 14 条 link 断言全过；单曲/专辑/歌手页不误认；fragment/尾部标点/大小写/多 URL 有断言 | `JZCoreTests` 纯规则（链接识别/归一化/替换/截断/酷狗文件名） | FR-IMP-001 |
| IMP-02 | 短链仅白名单 host 才跟；最终必须 https+白名单；302 落地再识别；403/429 停、不重试；未知/循环/JS 跳转给明确失败 | `JZDomainTests` fake transport（`finalURL`/HTTP 状态/超时） | FR-IMP-001 |
| IMP-03 | 四家解析夹具逐字段：QQ（mid/singer/album mid/interval）、网易（ar/al/dt 与 artists/album/duration、trackIds 合并、200 批、缺失跳过）、酷我（复用 parser：rid/时长/封面/顺序/空页结束）、酷狗（hash/filename 拆分/{size}/gcid `\uXXXX`/info 降级） | `JZDomainTests` fixture + 旧 SelfTest 口径移植 | FR-IMP-001/002 |
| IMP-04 | 引擎：同平台同歌单替换、最新在前、同歌单内按 TrackID 去重、上限 1000、QQ 也截断、酷狗 gcid 归一数字 ID；不同平台同曲不去重；**部分失败不落盘/不覆盖旧快照（按拍板）** | `JZDomainTests` fake adapters + MemoryFileStore | FR-IMP-002/003/004 |
| IMP-05 | 存储：单文件 `Data/ImportedPlaylists.json` + 信封；原子写；保存失败不提示成功、不改内存；主文件坏→`.bak` 恢复；不可恢复→明确失败不静默覆盖；重载一致 | `JZDomainTests`（RecordingStore 注入写失败/坏文件/备份） | FR-IMP-002/FR-DATA-006 |
| IMP-06 | 进度与上限：大歌单有阶段/条数进度；每平台请求数符合上限（100/200/10 页）；总预算超时；重复点击 busy；无自动重试 | `JZDomainTests` fake clock/transport 计数 + UI | FR-IMP-004 |
| IMP-07 | 零请求详情：断网下已导入列表/详情完整；播放走现有取流链（有缓存/下载可播，无源统一提示）；导入页/详情不触发歌单接口 | 真机飞行模式 + 代码检查/请求日志；UI | FR-IMP-002/006 |
| IMP-08 | 发现模块：无导入不出现/不占位/无标题；有导入出现于最近后/最新前，数量/卡片正确；导入后/删除后刷新；设置入口与导入页可用；空态/错误文案正确 | `DiscoverFeedEngineTests`（有/无 myPlaylists loader；空/失败隐藏）；`DiscoverUITests`/新 `PlaylistImportUITests`；真机 | FR-HOME-012/FR-IMP-005 |
| IMP-09 | 队列/收藏/搜索/定位：点行=可见整列；播放全部/随机走 `QueueStarter`；`origin=.myPlaylists`；收藏与搜索/榜单同一 TrackID；本页搜索筛后队列；定位可用 | UI 用例（demo 注入）+ 真机；G16 回归 | FR-IMP-005/006/FR-PLAY-003 |
| IMP-10 | 失败与文案：未识别/私密或失效/空/酷狗 H5 失败/网络/超时/403/429 全部人话且不暴露内部 token；不假装成功；不静默部分（按拍板） | 单测 `FailureCopy` + fake transport；真机死链/飞行模式；不故意触发真实 403/429 | FR-IMP-004/FR-MULTI-007 |
| IMP-11 | 第二源闸：Features 不得构造引擎/读文件/持可变列表；Network 不得写文件；路径/端点/正则/重复文案只有一份；G01/G02/G03/G06/G09/G15/G16/G19/G20/G22 全绿；新闸带考试与变异红证 | `G33`（新）+ 现有闸；`run_all.py`；考试/演练 | NFR-ARCH/TEST |
| IMP-12 | 迁移/心动：旧 `importedAt`（ref 秒）归一化后 = 正确 Unix 秒；旧值经心跳 reader 得到正确年龄；迁移测试；`FR-HB-002` 导入通道真机（若迁移已接线/新导入） | `JZDomainTests` + 真机心动理由 | FR-HB-002/FR-DATA-001 |
| IMP-13 | 删除/清空：详情删除确认→消失；导入页单删/清空确认；不影响收藏/下载/当前队列；重导入替换；重启保留 | UI + 真机 | FR-IMP-005 |
| IMP-14 | 迁移去留：按老板拍板 A/B 验证；不留第二路径 | 计划/追溯/真机 | FR-DATA-001 |

#### 4.10.2 新闸建议：G33“歌单导入第二源”

现有 28 道闸到 G32（`run_all.py` 当前 GATES 清单，编号非连续）；建议新增 **G33（编号合并时按实际）** + 考试 + 变异演练，守以下结构性风险（纯文本闸，与现有 G20/G22 同风格）：

- R1 `JZFeatures/**`：出现 `PlaylistImportEngine(`、`JSONFileStore(`、`Data/ImportedPlaylists.json`、`ImportedPlaylists.json` 读写、可写 `[ImportedPlaylist]` 存储属性（`@State/@Published` 等）→ 红；只允许读 `any PlaylistImportServing` 与 `PlaylistImportModel` 投影（`private(set)`/计算属性/let 放行）。
- R2 `JZNetwork/**`：出现 `ImportedPlaylists.json`/`JSONFileStore`/`ImportedPlaylist` 写路径 → 红；适配器只取数。
- R3 链接 host/正则/端点单一源：`163cn.tv`、`c6.y.qq.com`、`t1.kugou.com`、`kugou.com/songlist`、`specialid` 正则、`qzone/fcg-bin/fcg_ucc_getcdinfo_byids_cp`、`api/v6/playlist/detail`、`api/song/detail` 等只许出现在 `JZCore/ImportRules.swift` 与 `JZDomain/PlaylistImport/*`（+ 现有 Discover 端点）；Features/其他 Network 出现 → 红。
- R4 队列：已有 G16；再加 `Features/Library` 不得出现 `PlayQueue(`/`playSingle`/`playOnly`（G16 已覆盖全局，无需重复）。
- R5 身份：G09 已禁 `normTitle/identityKey/...` 与 `lowercased+contains`；导入 parser 不得用 `title.contains` 判重；G20 的 LocalLibrary 规则不覆盖 Import，可用 G33 加一条“Import 目录内出现字段 `.contains(` 判同曲 → 红，除非同行 `TrackID`/`Set` 精确去重”。避免把正常 Collection.contains 误伤：只抓字段名 keywords 与 `lowercased`/相似度函数；设计时精确化。
- R6 旧 `MyPlaylistStore.swift`/`my_playlists.json` 只许出现在迁移/`LegacyLayout`/证据，产品新代码不得写旧路径。

（G33 与 G20 的 `…ImportEngine(` 规则有重叠，实现时可选择扩 G20 或新闸；审计建议新闸，语义清楚：“导入第二源”已有 G20，歌单导入是不同域，单独 G33 便于判据/考试。）

#### 4.10.3 UI 自动化与真机证据

- **UI 自动化**：现有 `JZ_DEMO=1` 走 App 层 demo 注入；为导入加**仅 App/UITests** 的 demo 服务/夹具（如 `JZ_DEMO_PLAYLIST_IMPORT=1`，默认不带 → 现有“无导入隐藏”用例不变），用假平台结果验证：设置入口→导入页→粘贴/导入→进度/成功→发现模块→详情→播放全部/随机/点行/收藏/搜索/定位/删除→返回模块消失/数量更新；失败用例（假服务返回失败）验证文案；不依赖真实外网。不要为 UI 测试在 Packages 里加 demo 分支（G22 R5）。
- **真机（USB，按老板真机走查）**：
  - 四平台各一真实公开歌单：QQ `https://y.qq.com/n/ryqq/playlist/8887675900` 或分享文案；网易公开歌单（如热歌榜 `https://music.163.com/playlist?id=3778678`，或一个较小公开歌单；另测“我喜欢的音乐”需真实分享链接）；酷我 `https://www.kuwo.cn/playlist_detail/1082685104`；酷狗数字 `https://www.kugou.com/yy/special/single/5988470.html` + gcid `https://m.kugou.com/songlist/gcid_3z9vj1svz2yz0c4/`。
  - 每个平台记录：链接/解析结果/请求次数/耗时/首数/首曲字段/封面/创建者；导入后详情零请求（飞行模式打开详情）；播一首（缓存/有源）；收藏；队列来源；重导入替换；删除；重启保留；错误用例（乱文、单曲链接、不存在歌单、断网）；大歌单（Netease 200/729 若有链接；无则 1000 上限单测 + 200 首实测）；短链每条真机至少一条（163cn.tv 旧链接/QQ/Kugou 各一条，若老板提供）。
  - 不制造高频：每链接只导一次；重导入用同链接第二次（替换断言）由用户操作；不在真机上进行 403/429 压力测试；遇 403/429 立即停并记录。
  - 证据：截图/录屏、导入结果 JSON、请求计数、`Data/ImportedPlaylists.json` 拉回对照（脱敏）、备份文件、日志；独立裁判按 `jz-dev-workflow`。

#### 4.10.4 更新文档/追溯
- `FR-TRACE.md`：FR-IMP-001~006、FR-HOME-012（导入后出现）、FR-HB-002（导入通道真机）、FR-DATA-001（迁移/时间归一化）逐条补判据与证据；`v3-M5-plan`/`v3-M6-plan` 状态行补 IMP 交付；架构 §4.13/§6.2 口径若调整（如 `importedAt` 归一化、`finalURL`）回填；`SettingsUITests`/`DiscoverUITests` 断言更新；`docs/dev/v3-M8-plan.md` 登记本片（目前 M8 计划没有 IMP 行，需 lead 决定归属/编号）。

### 4.11 工作量估计与分阶段落地

**估计口径**：1 人日 = 熟悉该仓库的 1 名工程师 1 天；含实现 + 单测/夹具 + 自查，不含真机等待、外部接口返工、老板评审等待；`[推断]`，误差 ±30%。旧版首版 1514 insertions（含测试/文档，`77359f02`）；v3 架构预算 1,400 行；因要补 UI 测试/闸/迁移时间修复，预计新增产品代码 ~1,600–2,300 行 + 测试/夹具 ~900–1,500 行。

| 工作包 | 内容 | 估计（人日） | 风险/依赖 |
|---|---|---|---|
| P0 基座 | `ImportRules`/`ImportPolicies`/文案、模型更名+alias、`PlaylistImportEngine`/Store、端口、进度、时间归一化、纯规则/引擎单测 | 2.5–3.5 | 依赖契约冻结；G01/G03/G06/G15 |
| P1 UI | `PlaylistImportModel`、导入页、列表、详情（复用 scaffold）、模块卡片、设置入口、剪贴板读端口、App/Root 接线、UI 用例 | 2.0–2.5 | 依赖 P0 契约；G22 R3/G06；Discover/Settings 现有测试更新 |
| P2a 酷我 | 适配器（复用端点+parser）、空页/分页、夹具、真机 | 0.5 | 低；已 12-16 验证；复用 parser 空页语义 |
| P2b QQ | 端点/解析/夹具/真机 | 0.5–0.75 | 低；12-21 探针 200/102 首；单包无分页 |
| P2c 网易 | 端点 v6(+v3 回退)、trackIds/批量补歌、共享行解析、夹具/真机 | 1.0–1.5 | 中；v6/song detail 未复测；“我喜欢的音乐”真实链接需准备 |
| P2d 酷狗 | numeric + info + gcid H5、解码、夹具/真机 | 1.0–1.5 | 中高；H5 5.4s/结构依赖；info 未复测 |
| P3 短链 | `HTTPResponse.finalURL`、resolver、host 校验、fake+真机短链 | 0.5–1.0 | 中；短链本轮未验，需真实码 |
| P4 集成/质量 | `G33`+考试+变异、全量回归、真机四平台/失败/离线/替换/删除、证据包、独立裁判、FR/计划/架构回填 | 1.5–2.5 | 依赖真机/老板排期；外部变更返工 |
| **合计** | | **9.5–13.5（约 9–13）** | |

**分阶段建议**：

- **推荐：一个 IMP 片、四平台一起交付**（老板明确要四平台；避免半成品）。内部顺序：
  1. **S1 基座 + 假适配器 + UI 壳**：先写红判据（纯规则/引擎/UI 不可用），落 P0/P1；用 demo 服务跑通设置→导入→发现→详情→播放/收藏/删除；此时四平台真实适配器可并行开发。
  2. **S2 适配器**（可并行、互不共享文件）：酷我（复用）→ QQ → 网易 → 酷狗；每个适配器夹具 + 引擎集成测试；先不合入真机，等四个都绿。
  3. **S3 短链 + 真机**：`finalURL`/resolver 合入；准备真实链接；USB 四平台真机 + gcid/短链 + 失败 + 离线；证据/裁判。
- **若必须分批交付**（需老板确认）：先交 QQ+酷我（P0+P1+P2a+P2b ≈ 5.5–7 人日；设置页/说明只写两平台，发现模块/详情/队列/收藏完整），再交网易+酷狗+短链（≈ 3.5–5 人日）；**不建议**在未完成四平台前对老板宣称“导入已做好”。
- 并行建议（多 Agent）：`A` JZCore 规则+引擎+存储（P0）；`B` UI/App 接线（P1，依赖 A 的契约可先按接口写）；`C/D` 平台解析+适配器（各自目录/夹具，文件不重叠）；`E` 探针/证据/闸/回归。共享文件（`AppContainer`、`RootShellView`、`DiscoverScreen`、`DiscoverModels`、`DiscoverPolicies`、`SettingsScreen`、`Time.swift`、`FailureCopy.swift`）必须单写者/先后合并；设备串行。

---

## 5. 外部接口可用性与风险（截至 2026-12-21）

### 5.1 本轮只读探针（3 目标，顺序，无 Cookie，无重试）

脚本：`work/m8-6-playlist-import-probe.py`；记录：`work/m8-6-playlist-import-probe.json`。未遇 403/429；均在 2026-12-21 14:19（+08）左右完成。

| 目标 | 请求（脱敏） | HTTP | 字节 | 耗时 | 结果摘要 |
|---|---|---|---|---|---|
| QQ 歌单 | `c.y.qq.com/...fcg_ucc_getcdinfo_byids_cp.fcg?...&disstid=8887675900`，`Referer: y.qq.com` | 200 | 165,931 | 525 ms | `code=0,subcode=0`；`dissname=2001-2010`；`nickname=Roma`；`songnum=102`；`songlist=102`；首曲 `mid=003f8Gqc32Unpb`、`interval=251` |
| 酷狗数字歌单 | `mobiles.kugou.com/api/v3/special/song?specialid=5988470&page=1&pagesize=100&version=8000&plat=0`，`Referer: m.kugou.com` | 200 | 133,736 | 3,297 ms | `status=1,errcode=0`；`total=83`；`info=83`；首曲 `filename=队长 - NUNA`、`duration=222`、hash/union_cover 均存在；**Content-Type 为 `text/html; charset=utf-8`（内容是 JSON）** |
| 酷狗 gcid H5 | `m.kugou.com/songlist/gcid_3z9vj1svz2yz0c4/`，`Referer: m.kugou.com` | 200 | 33,884 | 5,421 ms | 内联 `specialid=8268942`；`name` 为 `2026\u4f24...`（`\uXXXX` 转义）；cover 存在 |

**读法**：
- QQ/酷狗主接口当前可用；酷狗 H5 实测 5.4s（预算 15s 合理）；H5 name 必须解 `\uXXXX`（旧 `TextClean` 会；v3 `DiscoverText.clean` 会；`SearchText.decodeEntities` 不会）。
- 酷狗 `special/song` 的 Content-Type 是 HTML，适配器**不能**按 Content-Type 判 JSON；按 body 解析、失败映射 `.decodeFailed`。
- 未探：酷狗 `special/info`、网易 v6/`song/detail`、任何短链、403/429；不要把这些写成“已验”。

### 5.2 已有证据（不重复联网）

- 2026-12-16 M6-S2 真机：`music.163.com` 的 `api/v3/playlist/detail`（含 v1 回退）、`api/playlist/list`、`api/homepage/block/page` 与 `wapi.kuwo.cn/api/www/playlist/playListInfo` 均正常；源快照 7 GET 一次成功、无 429/403；D12/D13b/D16 实跑网易详情/歌单；D12 酷我新歌/酷我热歌/广场正常。`[文档+真机证据]` `evidence/v3-M6/S2-EVIDENCE-INDEX.md:23-24,47-56`；`docs/dev/v3-M6-plan.md:4`；`FR-TRACE.md` M6 S2 段。
- 2026-11-19 旧版实测（文档记载）：四家主接口匿名可读；QQ 102 首；网易 200 首、热歌榜；酷我 310 首分页；酷狗 83 首、gcid H5。`[文档]` `docs/ios/IOS-PLAYLIST-IMPORT.md:10-24`。
- 旧代码/旧测试：`SelfTest:4223-4504`；本轮未用旧真机数据逐条复验。

### 5.3 风险与替代

| 风险 | 概率/影响 | 触发/证据 | 处置/替代 |
|---|---|---|---|
| 酷狗 gcid H5 改版/跳转到 JS 页 | 中/高（只有这一形态坏） | 当前实测可用但 5.4s；H5 依赖内联 `specialid` | 失败明确报错；数字链接不受影响；真机优先测 gcid；若老板能接受，引导用老版数字链接/App 分享；不要猜 ID/绕页面 |
| 酷狗 `info` 改版/空 | 中/低 | 本轮未测；旧版 `try?` 容忍 | `info` 失败不致命（用 H5/默认名），记诊断；真机核对歌单名/创建者/封面 |
| QQ 接口变更/上限 | 低–中/高（四平台之一不可用） | 12-21 实测 102 首；接口是旧版非官方 | 失败明确文案；真机准备多条 QQ 链接；没有匿名签名替代；不要用搜索逐首拼歌单（会变身份/漏歌） |
| 网易 v6 `n=1000` 或 `song/detail` 失效 | 中/中 | 本轮未测；12-16 只证 v3 `n=100` | 主 v6 + v3 回退（同一总预算）；`trackIds` 为空/补歌失败按失败/可见部分；真机优先测“我喜欢的音乐”大歌单 |
| 网易 `specialType=5` 行为变化 | 中/中 | 旧 11-19 实测 6/729；可能改 | 按 `trackIds` 补歌；`reportedTotal` 与实得数差异可见；不承诺一定全量 |
| 短链落到 JS/meta/App scheme，302 不可用 | 中/中 | 本轮未验；旧代码只依赖 URLSession 302 | 用 `finalURL`；仅 HTTP 3xx/2xx；JS/meta 不猜；失败提示用户粘贴长链接；真机短链清单由老板提供 |
| 私密歌单/需要登录 | 确定/中 | 旧文档明确；不碰 cookie | 明确失败“私密歌单不支持/不登录”；不做 cookie；公开“我喜欢的音乐”尽力 trackIds，不承诺私密 |
| 403/429/风控 | 低–中/高 | 本轮未触发；无自动重试/并发 | 串行、1 次/目标、总预算、无重试；遇到立即失败并记录；不换方法重试 |
| 网易/酷我接口返回字段漂移 | 中/中 | 旧/新字段名两套已兼容；历史曾空 | 夹具+解析宽容；失败明确；探针/真机复测留档；不静默造 0 首 |
| 封面缺失 | 中/低 | v3 无 `CoverResolver`；酷我新解析读 `pic`；部分 UGC 无图 | 只用源封面/歌单封面/占位；不逐首搜索；若老板要求全封面，另立需求（不塞进 IMP） |
| 旧版 1000 首以上的预期 | 确定/中 | 需求上限 1000；网易 `n` 上限 1000；旧版酷我/酷狗截断 | 明确文案“只导入前 1000 首”；`reportedTotal` 提示；真机选 200–729 首歌单验证补歌/分页；不承诺 1000+ |
| 旧数据迁移/时间错 | 确定/中 | §3.3；迁移未接线 | 见 §6-5；本片至少修时间归一化；交付说明诚实写旧歌单去留 |

### 5.4 若某平台接口真的失效：替代顺序（不要临场造第二套）

1. **既有本地快照优先留住**：导入失败不覆盖旧快照；旧版 `Documents/my_playlists.json`（若 M9 已迁移/后续接线）仍可展示/播放；旧歌单用户数据不丢。
2. **长链/公开页面**：短链失败时引导用户用浏览器打开分享链接，粘贴落地长链（只对能用现有接口读取的公开歌单有效）；公开页面本身不能替代全量曲目接口时，明确失败，不抓页面硬凑。
3. **用户分享的曲目列表（文本/截图）**：当前没有稳定格式与可靠身份/封面来源；如老板要支持，另立需求（解析格式、去重、身份/取流映射都要重新设计），**不在 IMP 里用 OCR/文本猜测做临时方案**。
4. **不做的替代**：登录/cookie、重放签名、绕过风控、并发重试、用搜索逐首拼歌单（会变身份/漏歌/放大请求，违反一套引擎与红线）。
5. 旧版缓存仅指已导入快照；旧版发现页的 UserDefaults 缓存不迁移、不拿来当歌单源（架构 §6.2 已定）。

---

## 6. 必须老板拍板的点（按影响排序）

> 每项给推荐与不选的后果；未拍板前不要自行按默认做。工程细节（文件拆分、命名、预算初值）不需要老板拍板，按 §4 执行即可。

### 6-1 入口位置（发现页模块 / 侧栏 / 设置）

- **A（推荐，旧版实际）**：设置 → 歌单 → 导入歌单 是唯一导入/管理入口；发现页“我的歌单”模块只在已有导入时出现，只读展示 + “查看全部”/点卡进详情；侧栏不加。
- **B**：在 A 基础上，发现模块标题加“导入”或在空态放“去导入”（会改变“未导入不占位、不引导”的旧约定，并需要模块内直接进导入页/返回刷新）。
- **C**：侧栏加入口（旧版没有；v3 侧栏目前只有助眠；不建议）。
- **不选 A 的后果**：B 需要额外改 FR-HOME-012/D-15 口径与 UI 用例；C 会扩大侧栏入口面、与“发现页才可进助眠”的产品讨论冲突。

### 6-2 导入成功后是否自动播放 / 打开歌单

- **A（推荐，旧版）**：只入库 + 成功提示（+ 可选“去我的歌单”/“查看”链接）；不自动播放、不改当前队列。
- **B**：自动进详情；**C**：自动播放第一首（会打断当前音乐、可能触发取流请求；不建议）。
- **不选 A 的后果**：B/C 会改播放队列与当前播放，属于额外行为，需单独判据。

### 6-3 分享文案/短链支持范围

- **A（推荐）**：支持整段分享文案中抠链接；长链 + 旧版已知短链 `163cn.tv`、`c6.y.qq.com/base/fcgi-bin/u?__=`、`t1.kugou.com`；短链只做 HTTP 302/finalURL，不解析 JS/meta 跳转；失败给明确原因并建议粘贴长链接。
- **B**：只支持长链（实现简单、风险低，但老板给的分享文案多为短链，体验倒退）。
- **C**：短链 + JS/meta 兜底（需针对页面另做解析，维护面大；未验证前不建议）。
- **不选 A 的后果**：B 大概率不满足“分享链接”日常用法；C 需要更多页面级逆向与真机样本，容易变成临时补丁。

### 6-4 失败是否保留部分（部分成功策略）

- **A（推荐）**：**整次失败不落盘**（原子）；任何必需请求/补歌批失败 → 保留旧快照不变；成功只可能是“完整（或达到 1000 上限的截断）”。上限截断不算失败，但成功文案明确“只导入前 1000 首”。
- **B**：允许保留已取部分并落盘，加 `incomplete/partial` 标识/提示；上线后可重导补全（重导仍替换）。实现/数据/UI 复杂度更高，且旧版“部分即成功”的坑会回来。
- **C**：旧版行为（静默部分成功）——**不建议**；会出现“重新导入后 729 首变 6 首”。
- **不选 A 的后果**：B 需新增可见状态/文案/测试，且用户可能以为不完整快照是完整；C 直接违反 FR-IMP-004“不假装成功”。

### 6-5 旧版 `Documents/my_playlists.json` → 新版 `Data/ImportedPlaylists.json` 迁移

- **A（推荐，范围最小）**：IMP 只读写新文件；不接线迁移；旧歌单在 M9 迁移前不显示（磁盘不丢，可重新导入）；本片修 `importedAt` 归一化；交付说明明确告知。
- **B**：本片正式接线迁移（至少 `.importedPlaylists` 类，最好按类标记/或完整迁移提前）；升级后旧歌单可见；代价是动启动/迁移/其他数据类型，超出 IMP 模块范围，需要额外判据与真机核对。
- **C**：IMP 自行读旧文件/写新文件（不推荐；第二迁移路径，M9 可能覆盖新导入）。
- **不选 A/B 的后果**：老板升级后看不到旧歌单，可能认为“导入歌单还是没做好”；请明确他要“先能用新导入”还是“升级即保留旧歌单”。

### 6-6 登录 / Cookie / 私密歌单边界

- **A（推荐）**：不登录、不读/不存任何 cookie/token；只支持公开歌单；私密歌单明确失败；公开“我喜欢的音乐”按 `trackIds` 尽力补歌，不保证 100%；文案不写“我喜欢的音乐读不到”。
- **B**：支持用户粘贴自己的 cookie（触碰账号凭据/安全/风控；**强烈不建议**，与红线冲突）。
- **不选 A 的后果**：B 会引入账号凭据存储、失效、封号、隐私风险，且与“不碰用户账号 cookie”红线冲突。

### 6-7 四平台是否接受分批交付 / 优先级

- **A（推荐）**：一个 IMP 片内四平台一起交付；内部按 酷我→QQ→网易→酷狗 落；期间不发半成品包给老板。
- **B**：先交 QQ+酷我（约 5.5–7 人日），再交网易+酷狗+短链（约 3.5–5 人日）；设置页/文案如实写当前支持平台；需要老板确认“先收两平台包”。
- **C**：按平台优先级砍掉一家（不符合老板“四平台”要求；不建议）。
- **不选 A 的后果**：B 会让老板早看到东西，但“四平台”验收延后；A 反馈稍晚但一次到位。

### 6-8 酷狗 gcid 与数字链接是否归一为同一歌单

- **A（推荐）**：新导入把 gcid 解析出的数字 `specialid` 作为 `sourceID`；同歌单用 gcid 或数字链接导入都替换同一条；旧迁移的 `gcid_...` 快照保留原 ID（登记：旧 gcid 与新数字可能并存，除非重导/删除）。
- **B**：沿用旧版（gcid 与数字各存一条；已知边界）。
- **不选 A 的后果**：B 同一歌单可能两条，违反 FR-IMP-003 的“同一歌单重复导入=替换”精神；A 的迁移残留需要一次说明/清理。

### 6-9 删除/管理入口与旧版差异

- **A（推荐，旧版实际）**：详情工具栏垃圾桶+确认；导入页列表单删/清空+确认；我的歌单整页不删、无长按；发现模块无删除。
- **B**：我的歌单整页也支持左滑删（符合旧文档但旧代码/12-07 决策已下线长按；需额外确认）。
- **不选 A 的后果**：B 要恢复/新增列表左滑交互，可能和 12-07“全局下线长按”及现有列表交互口径冲突；需 UI 对齐片/老板确认。

### 6-10 复用共享随机按钮时是否顺带修“连点必换”

- 旧版 2.4.101 语义：随机连点排除当前曲；v3 `QueueStarter.shuffleAll` 未排除（§3.4）。
- **A（推荐）**：在共享 `QueueStarter`/`QueueFactory` 修一次并加单测（导入详情与收藏/下载/搜索等所有列表一起受益）；不在导入页写第二套随机。
- **B**：只接受	v3 当前概率行为（连点可能重复）；不满足旧版口径。
- **不选 A 的后果**：导入歌单“随机”与旧版不一致，且以后别的页面也继续继承；改动在共享组件，需回归所有 `shuffleAll` 页面。

### 6-11 封面缺失是否要求导入时逐首补封面 / 元数据编辑联动

- **A（推荐）**：导入只存源封面（歌单封面 + 曲目封面字段），空则占位；不新增逐首搜索/封面引擎；元数据编辑同步歌单快照**不在 IMP 内做**，登记相邻缺口；若老板要，另立统一元数据/封面需求。
- **B**：要求导入后所有歌有封面 → 需复用/新建封面解析链，1000 首会带来大量请求/预算/身份闸问题，超出 IMP；元数据同步同理。
- **不选 A 的后果**：B 会把导入变成“批量搜索+封面匹配”，触碰一套引擎/请求预算/旧 `CoverResolver` 回归风险，工期显著增加。

### 6-12 超过 1000 首 / `reportedTotal` 不一致的展示

- **A（推荐）**：单歌单上限 1000；超过时成功导入前 1000 首，成功文案明确“只导入前 1000 首”；`reportedTotal` 与实得数不一致时如实提示（不假装全量）。
- **B**：超 1000 视为失败（更严格，但大歌单不可用，违背旧版/需求）。
- **C**：静默截断/静默差异（旧版，不建议）。
- **不选 A 的后果**：C 会让用户以为歌单完整；B 会拒掉“我喜欢的音乐”729/常见大歌单。

> 工程默认（不单独拍板，按 §4）：`PlaylistImportEngine` 命名与位置、`ImportedPlaylist` 由 `PlaylistSnapshot` 更名+alias、`HTTPResponse.finalURL` 扩展、`TimeBudget` 初值、G33 新闸、无自动重试、单次一个导入。

---

## 7. 判据草案（汇总表，供计划直接抄）

| ID | 判据（可执行） | 类型 | FR |
|---|---|---|---|
| J-IMP-01 | 旧版链接断言全部移植并绿：QQ i2/网页、网易 query/hash/App、酷我网页/移动、酷狗 gcid/数字、分享文案、单曲页拒绝；新增单曲/专辑页误认反例与多标点/大小写/多 URL | L（JZCoreTests） | IMP-001 |
| J-IMP-02 | 短链：白名单短链 302→落地长链→识别；未知 host 不跟；最终 host/https 校验；403/429 立即失败且只请求 1 次；超时/循环给明确错误 | L（fake transport）+ 真机 | IMP-001 |
| J-IMP-03 | 四家 fixture 字段逐项断言：QQ 102 首夹具（mid/歌手/专辑 mid/interval/去重/缺字段丢弃）；网易两套字段+trackIds 合并顺序+200 批+缺失跳过；酷我复用 parser 顺序/时长/封面/空页；酷狗 filename/cover/gcid `\uXXXX`/info 降级 | L（JZDomainTests） | IMP-001/002 |
| J-IMP-04 | 引擎：替换、最新在前、TrackID 去重、四家均截 1000、酷狗 gcid 归一 ID、不同平台不去重；失败不改旧快照、不写盘；保存失败不成功 | L（fake adapters + RecordingStore） | IMP-002/003/004 |
| J-IMP-05 | 存储：信封/schema/`Data/ImportedPlaylists.json`；主文件坏读 `.bak`；不可恢复不静默覆盖；重载字段一致；旧 `importedAt` 归一化 | L | IMP-002/DATA-006 |
| J-IMP-06 | 预算/限流：每页 100、补歌 200、≤10 页、总预算 60s；伪造慢响应/取消；并发第二导入 busy；无自动重试 | L（fake clock/transport）+ 代码审查 | IMP-004 |
| J-IMP-07 | 详情/列表零歌单请求：飞行模式打开已导入列表/详情完整；播放走现有取流（缓存/有源可播，无源统一提示） | D（真机）+ 代码审查 | IMP-002/006 |
| J-IMP-08 | 发现模块：无导入=无标题/无 section/不占位；有导入=最近后/最新前；数量/卡片正确；删除/导入后刷新；设置入口/导入页可用 | L（DiscoverFeedEngineTests）+ U + D | HOME-012/IMP-005 |
| J-IMP-09 | 队列/收藏/搜索/定位：点行整列、播放全部/随机、搜索筛后列、心形一致、定位；`origin=.myPlaylists` 队列面板文案；无 `playSingle` | U + D + G16 | IMP-005/006/PLAY-003 |
| J-IMP-10 | 失败/文案：未识别、私密/失效、空、gcid 解析、网络、超时、403、429 全是人话；不暴露内部 token；不假装成功；按拍板处理部分失败 | L（FailureCopy+引擎）+ D（不主动触发 403/429） | IMP-004/MULTI-007 |
| J-IMP-11 | 闸：G33（第二源/链接 host 单一源/无第二存储）+ 考试 + 变异红证；G01/02/03/06/09/15/16/19/20/22 全绿；无 UI 占位 | G/CI | NFR |
| J-IMP-12 | 迁移/心动：旧 `importedAt` 归一化正确；心动 reader 旧值正确；迁移器测试；若接线迁移，真机核对旧歌单与心动理由 | L + D（依拍板） | HB-002/DATA-001 |
| J-IMP-13 | 删除/清空：详情确认删除、导入页单删/清空；不误删收藏/下载/当前队列；重导入替换；重启保留 | U + D | IMP-005 |
| J-IMP-14 | 四平台真机实导：四家各一条；记录请求数/耗时/首数/字段/封面/创建者；URL 输出；不出现 403/429；遇限流立即停 | D（证据包） | IMP-001/002 |
| J-IMP-15 | 短链真机：至少 `163cn.tv`（旧样例）及 QQ/酷狗各一条（老板提供/确认）；失败时如实失败并建议长链 | D | IMP-001 |

---

## 8. 未验证 / 未知清单

1. `short link` 302 展开在当前时点的真实行为（`163cn.tv` 旧样例、`c6.y.qq.com`、`t1.kugou.com`）；本轮未请求短链（遵守 3 目标预算）。
2. 网易 `api/v6/playlist/detail?n=1000` 与 `api/song/detail` 批量补歌在当前时点是否仍可用、`specialType=5` 是否仍截断；本轮未探测（M6 只验证 v3 发现接口 n=100）。
3. 酷狗 `special/info` 当前可用性/字段；本轮只测 `special/song` 与 H5。
4. 真实旧设备 `Documents/my_playlists.json` 的样本（字段实际组合、`meta/original` 是否出现、`importedAt` 实际数值）——本轮未拿设备/旧数据；迁移兼容性基于旧代码与测试 fixture（`[推断]`）。
5. 旧版 `ImportPlaylistView` 与 `MyPlaylistsView` 的当年真机截图（旧版无截图；`docs/dev/ui-align-research/40-visual-evidence.md:437,504`）；本审计以旧代码为准，视觉细节需按 UI 对齐片/真机重定。
6. 四家真实私密歌单/失效歌单返回形态；本轮不拿账号 cookie、不主动探测私密内容。
7. 403/429/验证码实际返回；按红线不主动触发；只用假 transport 测试映射。
8. 各平台真实大歌单（>1000、729 首“我喜欢的音乐”）当前表现；需真机选择链接验证。
9. 旧 `importedAt` 在所有历史版本中是否始终是 ref 秒（旧 `JSONEncoder` 默认；未见其他编码策略；`[推断]`，以真机旧文件为准）。
10. 网易/QQ 对“同一歌单不同入口 URL”的 ID 稳定性（旧文档称 163cn 两次都落到同一 id）；酷狗 gcid 数字 `specialid` 稳定性由本轮单次确认，未做两次入口对照。
11. 旧版 `MetadataWriter` 同步到 `MyPlaylistStore` 在 v3 的对应产品要求（是否要补）；本审计按“不在 IMP 内做”建议。
12. `M8-6` 的片号/归属：`docs/dev/v3-M8-plan.md` 当前没有 IMP 行；本审计按老板 12-21 报障独立立项，需 lead 决定放哪片/是否单开 IMP 片。

---

## 9. 证据索引（关键文件与行号）

- 旧版：
  - `ios/JZMusicHelper/Services/PlaylistImport.swift`: 模型 30-49；错误 53-71；常量 84-89；URL 提取 96-110；detect 122-190；resolve/短链 196-224；QQ 255-304；网易 319-456（补歌 331-375、合并 426-438）；酷我 460-486；酷狗 490-598；去重/替换 603-621。
  - `ios/JZMusicHelper/Models/MyPlaylistStore.swift`: 路径 22-25；导入 46-55；替换 58-61；元数据同步 66-83；删除 85-93；保存/读取 97-108。
  - `ios/JZMusicHelper/Views/MyPlaylistViews.swift`: 卡 19-144；整页 148-220；详情 227-414；导入页 418-535。
  - `ios/JZMusicHelper/Views/DiscoverView.swift`: 模块顺序 42-66；我的歌单 436-470。
  - `ios/JZMusicHelper/Views/SettingsView.swift`: 入口 105-120。
  - `ios/JZMusicHelper/Views/DiscoverSidebar.swift`: 侧栏 55-82。
  - `ios/JZMusicHelper/Services/HeartbeatEngine.swift`: 导入信号 371-377、492-519。
  - `ios/JZMusicHelper/Services/MetadataWriter.swift`: 26-30。
  - `ios/JZMusicHelper/Services/AudioPlayer.swift`: 随机 775-786；`services/PlaybackRules.swift`: `ShuffleStart` 653-668；`SongListPlay.swift`: 4-18；`QueueScope`: `PlaybackRules.swift:853-858`。
  - `ios/JZMusicHelper/Services/KuwoPlaylist.swift`: URL 107-110；fetchDetail 168-181；rawReleases 194-206；release 298-319；时长 324-338。
  - `ios/JZMusicHelper/Models/Song.swift`: 平台 4-33；Song id/make 213-246,318-331；TextClean 84-127。
  - `ios/JZMusicHelper/Services/APIClient.swift`: 超时 9-32；UA 45-46；默认 Referer 83；encode 190-202。
  - `ios/SelfTest/main.swift`: 链接 4223-4265；四家解析/补歌/酷狗 4267-4504；替换 4507-4529。
  - `docs/ios/IOS-PLAYLIST-IMPORT.md`: 全文 1-129（其中文档 67、80 行及 `MyPlaylistViews.swift:468` 文案与旧代码/修复后行为有漂移，见 §2.6）。
  - `work/m6-legacy-research.md`: 264-266（旧编码/迁移兼容）；`work/m7-hb-context.md:38`（IMP 缺口）；`docs/dev/SESSION-LESSONS.md:146-155,287-288`。
- v3：
  - `ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/DiscoverPolicies.swift`: 42-52,162,185-187,249,267-275,277-300,336-563。
  - `.../JZDomain/Discover/DiscoverModels.swift`: 257-268,299-397；`DiscoverFeedEngine.swift`: 8-11,192-205；`DiscoverPorts.swift`: 45-56。
  - `.../JZDomain/Discover/DiscoverRepository.swift`: 81-82；`DiscoverEndpoints.swift`: 29-38,80-92；`Parsing/KuwoPlaylistParser.swift`: 76-113；`Parsing/NeteaseDiscoverParser.swift`: 16-208；`Parsing/DiscoverParsingSupport.swift`: 117-225。
  - `.../JZDomain/LegacyModels.swift`: 18-48；`MigrationModels.swift`: 8-19；`MigrationEngine.swift`: 147-159,259-269；`MigrationEngineTests.swift`: 79-81。
  - `.../JZDomain/Heartbeat/HeartbeatSignalCollector.swift`: 62-109；`HeartbeatEngine+Candidates.swift`: 153-172；`HeartbeatPolicies.swift`: 8-24；`AppContainer+Heartbeat.swift`: 44-51；`HeartbeatSignalStoreTests.swift`: 207-223,298-309。
  - `.../JZDomain/JSONFileStore.swift`: 25-112；`Ports.swift`: 23-47；`JZPlatform/FileStoreLive.swift`: 5-47；`JZPlatform/RemoteImageLoaderLive.swift`: 5-7；`JZCore/Policies/ImagePolicies.swift`: 19-94。
  - `.../JZDomain/Playback/QueueStarter.swift`: 6-41；`JZCore/Playback.swift`: 4-19,49-77；`JZCore/PlaybackRules.swift`: 36-57；`JZMusicUI/.../QueueSheet.swift`: 183-199；`JZMusicUI/.../PlayerModel.swift`: 230-248。
  - `.../JZMusicUI/Sources/JZFeatures/Discover/Shared/DiscoverListScaffold.swift`: 3-15,102-126,171-228,294-324；`Discover/Detail/PlaylistDetailScreen.swift`: 24-43；`PlaylistDetailHero.swift`: 12-64；`Library/SongRow.swift`: 101-129。
  - `.../JZFeatures/Discover/Home/DiscoverHomeSections.swift`: 21-68；`DiscoverScreen.swift`: 44-59,163-181；`DiscoverModel.swift`: 17-74；`DiscoverSkeletons.swift`: 31-120。
  - `.../JZFeatures/Settings/SettingsSectionStorage.swift`: 79-96；`SettingsScreen.swift`: 33-51；`SettingsUITests.swift`: 84-91。
  - `.../JZFeatures/Shell/RootShellView.swift`: 308-342,390-419；`AppContainer+Discover.swift`: 38-42,73-87；`AppContainer.swift`: 87-106,190-205,315-367,385-391；`JZMusicApp.swift`: 41-58。
  - `.../JZDomain/Settings/SettingsAdminPorts.swift`: 62-64；`JZPlatform/PasteboardClipboardLive.swift`: 6-14。
  - `.../JZDomain/LocalLibrary/ImportEngine.swift`: 14（已存在的 `ImportEngine` 是本地文件导入，勿混）；`LocalLibrary+Writeback.swift`: 27,136,170,201；`Download/DownloadModels.swift`: 110-123。
  - `ios-v3/UITests/DiscoverUITests.swift`: 18-19,81-88,219,2475-2483；`DiscoverFeedEngineTests.swift`: 971-990。
  - `docs/requirements/2026-12-12-iOS重写-需求文档.md`: 263,340,445,586-595,602,659,975,981；`FR-TRACE.md`: 265,278,300,348,454；`docs/design/.../iOS重写-架构设计.md`: 326,346,553-563,1012,1333-1356；`docs/dev/v3-M5-plan.md`: 32,47,128,134；`v3-M6-plan.md`: 18,34,94-95,234；`work/m6-s2-netease-banner.md` 等旧研究（如需）。
- 本轮探针：
  - `work/m8-6-playlist-import-probe.py`（3 目标、串行、无 Cookie、无重试、403/429 即停）
  - `work/m8-6-playlist-import-probe.json`（HTTP 状态/字节/sha256/耗时/关键字段/时间）
- 现有真机证据：`evidence/v3-M6/S2-EVIDENCE-INDEX.md:23-24,47-56`（2026-12-16 网易/酷我源快照与 D12/D13b/D16）；`evidence/v3-M6/manifest.json`；`docs/dev/v3-M6-plan.md:4`。

---

## 10. 给 lead 的一句话摘要（对应最终 ≤35 行）

旧版四家导入机制完整（快照、替换、零请求详情、心跳第五路、元数据联动），但 v3 只有 `myPlaylists` 预留位与迁移/心跳只读骨架，没有 IMP 引擎/Store/UI；设置仍是占位。主接口 QQ/酷狗本轮实测可用，网易/酷我沿用 12-16 真机证据；短链、网易 v6 导入/补歌、酷狗 info 未验。建议按“唯一 `PlaylistImportEngine` + `ImportRules` + 四适配器 + `ImportedPlaylist`（由 `PlaylistSnapshot` 更名并保留 alias）+ 现有 `DiscoverListScaffold`/`QueueStarter`/`RemoteImage`”落地，9–13 人日、四平台一片交付。最大风险是旧歌单迁移未接线且 `importedAt` 基准错（旧 2001 秒 vs 心跳 Unix 秒）、短链/gcid H5 脆弱、部分失败旧语义。待老板拍板：入口、自动播放、短链范围、部分失败、迁移时机、无 cookie 边界、是否分批、酷狗 gcid 归一、删除入口、随机/封面/元数据相邻项。
