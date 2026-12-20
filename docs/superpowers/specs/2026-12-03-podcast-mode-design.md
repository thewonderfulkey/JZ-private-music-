# 播客模式（iOS）设计方案

> ## ⛔ 已否决（2026-12-03 01:47，老板拍板）
>
> **不要按这份文档实施。** 否决理由：iPhone 用户本来就有 Apple Podcasts，我们做出来增量是 0（连"内容更全"都不成立）。
> 留档见 [`docs/decisions/2026-12-03-否决-播客模块.md`](../../decisions/2026-12-03-否决-播客模块.md)。
>
> 这份文档保留下来的价值：RSS 归一化规则（§9.5）、Apple 接口全图（§1）、`AudioCoordinator` 三方会话仲裁设计（§20.1）—— 以后别的功能能复用。

- 状态：**已否决**（原：待批准）
- 日期：2026-12-03（v2：依据只用本轮实测，已废弃 11-28 那份多源调研）
- 归属：`Private_music` / `ios/JZMusicHelper`
- 接口依据：见 §1「本轮实测基线」——**本文所有关于接口行为的陈述，都来自本轮实调，不用任何二手资料**
- 本方案不写代码；批准后才进计划阶段。

---

## 0. 一句话

在侧边栏「助眠模式」下面加一个「播客模式」，点进去是 push 出来的独立页面；**自己的播放器**（不碰音乐那套），内容走 **Apple iTunes Search API + RSS 直链 + Apple 榜单 RSS**，全公开、全免费、不需要登录；收藏只收**节目**，进度只记**播客单集**，全部存本地。

---

## 1. 本轮实测基线（设计的唯一事实来源）

以下每一条都是 2026-12-02/03 真调出来的，设计里凡引用接口行为都以这张表为准。

| # | 实测项 | 结果 |
|---|---|---|
| 1 | `itunes.apple.com/search?term=科技&media=podcast&country=cn&limit=3` | 200，返回 `collectionId / artistName / trackCount / feedUrl / artworkUrl600 / artworkUrl100 / primaryGenreName / country / releaseDate` |
| 2 | `itunes.apple.com/lookup?id=<id>` | 200，节目对象 29 个字段（无订阅/付费字段） |
| 3 | `lookup?...&entity=podcastEpisode` | 200，每条带 `episodeUrl`（mp3 直链）、`trackTimeMillis`、`description`、`contentAdvisoryRating` |
| 4 | 同上 `limit=200` | **返回 200 条，已顶到上限**（该节目共 439 集，只能拿最近 200） |
| 5 | `search?...&entity=podcastEpisode` | 200，能直接搜单集，带 `episodeUrl` |
| 6 | `search?...&limit=200` | 返回 82 条（该词总量），**720 ms / 131 KB** |
| 7 | `search?...&offset=0/20/40/60` | **四次返回完全相同的 20 条 → offset 被忽略，没有分页** |
| 8 | `entity=podcastChannel` | **400，`Invalid value(s) for key(s): [resultEntity]`** —— 只认 `podcast` / `podcastEpisode` |
| 9 | `search?...&genreId=1318` | 期望科技，**实际返回语言学习** → genreId 对播客不可靠 |
| 10 | RSS `feeds.fireside.fm/...` | 200，**7,768,197 B / 440 条 / 缺音频 0 条**，`application/xml` |
| 11 | RSS 单集字段 | `title / link / guid / pubDate / author / enclosure / itunes:duration / itunes:image / itunes:explicit / description / itunes:summary / podcast:person` |
| 12 | `artworkUrl600` | 200，`image/jpeg`，**81,884 B**，首字节 `FFD8FFE0 JFIF` |
| 13 | `episodeUrl` | HEAD 200，`audio/mpeg`，**124,579,873 B**，`Accept-Ranges: bytes`；Range 请求 **206**，首字节 `49 44 33`（ID3） |
| 14 | 同一集的 `episodeUrl` vs RSS `enclosure` | **完全相同的 URL** |
| 15 | `rss.applemarketingtools.com/api/v2/cn/podcasts/top/10/podcasts.json` | 200，5,417 B，10 条，**排序与网页 `/cn/charts` 一致** |
| 16 | 同一端点 us / top/25 | **us 超时、cn/top/25 = 502** → 间歇不稳 |
| 17 | cn vs us storefront | `The Daily` 在 cn 搜到的是同名的另一个节目，us 才是预期那档 → 地区内容不同 |
| 18 | 匿名 `amp-api.podcasts.apple.com`（另一套） | 四页可匿名调，但 Bearer 是 bundle 常量且 JWT 写死 `root_https_origin:["apple.com"]` → **本方案不用它** |
| 19 | **RSS 数据质量（多托管商抽样，2026-12-03 补测）** | 搜「科技/故事/news」得到 **21 个不同托管域名**；抽测成功 2 个：<br>• **Fireside**（440 集）：`itunes:duration` **同一个 feed 内混用三种格式** —— `秒`×2、`h:mm:ss`×78、`m:ss`×360；guid 齐全；无缺图<br>• **故事FM**（1004 集）：全部 `秒` 格式；guid 齐全；**13 条缺 `itunes:image`**<br>→ 结论：**"音频全有"和"格式统一"是两件事，后者确实不成立**，容错解析必须写 |
| 20 | **`lookup` 的单集能不能翻页（2026-12-03 补测）** | ❌ **不能**。`lookup?id=…&entity=podcastEpisode&limit=200&offset=0` 与 `offset=200` 返回**完全相同的 200 条**（重复 200/200，最新/最早日期都一样）。<br>→ 这就是"为什么还需要 RSS"的唯一原因：**iTunes 公开接口在第 200 条就断了，没有任何翻页手段**；439 集的节目只用 API 会少 239 集。<br>→ 对照：`search` 的 `offset` 同样无效（§1-7），两个接口都不支持分页。 |
| 21 | **音频地址是不是 API 直接给的** | ✅ **是**。`episodeUrl` 就是 m4a/mp3 直链（`audio/mpeg`、124,579,873 B、ID3 头、Range 206）。**RSS 不是用来"拿音频"的**，只用来补第 201 集之后。实测 440 条里缺 `enclosure` 的是 **0 条**。 |
| 22 | **RSS 归一化后能不能和 API 对齐（6 个托管商实测，2026-12-03）** | 样本：Fireside 440 集 / 故事FM 1004 集 / Acast 11 集 / Simplecast 160 集 / Megaphone 3 集 / 小宇宙（失败）。<br>**5 个成功的样本，按音频 URL 配对率全部 100%**，归一化后 `duration / 发布日期 / 标题` **差异 0 条**。<br>→ 结论：**归一化可行，规则见 §9.5**。<br>→ 但暴露 4 个缺陷：① 小宇宙返回 HTML 不是 XML ② Acast 的 `trackCount=599` 但 RSS 只有 **11 集**（付费墙截断，见 §24.5）③ 单集封面缺失率最高 **115/160 = 72%** ④ 封面 URL 与 API 不同（Apple 转存 CDN，非缺陷）。 |

