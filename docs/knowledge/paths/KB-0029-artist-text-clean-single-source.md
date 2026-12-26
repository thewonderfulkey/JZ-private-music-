# KB-0029 · 多源歌手字段清洗口径不一：酷我 `//`、空项、数组元素带斜杠 → 唯一 `ArtistText` 入口

- **类型**：rule
- **领域**：搜索 / 发现 / 歌单导入 / 解析清洗 / 单一真源
- **关键词**：歌手双斜杠, //, 酷我歌手, 歌手显示异常, 歌手空项, 连续斜杠, 全角斜杠, 歌单导入歌手, splitArtists, ArtistText, sanitize, sanitizedArray, split(rawJoined:), 清洗, 源返回结果
- **状态**：active
- **首次发现**：2026-12-26
- **关联**：`docs/dev/v3-M8-13-plan.md` T29；`JZCore/ArtistText.swift`（新）；`JZDomain/Search/Parsing/*`、`Discover/Parsing/*`、`PlaylistImport/Parsing/*`；测试 `ArtistTextTests`、`SearchParsingTests`、`DiscoverParsingTests`、`PlaylistImportParserTests`；闸 G36 R14；KB-0008（一套引擎）、KB-0021（数据单一真源）

## 现象（用户可观察）

- 某些源（尤其酷我）返回的歌手字段会出现双斜杠 `//`（如 `A//B`、`A///B`、`A / / B`、全角 `／／`），歌曲行/歌手页/歌单导入后显示异常或出现空歌手。
- 用户要求：对源的返回结果做统一清洗，且应全局一致，不是只补一个页面。

## 取证（怎么确认为真）

- 修复前：
  - `SearchText.splitArtists` 处理原始 joined 串（按 `/ & 、 ， , ; ； |` 拆、全角 ／ 归一），但网易/QQ 搜索的 `artists` 数组逐项只 `decodeEntities`；网易/QQ 歌单导入解析的 artists 数组同样未清洗；`KuwoArtistParser` 歌手目录/搜索档案的 `name`/`aartist` 只 `clean`，`//` 原样进 `ArtistSummary.name`。
  - `DisplayedTrack.artistLine = artists.joined(separator: "/")`：数组元素自身含 `/` 就显示成 `//`。
- 测试：`ArtistTextTests` 直接断言 `A//B`/`A///B`/`A / / B`/`A／／B`/`//A//` 等清洗结果与 `DisplayedTrack.artistLine` 永不含 `//`；解析器测试覆盖四平台搜索、发现（酷我榜单/歌单/歌手歌曲/歌手档案、网易、B 站展示行）、四平台歌单导入。

## 根因（为什么）

- 同一件事（歌手文本清洗/拆分）在搜索、发现、歌单导入各写了一份，口径不一致；数组型来源（网易/QQ）没有经过拆分清洗，单元素里的 `//` 直接保留。
- 没有唯一字符串清洗入口 → 新源/新解析器按各自习惯写，旧口径漏改。

## 有效解法（现在怎么做）

- 在 **JZCore** 新增唯一的 `ArtistText`（JZCore/ArtistText.swift）：
  - `decodeEntities` / `decodeUnicodeEscapes` / `decode`：HTML 实体、NBSP、零宽、`\uXXXX`（含代理对）、trim（从 SearchText/DiscoverText 迁入）。
  - `split(rawJoined:)`：原始 joined 串 → 按完整分隔符 `/ ／ & 、 ， , ; ； |` 拆分、去空、trim；保留既有 `&` 分词（如 `A&B`）。
  - `sanitize(_:)`：单个歌手名/来源展示串 → 只按斜杠类（/ ／）折叠连续斜杠、去首尾分隔符与空白、去空；**不拆 `&` 与逗号**（B 站榜单 singer 原文要保留 `A, B`，已有测试钉住）。
  - `sanitizedArray(_:)`：数组逐项按同一组非 `&` 分隔符拆分并扁平化（不拆 `&`；QQ 返回的 `周杰伦;费玉清` → 两位歌手）。
- 所有解析边界统一委托（不再另写清洗）：
  - 搜索：Kuwo/Kugou 的 joined 串走 `split(rawJoined:)`；Netease/QQ 的 artists 数组走 `sanitizedArray`。
  - 发现：`DiscoverText.clean/splitArtists` 委托 `ArtistText`；Netease/B 站显示行走 `sanitizedArray`/`sanitize`；酷我歌手档案 name/alias 走 `sanitize`（`//` 折叠成单斜杠，不拆）。
  - 歌单导入：QQ/Netease artists 数组走 `sanitizedArray`，Kugou filename 歌手走 `split(rawJoined:)`。
- 结果：任一来源得到的 `artists` token 不含非 `&` 分隔符（或已折叠为单个 `/`）、无空项 → `artistLine` 不再出现 `//` 或 `周杰伦;费玉清` 这类未拆合唱歌手。
- 已知边界：历史发现日缓存 / 已导入歌单里的旧 `//` 不回溯重写，按缓存日自然过期；本地库标签/LocalArtistLine、IdentityEngine.singerTokens、NetworkCoverFetcher 的独立拆分不在本轮统一范围（记入 residual）。

