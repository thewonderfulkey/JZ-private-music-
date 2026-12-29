# KB-0037 · 下载选档只在「本平台无源」时才跨平台补源：选无损却被判「只有标准」（《别离开》QQ 128k / 网易真 FLAC）

- **类型**：bug
- **领域**：下载 / 取流 / 跨平台补源 / 音质
- **关键词**：只有标准，还要下载吗, 没有无损, 无损取不到, 下载无损, FR-DL-003, 跨平台补源, SearchRescue, 档位不足, StreamEngine, QualityPicker, lossless 打平, downloadResolve, 别离开, HENRY刘宪华, 网易 1462631921, downloadPlatformRank
- **状态**：active
- **首次发现**：2026-12-29
- **关联**：`JZDomain/Stream/StreamEngine.swift`、`JZCore/StreamRules.swift`、`JZCore/Time.swift`、`JZDomain/Download/DownloadEngine.swift`、`JZDomain/Stream/SearchRescue.swift`；旧线 `ios/JZMusicHelper/Services/URLResolver.swift`（`DownloadResolver.plan` / `downloadPlatformRank` / v2.4.19 同类修复）；单测 `StreamEngineTests`、`DownloadEngineTests`、`StreamRulesTests`；闸 G36 T68；KB-0024、KB-0032、KB-0008

## 现象（用户可观察）

- 老板 2026-12-29 发布群录屏（`12-29_100003_2197953687.mov.mov`）：播放页《别离开》HENRY 刘宪华（QQ · 实测 128kbps）→ 点下载选「无损」→ 弹窗写「只有标准，还要下载吗？」。
- 老板要求核对所有音乐源：任意一个源有真无损就说明是软件 bug（一类问题，不是单首歌）。

## 取证（怎么确认为真）

- 2026-12-29 本机实测（`.tmp-m821/probe_netease.py` 等一次性探针，输出记录见 `evidence/v3-M8-21/network/`）：
  - 网易搜索「别离开 HENRY刘宪华」→ id `1462631921`，时长 248,768ms；
  - gdstudio `source=netease&id=1462631921&br=740` → `https://m801.music.126.net/...6d48c4326.flac`，`br=2778`，`size=86414121`；Range 头 `664c6143000000220400040000003c00` = `fLaC` → **真无损**；
  - 酷狗搜索命中 hash `9037dd971182e6a310f410fa5387c632`，星海酷狗 `quality=flac` 当时 `code=502 upstream HTTP 403`；
  - 酷我搜索无原唱（只有翻唱与同名不同歌）；QQ 搜索得 mid `002hwtIV2QWZNl`（248s），录屏时 QQ 只给 128kbps。
- 代码事实（修复前）：`StreamEngine.resolve` 第 4 步 `resolveParallel` 只要返回任意音频就 `return resolved(..., stage: "platform")`；只有返回 nil 才走第 5 步 `SearchRescue`。`DownloadEngine` 走 `StreamEngine.resolve(quality:)`，解析 deadline 用 `TimeBudget.firstAudio`（8s）。
- **真机复测 r28（已含跨平台补源修复）仍弹「只有标准」**：设备 `Downloads.json` 里该条目 `quality=lossless`、`actualQualityRaw=standard`、`backendName=playbackCache`、`containerRaw=mp3` → 下载解析第 2 步直接复用了之前播放时写下的 128k 播放缓存；缓存只复核了身份，没复核档位（`evidence/v3-M8-21/device/device-downloads-bielikai-before-cachefix.json`）。
- `QualityPicker.score`：`want == .lossless` 时 `.high` 与 `.lossless` 都是 100 分（打平，`max(by:)` 取先到者）→ 即便同轮里有无损候选，先验到的 320k 也可能被当成本次结果。
- 历史查重：旧线 v2.4.19 同类《연애의 조건》（2026-11-19，CHANGELOG）已修：下载换源按 `downloadPlatformRank`（无损 网易→酷我→酷狗→QQ）+ 无损优先排序；v3 重写丢了「档位不足继续跨平台」这一条件（`SearchRescue` 只在无源触发）。KB-0024 只记录「alternates/前 3/重试」，KB-0032 只记录「装载失败同曲换源」。归类：**旧问题在 v3 重写中丢失（同类变体）**。

## 根因（为什么）

