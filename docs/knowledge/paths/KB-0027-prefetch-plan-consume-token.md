# KB-0027 · 播放预取「只规划不消费」→ 播完下一首仍重新取流；shuffle 预取 index+1 不是实际下一首；迟到结果会串歌

- **类型**：bug
- **领域**：播放引擎 / 预取 / 随机顺序 / 音源缓存
- **关键词**：播完下一首要等, 切歌加载, 预缓存, 预取, 下一首, 无缝切换, prefetch, PrefetchState, prefetchReady, prefetchFailed, plannedNext, shuffle, 随机顺序, 预取结果丢弃, 重复 resolve, token, prefetchPlanSeq, wrapSeed, 1...20
- **状态**：active
- **首次发现**：2026-12-26
- **关联**：`docs/dev/v3-M8-13-plan.md` T33；`JZCore/Playback.swift`、`PlaybackReducer.swift`、`PlaybackReducer+Prefetch.swift`、`PlaybackRules.swift`、`Policies/PlaybackPolicies.swift`；`JZDomain/Playback/PlaybackEngine.swift`；测试 `PlaybackReducerTests`、`PlaybackEngineTests`、`BiliPlaybackWiringTests`；闸 G36 R14；旧线 `ios/JZMusicHelper/Services/AudioPlayer.swift`（maybePrefetchNext / plannedNextForAdvance / PlaybackCache.prefetch）

## 现象（用户可观察）

- 一首歌完整播完自动切下一首，仍要等一段时间加载（不像有预缓存）；手动点「下一首」同理。
- 旧版（重构前）在最后 20–30 秒会预取下一首并在切歌时直接用。

## 取证（怎么确认为真）

- 修复前 v3 代码：
  - `PlaybackReducer.tickPrefetch` 在 20–30s 窗口发 `.prefetch(index: state.index + 1)`，`prefetchReady` 只把 audio 存进 `state.prefetch.audio`。
  - `advance`/`start` 永远 `state.prefetch = PrefetchState()` 并发 `.resolve(index: target, …)` —— 已就绪的预取结果从未被读取（全仓 grep `prefetch.audio` 只在 reducer 写入处出现）。
  - shuffle 模式下实际下一首由 `shuffleNext` 从 `shuffleOrder` 取，不是 index+1，预取目标大概率错歌。
  - `prefetchReady/Failed` 只按 index 匹配；换队列/adoptQueue 不递增 generation，旧任务结果可能被新队列同 index 新计划接受（播错歌音频）。
- 旧线：`AudioPlayer.maybePrefetchNext` → `PlaybackCache.prefetch`（整首落盘）+ `plannedNextForAdvance`（预取时确定下一首，推进时用同一首），说明旧能力存在、重构漏迁。
- 用户 2026-12-26 反馈原话：「播完下一首还要等一段时间加载，这也就是说我们没有预缓存的机制……最后 10-20 秒自动缓存下一首歌」。

## 根因（为什么）

- v3 只实现了「预取解析」的一半：计划、解析、事件都在，但推进时没有消费预取结果的分支；预取解析出的直链只进状态、不进 `resolved/load` 链。
- shuffle 的「计划下一首」没有与 `advance` 的随机推进共用同一口径（预取 index+1 vs 推进 shuffleOrder 下一个）。
- 预取异步任务用 index 认领，缺计划 token；队列替换（尤其 T32 的 adoptQueue，generation 不变）后迟到结果会落到新计划上。

## 无效/错误尝试（避免重走）

- 只在推进时先查 `MediaCache`（原 StreamEngine 会查）不等于消费预取：解析/落盘没完成时仍走网络解析，且预取状态仍被丢弃。
- 把预取窗口拉大不改消费逻辑，下一次仍重新 resolve。
- 用 `state.generation` 当预取认领依据不够：adoptQueue 保持 generation（同曲不重载），新队列同 index 仍会撞上旧结果。

## 有效解法（现在怎么做）

- **窗口**：`PlaybackPolicies.prefetchWindowSeconds = 1...20`（最后 20 秒内、含边界；seek 后落入窗口下一 tick 也会触发）。
- **目标**：`plannedPrefetch` 与推进共用口径：repeatAll 用 `PlaybackAdvance.nextIndex`（含回绕）；shuffle 用 `shufflePrefetchPlan` 按当前随机顺序下一首（轮末用 `generation+1` 重洗的确定性首曲，存 `wrapSeed`）；heartbeat 走自身预取、repeatOne 无下一首不预取；单曲队列不预取。
- **计划锁定**：shuffle 推进 `shuffleNextWithPlan`/`applyPlannedShuffle` 优先使用 `state.prefetch.index`（旧版 plannedNext 口径），保证预取与推进同一首。
- **消费**：forward 推进（曲终/手动下一首/自动失败跳歌）若目标 index == 预取 index、phase == .ready 且有 audio → `startWithPrefetchedAudio`：`phase=.loading`、`resolved=audio`、`generation+1`、清 prefetch，effects 只发 `.cancelPrefetch` +（原在播时 `.pause`）+ `.load(audio, 0, generation)` + `.updateNowPlaying` + `.persistSnapshot`，**不再 `.resolve`**；未 ready/失败/目标不一致回退原 resolve。点行/换队列/上一首不消费 forward 预取。
- **token 防串**：`PlaybackState.prefetchPlanSeq` 单调递增；每次建计划把 token 写进 `PrefetchState.token`；`PlaybackEffect.prefetch(index:token:deadline:)` 与 `prefetchReady/Failed(token:index:...)` 带 token；reducer 只接受 token+index+phase==resolving 都匹配的结果。`invalidatePrefetch()` 在 start/restore/adoptQueue/setMode/stop/消费后清计划并递增序号。
- 说明：预取解析走 StreamEngine 时同时异步整首落播放缓存（FR-PLAY-011）；切换直接装载已解析音频，不再发 resolve。AVPlayer 仍需装载音频（非真 gapless）。

## 防再犯（闸 / 结构约束）

- G36 R14：`PlaybackPolicies.prefetchWindowSeconds: ClosedRange<Double> = 1...20`（禁 `20...30` 回退）；`PlaybackReducer+Prefetch.swift` 必须含 `startWithPrefetchedAudio` / `shufflePrefetchPlan` / `tickPrefetch` / `.load(audio`；`PlaybackReducer` 必须含 `case .adoptQueue` 与 token+index+resolving guard；红例覆盖窗口回退、预取不再被消费、token 校验被去掉。
- 单测：`PlaybackReducerTests`（窗口边界、repeatAll 回绕、shuffle 实际下一首+重洗、消费只发 load 不发 resolve、未 ready/失败/目标不符回退、点行/backward 不消费、重复 itemEnded 只消费一次、队列/模式/恢复/停止取消、token 串台丢弃）、`PlaybackEngineTests`（预取后自动续播不再新增 resolve target）、`PlaybackQueueTests`/`BiliPlaybackWiringTests`（预取仍走 seed）。

## 检索提示（下次遇到什么先看这张）

- 「播完一首切下一首要等 / 预取没生效 / 切歌又加载 / 随机下一首预取错 / prefetchReady 不知道怎么用 / 旧版预取能力 / 播放无缝」→ 先看这张。
- 改预取/推进/随机顺序时，必须同时看 `plannedPrefetch`、`shufflePrefetchPlan`、`startWithPrefetchedAudio` 和 token 校验；改 shuffle 种子规则会同时影响预取计划（已有测试钉住）。
