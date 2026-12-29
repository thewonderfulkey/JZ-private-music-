# KB-0024 · 跨平台补源只搜 `songs` 忽略 `alternates`、只验真前 3 候选、适配层无瞬态重试 → 歌曲偶发「加载不出来 / 加载更多无响应」

- **类型**：bug
- **领域**：取流 / 搜索 / 发现页 / 补源 / 重试
- **关键词**：花海, 周杰伦, 加载不出来, 偶发失败, 重试后可以, 服务器暂时没响应, 加载更多没反应, 兜底源, 补源, SearchRescue, alternates, SearchOutcome, resolveParallel, prefix(3), maxSameSongSwitches, 第 4 条候选, 瞬态失败, 自动重试, RetryRunner, RetryPolicies, 403, 429, 不许重试, DiscoverAdapterRunner, SearchAdapterRunner, StreamAdapterSupport, sniff, trackIds
- **状态**：active
- **首次发现**：2026-12-26
- **关联**：修复见 `docs/dev/v3-M8-12-plan.md` T18/T19；`JZCore/Policies/RetryPolicies.swift`（新）、`JZCore/Time.swift`、`JZDomain/Stream/SearchRescue.swift`、`JZDomain/Stream/StreamEngine.swift`；`JZNetwork/Discover/DiscoverAdapters.swift`、`Search/SearchAdapters.swift`、`Stream/StreamAdapterSupport.swift`；测试 `RetryPoliciesTests`、`SearchRescueTests`、`StreamEngineTests`、`RetryAdaptersTests`；闸 G36 R13；KB-0008（一套引擎）

## 现象（用户可观察）

- 歌手大全点周杰伦《花海》有一定概率加载不出来；手动再点/重试后又能播（说明不是真的没源）。
- 歌手大全「加载剩余歌曲」/歌手详情「显示更多」偶发「服务器暂时没响应」，再点有时就好了。
- 期望：一个源没了/一时抖动要自动兜底并重试，让所有能取的都尽量取到；但 403/429（限流/风控）必须立刻停。

## 取证（怎么确认为真）

- 源码定位（修复前）：
  - `SearchRescue.rescueTargets` 只遍历 `outcome.songs`，忽略 `SearchMerge` 折叠进 `outcome.alternates` 的同录音其它平台版本；当保留行平台 == seed.platform（例如酷我《花海》）时补源候选为 0。
  - `StreamEngine.resolveParallel` 只验真 `candidates.prefix(min(count, StreamPolicies.maxSameSongSwitches=3))`，第 4 条及以后永不验真。
  - `DiscoverAdapterRunner.fetch` / `SearchAdapterRunner.run` / `StreamAdapterSupport.send` / `StreamEngine.sniff` 都是单次请求，无瞬态自动重试；`DiscoverRepository.loadArtistSongs`/loadMore 失败直接显示服务器暂时没响应。
  - `StreamEngine` 补源候选解析用 `rescueDeadline`（4s 子预算）而非总 deadline：补源搜索耗掉时间后没有时间验真。
- 历史查重：KB/CHANGELOG/SESSION-LESSONS/git log 无“网络瞬态重试”或 “SearchRescue alternates” 记录；旧线有播放器级 `networkRetryDelays` 与 `PrefetchRules.maxResolveAttempts=2`（未迁移到 v3 适配层）；`SearchRescue` 必须 `recordHistory:false`（S2 E7 真机历史多出「如愿 王菲」）。归类：重试 = 同类变体（旧线播放器级重试未迁移）；alternates/只验前 3 = 新问题（v3 M3 实现缺口）。

## 根因（为什么）

- **补源候选来源不完整**：`SearchOutcome.songs` 是各平台“保留行”，同录音其它平台版本在 `SearchOutcome.alternates`；只看 songs 等于把兜底源丢掉。
- **换源上限被当成验真上限**：前 3 条候选可能全是坏链/错版本，但第 4 条其实可用；只验前 3 = 偶发 noSource。
- **瞬态失败没有统一重试**：网络抖动（timeout/offline/5xx/408/URLSession 瞬态）一次失败就冒到 UI；且各适配层各写各的容易漏、容易把 403/429 也重试。

## 有效解法（现在怎么做）