**未验证（本文不当作事实，只作为"实现时请自行防御"的提醒）**：

- 音频直链 302 之后的 CDN 地址会不会过期、多久过期 → 设计上**不做持久化**即可，不需要知道 TTL
- `enclosure@length` 是否可靠 → 设计上**不用它算时长**
- iTunes 的频率上限具体是多少 → 设计上**保守节流**（见 §9.4）
- Megaphone / Acast / 小宇宙 三个样本本次抓取 0 字节（URL 是猜的，不是它们的真实 feed），**不能当失败证据**

> 勘误：v2 把「`itunes:duration` 格式是否统一」列为"未验证"。2026-12-03 补测后 **已证实不统一，且同一个 feed 内就混用**（见第 19 条）。这条从"防御性假设"升级为"实测事实"。

---

## 2. 意图与为什么

把 Apple Podcasts 的内容搬进 JZ 音乐助手，让用户在同一个 App 里"听歌 + 听播客"，不用再装一个 App。

**为什么现在能做**：本轮实测证明 `iTunes Search + RSS` 这条链路能拿到节目、单集、封面、音频直链，全部公开、零注册、零成本（§1 第 1~14 条）。缺的只是一份能照着实现的设计。

**成功的样子**：打开侧边栏 → 点「播客模式」→ 看到热门节目、能搜、能点进去听、退出再进能接着上次的位置继续。

---

## 3. 目标 / 非目标 / 反目标

### 目标

1. 侧边栏新增入口，push 出独立页面
2. 榜单（热门节目）+ 分类浏览
3. 搜索（节目 / 单集）
4. 节目详情 + 单集列表
5. 播放（独立播放器：倍速、±15/30 秒、上一集/下一集、进度条）
6. 收藏（节目级，本地）
7. 播放进度（单集级，本地，仅播客）
8. 来源标注（合规）

### 非目标（明确不做，别顺手加）

- ❌ 登录、Apple 账户
- ❌ 付费订阅内容（拿不到，老板已确认不做）
- ❌ 推荐流 / 编辑精选（无公开接口）
- ❌ 下载离线（这一版）
- ❌ 章节、字幕、文稿（源里没有）
- ❌ 不碰 `AudioPlayer` / `PlaybackCache` / `DownloadManager` 的任何逻辑

### 反目标（做到了反而是失败）

- 🔴 播客音频进音乐的播放缓存层
- 🔴 把播客塞进 `Song` 模型、污染 `platformID` 主键空间
- 🔴 第三套播放器和音乐/助眠抢会话却没有让位逻辑
- 🔴 引入第二套配色，破坏"朱砂一屏只许一处"
- 🔴 持久化音频的最终 CDN 地址

---

## 4. 约束

| 约束 | 内容 | 依据 |
|---|---|---|
| 搜不到就翻不了页 | iTunes Search **无分页**（offset 被忽略），一次最多 200 条 | §1-7 |
| 单集上限 200 | `lookup&entity=podcastEpisode` 最多 200 条 → **全量必须走 RSS** | §1-4、§1-10 |
| 分类不能靠 genreId | 传 1318 返回语言学习 | §1-9 |
| 实体只有两种 | `podcast` / `podcastEpisode`，`podcastChannel` 会 400 | §1-8 |
| 榜单不稳 | 三次里两次失败（超时/502）→ **必须缓存 + 降级** | §1-16 |
| 地区不同 | 同一词在 cn/us 结果不同 → country 必须可配 | §1-17 |
| 导航 | push（不是全屏 cover），底部五格栏保留 | `SleepView` 同款 |
| 设计令牌 | 颜色只有 `paper` / `paperElevated` / `vermilion`；朱砂一屏一处 | `Tokens.swift` |
| 存储 | Documents 下 JSON + 原子写 | `MyPlaylistStore` 同款 |
| 播放器 | 已有 `AudioPlayer`(2141 行) + `SleepAudioEngine` 两套抢会话 | 现有代码 |
| 文案 | 必须声明来源、说明不含付费订阅 | 老板 12-02 |

---

## 5. 关键取舍

### 5.1 播放器与音乐的关系 —— **老板已拍板：A（独立）**

| 方案 | 做法 | 取舍 |
|---|---|---|
| **A（选它）** | 独立 `PodcastPlayer`，共用底层 `AVPlayer` 与会话让位代码 | 播客 UI 完全定制；代价是锁屏/耳机控制要再接一遍 |
| B | 塞进现有 `AudioPlayer`，单集当"一首歌" | 白拿锁屏/迷你条；但播放页 UI 是为歌设计的 |
| C | 两套同时放 | 会话管理会崩 |

**落地口径**：`PodcastPlayer`（`@Observable` 单例）内部持 `AVPlayer`。

**会话让位：现有代码里能用的只有两样**（实现者评审确认）

| 现有机制 | 在哪 | 行为 |
|---|---|---|
| `onWillStart`（单槽闭包） | `SleepAudioEngine`，`RootTabView` 把它赋成"停音乐" | 只有一个槽位，播客再抢会覆盖助眠的 |
| `yieldToMusic(releaseSession:)` | `SleepAudioEngine` | 会 `deactivateSession()` + `clearNowPlaying()`；**无条件调用会掐掉播客刚拿到的会话** |

所以**不能"照抄"**——现状没有"谁在响"的唯一 owner。三个选择：

| 做法 | 成本 | 风险 |
|---|---|---|
| **抽 `AudioCoordinator`（推荐）** | 约 1 天 | 三个引擎都向它申请/释放会话，`onWillStart` 升级成多订阅、`yieldToMusic` 加"只让给当前持有者"的判定 |
| 播客自己再挂一个 `onWillStart` | 0.5 天 | 单槽被覆盖，助眠和播客互相踩，锁屏按播放可能放出音乐 |
| 播客直接调 `yieldToMusic` | 0.1 天 | **必现 bug**：播客一开播就把自己的会话掐了 |

**这条必须现在做**：等三套都上线再抽，音乐+助眠全路径要重测。见 §20.1。

### 5.2 数据模型 —— 新建，不复用 `Song`

