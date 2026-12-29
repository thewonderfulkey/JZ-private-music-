# KB-0039 · 旧文件里的歌词是一字一行展开的坏 LRC，v3 本地词源不做质量闸直接当官方词 → 眉南边 70 行全是「人去眉南边」

- **类型**：bug
- **领域**：歌词 / 本地导入 / 旧数据迁移
- **关键词**：歌词错误, 歌词对不上, 重复行, 一字一行, 逐字展开, 坏 LRC, 本地歌词, 眉南边, 平凡的一天, 空壳, LocalLyricsAdapter, LyricsPolicy, 质量闸, 身份闸, alignment, 拉伸, declaredDuration, 旧数据, localFile, 逐字
- **状态**：active
- **首次发现**：2026-12-29
- **关联**：`docs/dev/v3-M8-23-plan.md` §2–§4；设备只读取证 `Documents/Data/Downloads.json`（2026-12-29，681 条）；`ios-v3/Packages/JZCoreKit/Sources/JZDomain/Lyrics/LocalLyricsSource.swift`；`ios-v3/Packages/JZCoreKit/Sources/JZCore/LyricsPolicy.swift`；KB-0011；KB-0009

## 现象（用户可观察）

- 播放页本地歌曲（例：《眉南边》银临、FLAC）歌词 70 行全部显示同一句「人去眉南边」，时间戳在 00:01.50/1.59/1.69/1.86… 密集出现；真实歌词是「风花雪月有无边…」等多行不同文本。
- 同一份本地库里还有《平凡的一天》（51 行仅 1 种文本）、《空壳》（64 行 2 种文本）同样；19 首本地歌 `lyrics=empty`（无词）；其余 659 首歌词看似正常。
- 在线播放的《别离开》《Timber》抽查高亮行与歌词时间戳能对上——所以用户看到「有些又能对上，有些完全错文件」。

## 取证（怎么确认为真）

- 2026-12-29 只读拉取 iPhone `Documents/Data/Downloads.json`（681 条 completed：680 localFile + 1 network）：对 681 条 `fileTruth.lyrics` 解析 `[mm:ss.xx]` 行，按「行数 ≥10 且不同文本 ≤ 行数/5」或「相邻同文且间隔 ≤300ms 的爆发 ≥5 次」筛出 3 首坏词：`眉南边`(70 行/1 种/13 次 0.1s 级重复)、`平凡的一天`(51 行/1 种/11 次)、`空壳`(64 行/2 种)；19 首无时间戳（`empty`）；659 首正常。
- 真实歌词对照：QQ 音乐/百科《眉南边》为多行不同文本（如「风花雪月有无边，眉南是眼看人间」「去 同去 忙忙人间」「眼 北面 山重山」等），不是 70 行同一句。
- 代码事实：`LocalLyricsAdapter.candidates` 把本地旁车/内嵌词以 `role=.official`、`claimedIdentity=nil` 交给 `LyricsPolicy.admit` → `admit` 对 `claimedIdentity == nil` 且 `role == .official` 直接返回 true；`LyricsPolicy.decide` 只做身份闸 + 最小行数（官方 3 行）+ `preferred`（逐字 > 行级；官方 > 名字搜 > 公益；行数多 > 少），**不做文本质量校验**；`LyricsPolicy.aligned` 在 `declaredDuration` 与 `audioDuration` 差 >4s 时按比例整体拉伸行时间（0.5–2.0），版本不同时会把时间改偏。
- 录屏核对（`tools/notify/inbox/12-29_184917_175444175.mov.mov`）：45–66s 的《眉南边》播放页 70 行全同句；12–45s《别离开》抽点高亮与 `LyricsCache` 时间一致；67–108s `Timber` 抽点一致（但它是 CDM Project 翻唱，词来自原版）。09:59 录屏同时确认 `别离开` 在线为 QQ 128k。

## 根因（为什么）

