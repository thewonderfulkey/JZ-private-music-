# KB-0047 · 切歌瞬间“暂无音源”重试页：曲风外部补全与取流抢网络 + 解析阶段无自动重试（T87）

- **类型**：bug
- **领域**：播放 / 取流 / 曲风标签 / 网络预算
- **关键词**：暂无音源, 换一首再试, 重试, 加载失败, 下一首失败, resolve noSource, stream.nosource, bili.seed.resolved, 切歌失败, 自动重试, PlaybackEngine, GenreModel, PlayerScreen, genreTaskID, T46 复发, 标签补全抢网络
- **状态**：active
- **首次发现**：2026-12-30（老板测试反馈；本会话 r47 真机复现）
- **关联**：`JZDomain/Playback/PlaybackEngine.swift`、`JZCore/Policies/PlaybackPolicies.swift`、`JZFeatures/Player/GenreModel.swift`、`JZFeatures/Player/PlayerScreen.swift`、`JZDomain/Genre/GenreStore.swift`、需求 `docs/requirements/2026-12-30-标签与播放模式反馈.md` §6；旧卡 KB-0032 / KB-0045

## 现象（用户可观察）

- r47 真机：播放页点下一首到《海阔天空》（B 站榜行 `bilibili_MA406539207595563698`），页面转 8 秒后显示「这首暂无音源，换一首再试」+「重试」；再手动重试/点上一首同一首能正常播放（`qq.cyapi` 98kbps）。老板：“测试的时候有一首歌没有加载出来，复现了之前我们误以为似乎修好的 bug”。

## 取证（怎么确认为真）

- 设备诊断（播放诊断“复制全部”，`evidence/v3-M8-23/t83-t86/device/diagnostics-r47.txt`）：
  - `14:01:13 playback.resolve.start track=bilibili_MA406539207595563698 index=2 intent=userTap`
  - `14:01:14 bili.seed.resolved ... -> qq_001yS0N33yPm1B`
  - `14:01:21 stream.nosource ...` / `playback.resolve.fail ... reason=noSource` / `playback.failure noSource ... badSources=0`
  - 14:06:00 手动再点同一首：`bili.seed.hit` → 1 秒内 `stream.resolved stage=platform backend=qq.cyapi ... kbps=98`。
- 同时段（14:01:13 起）r47 新加的曲风自动补全正在为该曲并发请求 iTunes + QQ 搜索 + QQ 详情（GenreStore 记录后来为 `itunes+qq`，4 个标签）；第二次播放时该曲标签记录已缓存，不再发补全请求。
- 对照 T46（KB-0032）：T46 只覆盖「已拿到 resolved 后播放器装载/播放失败 → 同曲换源」；解析阶段 `resolveFailed(.noSource)` 仍直接 `fail()` 停失败页（T46 残余已写明）。本次不是 T46 代码回退，是**未覆盖路径 + 新并发源**的同类变体。

## 根因（为什么）

1. T84 让「播放页曲风任务」在切歌瞬间触发多个外部请求（iTunes 1 + QQ 搜索 1 + QQ 详情 1，缺项时还会 Kugou/Netease），与同一时刻的 B 站种子解析/取流/跨平台补源共用网络与 `TimeBudget.firstAudio = 8s`，一次慢抖动就把取流挤出预算 → `noSource`。
2. 解析阶段（还没有 `resolved`）失败没有自动重试；`PlaybackReducer.fail` 对 `userTap` 立即进入 `.failed`，UI 弹重试页，必须人工点。

## 无效/错误尝试（避免重走）

- 不要把问题只当“网络抖动”加长 8s 预算或多次重试就完事——补全请求与取流并发才是新引入的争用源；只加预算会在差网时让等待更久。
- 不要把 `.noSource` 当成 `.offline`/429 自动重试无限次——403/429/离线/取消/身份拒绝必须立即停（红线）；只允许 1 次同曲瞬态重试。
- 不要在 View 层给“重试”按钮加定时器自动点；走唯一 PlaybackEngine。

## 有效解法（现在怎么做）

- **标签补全让位取流**：`GenreModel.load(for:allowExternal:)`；`PlayerScreen` 的 `.task(id: genreTaskID)`（曲目 + 播放阶段）在 resolving/loading/failed 只读本地/缓存标签，进入 `playing`/`paused` 才允许外部补全（GenreStore 仍按 TTL/会话去重）。
- **解析阶段有界自动重试**：`PlaybackEngine.completeResolve` 在失败时判定 `PlaybackPolicies.isResolveRetryable`（noSource/timeout/decodeFailed/5xx/瞬态 unknown）且用户主动点、未 resolved、仍在 resolving、未超 `maxResolveRetries = 1` 时，延迟 `resolveRetryDelay = 800ms` 用同一曲同一代次重新 `beginResolve`（不换歌、不弹失败页）；成功则正常起播，耗尽/不可重试才发 `.resolveFailed`。`resolveRetriesUsed` 只在代次/曲目变化时重置（`fromRetry` 不重置）。
- 诊断：`playback.resolve.retry track=... generation=... attempt=... reason=...`；原 `stream.nosource` / `playback.resolve.fail` 保留。
- 不重试：403/429/offline/cancelled/identityRejected/placeholderRejected/encryptedRejected；429 仍只尝试 1 次。

