# KB-0004 · 歌手搜索口径：只留最佳分一组、无匹配返回空、短拉丁不子序列、搜索卡不显示假 0 粉丝

- **类型**：rule
- **领域**：发现 / 歌手大全 / 搜索 / 下载筛选
- **关键词**：歌手搜索, 歌手大全, 错误选项, 0 粉丝, 周杰伦微博台, 粉丝数错误, zhoujielun, jay, 子序列, 拼音, 别名, 最佳分, rankProfiles, ArtistSearchRules, DiscoverArtistSearchRank, 下载筛选
- **状态**：active
- **首次发现**：2026-12-25
- **关联**：`85f76164`、`e0083f58`；`JZCore/Policies/ArtistSearchPolicies.swift`；`JZDomain/Discover/DiscoverRules.swift`；`JZFeatures/Discover/Detail/ArtistDirectoryScreen.swift`、`ArtistDirectoryCard.swift`；`JZCore/DownloadQueries.swift`；闸 G36 R4/R11；单测 `ArtistSearchTests` / `DiscoverPoliciesTests` / `DownloadReducerTests`；证据 `evidence/v3-M8-11/device/final/59-final-artists-jay.png`、`63-final-artists-zhoujielun.png`、`50-final-picker-jay.png`、`51-final-picker-zhoujielun.png`、`repro/11-artist-search-jay.png`、`repro/14-artist-search-zhoujielun.png`

## 现象（用户可观察）

- 歌手大全搜 `zhoujielun` 返回 13 个：`周杰伦` + `周杰伦微博台` / `周杰伦的歌` / `周杰伦演唱会`…；每张卡下面都是“0 粉丝”。
- 下载歌手筛选搜 `jay` 出现 8 个无关歌手（徐佳莹、蔡健雅、江越、米津玄师…），因为拼音里散落 j…a…y 就被子序列匹配。
- 旧版（冻结旧线 `ios/` 的 `ArtistFeed.search` / `rankProfiles`）：只保留最佳分的一组并排序；搜索卡副标题显示别名/曲数/“歌手”，不显示粉丝（搜索档案接口不返回粉丝数）。

## 取证（怎么确认为真）

- 真机修复前：`repro/14-artist-search-zhoujielun.png`（13 个结果、全部 0 粉丝）、`repro/11-artist-search-jay.png`（JAY 周杰伦 / 0 粉丝）；`prefix-85f7616/m811-07-artist-picker-jay.png`（8 个无关歌手）。
- 真机修复后：`63-final-artists-zhoujielun.png`（找到 1 位歌手：周杰伦 / 1705 首）；`59-final-artists-jay.png`（找到 1 位歌手：JAY 周杰伦 / 1 首）；下载筛选 `50-final-picker-jay.png`（匹配 0 位 + 空态，没有无关歌手）；`51-final-picker-zhoujielun.png`（匹配 3 位：周杰伦 77 / 周杰伦/林迈可 1 / 周杰伦/Lara梁心颐 1，均为包含“周杰伦”的真实歌手串）。
- 旧线对照：`ios/JZMusicHelper/...` 的 `rankProfiles` 只取最佳分；旧 UI 搜索卡副标题为别名/曲数。

## 根因（为什么）

1. `DiscoverArtistSearchRank.rank` 把不同匹配分的结果全量保留；本地全不命中时又“回退服务端整列”，于是服务端相关搜索的“周杰伦微博台/的歌/演唱会”全进来了；无本地匹配也没空态。
2. 搜索卡直接显示 `artist.fans`；搜索档案接口不返回粉丝 → 全是 0，被当成“粉丝数错误”。
3. `ArtistSearchRules` 对所有查询允许子序列（按字符顺序出现即可）：3 键拉丁 `jay` 在 `zhoujielun`/`cai jian ya`/`xu jia ying` 的拼音里散落命中。短拉丁片段没有语义，只是噪音。
4. 每次查询都重新归一化（ICU 拼音/繁简/全角），下载筛选逐键重算导致卡顿（见 KB-0005）。

## 有效解法（现在怎么做）

- **唯一引擎** `ArtistSearchRules`（歌手大全、播放页歌手解析、下载歌手筛选共用，不许另写）：
  - 评分：0 全名/别名完全相等；1 前缀；2 包含；3 子序列（仅中文查询或 ≥4 键拼音；不含 CJK 且 <4 键的拉丁片段不走子序列）；
  - 查询侧预归一化 `ArtistSearchQuery`（原文+整段拼音）；目标侧 `ArtistSearchTarget`（原文+拼音+汉字名拼音首字母），别名同样参与；
  - 归一化：全角→半角、繁→简、转拼音去声调、只留字母数字。
- **排序** `DiscoverArtistSearchRank.rank`：只保留最佳分一组，同分按曲数降序、名字短、id 小；按 id/归一化名去重；无本地匹配返回空（UI 有空态），**不再回退服务端整列**。
- **展示**：搜索卡副标题 = 别名 > 曲数 > “歌手”（`ArtistDirectoryCard(subtitle:)`）；目录卡仍显示真实粉丝；accessibilityLabel 同步。
- **下载歌手筛选**：`DownloadListQuery.artistFilterIndex` 预建索引 + `filterArtistIndex` 只比较字符串（查询归一化一次）；`DownloadArtistPickerSheet` 打开时一次构建、`model.revision` 变化才重建。
- 播放页歌手解析 `bestMatch` 同样只认最佳匹配；查不到返回 nil → 回退搜索（不是猜一个）。

## 防再犯（闸 / 结构约束）

- G36 R4（播放页歌手同源查找/chooser/回退）；R11（下载歌手弹层走预归一化索引；forbid 逐键归一化 / 回退旧菜单形态）；R12 TEST_NAMES 必含 `testArtistSearchRulesMatchFuzzyAliasAndSubsequence`、`testRankOrdersExactPrefixContainThenSubsequence`、`testRankDropsAliasLikeNoiseAndKeepsOnlyBestGroup`、`testPreparedArtistSearchMatchesLegacyMatchScore`、`testBestMatchUsesAliasAndFallsBackToNil`、`testArtistFilterIndexMatchesLegacyFilterAndSortsByCount`、`testArtistDirectoryFuzzySearchByAlias`、`testArtistFilterOpensSearchablePickerAndAppliesArtist`。
- Core 单测：`DiscoverPoliciesTests`（短拉丁 jay 不命中无关歌手）、`ArtistSearchTests`（最佳分/噪音/别名/预归一化与旧 `matchScore` 一致）、`DownloadReducerTests`（索引过滤与名字列过滤器同口径）。
- 禁止在调用点另写“包含/相似度/是否同一歌手”的第二套逻辑（一套引擎原则）。

## 检索提示（下次遇到什么先看这张）

- “歌手搜索出很多无关结果 / 0 粉丝 / 别名搜索 / 拼音搜不到 / 短英文搜出乱七八糟歌手 / 下载筛选卡顿或搜 jay 出无关歌手”
- 改歌手搜索前先确认：是否只留最佳分、是否有服务端整列兜底、是否允许短拉丁子序列、搜索卡的副标题是否来自真实字段。