- 本地旧文件（旧版/导入写回）里存在**坏歌词**：每个字的逐字时间被展开成一行，文本却是整行，于是 70 行重复同一句。这不是 v3 取词时新产生的。
- v3 把本地词当「按平台 id 精确取」的官方词直接放行：`LocalLyricsAdapter` 是 `.official` + `claimedIdentity=nil`，`LyricsPolicy` 只过身份与行数，不过**内容质量**；本地词又优先进入展示 → 坏词永远显示，也没有回补/修复路径。
- 选词偏好「行数多者优先」，坏词行数反而更多；`aligned` 的时长比例拉伸又给「版本不同的词」制造错位，而不是判为不匹配。
- 相关旧口子：`KB-0011` 曾把本地词接进唯一 `LyricsEngine`（正确方向），但没有把「本地词也可能坏/版本不对」纳入质量闸。

## 无效/错误尝试（避免重走）

- 不要按歌名/歌手特判「眉南边」「平凡的一天」「空壳」，也不要让用户手动删 3 个文件——坏词是旧版成批写出来的，下一台设备/下一批旧库仍会出现。
- 不要把「有歌词」当成「对」；不要只加等待/重试或只看行数阈值（坏词行数更多）。
- 不要继续靠 `aligned` 的比例拉伸去「凑」不同版本的词。

## 有效解法（现在怎么做）

- **本轮仅取证，修法待老板拍板后落码（未验证）**。拟走唯一 `LyricsEngine` 结构修：
  1. 在 `LyricsPolicy` 增加纯函数**内容质量闸**（一字一行/同文 0.3s 级爆发/单文本占比过高/有效不同行过少/标题行等），所有词源（含本地）统一过闸；本地词不过闸不得以 `.official` 直接放行。
  2. 本地坏词被拒后，按现有身份闸从网络源重取；候选需与**实际音频时长**接近；`aligned` 的比例拉伸仅在确认同录音时使用，否则不匹配/不换行，不把版本不同的词硬改。
  3. 对旧库（680 localFile）做一次性**坏词审计/修复**：只重取过闸的词并写回文件/旁车（复用唯一 `TagWriteback`），修不了的不显示坏词。
  4. 字段/规则全部走唯一 `LyricsPolicy`，不在 UI 另写第二套。

## 2026-12-29 落码（待构建/CI/真机验证）

- `LyricsPolicy.qualityIssue`：三条纯函数规则（连续相同非空行 ≥20；相邻同文 ≤300ms 重复 ≥5；非空 ≥16 行且不同文本 ≤max(3,行数/8)）——对真机 662 首有词库实测只命中 3 首坏词、0 首正常词误杀；`LyricsPolicy.isDurationCompatible`：声明时长与实测差 >4s 判不同版本直接拒，**不再按比例拉伸**。
- `LyricsEngine`：所有词源（本地旁车 + 网络）统一过闸；本地坏词被拒后回退网络；缓存命中也要过 `isTrustworthy` 复核；空态新增 `rejectedByQuality`/`rejectedByDuration` 及文案。
- `LocalLibrary` 写回前 `sanitizedLyrics` 过滤坏词（坏词不写进文件/标签）；自动补全只写可信词。
- 测试：`LyricsPolicyTests`（坏词/正常副歌/逐字/回退网络/版本拒绝）、`LyricsParsingTests.testLrcText...`、`LyricsEngineTests`（19s 差拒词、容差内不拉伸）、`WritebackBatchTests`（坏词不写回/好词保留/自动补全/只补缺）。
- 未验：App 构建/CI/真机（3 首坏词不再显示、网络好词可回补）；代码证据见 `docs/dev/v3-M8-23-plan.md` §10。

## 防再犯（闸 / 结构约束）

- 落码时补：`LyricsPolicy` 坏词质量闸纯函数单测（眉南边式 70 行/1 文本、0.1s 重复、正常多行词、逐字词不得误杀）；本地词不过闸→回退网络；`aligned` 不同时长不拉伸；旧库修复只写回空白/坏词不覆盖手改；G 闸锚点 + 红例；真机复验 3 首坏词。
- 测试基线只增不减；`kb.py check` 通过。

## 检索提示（下次遇到什么先看这张）

- 「歌词全是同一句」「歌词重复行」「本地歌词错」「歌词完全是错误文件」「有些能对上有些对不上」「歌词时间对不上」「本地导入歌歌词坏」「旧版写回的歌词」→ 先读这张；
- 相关：`KB-0011`（本地词接唯一引擎）、`KB-0009`（seek 单一真源）、`KB-0033`（音频身份/缓存错源）。