- 下载选档的判据被写成「本平台有返回 = 成功」，没有对照用户所选档位（FR-DL-003 要求下载链 本平台 → 跨平台补源；FR-DL-002 只拿到低档必须先问）。
- `QualityPicker` 在 `want == .lossless` 时无损与 320k 同分，顺序相关。
- 下载解析沿用播放首声 8s 预算：即使触发补源，搜索（最多 4s）后也来不及验真其它平台。
- **播放缓存/本地文件按身份直接复用，不看档位**：买过/播过的歌在缓存里是 128k 时，下载选无损也拿到 128k（r28 真机实测命中）。

## 有效解法（现在怎么做）

- `StreamEngine` 区分两条口径：播放 `resolve(intent:)` 保持旧行为（本平台取到就返回，D-03 / FR-SRC-002 不增加起播等待）；下载 `resolve(quality:)` 传 `upgradeForRequestedQuality: true`。
- 下载链：本平台结果不满足所选档（`QualityPicker.satisfies`：`tier.rank >= want.rank`）→ 记 `stream.quality-below` 诊断 → 仍走唯一 `SearchRescue.rescueTargets`（身份闸 + 12s 时长闸 + `recordHistory:false`，不改规则）→ `resolveRescue` 并行解析各补源平台（每个平台仍复用 `resolveParallel`：前 3 条 + 兜底验剩余）→ `QualityPicker.best` 择优；只有严格更优才替换本平台结果（同分保留本平台/时长更接近者）；来源仍记实际候选身份（T47）。
- **本地/播放缓存也按所选档把关（仅下载链）**：`upgradeForRequestedQuality` 为真时，本地文件/播放缓存先过 `QualityPicker.satisfies`，低于所选档不复用（记 `stream.local-below-quality` / `stream.cache-below-quality`），继续走本平台 + 跨平台补源；在线播放（upgrade=false）保持原口径（缓存命中即用，不因升档加等待）。
- `QualityPicker.score`：选无损时 320k 记 `tierBonus - losslessPenalty`（90）< 真无损 100；选高品保持 D-03（320k 100 > 无损 90）；新增 `QualityPicker.satisfies` 唯一满足判定。
- 预算：`TimeBudget.downloadResolve = 15s`（旧线 `DownloadResolver.collectDeadline = 15`）；`DownloadEngine.runResolve` 改用它；下载选档的补源搜索子预算 `TimeBudget.downloadRescueSearch = 8s`（与 SearchEngine 自身总预算一致；原来所有补源都只用 4s，平台稍慢就放弃）。
- **更正（2026-12-29 12:1x）**：原文「真机下载《别离开》选无损拿到 FLAC」是未验证前的误写；r28 真机仍弹「只有标准」（缓存根因），r30 真机仍弹「只有高品」（候选截断根因，见下方追加）。最终真机结论：r32 `c2712b01` 真机取到 FLAC（见下）；r33 `36b1613e` gates G06 失败未产包；r34 `4ce077c8`（最终包）真机重验被上游 gdstudio HTTP 521 阻断（非代码回归，见文末追加）。

## 防再犯（闸 / 结构约束）

- G36 T68 锚点：`StreamRules` 必须有 `satisfies` 与「选无损时 320k 减分」；`StreamEngine` 必须有 `upgradeForRequestedQuality: true`、`QualityPicker.satisfies(ownSourced, want: quality)`、`QualityPicker.satisfies(localAudio, want: quality)`、`QualityPicker.satisfies(cacheAudio, want: quality)`、`resolveRescue`、`TimeBudget.downloadRescueSearch`、`QualityPicker.best(rescued, want: quality)`、诊断 `stream.quality-below`/`stream.cache-below-quality`；`TimeBudget` 必须有 `downloadResolve = Duration.seconds(15)` 与 `downloadRescueSearch = Duration.seconds(8)`；`DownloadEngine` 必须用 `TimeBudget.downloadResolve`；考试红例 4 条（档位不足不补源 / 不看满足 / 无损打平 / 预算退回 8s）。
- 单测：`StreamEngineTests`（档位不足升级到网易 FLAC / 本平台满足不搜 / 补源无更优保留原源 / 多补源选真无损 / 播放不为升档等待 / **低于所选档的播放缓存不复用并升级到无损** / 缓存满足所选档时复用 / 播放仍复用低档缓存）；`DownloadEngineTests.testResolveBudgetUsesDownloadResolveWindow`；`StreamRulesTests.testSatisfiesRequiresRequestedTier` / `testLosslessBeatsHighForLosslessRequestInAnyOrder`。
- 规则：任何「下载选档」都走 `QualityPicker.satisfies`；不得在 DownloadModel/视图里另写判断，不得为某首歌写 platform/id 特判。