`Song.platformID` 是收藏/队列/去重的主键（`Song.swift` 注释写明"永远不变，它是主键"）。播客有自己的 `showID` / `guid` / `feedURL`，塞进 `Song` 会污染音乐侧主键空间，并牵连收藏、下载队列、去重、旁车命名一大片。

→ 新建 `PodcastShow` / `PodcastEpisode`（§7）。

### 5.3 单集从哪来 —— **lookup 优先，RSS 兜底**（2026-12-03 改）

原方案是"只拉 RSS"。改掉，原因是**归一化**：

| 方式 | 数据质量 | 条数 | 速度 |
|---|---|---|---|
| **iTunes `lookup?entity=podcastEpisode&limit=200`（先用它）** | ✅ Apple 归一化过：`trackTimeMillis` 是**整数毫秒**、封面统一 CDN、分类统一、日期统一 | 最近 200 条 | ~200 ms |
| RSS `fetchFeed` | ❌ 原始格式：`itunes:duration` 一个 feed 里混三种格式（§1-19 实测）、缺图、日期多种写法 | 全量（实测 440） | 几秒 + 最大 7.7 MB |

**最终策略**：

```
进节目详情
  ↓
① lookup 拿最近 200 集（归一化数据，直接显示）
  ↓
② 用户翻过第 200 条 → 才拉 RSS 补全量，此时才走容错解析
```

**收益**：90% 的节目（≤200 集）**永远不碰 RSS 脏数据**；长节目的前 200 集也是干净的。

**代价**：长节目要多一次请求（lookup + 后来的 RSS）。可接受。

**这解决了什么**：iTunes 的 `trackTimeMillis` 是整数毫秒，而 RSS 的 `itunes:duration` 是三种字符串格式 —— 优先用前者，格式问题的影响面从"全部"缩到"翻过 200 条之后的极少数场景"。

### 5.4 存储 —— 沿用 JSON 文件

Documents + JSON + 原子写，**不引入 SwiftData/CoreData**。项目里没有 ORM，播客数据量（几百节目、几千集）JSON 完全够。

### 5.5 RSS 解析 —— Foundation `XMLParser`

不引第三方库（项目当前零第三方依赖）。命名空间、CDATA、日期格式自己处理。

---

## 6. 播客页有什么模块

```
播客模式（PodcastHomeView）
├── ① 顶部：标题「播客」+ 搜索入口
├── ② 我的收藏            ← 空则整块不显示
├── ③ 继续收听            ← 有未听完的单集才显示
├── ④ 热门榜（可切分类）   ← Apple 榜单 RSS
├── ⑤ 分类网格            ← 点击 = 用分类名搜索
└── ⑥ 页脚：来源说明 + 在 Apple Podcasts 中查看
```

| 模块 | 数据源 | 空态 | 更新 |
|---|---|---|---|
| ② 我的收藏 | 本地 `podcast_favorites.json` | **整块隐藏** | 用户操作即时 |
| ③ 继续收听 | 本地 `podcast_progress.json` 未完成的最近 3 条 | **整块隐藏** | 播放时写 |
| ④ 热门榜 | §1-15 的端点 | 有旧缓存显示旧数据 + 小字提示；无缓存显示"榜单暂时拉不到" | 缓存 15 分钟 |
| ⑤ 分类 | 本地常量表 | — | 静态 |

**分类为什么不用 genreId**：§1-9 实测不可靠。分类点击 = `term=<分类名>` 搜索。

---

## 7. 页面与交互

### 7.1 播客首页

```
┌─────────────────────────────┐
│ ←      播客    [中国 ▾]  ⌕  │  ← 地区切换只影响首页
├─────────────────────────────┤
│ 我的收藏                     │
│ [封面][封面][封面][封面] →   │
├─────────────────────────────┤
│ 继续收听                     │
│ [小封面] 第 12 集 23:45 ▸    │
├─────────────────────────────┤
│ 热门节目        [全部 ▾]     │
│ ①大封面卡片（2 列网格）      │
│ ②…                          │
├─────────────────────────────┤
│ 分类                         │
│ [科技][喜剧][新闻][商业]…    │
├─────────────────────────────┤
│ 内容来自 Apple Podcasts 公开目录 │
│ 不含付费订阅内容 · 在 Apple 中查看│
└─────────────────────────────┘
```

下拉刷新 = 强制绕过缓存重拉榜单。

### 7.2 搜索页

```
┌─────────────────────────────┐
│ ←  [搜索播客____________]    │  进入即聚焦
├─────────────────────────────┤
│  全部 | 节目 | 单集           │  三段，默认「全部」
├─────────────────────────────┤
│ [封面] 节目名                │
│        作者 · 分类 · 439 集  │
│ …（每次 20 条）              │
│ ┌─────────────────────────┐ │
│ │      加载更多           │ │  ← 本地分批，不发请求
│ └─────────────────────────┘ │
├─────────────────────────────┤
│ 换个地区搜：中国 ▾（小字）    │  ← 只影响当次
└─────────────────────────────┘
```

**规则（直接对应实测）**：

- 输入 debounce **300 ms**
- 一次 `limit=200`（§1-6：82 条 / 131 KB / 720 ms）
- 首屏 20 条，「加载更多」每次 +20，**纯本地切片**（§1-7 证明没有网络分页）
- 200 条展示完 → 按钮变灰「没有更多了」
- 底部三个"再挖一层"：换实体（分段控件已覆盖）、**换地区**（§1-17）、换更具体的词
- 同一个词 15 分钟内复用缓存

### 7.3 节目详情

```
┌─────────────────────────────┐
│ ←                            │
│   ┌────────┐                 │
│   │ 节目封面│  节目名          │
│   └────────┘  作者 · 分类      │
│            439 集 · 更新至 12/02│
│  ┌─────────┐ ┌──────────┐   │
│  │ ▶ 继续播放│ │ ♡ 收藏   │   │
│  └─────────┘ └──────────┘   │
│  简介（3 行，可展开）         │
├─────────────────────────────┤
│ 单集 (439)                   │
│ ┌─────────────────────────┐ │
│ │ S10E38 年终总结2…        │ │
│ │ 1:04:25 · 12/02          │ │
│ │ ▓▓▓▓▓░░░░░ 23:45 / 1:04  │ │  ← 有进度才显示
│ └─────────────────────────┘ │
│         [加载更多]           │  ← 本地分批，每次 20 集
└─────────────────────────────┘
```

- 单集按 `pubDate` 倒序
- 有进度 → 主按钮「继续播放」；没进度 → 「播放最新」
- 收藏按钮实心朱砂 = 已收藏（**全屏唯一一处实心**）

### 7.4 播放页（sheet，不是 push）

