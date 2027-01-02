# KB-0063 · 同名不同演唱者被身份闸判成同一录音（共享企划/作曲名 token；跨平台补源换歌）

- **类型**：rule
- **领域**：身份判定 / 搜索补源 / 取流与下载校验
- **关键词**：同名不同歌手, 身份闸, IdentityEngine, singerMatches, 共享企划, SawanoHiroyuki, Avid, LilaS, 跨平台补源, SearchRescue, 取流校验, T124
- **状态**：active
- **首次发现**：2027-01-02（T124，老板真机反馈）
- **关联**：`ios-v3/Packages/JZCoreKit/Sources/JZCore/Identity.swift`（singerMatches/verdict/bridgedByTitleAndAlbum）、`JZDomain/Stream/SearchRescue.swift`、`StreamEngine.swift`、`evidence/v3-M8-26/`、`docs/requirements/2026-01-02-下载Tab分页与同名歌曲取流身份.md`

## 现象（用户可观察）

- 老板 2027-01-02 11:0x：搜索结果两首看起来几乎一样的歌并不是同一首（不同歌手、不同文件；86 系 Avid/LilaS 一带），但有时播放、收藏后播放、下载都听到同一份音频；怀疑「歌曲文件校验」。

## 取证（怎么确认为真）

- 录屏 `tools/notify/inbox/01-02_104524_3539022848.mov.mov`（146s，群 01-02 10:45）：收藏页 Avid QQ 04:10、LilaS QQ 04:05（SawanoHiroyuki[nZk]/たかはしほのか）、LilaS 网易 04:06（SawanoHiroyuki[nZk]/Honoka Takahashi）；点两行 LilaS 播放/下载。
- 单测红（修前）：`IdentityEngineTests.testDifferentVocalistsUnderSharedProjectAreDifferentRecordings`：["SawanoHiroyuki[nZk]","瑞葵"] vs ["SawanoHiroyuki[nZk]","たかはしほのか"]，同标题、时长 250/251 → 修前 `verdict` 返回 `.same(.exactTitle)`（错）。
- `SearchRescue.rescueTargets` 搜索词只取 `seed.artists.first`（企划名），候选身份闸走同一个 `IdentityEngine.verdict`；`StreamEngine` 播放缓存身份（`cachedIdentity`）与补源同样走它 → 错误会被复用/缓存/下载。

## 根因（为什么）

- `IdentityEngine.singerMatches` 原规则：两边歌手 token 只要**有任意交集**就判同一演唱者；`singerTokens` 又会去掉方括号（"SawanoHiroyuki[nZk]" → "sawanohiroyuki"），于是一切共享企划/作曲名的不同演唱者被当成「同歌手」；`verdict` 再用标题精确 + 时长 ≤4s（补源 12s）放行 → `.same(exactTitle)`。
- 兜底 `bridgedByTitleAndAlbum`（同标题键 + 专辑包含 → 歌手不匹配也判同一录音）是第二个混同入口（同专辑不同演唱者版本）：已移除（T124 第二轮）；两边都有歌手且冲突时直接判 `.different`，同标题+同专辑也不再桥接（`BiliSeedPoliciesTests.testSingerGate` 同步改为拒绝）。

## 有效解法（现在怎么做）

1. `singerMatches`：token 集合相等、或一方是另一方子集（合唱署名 vs 单人署名、企划名 vs 企划名+演唱者）才算同一演唱者；保留「单 token 罗马音包含」（"jaychou" vs "jay"）。不再用「任意交集」。
2. 回归测试：`testDifferentVocalistsUnderSharedProjectAreDifferentRecordings`（不同专辑、同标题、共享企划名 → `.different`）、`testSingerMatchesSubsetStillMatches`（子集仍匹配）；`SearchRescueTests.testRescueRejectsSameTitleDifferentVocalistSharedProject`（不同演唱者候选被补源拒绝，同演唱者候选保留）。
3. 已移除 `bridgedByTitleAndAlbum`：`verdict` 两边都有歌手且不匹配 → 直接 `.different`（同标题同专辑也不桥接）；`BiliSeedPoliciesTests.testSingerGate` 同步改「不同歌手 → 拒绝」；`searchesByMetadata` 腿（`KuwoKugouAdapters.swift:41` 等）与流派补全都走唯一 `IdentityEngine.verdict`，自动受益。
4. 后续：真实平台元数据核对老板那两行（录屏里两行 LilaS 都显示 たかはしほのか/Honoka Takahashi，需老板确认“本该瑞葵”的那行/搜索页截图）；出包 r72 真机复验。

## 防再犯（闸 / 结构约束）

- 身份判定只此一套（`IdentityEngine`）；新模块/适配器必须调用它，不许自写「同名/相似」判断（既有 G09/G16/G23 等第二源闸）。
- 多歌手署名/企划名场景必须有测试：不同演唱者 + 共享企划 token → `.different`；子集署名 → 仍匹配；跨平台补源拒绝错误候选。
- 搜索两行保留（T119/T121 老板确认不是去重 bug）与「每行各播各的录音」必须同时成立。

## 检索提示（下次遇到什么先看这张）

两首同名歌听起来一样 / 播放收藏下载串音 / 歌手不同却同一录音 / SawanoHiroyuki[nZk] / singerMatches / 跨平台补源换源 / 缓存身份复用错歌。