## 防再犯（闸 / 结构约束）

- 单测：`PlaybackEngineTests.testResolveNoSourceAutoRetriesOnceAndPlays`、`testResolveRetryDoesNotBypass429RedLine`、`testResolveNoSourceStopsAfterRetryBudget`；`PlaybackReducerTests.testResolveRetryPolicyRetriesTransientButNotRedLineFailures`；既有 `testTappingCurrentSongAfterFailureResolvesAgain` 更新为「自动重试 1 次 + 手动再点」= 3 次。
- 结构约束：标签自动补全不得在解析/装载阶段打外部接口（`genreTaskID` 只在 playing/paused 允许 external）；解析失败自动重试只存在 PlaybackEngine 一处、阈值在 `PlaybackPolicies`。
- 真机复验：清掉某 B 站榜行的 GenreStore 缓存后播放，观察 `playback.resolve.*` 不出现先失败后重试页；诊断应见正常 `stream.resolved` 或 `playback.resolve.retry`。

## 2026-12-30 追加 T90/T91：唯一后台队列 + 解析空闲闸 + autoNext 重试（同型变体收口）

- 老板 19:16 追加反馈：“歌曲动不动偶发性的出现加载不出来的情况，播放页会显示让点击重试……这个问题你解决了吗”。r52 真机连续切歌压力测试未复现可见失败页（`.tmp_t80/diagnostics-1935.txt`：0 `playback.resolve.fail`/`retry`、5 条 `stream.nosource` 为快速切歌中旧代次事件）；**不能算根因已除**。
- 结构补强（不改 403/429/离线/取消红线）：
  - 标签网络全部收进唯一 `GenrePrefetchEngine`（不再由 View/GenreModel 直接触发外部查询）；`GenreStore.enrich` 每次外部查询前调 `waitForExternalClearance` → `PlaybackEngine.waitUntilResolveIdle()`（当前曲 `.resolving` 或下一首预取 `.resolving` 时挂起，`publish()` 空闲时统一唤醒）。
  - `PlaybackEngine.shouldRetryResolve` 覆盖 `.autoNext`（原仅 userTap/恢复）：自动下一首遇 noSource/timeout 等瞬态先同曲重试 1 次（`maxResolveRetries=1`、`resolveRetryDelay=800ms`）再按原口径跳歌；403/429/离线/取消/身份拒绝不重试；心动接续仍走原跳歌口径。
  - `waitUntilResolveIdle` 拆到 `PlaybackEngine+ResolveIdleGate.swift`（G06）；`GenrePrefetchEngine` 当前曲插队、停批唤醒等待者。
- 防再犯单测：`GenrePrefetchEngineTests` 6 条、`PlaybackEngineTests`（`testAutoNextTransientFailureRetriesSameTrackAndPlays` / `testAutoNext429StillNoRetry` / `testWaitUntilResolveIdleBlocksDuringResolveAndResumes`）、`GenreStoreTests.testRateLimitedStopsRemainingProvidersAndReports`。
- 仍未知/不冒充：用户原反馈的「点击重试」页在 r52 未复现；本轮按已知争用源 + 自动下一首无重试收口，真机继续压力切歌验证；歌词网络（`LyricsEngine` 在切歌即发）仍与解析并发，本轮未动、未证明它造成失败，作为残留风险记录。
- **2026-12-30 r53/r54 真机补证**：r53 连点下一首 8 次、r54 B 站榜队列连点 10 次（1.1s 间隔）均无可见失败页；r54 诊断 11 次 `playback.resolve.ok`（6 首 playbackCache + 5 首网络取流：kugou.xinghai / kuwo.yaohu / kuwo.xinghai / qq.luoyue），`playback.resolve.fail=0`、`playback.resolve.retry=0`、`stream.nosource=0`、`playback.failure=0`（`evidence/v3-M8-23/t89-t91/device/r54-diagnostics-prefetch-rate-limit-and-stress.json`）。注意 r54 压测开始时标签预取已因 iTunes 429 停批（`done=131`），**预取网络与网络解析的真并发未在真机上同时发生**，让路逻辑由 `PlaybackEngineTests.testWaitUntilResolveIdleBlocksDuringResolveAndResumes`、`GenrePrefetchEngineTests.testPrefetchWaitsForPlaybackIdleBeforeLookup` 与 `GenreStoreTests` 单测覆盖。

## 检索提示（下次遇到什么先看这张）

- “暂无音源/换一首再试/切歌失败/要人工点重试/播放加载不出来/标签补全后播放失败/B站榜行播不出” → 先看这张；再看 KB-0032（T46 装载阶段换源）与 KB-0045（曲风补全多来源）。
- 若 429/403：不要按本卡自动重试，按红线停。