```
┌─────────────────────────────┐
│ ⌄            正在播放    ⋯   │
├─────────────────────────────┤
│      ┌───────────────┐      │
│      │   大封面       │      │
│      └───────────────┘      │
│  单集标题（2 行）             │
│  节目名 · 12/02              │
│  ──────●───────────          │
│  23:45            1:04:25   │
│    ⏮15    ⏯    ⏭30          │
│  1.0×  ▾        ⏮上集 ⏭下集  │
├─────────────────────────────┤
│ 简介（可展开）                │
│ 在 Apple Podcasts 中查看 →   │
└─────────────────────────────┘
```

**行为**：

- 进播放页 → 暂停音乐（复用助眠的让位通知）
- 退出 → 不自动恢复音乐
- 播完自动下一集；最后一集停
- 锁屏/控制中心接 `NowPlayingCenter`
- 耳机中间键播/停，双击下一集

---

## 8. 数据模型

```swift
// Models/Podcast.swift

struct PodcastShow: Identifiable, Codable, Hashable, Sendable {
    let id: String              // iTunes collectionId
    let name: String
    let artist: String
    let feedURL: String         // 单集列表的唯一来源
    let artworkURL: String      // 600x600bb
    let genre: String?
    let descriptionText: String?
    let episodeCount: Int?
    let country: String         // 这条来自哪个 storefront
    let storeURL: String        // collectionViewUrl，用于"在 Apple Podcasts 中查看"
}

struct PodcastEpisode: Identifiable, Codable, Hashable, Sendable {
    let id: String              // RSS <guid>；缺失时用 audioURL 的哈希前 16 位
    let showID: String
    let title: String
    let audioURL: String        // enclosure@url —— 每次播放重新取
    let publishedAt: Date?
    let durationSeconds: Int?   // 由 itunes:duration 容错归一
    let descriptionText: String?
    let imageURL: String?
    let explicit: Bool
}

struct PodcastFavorite: Identifiable, Codable, Sendable {
    var id: String { show.id }
    let show: PodcastShow       // 存快照：节目下架收藏也在
    let favoritedAt: Date
}

struct PodcastProgress: Identifiable, Codable, Sendable {
    var id: String { episodeID }
    let episodeID: String
    let showID: String
    let positionSeconds: Double
    let durationSeconds: Double
    let updatedAt: Date
    var isFinished: Bool { durationSeconds > 0 && positionSeconds / durationSeconds > 0.97 }
}
```

**收藏为什么存快照**：节目可能从目录下架，但收藏不该消失；快照带 `feedURL`，RSS 大概率还在。

---

## 9. 存储与网络

### 9.1 存储

| 文件 | 内容 | 写时机 |
|---|---|---|
| `podcast_favorites.json` | `[PodcastFavorite]` | 收藏/取消 |
| `podcast_progress.json` | `[PodcastProgress]`，**只留最近 500 条** | 每 10 s + 暂停/切集/退出 |

全部 `Data.write(options: .atomic)`。

### 9.2 新建 `PodcastClient`

| 方法 | 端点 | 缓存 | 超时 |
|---|---|---|---|
| `searchShows(term:country:limit:)` | iTunes `search&entity=podcast` | 15 min | 15 s |
| `searchEpisodes(term:country:limit:)` | iTunes `search&entity=podcastEpisode` | 15 min | 15 s |
| `charts(country:limit:)` | `rss.applemarketingtools.com/api/v2/{c}/podcasts/top/{n}/podcasts.json` | **15 min + 失败降级** | 20 s |
| `fetchFeed(feedURL:)` | RSS | 30 min | 30 s |

### 9.3 缓存与降级（榜单必须）

```
读榜单
 ├─ 缓存 <15min → 直接用
 ├─ 过期 → 请求
 │    ├─ 200 → 更新缓存
 │    └─ 失败/502/超时 → 用旧缓存（哪怕过期）+ UI 小字"榜单暂时没更新"
 └─ 无缓存且失败 → "榜单暂时拉不到，下拉重试"
```

**不是可选项**：§1-16 实测三次里两次失败。

### 9.4 节流（保守，因为上限未知）

- 全局同时最多 **2 个** iTunes 请求在飞
- 任意 60 秒内不超过 **15 次**
- 搜索 debounce 300 ms
- 同一个 feed 15 分钟内不重复拉

### 9.5 RSS 解析的防御性约定（2026-12-03 多托管商实测后更新）

**已经实测验证有效的归一化规则**（6 个托管商、2000+ 集，与 API 逐字段对齐，差异 0 条）：

| 字段 | 规则 | 实测结果 |
|---|---|---|
| `itunes:duration` | ① 纯数字=秒 ② `m:ss` ③ `h:mm:ss`，三种都试 | **0 条解析失败**；同一个 feed 内会混用三种（Fireside 440 条里有 3 种） |
| `pubDate` | 依次试 `%a, %d %b %Y %H:%M:%S %z` / 同格式 `%Z` / ISO8601 / `GMT→+0000` | **0 条失败** |
| 标题 | HTML 反转义 → 去 `<...>` 标签 → 空白折叠 → 比较时小写 | 归一后与 API **0 条差异** |
| 音频地址 | `enclosure@url` 与 API 的 `episodeUrl` **原样相等**（不要去 query、不要解码） | **配对率 100%** |
| 单集封面 | `itunes:image@href`；**缺失时回落到节目封面** | 缺失率：Simplecast **115/160**、Megaphone 3/3、故事FM 13/1004、Fireside 0/440 |

**必须防、已在样本里真的遇到的问题**：

| 情况 | 实测证据 | 处理 |
|---|---|---|
| **feed 返回 HTML 不是 XML** | 小宇宙 `feed.xyzfm.space` 返回 `<!doctype html>...` | 解析前看 `Content-Type` 和首字节；不是 `<` 开头就判为"feed 不可用"，UI 提示换源 |
| **feed 不是全量** | Acast 的 `trackCount=599`，RSS 只有 11 集（付费墙只放最近 N 集） | 条目数 < `trackCount` 的 50% 时，列表底部加一行「这个节目只提供最近 N 集」 |
| **gzip 响应** | 部分托管商默认 gzip | 请求带 `Accept-Encoding: gzip`，解压后再解析 |
| **封面 URL 两边不同** | Fireside 200/200、Acast 10/10 全部不同（Apple 转存到 `mzstatic` CDN） | **合并时优先用 API 的封面**（尺寸统一），RSS 封面只作兜底 |
| `enclosure@length` 不可靠 | 未验证，但也不需要 | **不用它算时长/进度** |
| `<guid>` 缺失 | 本次 5 个样本全都有 | 仍保留 `audioURL` 哈希兜底的代码 |