- **唯一共享重试引擎**：`JZCore/Policies/RetryPolicies.swift` 的 `RetryPolicies` + `RetryPolicy` + `RetryRunner`（整个仓库只此一套，数字在 Policies/Time，满足 G01）：
  - 只重试瞬态：`.offline` / `.timeout` / `.decodeFailed` / `.httpStatus(408)` / `.httpStatus(500...599)` / `unknown` 里明确的 URLSession 瞬态码（`urlsession`、`urlerror-1001/1003/1004/1005/1006/1009/1011/1200`）。
  - **永不重试**：403、429、cancelled、其它 4xx、业务 `unknown` 码、noSource、身份/占位/加密拒收、权限/磁盘/文件。
  - 自动重试最多 1 次、退避 200ms、剩余不足 `backoff + 300ms` 不再发；每次尝试可单独封顶（`attemptBudget`）。
- 接入（全部走 `RetryRunner.run`，不另写循环）：
  - `DiscoverAdapterRunner.fetch`：总 20s（`TimeBudget.discoverRequest`），单次 10s（`discoverAttempt`）；覆盖歌手详情 loadArtistSongs、歌手大全 loadMore、发现页 GET。
  - `SearchAdapterRunner.run`：总 8s，单次 4s（`searchAttempt`）。
  - `StreamAdapterSupport.send`：每腿 3s，单次 1.5s（`streamAdapterAttempt`）。
  - `StreamEngine.sniff`：嗅探 2s，单次 1s（`streamSniffAttempt`）。
- `SearchRescue`：合并 `outcome.songs + outcome.alternates`（TrackID 去重、排序稳定），只保留 `platform != seed.platform`，仍过 `IdentityEngine` + `DurationTolerance.crossPlatformRescue`（12s）闸，`recordHistory: false` 不变；补源搜索用 task group 受传入 deadline 约束（过期不搜、到点取消）。
- `StreamEngine`：先验前 3 条（保留 FR-SRC-007 正常口径，前 3 有成功仍只用前 3 择优）；前 3 全失败后再验真剩余全部候选；补源候选解析改用总 deadline（`rescueTargets` 只用 4s 子预算）。

## 防再犯（闸 / 结构约束）

- G36 R13：`RetryPolicies.swift` 必含 `enum RetryPolicies` / `maxAutomaticRetries = 1` / `enum RetryRunner` / `isRetryable` / 瞬态 case；禁止 `maxAutomaticRetries = [2-9]`；`SearchRescue` 必须含 `outcome.alternates`、`recordHistory: false` 且禁止 `recordHistory: true`；`StreamEngine` 必须含 `RetryRunner.run`、`dropFirst(limit)`、`verify(rest)`；Discover/Search/Stream 三个 runner 必须含 `RetryRunner.run` + 对应 `TimeBudget.*Attempt`；考试红例覆盖「重试上限改 3」「补源忽略 alternates」「取流只验前 3」「三类请求绕过 RetryRunner」。
- 单测：`RetryPoliciesTests`（判定表、403/429/cancelled 不重试、最多一次、deadline 不足不重试、单次预算）、`SearchRescueTests`（alternates 合并/去重/身份与时长闸/不写历史/deadline）、`StreamEngineTests`（前 3 败第 4 成、前 3 成时不验第 4、sniff 503 重试一次、sniff 429 不重试、补源用总 deadline）、`RetryAdaptersTests`（三类 runner 首次 503 重试一次成功、429 不重试、timeout 重试成功、持续 503 只重试一次）。

## 无效/错误尝试（避免重走）

- 只把 `maxSameSongSwitches` 调大：正常情况会多验真多烧时间且违背“至多 3 条”口径；正确做法是前 3 全败才兜底验剩余。
- 在各适配器里各自写 for 循环重试：会形成第二套重试口径，且很容易在 403/429 上也重试（违反老板红线）。
- 补源时直接 `SearchEngine.search` 不设 deadline：搜索耗时会把后续验真时间吃光。

## 检索提示（下次遇到什么先看这张）

- 「某首歌偶发加载不出来 / 重试一下又能播 / 一个源没了就报错 / 服务器暂时没响应 / 加载更多偶发失败 / 补源没生效 / 第 4 个候选 / 搜索历史里多出歌名 / 403 429 不能重试」→ 先看这张。
- 任何自动补搜必须 `recordHistory: false`，任何自动重试必须先过 `RetryPolicies.isRetryable`（403/429/cancelled 永不重试）。

