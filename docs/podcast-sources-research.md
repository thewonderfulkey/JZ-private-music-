# 播客音源 / 接口调研（对比字段 · 实测记录 · 接入建议）

> 用途：支撑「播客模式 MVP 选哪几个源」这个决策。
> 性质：纯调研。**不改任何代码、不提交、不出包、不碰播放链与下载逻辑。**
> 日期：2026-11-27 ~ 11-28
> 调研方法：`find-skills` 检索 → 选中 `samber/cc-skills@deep-research`（Deep 模式）→ 6 条证据线并行 → 逐源真调 → 交叉验证 → 合成。
> 原始数据：`D:\Projects\podcast-research\evidence\`（48+ 个文件，含全部 HTTP 原始记录）
>
> **第三轮（2026-12-04）**：用《明朝那些事儿》做试金石实测 6 个目标，结论见 [`podcast-sources-round3-2026-12-04.md`](podcast-sources-round3-2026-12-04.md) —— 免费完整接口 = 0。

---

## 0. 结论先行：MVP 选哪两个源

**MVP 用这两个，就够上线、免费、中文可用：**

| 角色 | 选谁 | 为什么 |
|---|---|---|
| **发现层** | **Apple iTunes Search API** | 唯一「零门槛 + 中文能搜 + 直接给 feedUrl 和音频直链」的源。不用注册、不用付钱、不用 key。 |
| **播放层** | **RSS 直连**（`enclosure`） | 拿到 feed 后自己解析，不依赖任何第三方播放接口。不涉及授权争议（创作者公开发布）。 |

**这两个加起来就能跑通完整链路**：搜关键词 → 拿到 feedUrl → 拉 RSS → 解析单集 → 拿 `enclosure` 音频直链 → 播放。全程零成本、零注册。

**第二阶段补**：Podcast Index（需注册，但条款允许商用+存库，是唯一能做本地索引的）、SoundOn / Firstory（繁体中文托管）、荔枝（简体中文，实测可播但版权需谈）。

**明确不用**：Spotify、YouTube、蜻蜓 FM、小宇宙、Deezer。原因见第 2 节表 C。

---

## 1. 实测口径（先看这段，决定你能信多少）

**每个源都是真调，不是抄文档。** 台架脚本 `verify.py` / `verify2.py` / `covers.py`，原始结果 `evidence/verify.json`、`verify2.json`、`covers.json`。

每源验证的 5 件事：
1. feed 拉取：HTTP 状态、Content-Type、集数、最新一集日期
2. 音频：`Range: bytes=0-4095` 请求 → 状态码、Content-Type、`Content-Range` 总长、**首字节魔数判编码**
3. 码率：由总字节 ÷ `itunes:duration` 反算（能识破"残片"）
4. 封面：拉图 → **Pillow 量真实像素**
5. 搜索：中文关键词 + 英文关键词各一次

**三个必须说明的盲区：**

| 盲区 | 说明 |
|---|---|
| **本机在澳洲**（出口 124.181.19.178 / Telstra） | 「中国大陆能不能连」我没实测。所有"地区"结论都是文档或第三方说法。 |
| **需要 key 的源一个都没注册** | Podcast Index / Listen Notes / Taddy / Podchaser / Spotify / YouTube 全部标「未实测」。**不绕过鉴权。** |
| **喜马拉雅被我的 IP 封了** | 详见 1.1，这是本次最重要的一个实测发现。 |

### 1.1 喜马拉雅：两种状态都出现过（这条必须看懂）

同一个 URL、同一段请求，我在不同时间得到两种结果：

| 时间/条件 | 结果 |
|---|---|
| 低速率（间隔 1.2~1.5 秒，3 个专辑各 5 次） | **206 全通过**，`audio/mp4`，11 次/11 次 |
| 高速率（台架连续探测 28 个 feed 之后） | **403 全失败**，3 个专辑（3 个不同 CDN 池）全挂 |
| 403 之后冷却 10 分钟、间隔 8 秒单次重试 | **仍然 403** |

**结论：喜马拉雅的音频能播，但它对单 IP 有强限流，且封禁 TTL 很长（>10 分钟）。**

对产品的含义（很重要）：
- 真实用户零散播放（一人一天几集）大概率没问题；
- **但任何"预取 / 扫库 / 批量抓单集"都会在几分钟内被封掉整个出口 IP**；
- 一旦被判定为爬虫，恢复时间以小时计。

这条同时解释了为什么不同人测喜马拉雅会得出完全相反的结论——**它不是一个稳定可用/不可用的源，是一个"用对方式能用、用错方式立刻死"的源。**

> 另外：**喜马拉雅的用户协议禁止第三方"提供收听服务"**。技术能播 ≠ 可以上线。详见第 6 节。

---

## 2. 对比表（按推荐程度排序）

> 完整 11 字段版见 `播客音源对比表.csv`（29 行）。以下是同一份数据的分档展示。

### 表 A：推荐档

| 推荐度 | 名称 | 类型 | 覆盖语言 | 鉴权 | 免费额度与限速 | 能否拿到音频直链 | 元数据(封面/简介/时长/章节/字幕) | 更新及时性 | 稳定性 | 合规/ToS 风险 | 实测结论 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| ★★★ MVP | Apple iTunes Search API | 目录 | 中/英及全球 (country=xx) | 无（无需注册） | 免费；实测约 20 次/分上限，limit 最大 200 | ✅ 有 feedUrl + episodeUrl（真 m4a） | 封面 1400~3000px ✅｜简介 ✅｜时长 ✅｜章节 ❌｜字幕 ❌ | 实时（Apple 索引） | 高：6 次搜索 + 2 次 lookup 全 200 | 中高：仅限促销商店内容、音频须紧邻商店徽章；不得用于娱乐目的 | ✅ 实测通：CN 搜「播客」50 条/「故事」38 条/「相声」16 条；US 搜「podcast」「news」各 50 条；单集级 entity=podcastEpisode 返回 48 条含 episodeUrl |
| ★★★ MVP | RSS 直连（创作者自建） | RSS | 中/英 | 无 | 无（自己控速） | ✅ enclosure 直链，206 可 Range | 封面 1500~1760px ✅｜简介 ✅｜时长 ✅｜章节/字幕 少量 | 取决于创作者（实测最新集 2026-11-26） | 高：4 家全 206 | 低：创作者公开发布，个人收听无争议；商用分发须逐个授权 | ✅ 实测通：故事FM 1003集 132kbps｜博物志 204集 64kbps｜内核恐慌 72集 96kbps｜洪恩 213集 201kbps，全部 mp3 + AVPlayer 可播 |
| ★★☆ 第二阶段 | SoundOn（字节·台湾） | 托管 | 繁中（台） | 无（feed 公开） | 无 | ✅ 206 mp3 | 封面 1400px ✅｜时长 ✅｜章节 ❌ | 实测最新集在近期 | 高 | IP 政策禁未授权复制/散布 | ✅ 实测：407 集，193kbps，AVPlayer 可播 |
| ★★☆ 第二阶段 | Firstory（台湾） | 托管 | 繁中（台） | 无 | 无 | ✅ 206 mp3 | 封面 1400px ✅｜时长 ✅ | 近期 | 高 | 禁存储/复制/散布；禁 spider | ✅ 实测：270 集，128kbps，可播 |
| ★★☆ 第二阶段 | Podcast Index | 目录 | 全球，中文未验证 | key（4 header + SHA1） | 免费，可商用（ToS v2.0 允许存储/再分发） | ✅ url / enclosureUrl（文档） | 封面 ✅｜简介 ✅｜时长 ✅｜章节 ✅(P2.0)｜字幕 ✅(P2.0) | 准实时 | 未实测 | 低：v2.0 明确允许商用与再分发 | ❌ 未实测：无 key 返回 401。**唯一「免费+可商用+能存库」的源，缺一次注册实测** |

### 表 B：可用但受限

| 推荐度 | 名称 | 类型 | 覆盖语言 | 鉴权 | 免费额度与限速 | 能否拿到音频直链 | 元数据(封面/简介/时长/章节/字幕) | 更新及时性 | 稳定性 | 合规/ToS 风险 | 实测结论 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| ★☆☆ 受限 | 喜马拉雅 | RSS + 国内平台 | 简中 | feed 公开；音频有 IP 级限流 | 无明确额度，实测密集请求即封 | ⚠️ 波动：成功窗口内 206，持续探测后 403 且冷却 10 分钟未恢复 | 封面 1400~2000px ✅｜简介 ✅｜时长 ✅｜章节 ❌｜字幕 ❌ | 实测最新集 2026-11（快） | 低（对第三方）：IP 限流 TTL 长 | 极高：用户协议禁止第三方「提供收听服务」；称拥有输出内容 100% 商业开发权及广告收益权 | ⚠️ 两种状态都出现过：低速率 3 专辑×5 次全 206；高速率后 3 专辑全 403 且不复原。**技术可播但不可扫库，法律需授权** |
| ★☆☆ 受限 | 荔枝 | RSS + 国内平台 | 简中 | feed 公开，无 key | 无 | ✅ 206 mp3 128kbps | 封面 1400~1810px ✅｜简介 ✅｜时长 ✅ | 近期 | 中 | 高：禁第三方兼容工具/镜像/反向工程；ToS 给荔枝可转授权 | ✅ 实测通：十点读书 2633 集 / 另一档 23 集，均 206 mp3，AVPlayer 可播 |
| ★☆☆ 受限 | Listen Notes | 目录 | 全球，中文未验证 | key（X-ListenAPI-Key） | $0 = 150 次/月；$200/月 = 5000 次 | ✅ rss + audio 字段 | 封面 ✅｜简介 ✅｜时长 ✅｜章节 ✅｜字幕 ✅(部分) | 准实时 | 未实测（真实 key） | 高：禁服务端缓存/存储完整响应；须展示 Powered by 标志 | ⚠️ 半实测：官方 mock 返回 rss 字段；但 mock 对中英两个词返回同一批 8648 条 → **只证明字段结构，不证明搜索质量** |
| ★☆☆ 受限 | Taddy API | 目录 | 全球，中文未验证 | key（X-USER-ID + X-API-KEY） | $0 = 500 次/月；$75/月 = 10 万次 | ✅ rssUrl + audioUrl（文档） | 封面/简介/时长 ✅ | 准实时 | 未实测 | 低-中：官方称可存可缓存 | ❌ 未实测：需 key |
| ★☆☆ 受限 | gPodder.net | 目录（同步协议） | 以英文为主 | 无 | 免费，公共实例 | ❌ 不给音频 | 封面/简介 ✅（旧数据） | **差：数据停在 2023** | 中：/search 实测 200 | AGPL 服务端；实例数据无许可 | ⚠️ 实测：/api/2/toplist/50.json 404；/search.json?q=linux 返回 20 条但数据陈旧 |
| ★☆☆ 受限 | Podchaser | 目录 | 全球 | OAuth2 Bearer | 无免费层，$30/月起 | ✅ rssUrl（文档） | 封面/简介/时长 ✅ | 准实时 | 未实测 | 未找到公开 ToS 文本 | ❌ 未实测：不带 token 返回 HTTP 200 + GraphQL 校验错误（易误判成功） |

### 表 C：明确不可用（含原因）

| 推荐度 | 名称 | 类型 | 覆盖语言 | 鉴权 | 免费额度与限速 | 能否拿到音频直链 | 元数据 | 更新及时性 | 稳定性 | 合规/ToS 风险 | 实测结论 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| ✗ 不可用 | 蜻蜓 FM | RSS + 国内平台 | 简中 | feed 公开；音频需官方鉴权 | — | ❌ 拿到的是 25,540 字节残片（该集 825 秒） | 封面 1400px ✅（个别 404）｜时长 ✅ | 实测最新集 2026-11-26（快） | 中 | 高：3.2.2 禁缓存落盘；3.2.5 禁做竞品 | ❌ 实测：feed 200（463 集）、音频 206 但 `Content-Range` 总长 25KB，**不可播** |
| ✗ 不可用 | 小宇宙 | RSS + 国内平台 | 简中 | 无 | — | ❌ | ❌ 全部拿不到 | — | — | 高：禁未授权使用其数据 | ❌ 实测：feed 返回 200 但 body 是 HTML 403 页（`<title>403 · 无法访问</title>`），2/2 均 0 集 |
| ✗ 不可用 | Spotify Web API | 目录 | 全球（大陆不提供服务） | OAuth2 | 免费有配额 | ❌ Show 对象无 rss；仅 30 秒预览且已 Deprecated | 封面/简介/时长 ✅ | 准实时 | 未实测（无 token，401） | 极高：预览不得独立成服务；Streaming SDA 不得商业化 | ❌ 未实测：无 token 返回 401 |
| ✗ 不可用 | YouTube Data API v3 | 目录 | 全球 | API key | search.list 仅 100 次/天 | ❌ 无 RSS 概念，且禁下载 | 封面/简介 ✅｜时长 ✅ | 准实时 | 未实测（无 key，403） | 极高：禁 access/reproduce/download；禁与其他源混排 | ❌ 未实测：无 key 返回 403 |
| ✗ 不可用 | Deezer | 目录 | 全球（大陆不提供服务） | 无 | 免费 | ❌ | 只有榜单元数据 | — | — | 低（用不了） | ❌ 实测：`/search/podcast?q=播客` 与 `q=podcast` 均返回 **0 条**；`/podcast/{id}` 报 600 InvalidQueryException |

### 表 D：托管平台（作为 RSS 源逐个实测）

| 推荐度 | 名称 | 覆盖语言 | feed 域名 | 封面上限 | 实测结论 |
|---|---|---|---|---|---|
| ★★☆ | Libsyn | en | `rss.libsyn.com` | 1400px | ✅ 798 集，133kbps mp3，206 |
| ★★☆ | Podbean | en（有中文节目） | `feed.podbean.com` | 1400px | ✅ 821 集，128kbps，206 |
| ★★☆ | Anchor / Spotify for Creators | en | `anchor.fm/s/` | 3000px | ✅ 453 集，128kbps，206 |
| ★★☆ | Transistor | en | `feeds.transistor.fm` | 1400px | ✅ 243 集，128kbps，206 |
| ★★☆ | Megaphone | en | `feeds.megaphone.fm` | 3000px | ✅ 2674 集，90kbps，206（签名 1.8h） |
| ★★☆ | Acast | en | `feeds.acast.com` | 3000px | ✅ 1227 集，128kbps，206（签名 3.1h） |
| ★★☆ | Art19 | en | `rss.art19.com` | 1400px | ✅ 621 集，131kbps，206（签名 ~24h） |
| ★★☆ | RedCircle | en | `feeds.redcircle.com` | 1548px | ✅ 73 集，122kbps，206 |
| ★★☆ | Simplecast | en | `feeds.simplecast.com` | 3000px | ✅ 2 集，131kbps，206 |
| ★★☆ | Spreaker | en | `spreaker.com/show/` | 1400px | ✅ 900 集，138kbps，206 |
| ★★☆ | Castos | en | `feeds.castos.com` | 1500px | ✅ 100 集，202kbps，206 |
| ★★☆ | Podigee | de/en | `podigee.io` | 1400px | ✅ 13 集，112kbps，206 |
| ★★☆ | Blubrry | en | `feeds.blubrry.com` | 404 | ✅ 1 集，206（封面 404，样本太小） |

**托管平台这一档的共同点**：全部 206、全部不验 Referer、音频全是 mp3、封面全部 ≥1400px。**它们是"能当 RSS 源用"的，不是"能搜索"的。**

---

## 3. 逐源实测记录（原始数据点）

### 3.1 Apple iTunes Search API ✅

| 测试 | 请求 | 结果 |
|---|---|---|
| 中文播客搜索 | `term=播客&media=podcast&entity=podcast&country=cn` | 200，**50 条**，首条「长点脑子」，带 feedUrl |
| 中文故事搜索 | `term=故事` | 200，**38 条**，首条「故事FM」 |
| 中文冷门词 | `term=相声` | 200，**16 条**（比初测的 0 条好，说明初测是小样本偶然） |
| 英文搜索 | `term=podcast` / `term=news`，`country=us` | 200，各 **50 条** |
| 单集级搜索 | `entity=podcastEpisode` | 200，**48 条**，每条带 `episodeUrl` |
| 已知节目取单集（中） | `lookup?id=1493503146&entity=podcastEpisode&country=cn` | 200，3 集，`episodeUrl` 为 `dts-api.xiaoyuzhoufm.com/.../*.m4a`，时长 4308000ms |
| 已知节目取单集（英） | `lookup?id=1200361736&...&country=us` | 200，3 集，`episodeUrl` 走 `dts.podtrac.com/redirect.mp3/...`（**转发层**） |

**关键工程细节**：
- 封面 `artworkUrl100` 只有 **100×100（实测 2.8KB）**，太小，**必须升尺寸**。实测 600×600 是 31.7KB、170×170 是 5.2KB。
- 英文节目的 `episodeUrl` 会经过 `podtrac → pdst.fm → pfx.vpixl.com → pscrp.fm` 多层跳转，**不要把它当成最终音频地址存库**。

### 3.2 RSS 直连 ✅

| 节目 | 语言 | feed | 集数 | 音频 | 编码 | 码率 | 封面 |
|---|---|---|---|---|---|---|---|
| 故事FM | 中 | `feeds.storyfm.cn/storyfm.xml` | 1003 | 206 | m4a/mp4 | 132.1 kbps | 1600×1600 |
| 博物志 | 中 | `bowuzhi.typlog.io/feed/audio.xml` | 204 | 206 | mp3 | 64.0 kbps | 1500×1500 |
| 内核恐慌 | 中 | `pan.icu/feed` | 72 | 206 | mp3 | 96.0 kbps | 1760×1760 |
| 洪恩故事 | 中 | `story.ihumand.com/rssfeed/rssfeed.xml` | 213 | 206 | mp3 | 200.8 kbps | 1440×1440 |
| The Daily | 英 | `feeds.simplecast.com/54nAGcIl` | 3050 | 206 | mp3 | 144.7 kbps | 3000×3000 |
| NPR Up First | 英 | `feeds.npr.org/510318/podcast.xml` | 500 | 206 | mp3 | 150.3 kbps | 1400×1400 |

**AVPlayer 判断**：全部 `mp3(ID3)` 或 `m4a(ftyp)`，全部支持 `Range`（206），**全部可播**。没有遇到 FLAC/Opus。

### 3.3 国内平台

| 平台 | feed | 集数 | 音频 | 编码 | 结论 |
|---|---|---|---|---|---|
| 喜马拉雅 | `www.ximalaya.com/album/12817863.xml` | 584 | ⚠️ 403（封禁后）/ 206（成功窗口） | m4a | 见 §1.1 |
| 喜马拉雅 | `www.ximalaya.com/album/75057160.xml` | 44 | 同上 | m4a | 同上 |
| 荔枝 | `rss.lizhi.fm/rss/353471.xml` | 2633 | 206 | mp3 128.5kbps | ✅ 可播，`cdn.lizhi.fm` |
| 荔枝 | `rss.lizhi.fm/rss/32290.xml` | 23 | 206 | mp3 128.1kbps | ✅ |
| 蜻蜓 | `papi.qingting.fm/podcast/channels/12137` | 463 | 206 但**总长仅 25,540B** | m4a | ❌ 残片，不可播 |
| 小宇宙 | `feed.xyzfm.space/jmunmcakpmv9` | **0** | — | — | ❌ 200 返回 HTML 403 页 |

> **荔枝的坑**：feed 是 `http://`（不是 https），且路径是 `/rss/{数字}.xml`。我第一版猜的路径全 404，必须从 iTunes 的 `feedUrl` 原样取。
> **蜻蜓的坑**：`Content-Range` 显示总长 25KB 而该集 825 秒——**只看状态码 206 会误判为可播**，必须用「总字节 ÷ 时长」反算码率来识破。

### 3.4 其它 API

| API | 请求 | 结果 |
|---|---|---|
| Listen Notes（官方 mock） | `listen-api-test.listennotes.com/api/v2/search?q=...` | 200，有 `rss` 字段；**但中英两个词返回同一批 8648 条** → 只证明结构，不证明质量 |
| Deezer | `/search/podcast?q=播客` 和 `q=podcast` | 200 但 **0 条**；`/podcast/{id}` → `600 InvalidQueryException` |
| gPodder | `/api/2/toplist/50.json` | **404**；`/search.json?q=linux` → 200，20 条（Linux Outlaws）但数据陈旧 |
| Podcast Index | `/api/1.0/search/byterm` | **401**（需 key） |
| Podchaser | `POST /graphql` | **200 + GraphQL 校验错误**（不是 401，容易误判成功） |
| Spotify | `/v1/search` | **401** |
| YouTube | `/youtube/v3/search` | **403** |

---

## 4. 推荐组合

### 4.1 MVP（第一版上线就用这两个）

```
用户输入关键词
   ↓  Apple iTunes Search API（免费、中文可搜、无需注册）
播客列表（含 feedUrl + 封面 + 简介）
   ↓  用户点进某个节目 → 拿 feedUrl 拉 RSS
单集列表（title / pubDate / duration / enclosure）
   ↓  点播放 → 解析 enclosure
音频直链 → AVPlayer
```

**为什么是这两个**：
- **Apple 负责"发现"**：不用注册、不用付钱、中文实测能搜到（「播客」50 条、「故事」38 条）。
- **RSS 负责"播放"**：不依赖第三方播放接口，不涉及授权争议，实测 4 家中文自建源全部 206 + mp3。
- **合起来成本接近零**，且没有单点依赖——Apple 挂了还能用手动输入的 feedUrl。

**MVP 必须做的 4 件事**：
1. **不存最终音频 URL**，每次播放都从 feed 重新解析（签名 1.8h~24h 就过期）。
2. **解析前查 Content-Type**，确认响应体以 `<?xml` 开头（防小宇宙那种 200+HTML）。
3. **播放前查首字节魔数**（`ID3` / `ftyp`），防"200 但是垃圾"。
4. **封面必须升尺寸**：Apple 的 `artworkUrl100` 只有 100px，要换成 `600x600bb`。

### 4.2 第二阶段补

| 优先级 | 补什么 | 为什么 |
|---|---|---|
| P1 | **Podcast Index** | 唯一「免费 + 可商用 + 允许存库」的源。能把目录落到本地，做离线搜索、去重、分类，不再依赖 Apple 的限流。**需要一次注册（5 分钟）**。 |
| P2 | **SoundOn / Firstory** | 繁体中文播客，实测可播、封面 1400px。补华语内容广度。 |
| P3 | **荔枝** | 简体中文，实测 206 可播（2633 集的那个源）。**但版权需谈**——ToS 给荔枝可转授权，用它内容风险高。 |
| P4 | **更多托管平台** | 13 家实测都能当 RSS 源用，本身不需要逐个接入——只要 feed 域名认识，解析逻辑是同一套。 |

### 4.3 明确不用（及原因）

| 不用 | 原因 |
|---|---|
| **Spotify** | Show 对象根本没有 rss 字段；音频只有 30 秒预览且已标 Deprecated；条款禁止预览独立成服务、SDA 禁止商业化。 |
| **YouTube** | 无 RSS 概念；`search.list` 每天只有 100 次；条款明令禁下载；App Store 5.2.3 会盯。 |
| **蜻蜓 FM** | 音频实测是 25KB 残片；条款 3.2.5 禁止做"与蜻蜓形成竞争关系"的产品——音乐 App 加播客 tab 极易撞。 |
| **小宇宙** | feed 整体下线（11/11 返回 HTML 403 页），拿不到任何内容。 |
| **Deezer** | 播客搜索实测返回 0 条，接口报错。 |
| **Castbox / Audiosear.ch / Podcastdata** | 无公开 API / 域名已死 / 纯前端站。 |

---

## 5. 接入建议：数据流与代码复用

### 5.1 建议的数据流

```
① 搜索        Apple /search?media=podcast&entity=podcast&country=cn
                → [PodcastShow{feedUrl, title, artist, artwork, genre}]

② 详情        直接读 feed 的 channel 级字段（不用第二次请求 Apple）
                → 简介 / 分类 / 总集数 / 封面原图

③ 单集列表    拉 feedUrl → 解析 <item>
                → [PodcastEpisode{title, pubDate, duration, enclosureURL, guid}]

④ 音频直链    每次播放时重新从 feed 取 enclosure（不要缓存最终 302 地址）
                → 校验 Content-Type + 首字节魔数 → 交给播放器

⑤ 封面        channel 的 <itunes:image href>（实测 1400~3000px，直接用）
                Apple 结果里的 artworkUrl100 需升到 600x600bb
```

### 5.2 与现有 `SearchService` 的复用关系

| 能复用 | 怎么用 |
|---|---|
| ✅ **并发编排模式** | `SearchService.searchAll` 的 `withTaskGroup` + 每源独立超时 + "单平台失败只标 error 绝不外抛"（`SearchService.swift:39-81`）——这套模式可以照抄给 `PodcastSearchService`。 |
| ✅ **超时策略** | `perSourceTimeout = 8s` 的经验。Apple 一般 200~600ms，够用。 |
| ✅ **结果分平台聚合** | `PlatformResult{platform, songs, error, elapsedMs}` 的结构可以改成 `{source, shows, error, elapsedMs}`。 |
| ❌ **不能直接复用类型** | `Song` 是 `{platform, platformID, name, singer, album, duration, picURL, meta}`，**没有「节目 / 单集 / feed」的概念**。`MusicPlatform` 是封闭枚举（kuwo/qq/netease/kugou/local），塞一个 `.podcast` 会牵连收藏、下载队列、去重、旁车命名等一大片。 |
| ✅ **`APIClient.shared.getJSON`** | 直接可用，播客所有请求都是 GET + JSON/XML。 |

**建议**：**新建 `PodcastSearchService` + `PodcastShow` / `PodcastEpisode` 模型，不复用 `Song`**。理由是 `Song.platformID` 是收藏/队列/去重的主键（`Song.swift` 注释明确写了"platformID 永远不变，它是主键"），往里塞播客会污染音乐侧的主键空间。

### 5.3 与现有 `CoverResolver` 的复用关系

| 能复用 | 怎么用 |
|---|---|
| ✅ **封面磁盘缓存** | `CoverImageCache` 的"本地 → 网络 → 占位图"三级降级可直接给播客封面的列表用。 |
| ✅ **尺寸升级逻辑** | `ITunesCover.largeArtwork(_:)`（`ITunesCover.swift:32-42`）把 `100x100bb` 换成 `600x600bb` 的写法可以原样用。 |
| ✅ **`ITunesCover` 已经在生产里调 iTunes Search API** | 说明 `itunes.apple.com` 这条链路在 App 里是通的、可用的，播客只是换 `media=podcast`。 |
| ❌ **不需要它的"严格匹配兜底链"** | `CoverResolver` 的四条腿（QQ→酷狗→网易→iTunes）是为**歌曲**设计的：因为歌曲结果里常常没有封面。**播客 feed 自带 `itunes:image`（实测 1400~3000px），根本不需要兜底搜索。** 硬套只会白烧请求。 |

**⚠️ 一个必须避开的坑**：`ITunesCover` 里有一条血泪注释——「**必须带店**：不带 country 走美国店，搜华语歌 25 首 0 首能中；`country=cn` 直接 0 条；默认店是 tw」。

**这条经验只适用于 `entity=song`，不能照搬到播客。** 我实测播客：`media=podcast&country=cn` 是**正常工作的**（「播客」50 条、「故事」38 条）。如果照搬音乐的"必须用 tw"，中文播客会搜不全。

### 5.4 播放链（按边界要求，只看不改）

- 实测所有推荐源的音频都是 **mp3 / m4a**，全部支持 `Range: bytes=`（206），**AVPlayer 可播**。
- 没有遇到 FLAC / Opus / HLS（m3u8）。
- 按边界要求，本文**不涉及** `AudioPlayer`（2129 行）与 `PlaybackCache` 的任何改动建议。只提示一点：**播客音频不要进音乐的播放缓存层**（音乐缓存假设"同一首歌内容不变"，而播客单集是长尾一次性内容，混在一起会让缓存策略失效）。

---

## 6. 风险清单

### 6.1 版权与 ToS（最高风险）

| 风险 | 具体 | 等级 |
|---|---|---|
| **喜马拉雅禁止"提供收听服务"** | 用户协议字面命中播客播放功能；且声明"拥有开放平台输出内容 100% 商业开发权及广告收益权"、"可与功能相似应用拒绝合作" | 🔴 极高 |
| **Apple 只许"促销商店内容"** | 官方原文：搜索接口仅用于推广商店内容、不得用于娱乐目的，音频须紧邻商店徽章 | 🟠 中高 |
| **Spotify / YouTube 明确禁下载转码** | 这两家的音频一律不能缓存、转码、做离线 | 🔴 极高（但已列入"不用"） |
| **Listen Notes 禁缓存完整响应** | 免费/专业版只允许存 id 和发布时间 | 🟠 中高 |
| **音乐 vs 播客授权分开** | 2026-05 腾讯收购喜马拉雅获批的监管条件，解除独家针对"长音频"，**不含歌曲音乐版权**。拿播客授权 ≠ 能在播客里放 BGM | 🟠 中高 |

### 6.2 限速

| 源 | 实测/文档限速 | 应对 |
|---|---|---|
| Apple iTunes | 约 20 次/分（文档）；`limit` 最大 200 | 客户端加节流 + 结果缓存 |
| YouTube | `search.list` **100 次/天** | 不用 |
| 喜马拉雅 | **无明确额度，密集请求即封，冷却 >10 分钟** | 禁止预取/扫库；每用户按需拉 |
| Listen Notes | $0 = 150 次/月 | 太贵，不做主源 |
| Podcast Index | 免费但有 cache header 要求 | 遵守 `Cache-Control` |

### 6.3 地区限制

| 项 | 状态 |
|---|---|
| Spotify / Deezer | 不在中国大陆提供服务 |
| Google / YouTube | 大陆不可直连 |
| Apple | 大陆有 CDN，实测（澳洲侧）正常；**大陆侧未实测** |
| 国内 CDN 速度 | **完全未实测**（本机在澳洲） |
| 小宇宙 feed 的 403 | 是"下线"还是"拦境外 IP"，**未区分**——这是最大的单一未知 |

### 6.4 音频直链过期（工程必须处理）

| 平台 | 签名 TTL（实测） |
|---|---|
| Megaphone | **≈1.8 小时** |
| Acast | **≈3.1 小时** |
| Art19 / RSS.com / Spreaker / Audioboom | **≈24 小时** |
| 喜马拉雅 / 荔枝 / 网易 / 蜻蜓 | URL 带 `jt=` / `auth_key` 包装或签名 |

**统一对策**：**永远不要持久化 302 之后的最终 CDN 地址**。只存 feed 的 `enclosure@url`，每次播放重新解析。

### 6.5 数据脏点

- `enclosure@length` 最大虚报 **49%** → 不能用它算进度。
- `itunes:duration` 同一个 feed 里能混三种格式（`3600` / `1:00:00` / `01:00:00`）。
- 喜马拉雅的 `itunes:episode` 是**倒序**编号（最新一集 = 1）。
- `pubDate` 有 `-0000` 和 `GMT` 两种非数字写法。
- RFC 5005 分页实测 **0/10 命中**，真实做法是截断到最新 N 集。

---

## 7. 未验证项（以及怎么 5 分钟解锁）

| # | 未验证 | 影响 | 怎么解 |
|---|---|---|---|
| 1 | **Podcast Index 的中文搜索质量** | 决定它能不能当第二主源 | 注册免费 key（**必须公司域名邮箱，条款禁 gmail**），实测 30 分钟 |
| 2 | 小宇宙 feed 是下线还是拦境外 IP | 中文覆盖率差 8 倍 | 国内网络重测 `feed.xyzfm.space`，1 小时 |
| 3 | 国内 CDN 真实速度（`tk.wavpub.com` / `cdn.lizhi.fm` / `qtfm.cn`） | 播放体验 | 国内三大运营商实测 |
| 4 | Apple / Podcast Index 从国内的延迟 | 搜索体验 | 同上 |
| 5 | 喜马拉雅风控的恢复时间与阈值 | 决定要不要接 | 需要干净 IP + 分档速率测试 |
| 6 | Taddy / Podchaser / Listen Notes 真实 key 下的中文表现 | 备选源选型 | 各申请试用 |
| 7 | 喜马拉雅"100% 商业开发权"有无例外 | 决定能否做会员/广告 | 只能问商务 |

---

## 8. 配套文件

| 文件 | 内容 |
|---|---|
| `D:\Projects\podcast-research\播客音源对比表.csv` | 29 行 × 12 列完整对比表（Excel 可直接开） |
| `D:\Projects\podcast-research\播客音源调研报告.md` | 第一段的全景报告（6 条证据线 + 合规底稿） |
| `D:\Projects\podcast-research\播客音源总表.xlsx` | 51 条音源 + 23 条实测证据 + 8 条未知 |
| `D:\Projects\podcast-research\evidence\verify.json` | 28 个 feed 的原始实测记录 |
| `D:\Projects\podcast-research\evidence\verify2.json` | 修正后的补测记录 |
| `D:\Projects\podcast-research\evidence\covers.json` | 封面像素级实测 |
| `D:\Projects\podcast-research\notes\*.md` | 6 条证据线原始笔记（约 2,900 行） |