---

## 10. 播放器（A 方案落地）

```swift
@Observable
final class PodcastPlayer {
    static let shared = PodcastPlayer()
    private(set) var current: PodcastEpisode?
    private(set) var show: PodcastShow?
    private(set) var isPlaying = false
    private(set) var position: Double = 0
    private(set) var duration: Double = 0
    var rate: Double = 1.0        // 0.8 / 1.0 / 1.25 / 1.5 / 1.75 / 2.0
    private var player: AVPlayer?
    private var queue: [PodcastEpisode] = []
}
```

**会话让位**：照抄 `SleepAudioEngine` 已有的那套（进页停音乐 / 开播让位 / 退出释放），不重新设计。

**复用而不重写**：

| 要的 | 从哪拿 | 要注意 |
|---|---|---|
| 锁屏/控制中心 | `NowPlayingCenter` | 见下方"必须补的三件事" |
| 会话让位 | 新抽的 `AudioCoordinator`（§20.1） | 不再直接调 `SleepAudioEngine` |
| 触感 | `Haptics` | 直接可用 |
| 封面缓存 | `CoverImageCache` | 实现时确认它能否脱离 `CoverResolver` 单独用 |
| 错误提示 | 现有 toast/alert | — |

**`NowPlayingCenter` 必须补的三件事**（评审确认的硬前提）：

1. **`attach()` 现在只在音乐首次起播时调**（`PlayerEngine` 里）。用户**先开播客**时，远程命令和中断监听根本没装上 → 播客必须自己触发一次 `attach()`，不能等音乐。
2. **远程命令的优先级**：现有 6 个命令各写 `if isSleeping` 分支。加播客后要有唯一判定顺序：**播客持有会话 → 播客处理；否则助眠；否则音乐**。写成一个 `resolveCommandOwner()`，不要继续散在各处。
3. **`update()` 覆盖时机**：音乐每 1 秒刷一次锁屏卡片；播客持有会话期间，音乐的 `update()` 必须早退，否则锁屏会跳回上一首歌。

**明确不做**：不接 `PlaybackCache`。

---

## 11. 播放进度（仅播客）

- 存 `podcast_progress.json`，与音乐最近播放**完全分开**
- 粒度：**每集一个位置**
- 写：10 秒一落 + 暂停/切集/退出强制落
- 读：进详情页批量读该节目所有进度，给每集画细条
- 完成：`position / duration > 0.97` 记听完
- 续播：详情页主按钮「继续播放 · 第 N 集 23:45」

---

## 12. 收藏（节目级）

- 只收节目，不收单集
- 存快照
- 首页模块②，空则整块隐藏
- 「进收藏接着播」= 收藏卡片 → 详情页 → 「继续播放」

---

## 13. UI 主题

**沿用项目纸感，不引入 Apple 紫色。**

| 元素 | 用什么 |
|---|---|
| 页面底 | `Tokens.Palette.paper` |
| 卡片/分组 | `paperElevated` + `Radius.card` |
| 强调（收藏实心、播放中细条、进度条已完成段） | `vermilion`，**一屏只一处实心** |
| 文字 | 语义色 `.label` / `.secondary` / `.tertiary` |
| 字号 | `FontRole.*` + 语义字体，不写死 size |
| 图标 | `antenna.radiowaves.left.and.right`、`play.fill`、`gobackward.15`、`goforward.30`、`heart`/`heart.fill` |
| 圆角 | 列表 `Radius.artworkSmall`，播放页 `Radius.playerArtwork` |
| 动效 | `Tokens.Motion.stateChange` / `tabSwitch` |

**版式**：大封面 + 大留白（杂志感），和发现页的高信息密度区分开。

**HIG**：44pt 触控、Dynamic Type、VoiceOver、Dark Mode（语义色天然支持）。

---

## 14. 合规与边界

### 14.1 必须上屏

- 首页页脚：`内容来自 Apple Podcasts 公开目录 · 付费订阅独家内容不提供`
- 详情页/播放页：`在 Apple Podcasts 中查看`（外链 `storeURL`）
- 关于页：完整声明

**为什么要有外链**：Apple 对 iTunes 内容有"须紧邻商店入口"的使用要求；同时这对用户也有用。

### 14.2 音频直链

- **只存 feed 的 `enclosure@url`，不存 302 之后的 CDN 地址**
- 每次播放从 feed 取（feed 有 30 分钟缓存，不是每次都真拉）
- 播放 403/404 → 重拉一次 feed 再试 → 仍失败提示"这一集可能已下架"

### 14.3 不做登录

不请求任何 Apple 凭证，用户数据全在本地。

---

## 15. 加载 / 空态 / 错误

| 场景 | 表现 |
|---|---|
| 首页首次加载 | 骨架屏（3 个灰块） |
| 榜单 502 | 有缓存→旧数据+小字；无缓存→"榜单暂时拉不到，下拉重试" |
| 搜索无结果 | 「没找到「xx」· 换个说法试试」+ 三个建议入口 |
| 搜索被限速 | 「搜索太频繁了，等一会再试」，**不自动重试** |
| feed 失败 | 「节目详情加载失败 · 重试」 |
| 音频 403/404 | 重拉 feed 一次 → 仍失败「这一集可能已下架」 |
| 收藏空 | 整块隐藏 |
| 继续收听空 | 整块隐藏 |
| 断网 | 顶部常驻条；已缓存内容仍可浏览 |

---

## 16. 文件清单

### 新建

```
Services/AudioCoordinator.swift   会话唯一 owner（音乐 / 助眠 / 播客 三方仲裁）
Models/Podcast.swift
Models/PodcastStore.swift
Services/PodcastClient.swift
Services/PodcastFeedParser.swift
Services/PodcastPlayer.swift
Views/PodcastHomeView.swift
Views/PodcastSearchView.swift
Views/PodcastShowDetailView.swift
Views/PodcastPlayerView.swift
Views/PodcastMiniBar.swift
Views/PodcastComponents.swift
```

### 修改