## 追加（2026-12-26 晚 · T25 显示更多自动重试加档）

- 现象复发：老板再次反馈歌手页「显示更多」偶发失败仍弹「刚才没取到，点重试」（上一轮 T19 只加了 1 次瞬态重试）。
- 结论：不是新引擎，而是显示更多这份只读 GET 的尝试次数不够；默认策略保持 `maxAutomaticRetries = 1` 不动，新增专用策略：
  - `RetryPolicies.artistMoreRetries = 2`（一次点击最多 3 次尝试）、`artistMoreBackoff = 300ms`、`artistMorePolicy(attemptBudget:)`；
  - `TimeBudget.artistMoreAttempt = 6s`、`TimeBudget.artistMoreRequest = 20s`（6s×3 + 0.3s×2 = 18.6s < 20s）；
  - 只有 `KuwoDiscoverAdapter.artistSongs`（显示更多与首屏同一端点）传该策略与总 deadline，仍只走唯一 `RetryRunner`；`403/429/cancelled` 由 `isRetryable` 硬拒绝、绝不重试。
- 模型层不叠加第二套重试：`ArtistDetailModel.loadMore()` 在适配器自动重试期间一直 await，`isLoadingMore` 保持 true（页尾只显示 spinner，不闪失败/重试按钮）；只有 3 次尝试都失败才 `moreFailure` 显示文案+重试兜底。
- 闸/单测：G36 R13 更新为默认 1 次 + `artistMoreRetries = 2` + `artistMorePolicy`；R14 增加 `artistMorePolicy(attemptBudget:)`/`TimeBudget.artistMoreRequest` 锚点与红例；`RetryPoliciesTests` 4 条 + `RetryAdaptersTests` 6 条（503 两次后成功、timeout 两次后成功、429/403 只尝试 1 次、三次全失败返回失败）。

## 追加（2026-12-27 · T34：10 秒恢复窗口 + 失败文案不早于窗口显示）

- 现象复发：r17 截屏（林俊杰歌手页）在 187/1225 仍立即出现「刚才没取到，点重试」+ 重试；上轮真机单次只读探测确认同一端点曾回 HTTP 429「超过阈值」。用户要求 10 秒内自动重试、仍加载不出来再显示失败。
- **10 秒是否合理**：合理。对“点一下重试能恢复”的网络抖动/首包失败，10s 既给自动恢复留时间，又不让用户长时间干等；超过 10s 再给手动重试符合“几乎肯定是真问题”的判断。
- 有效解法（阈值与提示时机统一到 10s 窗口）：
  - `TimeBudget.artistMoreRequest = 10s`、`artistMoreAttempt = 3s`、`artistMoreBackoff = 300ms`；仍最多 2 次自动重试（3 次尝试 ×3s + 2×300ms = 9.6s < 10s），仍只走唯一 `RetryRunner`。
  - `ArtistDetailModel.loadMore()` 从点击起算 `failureVisibilityWindow`（默认 `TimeBudget.artistMoreRequest`）：**成功立即收尾；失败在窗口剩余时间内保持 `isLoadingMore`（页尾只显示 spinner），剩余归零且仍失败才置 `moreFailure`**。`ArtistMoreWindow.remaining(elapsed:window:)` 是唯一窗口计算。
  - **403/429/cancelled 仍永不自动重试**（红线）：429 情况下只发一次请求，但失败文案同样须等满 10s 才显示；这是“延迟暴露失败”，不是重试，不要误报为已处理 429。若真的 429 需要在 10s 后恢复，需另立源头/冷却策略，不在本卡范围。
- 防再犯：G36 R15/T34 锚点（`artistMoreRequest = 10`、`artistMoreAttempt = 3`、`failureVisibilityWindow`、`ArtistMoreWindow.remaining`、`sleep(for: remaining)`）；`RetryPoliciesTests.testArtistMorePolicyLeavesGlobalDefaultAtOneRetryAndFitsBudget` 与新增 `testArtistMoreWindowKeepsFailureHiddenForTenSeconds` 钉死 10s 窗口；`RetryAdaptersTests` 保持 3 次尝试 + 429/403 只 1 次。
- 模型行为可测化：`ArtistDetailModel` 与 `DiscoverListPhase` 从 `JZMusicUI` 迁入 `JZDomain`（`JZMusicUI` 只做视图），并给 `ArtistDetailModel` 注入 `sleepForWindow`（默认走真实 clock）。`JZDomainTests/ArtistDetailModelTests.swift` 用注入 sleeper 确定性验证：窗口内瞬态失败保持 `isLoadingMore=true` 且 `moreFailure` 不出现，窗口走完仍失败才置 `moreFailure`；成功立即收尾不等窗口。这样 10s 行为不再只是视图层的口头约定，结构上把“显示更多状态机”放回唯一 Domain 层。
- 检索提示：「显示更多又立刻弹重试」「10 秒内不要显示重试」「429 为什么还转圈」「ArtistMoreWindow 是什么」→ 看本小节；不要把 429 的等待误写成自动重试。