## 防再犯（闸 / 结构约束）

- G36 R14：`JZCore/ArtistText.swift` 必须含 `enum ArtistText` / `split(rawJoined` / `sanitize(` / `sanitizedArray` / `decodeEntities` / `decodeUnicodeEscapes`；`SearchParsingSupport`/`DiscoverParsingSupport` 必须出现 `ArtistText.split(rawJoined` + `ArtistText.decodeEntities`/`ArtistText.decode(`，且 `SearchParsingSupport` 禁止 `replacingOccurrences`（禁止第二套清洗）；红例覆盖删除清洗引擎、搜索解析自带第二套清洗。
- 单测：`ArtistTextTests` 8 条；`SearchParsingTests`/`DiscoverParsingTests`/`PlaylistImportParserTests` 新增四平台 `//` 清洗用例（含数组不拆 `&`、joined 拆 `&` 的口径差异）。

## 无效/错误尝试（避免重走）

- 只修 `DiscoveredTrackBuilder`（酷我榜单/歌单）或只改 `KuwoSearchParser`：数组型来源与歌手档案仍漏，问题会在另一个入口复发。
- 对所有来源数组一律用 `splitArtists`（含 `&`）：会把 `Simon & Garfunkel` 拆成两位歌手；数组元素只按非 `&` 分隔符拆/折叠。
- 在 UI 显示层（`artistLine`）临时 replace `//`：会掩盖数据层脏值，歌手选择/搜索/去重仍用脏数组 → 必须源头清洗（唯一入口）。

## 检索提示（下次遇到什么先看这张）

- 「歌手有 // / 双斜杠 / 空歌手 / 歌单导入歌手异常 / 酷我歌手字段脏 / 清洗 / splitArtists」→ 先看这张；新增来源解析必须调 `ArtistText`，禁止新写清洗。

## 追加（2026-12-27 · T37：酷我双重转义残留反斜杠，artistLine 出现“V 形”）

- 现象：老板看到歌手之间像 `V` 的符号（例如 `林俊杰∨周杰伦`）；实际源码并非用了 V 分隔符，而是 `artistLine` 出现了 `\/`：反斜杠 + 正规 `/` 贴在一起，看起来像 V。
- 取证：真实夹具 `ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/Fixtures/Search/kuwo_search.json` 中一条 ARTIST 原串是 `林俊杰\\\\\\\\u0026周杰伦`（4 层反斜杠）。`KuwoSearchParser.parseDictionary` 先折掉 JSON 一层，值变成 `林俊杰\\u0026周杰伦`（2 层）；旧的 `ArtistText.decodeUnicodeEscapes` 只把紧邻 `u` 的一个反斜杠当转义，前一层残留，解出 `林俊杰\&周杰伦`；`split(rawJoined:)` 按 `&` 拆后第一个 token 带 `\`，`DisplayedTrack.artistLine` 以 `/` 连接于是变成 `林俊杰\/周杰伦`。
- 根因：Unicode 转义解码**没有消费多重反斜杠层**（`\uXXXX` / `\\uXXXX` / `\\\\uXXXX`）；不是搜索分隔符口径问题，也不是 UI 显示层问题。
- 有效解法：`ArtistText.escapeCode(_:startingAt:)` 从一段连续反斜杠的起点开始，跳过所有反斜杠后读 `uXXXX`；`decodeUnicodeEscapes` 用它并继续支持代理对（`\\uD83D\\uDE00` 仍合成一个字符）。`split` 解出 `林俊杰&周杰伦` → `["林俊杰","周杰伦"]` → `artistLine == "林俊杰/周杰伦"`（与其它源统一用 `/`）。
- 防再犯：
  - 单测 `ArtistTextTests.testDecodeUnicodeEscapesConsumesNestedBackslashLayers`（2/4 层反斜杠、代理对、`artistLine == 林俊杰/周杰伦`、不含 `\`/`∨`）；
  - `SearchParsingTests.testKuwoSearchRealFixtureCleansNestedEscapedAmpersandToSlashLine` 直接解析真实夹具，断言两位歌手及 `/` 连接；
  - G36 R15/T37 要求 `ArtistText.escapeCode`，禁止旧 `isEscapeStart` 单层逻辑。
- 无效/错误尝试：在 `DisplayedTrack.artistLine` 做 `replacingOccurrences(of: "\\", with: "")` 或替换 `∨`——只会盖住显示层，歌手数组仍带脏 token，歌手选择/搜索/去重继续受影响；必须在唯一清洗入口的转义层修。
- 检索提示：「酷我歌手之间有 V 形 / 反斜杠 / 林俊杰∨周杰伦 / \\u0026 双重转义 / 显示成 \/」→ 看本小节。