| 文件 | 改动 | 评审确认的硬前提 |
|---|---|---|
| `Views/DiscoverSidebar.swift` | 加一行「播客模式」 | **`SidebarOverlay.init` 现在只收 `onSleep`**，要加 `onPodcast` 参数，一处漏改就编译不过 |
| `Views/RootTabView.swift` | 传 `onPodcast` 闭包 | 同上，必须同步改 |
| `Views/DiscoverView.swift` | 加 `.navigationDestination` | 现有注释写明"进助眠页**不暂停**，互斥在开口那一刻"——播客要跟这个口径一致，不能进页就停音乐 |
| `Views/MiniPlayerBar.swift` | 播客持有会话时让位 | 同 sleep 的 `sleepPageVisible` 处理 |
| `Services/NowPlayingCenter.swift` | 加播客分支 + `resolveCommandOwner()` | 见 §10 的三件事 |
| `Services/SleepAudioEngine.swift` | 抽 `AudioCoordinator` 时改它的申请/释放 | 见 §20.1 |
| `Models/SettingsStore.swift` | 加 `podcastCountry`（默认 `cn`） | — |

**不改**：`PlayerEngine`（2310 行，**不是单例**，播客不碰它内部）、`PlaybackCache`、`DownloadManager`、`LibraryStore`、`Song`。

> 更正：本方案前几版把音乐引擎写成 `AudioPlayer`（非单例、2141 行），实读后确认类型名是 **`PlayerEngine`，2310 行，非单例**。播客拿不到它的实例，所以"让位"必须走 `AudioCoordinator`，不能调 `PlayerEngine` 的方法。

---

## 17. 风险

| 风险 | 等级 | 应对 |
|---|---|---|
| 榜单端点间歇失败（实测 2/3 失败） | 🟠 高 | 缓存 + 旧数据降级 + 不阻塞首屏 |
| iTunes 上限未知，可能被限速 | 🟡 中 | 保守节流（§9.4）+ 缓存 |
| feed 可能几 MB，拖慢详情页 | 🟡 中 | 流式解析 + 30 分钟缓存 + 骨架屏 |
| 音频直链可能过期 | 🟡 中 | 不持久化 CDN 地址 + 失败重拉 |
| 第三套播放器抢会话 | 🟠 高 | 照抄助眠让位逻辑 + 真机测三种切换 |
| 单集 id 不稳定 | 🟡 中 | `audioURL` 哈希兜底 |
| ToS：不得当作"Apple 播客替代品" | 🟠 中高 | 来源标注 + 外链 + 不宣传成"官方" |

---

## 18. 留给实现者（我不替你定）

1. 续播按钮文案
2. 分类取哪 8~12 个
3. 收藏上限（暂定无限）
4. 「继续收听」显示几条（暂定 3）
5. 播放页简介默认展开还是折叠

---

## 19. 批准后

1. 你在这份文档上点头（或指出要改的）
2. 我按 `writing-plans` 出实现计划
3. 顺序：**AudioCoordinator → 数据层 → 客户端 → 首页 → 详情 → 播放器 → 搜索 → 收藏/进度**
4. 每阶段出包前跑现有断言集 + 真机验证

---

## 20. 实现者评审后的补充（2026-12-03）

评审人实读了 `DiscoverSidebar / SleepView / AppRouter / RootTabView / MyPlaylistStore / Tokens / SleepAudioEngine / NowPlayingCenter / PlayerEngine / MiniPlayerBar / DiscoverView / CoverImageCache / ITunesCover / CarAudioAutoPlay / AudioCapture`。下面分三类落定。

### 20.1 结构问题：「谁在响」必须有一个唯一 owner（**开工第一件事**）

**现状**：装配绑在音乐首次起播；`onWillStart` 是单槽闭包；6 个远程命令各自写 `if isSleeping`。第三套一加，必现"锁屏按播放，放出的是音乐"。

**做法**：抽一个 `AudioCoordinator`（约 1 天）

```swift
@Observable
final class AudioCoordinator {
    static let shared = AudioCoordinator()
    enum Owner { case none, music, sleep, podcast }
    private(set) var owner: Owner = .none

    /// 谁要开口：先让当前持有者停，再授权
    func request(_ want: Owner) async
    /// 主动释放（只有当前持有者能释放自己的）
    func release(_ from: Owner)
}
```

- 三个引擎都只跟它说话，不再互相直接调
- `NowPlayingCenter.resolveCommandOwner()` 读它的 `owner`
- 中断/路由变化的处理也归它分发

**为什么现在做**：上线后再抽，音乐 + 助眠的全路径要重测一遍，成本翻倍。

### 20.2 我自己定了的（实现者可以直接照做，老板不用管）

| # | 决定 | 理由 |
|---|---|---|
| 1 | 榜单固定 `top/10`，不做 `n` 参数 | 只有这一档实测 200 过（§1-15） |
| 2 | `PodcastProgress` **加标题/封面/audioURL 快照** | 否则「继续收听」冷启动要为了标题重拉 7.7 MB |
| 3 | 进度主键用 **`showID:guid`** | feed 里的 guid 常是 `"1"`/`"2"`，跨节目会撞 |
| 4 | 播放 sheet 挂在**播客模块根容器**上，`.sheet(item:)` 绑 `current` | 首页「继续收听」、收藏直达也要能弹，挂详情页就弹不出来 |
| 5 | 解析 delegate 放**后台队列**；节流只统计 `itunes.apple.com` | feed/榜单不是 iTunes 限速对象 |
| 6 | 收藏与进度**拆成两个 `@Observable`** | 进度 10 秒一写，混在一起会让首页跟着重绘（`RootTabView` 刚为 `DownloadActivity` 踩过这个坑） |
| 7 | 缓存**落盘**（`Caches/` 目录），不是内存 | "断网仍可浏览"要求跨启动；`fetchFeed` 加 `force: Bool` 参数，`§14.2` 的重拉走 `force: true`，否则会被 30 分钟缓存原样挡回 |

### 20.3 遗漏场景（评审提出，全部补进方案）

| 场景 | 现状问题 | 播客要做什么 |
|---|---|---|
| **来电/闹钟打断** | 中断监听只喂音乐引擎 | 播客也要收 `AVAudioSession.interruptionNotification`，`.ended` 且 `shouldResume` 时恢复 |
| **拔耳机** | `routeChange` 只喂音乐 | 播客要收 `.oldDeviceUnavailable` → 暂停（不要外放） |
| **连车机** | `CarAudioAutoPlay` 在路由变化时**直接起播音乐** | 播客持有会话期间必须给它一个早退判断，否则听播客上车会双响 |
| **识曲** | `AudioCapture` 把会话切成 `playAndRecord`/可混音，播客不被暂停 | 进识曲前 `AudioCoordinator.request(.none)` 让播客停，出来再恢复 |
| **439 集导航** | 只能"加载更多"点 20 次才到最早 | 单集列表加一个「跳到最早 / 跳到未听」的快捷入口 |
| **进后台被杀** | 没挂 `scenePhase` | `.background` 时强制落一次进度，防丢最后 10 秒 |
| **单集搜索结果** | 结果只有 `episodeUrl`，没有 `feedURL`，进不了详情 | **待老板定，见 §20.4 第 3 条** |