## 追加（2026-12-27 · T40：10s 窗口被老板体验推翻 → 查清酷我限流根因，改节流 + 队列 + 页缓存）

- 现象复发：录屏里林俊杰页点「显示更多」转圈约 10 秒后仍报「刚才没取到，点重试」，陈奕迅页第 2 页同样；重试没有让页面出来，只是把错误推迟了 10 秒。
- 根因（本次定性）：酷我 `artistMusic` 按同一 IP 请求频率限流（旧证据 HTTP 429「超过阈值」；录屏约 10 秒连点 8 页即触发）。T25/T34 一直在「重试次数 / 失败文案时机」上打转，没有处理“连点触发限流”；429 红线不重试，所以 10s 窗口只是隐藏错误。
- 有效解法（**取代** T25/T34 的加档策略与 10s 窗口；旧锚点已在 G36 反转）：
  - 唯一节流闸 `JZCore/RequestPacingGate`（`JZCore/Policies/RequestPacing.swift`）：同端点请求按最小间隔排队（`TimeBudget.kuwoArtistMusicMinInterval = 2s`）；`KuwoDiscoverAdapter.artistSongs` 先 `await artistSongsGate.waitTurn()`，再走唯一 `RetryRunner`。
  - 恢复默认重试策略（`RetryPolicies.policy(attemptBudget: TimeBudget.artistMoreAttempt)`：瞬态最多 1 次重试、backoff 200ms；总预算 20s、单次 6s）；删除 `artistMoreRetries/artistMorePolicy/ArtistMoreWindow` 与模型里的 `failureVisibilityWindow/sleepForWindow` —— 失败立即 `moreFailure`。
  - 歌手歌曲**每一页**按日缓存（`DiscoverRepository.loadArtistSongs`，读写 `artist-<id>-p<n>.json`）；记录诊断 `discover.artistSongs.ok/cache/fail`（含 `AppFailureCode`，真机可区分 429 与超时）。
- 防再犯：G36 R15/T40 正向锚点（`kuwoArtistMusicMinInterval`、`RequestPacingGate`/`waitTurn()`、每页缓存、诊断）+ 反向禁回（`ArtistMoreWindow`、`sleepForWindow`、`artistMoreRetries`）；单测 `RequestPacingTests`、`RetryPoliciesTests`（默认 1 次重试、429/403 只 1 次）、`RetryAdaptersTests`（连点节流 + 429 不重试）、`ArtistDetailModelTests`（失败立即暴露、成功追加、retryMore）、`DiscoverRepositoryTests`（每页缓存）。
- 检索提示：「显示更多又 10 秒才报错」「显示更多连点就失败」→ 看本小节：先查限流与请求节奏，别只加等待/重试次数。

## 追加（2026-12-29 · 下载选档的「前 3 条有成功但未达所选档」兜底）

- 现象：下载选无损时，同平台多条腿（网易 4 条）按完成顺序被 `prefix(3)` 截断，真无损在第 4 条永不被验真，只剩第 1~3 条里的 320k；与 2026-12-26「前 3 全失败」不同，这次前 3 是**成功但低于所选档**。
- 解法：`StreamEngine.resolveParallel` 新增 `requireSatisfying`（仅下载选档链传 true）：前 3 条最佳结果不满足 `QualityPicker.satisfies` 时继续 `verify(rest)` 并 `QualityPicker.best(verified + fallback)`；前 3 条已达所选档仍只验前 3（FR-SRC-007 口径不变）；播放链不传，行为不变。
- 闸/单测：G36 T68 锚点 + 红例；`StreamEngineTests` 3 条（第 4 条真无损 / 已满足仍只验前 3 / 全低档保留最佳低档）。详见 KB-0037 追加节。