## 无效/错误尝试（避免重走）

- 只给《别离开》加特判 / 改某一首的源顺序：同病的所有歌仍坏。
- 只修「跨平台补源」但让播放缓存照旧直接复用：r28 真机实测仍弹「只有标准」（缓存里是 128k，backendName=playbackCache）。
- 把跨平台补源改成始终触发（连在线播放也升档）：会给 128k 歌曲每次起播增加最多 8s 等待，且改动 D-03 口径；本轮只修下载链路。
- 只把播放缓存里的标准档当无损：`QualityPicker.tier` 认容器 + 码率，不能用接口自报。

## 检索提示（下次遇到什么先看这张）

- 「下载选无损却只有标准 / 某首歌是不是真的没无损 / 下载音质判定 / 换源平台顺序 / 下载解析太慢 / 320k 和无损打平」→ 先看这张；再查 `StreamEngine.resolve` 的 `upgradeForRequestedQuality`、`QualityPicker.satisfies/score`、`TimeBudget.downloadResolve`。
- 核对某首歌有没有无损：按平台搜索拿 id/hash/rid，再对各家取流接口做 Range 嗅探看容器头（fLaC）+ 体积/时长算码率（见 `evidence/v3-M8-21/network/`）。

## 追加（2026-12-29 12:0x · r30 真机复测：仍是「只有高品」→ 根因=前 3 候选被完成顺序截断）

- **现象**：r30（2.5.21 (26)，`78521f5e`）真机《别离开》播放页点下载选「无损」→ 弹「只有高品，还要下载吗？」；`Downloads.json` 该条目 `quality=lossless`、`actualQualityRaw=high`、`backendName=netease.player`、`containerRaw=mp3`。
- **真机诊断**（`evidence/v3-M8-21/device/r30-12-diag-viewer.png`）：`stream.cache-below-quality qq_002hwtIV2QWZNl want=lossless` → `stream.quality-below ... want=lossless got=standard backend=qq.cyapi` → `stream.resolved target=qq_002hwtIV2QWZNl stage=rescue backend=netease.player source=netease_1462631921 sourceDuration=249 kbps=320 container=mp3 bytes=9953325`（stage=rescue 说明已经走到网易补源，但拿到的是 320k）。
- **本机精确探针**（`.tmp-m821/r30/probe_exact.py`，与 App 参数一致、同局域网）：gdstudio `br=740` 200 / 0.71s → FLAC URL（Range 头 `fLaC`，86,414,121 B）；netease.player `br=999000` 200 / 0.06s → 1 条 320k（9,953,325 B）；oiapi 200 / 0.07s → 1 条候选；meting 200 / 1.43s → 音频字节（mp3）。
- **根因**：`resolveParallel` 把 `gatherCandidates` 按**完成顺序**返回的全部候选只取 `prefix(maxSameSongSwitches=3)` 验真；网易有 4 条腿，快的 meting/player/oiapi 占满前 3，慢 0.7s 的 gdstudio 真 FLAC 是第 4 条，永不被 sniff；前 3 条只要有任意一条验真成功就 `return QualityPicker.best(verified)`（即使都不达所选无损档）→ 只剩 320k，弹「只有高品」。单测只覆盖了「补源平台各 1 条候选」，没覆盖「同平台多腿 >3 候选、高档在第 4 条」。
- **有效解法**：`resolveParallel` 新增 `requireSatisfying: Bool = false`；下载选档（`upgradeForRequestedQuality == true`）在本平台与补源解析都传 `requireSatisfying: true`：前 3 条验真后若最佳结果 `QualityPicker.satisfies(bestFirst, want: quality)` 不成立，则继续验真剩余候选（仍用同一总 deadline，`verify(rest)`），并把 `QualityPicker.best(verified + fallback)` 作为结果；前 3 条已达所选档时仍只看前 3 条（FR-SRC-007 换源上限口径保留）；在线播放不传该开关，行为不变。没有按歌/平台写特判，也没有改候选排序或扩大上限。
- **防再犯**：G36 T68 新增锚点（`requireSatisfying: Bool = false` / `QualityPicker.satisfies(bestFirst, want: quality)` / `requireSatisfying: upgradeForRequestedQuality` / `QualityPicker.best(verified + fallback, want: quality)`）+ 红例「下载选档前 3 条未达所选档不再验剩余候选」；`StreamEngineTests` 新增 3 条（前 3 高品→第 4 真无损 / 前 3 已达所选档仍只验前 3 / 全不高品时保留最佳高品）；测试基线 1838 → 1841。
- **检索提示**：「跨平台补源仍拿到低档 / gdstudio 有 FLAC 但只拿到 320k / 前 3 候选 / 完成顺序截断 / stage=rescue backend=netease.player」→ 看本小节；同类问题还要看 KB-0024 候选/换源上限。