### 20.4 只能老板拍的（6 条，按重要性）

| # | 问题 | 选 A 的后果 | 选 B 的后果 |
|---|---|---|---|
| 1 | **离开播客页还响不响** | A 继续响 → 锁屏/耳机/自动连播全部有意义，但要补后台音频 + 迷你条 + 中断恢复（多约 2~3 天） | B 停 → 锁屏卡、双击下一集、后台播放全部白写；"退出再进接着听"只剩进度续播 |
| 2 | **播客播放时底部条显示什么** | A 做播客迷你条 → 下拉关 sheet 后还能回播放页；要和音乐条/助眠条定互斥 | B 不做 → 关了 sheet 就暂停不了、回不去，只能从首页"继续收听"重新进 |
| 3 | **单集搜索结果点一下** | A 直接播 → 快；但没有节目上下文，进度归属要靠搜到的那条记录的 `collectionId` | B 先进详情 → 多一次 lookup，且该集未必在 RSS 前 200 集里 |
| 4 | **移动流量** | A 不提示 → 进详情就拉 7.7 MB | B 提示/仅 Wi-Fi → 多一层判断；注意"不做下载"会让每次播放都走流量 |
| 5 | **地区切换的影响范围** | A 只影响当次搜索 | B 写回全局，首页榜单跟着换 |
| 6 | **换机/重装丢收藏与进度** | A 接受（项目现在音乐的收藏也是本机 JSON） | B 要做导出/备份（新增模块） |

**第 6 条我可以自己判断**：和现有音乐收藏保持一致（本机 JSON）即可，不新增。除非你要一个"全 App 云备份"，那是另一个项目。

### 20.5 已修正的错误（评审抓出来的）

| 错的 | 对的 |
|---|---|
| 音乐引擎叫 `AudioPlayer`，2141 行 | **`PlayerEngine`，2310 行，非单例** |
| "会话让位照抄 `SleepAudioEngine`" | 抄不了 —— 只有 `onWillStart`（单槽）+ `yieldToMusic`（会掐掉别人），必须新抽 `AudioCoordinator` |
| §16 写"只加不改逻辑" | `SidebarOverlay.init` 和 `RootTabView` 必须改签名，否则编译不过 |
| "进播客页 → 停音乐"（§5.1） | 与现有口径冲突：`DiscoverView` 注释写明"进助眠页**不暂停**，互斥在开口那一刻"。播客统一为**开播那一刻才让位**，进页面不停 |

---

## 21. 老板拍板（2026-12-03 00:57）

四条全部定稿，下面是最终口径。

### 21.1 后台播放：**继续响，但口径和助眠完全一样**

老板原话：「可以继续响，但是要和助眠模式的逻辑完全一样，播放音乐就停」。

落地：

- 播客和助眠在 `AudioCoordinator` 里**同权**（都是"临时占用者"），音乐是"常驻"。
- **音乐一开播 → 播客立刻停**（不是暂停一下再混着放，是停）。
- 播客开播 → 音乐停（同助眠）。
- 进播客页本身**不停音乐**（同助眠：互斥在开口那一刻）。
- 必须补的：播客迷你条、后台音频、锁屏卡片、中断恢复、拔耳机暂停（见 §20.3）。

### 21.2 搜索：**加筛选（全部 / 节目 / 单集），按 API 原样排序**

老板原话：「搜索框下方会有筛选，是节目还是单集……如果筛选条件是节目那么返回的都是节目点进去是详情，如果筛选是单集那么就直接播」。

落地：

```
┌─────────────────────────────┐
│ ←  [搜索播客____________]    │
├─────────────────────────────┤
│  全部 | 节目 | 单集           │  ← 分段控件，进页默认「全部」
├─────────────────────────────┤
│ 结果（按 iTunes 返回顺序，不重排）│
└─────────────────────────────┘
```

| 筛选 | 请求 | 点击行为 |
|---|---|---|
| **全部** | 先 `entity=podcast`（节目区），再 `entity=podcastEpisode`（单集区），两段分区显示 | 节目→详情；单集→直接播 |
| **节目** | `entity=podcast`，`limit=200` | 进节目详情 |
| **单集** | `entity=podcastEpisode`，`limit=200` | **直接播**，播放页显示节目名 + 「进节目详情」入口 |

- **排序完全按 iTunes 返回顺序**，不本地重排（老板明确"逻辑就按照原生 API 返回结果排序即可"）
- 「全部」用两次请求拼两段；同一次会话内切筛选复用已有结果
- 之前的"节目|单集"两段控件 → 改成**三段**（全部/节目/单集），默认「全部」

**单集直接播的进度归属**：单集结果里带 `collectionId`，用它当 `showID`；`feedURL` 拿不到，所以该集**暂时进不了节目详情**（播放页的「进节目详情」按钮此时置灰，或点了走一次 lookup 补 feedUrl —— 留在 §22 待定）。

### 21.3 流量：**移动网只拉最近 30 集**

- Wi-Fi：解析全量（实测 7.7 MB / 440 集）
- 移动网：`XMLParser` 流式解析，**凑够 30 条就 `abortParsing()`**（约 0.5 MB）
- 列表底部提示：「移动网络下只显示最近 30 集，连 Wi-Fi 可加载全部」
- 点「加载全部」→ 强制拉全量（用户主动触发，不再判断网络）

### 21.4 地区：**搜索只影响当次；首页有独立地区切换；搜索默认跟随首页**

- 首页顶部加一个地区按钮（`中国 ▾`），切换后**首页榜单和分类立刻按新地区拉**
- 搜索页**默认继承首页当前地区**
- 搜索页自己也能切，但**只影响当次搜索**，不回写首页
- 地区值存 `SettingsStore.podcastCountry`，默认 `cn`；首页切换会写回它（这样下次打开还是上次的地区）

**这条的取舍**：搜索页切了美国、首页还是中国，看起来"不一致"——但这是老板要的：搜索是"临时换个地方看看"，首页是"我常在哪"。UI 上要把这个区别做出来（搜索页的地区按钮用小字+次要色，首页的用主色）。

---

## 22. 最后一处我自己定了

**单集搜索结果「进节目详情」拿不到 `feedURL` 怎么办？**

- 方案 A：按钮置灰，只能播 —— 省一次请求，但用户想"看看这个节目还有什么"就没路
- **方案 B（选它）**：点「进节目详情」时，用结果里的 `collectionId` 做一次 `lookup?id=<id>` 补 `feedURL`，拿到就 push 详情页；拿不到就 toast「这个节目暂时打不开」

理由：一次 lookup 很便宜（实测 200 ms 级），而且这正好复用详情页的入口逻辑，不新增概念。

---

## 23. 实现顺序（按 §21 拍板更新）

1. **`AudioCoordinator`**（含播客/助眠同权、音乐优先停）—— 一天
2. `Podcast` 模型 + `PodcastStore`（收藏 + 进度，两个 `@Observable`）
3. `PodcastClient`（搜索/榜单/feed，含缓存落盘 + 降级 + 移动网 30 集）
4. `PodcastFeedParser`（流式 + 三格式时长 + 脏数据防御）
5. `PodcastHomeView`（收藏/继续收听/榜单+地区切换/分类/页脚）
6. `PodcastShowDetailView`（详情 + 单集列表 + 继续播放）
7. `PodcastPlayer` + `PodcastPlayerView`（含锁屏、中断、拔耳机、迷你条）
8. `PodcastSearchView`（三段筛选 + 本地分批 + 地区）
9. 收藏/进度打通「收藏→详情→继续播放」

每阶段出包前跑现有断言集 + 真机验证。

---

## 24. 第二轮拍板（2026-12-03 01:10）

### 24.1 没有音频的单集：**保留，但要能看出来**

> **先纠正 v1 的措辞**：之前拿"无音频的单集"举例，容易让人以为这是常态。
> **实测 440 条里缺 `enclosure` 的是 0 条**（`missing_audio = 0`）。
> 这个状态是**防御性兜底**（防某个 feed 某天真的缺），正常情况不会出现。
> **音频本来就是 API 直接给的**（`episodeUrl` = m4a/mp3，实测验过 ID3/206），RSS 不是用来"拿音频"的。

老板反问得很对：「隐藏了就会显示少了一集」。所以不能丢条目。改成**三态 + 两源合并**：

| 状态 | 表现 |
|---|---|
| 有音频 | 正常行，可播 |
| 无音频（RSS 缺 `enclosure`） | **照样列出**，整行次要色 + 右侧小字「无音频」，点击 toast：「这一集原始 feed 没给音频地址，可以在 Apple Podcasts 里听」 |
| 有音频但只有 RSS 有 | 正常行（合并时以"有没有音频"优先） |

**两源合并规则（取代原来"先 lookup 后 RSS 兜底"）**：

```
进详情：
  ① lookup 最近 200 集  →  iTunes 数据（时长毫秒、封面统一、都有 episodeUrl）
  ② 拉 RSS 全量          →  补齐 201 集之后的 + 那些只有 RSS 才有的
  ③ 按 guid 合并：
       两边都有 → 用 iTunes 的元数据（归一化过），音频地址用 iTunes 的 episodeUrl
       只有 iTunes → 保留
       只有 RSS   → 保留（音频用 enclosure，没有就标"无音频"）
  ④ 结果按 pubDate 倒序，条目数 = 两边并集，不减
```

**为什么这样能最大化"有音频率"**：iTunes 的 200 条都有 `episodeUrl`（实测），RSS 补的那部分即使少数缺音频，也只是"标出来"而不是"消失"。

### 24.2 搜索里点单集 → 播完接的是**该节目 RSS 的下一集**

老板选了"该节目 RSS 里的下一集"。落地：

```
用户点搜索结果里的单集
  ↓ 立刻开播（不等任何请求）
  ↓ 后台异步：lookup(collectionId) 拿 feedURL → fetchFeed 拿全量
  ↓ 队列 = 该节目 RSS 倒序列表，定位到当前这集
  ↓ 播完自动播 RSS 里的下一集
```

**代价**：多一次 lookup + 一次 feed（在播放开始后做，用户无感）。**拿不到 feed 时**退化成"播完停"。

### 24.3 「继续播放」= **悬浮条跨重启保留**，不是按钮

**这是我上一版理解错的**。老板原话：

> 「当我正在播放某个节目的某单集，退出 App 后台后，再次进入 App 进入播客模式，下方还是保留着上次被打断的单集，播放悬浮栏一直保存停留，而不是新加一个按钮」

所以：

- **`PodcastPlayer` 必须持久化"上次播放"**：`{episode 快照, show 快照, positionSeconds, savedAt}`
- **App 重启后**：读出来 → 播客页底部**直接显示悬浮条**（不自动开始播，等用户点）
- **悬浮条常驻**：只要有过播放记录，进播客页就有；内容 = 上次那集 + 播/停按钮 + 一行进度
- **详情页不再放「继续播放」主按钮** —— 改成「播放最新」；如果上次听的就是这个节目的某集，按钮文案变「继续第 N 集」

**这改变了什么**：
- `PodcastPlayer` 增加 `restoreLastSession()`，在播客模块首次出现时调用
- 悬浮条不是"跟着播放器出现/消失"，而是"有记录就显示"
- 首页原来的「继续收听」横滑区 → **删掉**（悬浮条已经承担这个职责，两个入口重复）

### 24.4 分类点击 → 进搜索页并自动搜

点「科技」→ push `PodcastSearchView(initialQuery: "科技", initialCountry: 当前地区)`，进入即搜。复用一套页，不新建分类页。

### 24.5 一个必须说清的例外：**RSS 不总是全量**

多托管商实测里，Acast 的《Money Talks from The Economist》暴露了一个问题：

```
节目对象 trackCount = 599       ← Apple 索引里有 599 集
iTunes lookup          = 10 集
RSS                    = 11 集   ← 只有最近 11 集
```

**原因**：这是付费墙节目。托管商（Acast）对免费听众的 feed 只放最近 N 集，完整历史在付费层。Apple 那边之所以有 599 集的索引，是因为它早年抓过 / 或它有商业协议。

**对我们意味着什么**：

| 节目类型 | API + RSS 能拿到 | 说明 |
|---|---|---|
| 普通公开节目 | **全部**（Fireside 440、故事FM 1004、Simplecast 160 都对上了） | 正常情况 |
| **付费墙节目** | **只有最近 N 集**（Acast 例：11 集） | 不是我们漏了，源就只给这么多 |

**怎么识别**：拿到条目数后和 `trackCount` 比 —— 如果 `实际条数 < trackCount × 0.5`，就在列表底部加一行：
> 「这个节目只提供最近 N 集（共 M 集），其余内容可能需要订阅」

**这条不推翻"API + RSS 能拿全"的结论**，它是那个结论的**例外**：能用公开渠道拿到的，我们全拿到了；源本身不给的，谁都拿不到（包括 Apple 的网页，它显示 599 集但免费用户也只能听最近几集）。