## 追加（2026-12-29 13:0x · 功能裁判 F1：在线播放补源不得等全部候选）

- **判 FAIL**：独立功能裁判 round1 指出——`resolveRescue` 自 T68 改为并行解析全部补源 targets 并 `for await` 收齐结果；在线播放（`upgradeForRequestedQuality=false`，本平台无源）也走这条路径，若某个补源腿慢（最慢到总 deadline），即使已有可起播的补源结果也要等最慢腿，违反 R2.4/D-03「只改下载链，不增加在线播放起播等待」。
- **根因**：下载选档「等全部候选择优」与在线播放「首个成功立即起播」两条不同口径共用了一条补源路径，没有按 `upgradeForRequestedQuality` 分流。
- **有效解法**：`StreamEngine.resolve` 第 5 步按 `upgradeForRequestedQuality` 分流——下载选档用 `resolveRescue`（并行全量 + `QualityPicker.best` 择优）且内部 `requireSatisfying: true`；在线播放恢复旧口径，按 `SearchRescue` 候选顺序逐个 `resolveParallel`，首个成功立即 `return resolved(..., stage: "rescue")`（不再解析后续补源候选）。不按歌/平台特判。
- **防再犯**：新单测 `testPlaybackRescueReturnsFirstSuccessWithoutWaitingForOtherAlternates`（首个补源快、第二个补源 delay 2s；断言 `backend=netease` 且第二个补源 URL 未被请求——确定性断言、不靠计时；`4ce077c8` 已删计时断言）；测试基线 1841→1842；G36 新增锚点 `if upgradeForRequestedQuality {` / `for alternate in targets {` / `requireSatisfying: false)` + 红例「在线播放补源改成等全部候选」（把 `if upgradeForRequestedQuality {` 改 `if true {` 必须红）；功能裁判 round1 FAIL verdict 归档在 `evidence/v3-M8-21/judge/verdict-functional-round1.json`。
- **检索提示**：「在线播放补源变慢 / 本平台无源等很久 / resolveRescue 拖住起播 / 为无损拖慢在线」→ 看本小节：只有下载选档允许并行等全部补源候选。

## 追加（2026-12-29 13:40 · 最终包 r34 真机重验被上游 gdstudio HTTP 521 阻断）

- r34（2.5.21 (28) 4ce077c8）真机重验《别离开》无损：弹「只有高品」、`backendName=netease.player` 320k（`evidence/v3-M8-21/device/device-downloads-r34-upstream521-high.json`、`r34-04-diag-viewer.png`）。
- 同参只读探针：13:46 gdstudio exact 返回 `HTTP Error 521: <none>`（0.95s），同时 netease.player/oiapi 200；12:19 同探针 gdstudio 200/0.71s → FLAC。判定为上游故障，不是代码回归。
- r34 相对 r32（真机 FLAC 通过）的 diff 只改在线补源分流（F1）与 G06 文件组织，下载选档路径逐行等价。r32 证据：`device-downloads-r32-lossless-completed.json`、`r32-flac-verify.txt`、`r32-06-diag-viewer.png`。
- 残余：gdstudio 恢复后可在 r34 真机重试无损；不把 r34 的 521 写成通过，也不把 r32 的 FLAC 冒名成 r34 的。
