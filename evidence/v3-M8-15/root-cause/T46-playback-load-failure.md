# T46 根因：下一首偶发加载失败——取流成功后没有“装载/播放失败→同曲换源”闭环，离线失败后网恢复也不自动续播

- 来源：老板 2026-12-27 晚追加（第四轮反馈 T46）：播放页点「下一首」仍**偶发加载失败**（之前提过没完全改好），期望**不需要人工重试/刷新**。
- 基线包：r26（`9d277a5e`，2.5.12 (15)）；修复提交：`d36fd8bd`；最终包：r27。

## 现象

- 点「下一首」/切歌偶发停在失败页，用户必须点「重试」或刷新才能继续；离线时失败后网络恢复也不会自动继续同一首（`FailureCopy` 文案写「等网恢复后重试」）。
- 旧线 `ios/JZMusicHelper/Services/AudioPlayer.swift` 在 item 装载/播放失败时会 `rejectSource → switchSourceWithinSong`（同曲最多换 3 条源），离线失败后网恢复自动续播同一首；v3 重写把取流做完当成一定能播，丢了这两条恢复路径。

## 根因（修复前代码事实 + 对照旧线）

1. **取流成功 ≠ 能播**：`PlaybackEngine.perform(.load)` 捕获 `audio.load` 抛错后直接 `.resolveFailed(generation, failure)`；`PlaybackReducer.fail()` 对 `.userTap`（`.command(.next)` 也标成 `.userTap`）直接 `.failed` 停住，只能人工点「重试」。
2. **`SourceBlacklist` 是死数据**：只被 `begin/reset`，生产代码没有任何 `add/contains/exhausted` 调用；`StreamEngine` 不看黑名单；`ResolvedAudio` 没有坏源排除入口。
3. **预取直载路径（T33）继承同一缺口**：预取 URL 过期/装载失败直接失败，不回退重新取流；且 `.prefetchFailed` 不检查 `RetryPolicies.isRetryable`，连 `.noSource`/403/429 也会立刻再预取一次（与红线不一致）。
4. **离线恢复没迁入（FR-SRC-008）**：`NetworkStatusPort` 只有 `isOffline()`，没有变化事件；`failed(.offline)` 后网恢复不会自动重试同一首。
5. 次要同源：`perform(.load)` 未做 generation 守卫，旧代 load 迟到可能污染新歌。

## 有效解法（已落码 `d36fd8bd`）

- **装载失败 → 同曲换源闭环（FR-SRC-007）**：`PlaybackReducer.loadFailed` 收到 `.resolveFailed` 且已 `resolved`（说明失败发生在装载/播放阶段，含预取直载）时：把失败 URL 记入当前曲 `SourceBlacklist`；**403/429/offline/cancelled 不换源**；未到 `maxSameSongSwitches=3` 时清 `resolved`、回 `.resolving`、递增 generation、同 index 重新 resolve（**同曲不换歌、不显示失败页**）；到上限才按既有口径停失败页。不改 `.command(.next)` 的 `startIntent=.userTap` 口径（FR-PLAY-006：用户点的歌不自动跳）。
- **坏源唯一真源**：`StreamRejecting.setRejectedURLs(_:for:)`；`PlaybackEngine.beginResolve` 把 reducer 的 `state.blacklist.rejectedURLs(for:)` 交给 `StreamEngine`，`StreamEngine.gatherCandidates` 统一过滤后再验真；空集合清空。不再有第二套黑名单。
- **预取直载失败回退**：预取 `startWithPrefetchedAudio` 后同样处于 `.loading + resolved`，失败走同一个 `loadFailed` → 拉黑旧 URL → 重新取流；`.prefetchFailed` 只重试 `RetryPolicies.isRetryable` 的瞬态失败，`.noSource`/403/429/cancelled 立即失败。
- **离线失败网恢复自动续播（FR-SRC-008）**：新增 `NetworkReachabilityObserving.offlineChanges()`；`NetworkStatusLive` 用 `NWPathMonitor` 状态变化广播（订阅先拿当前状态）；`PlaybackEngine.start()` 订阅，当状态从离线转在线且当前 `.failed(.offline)` 时自动发 `.command(.play)`（走唯一 retry 口径），诊断 `playback.retry-on-network track=…`。
- **代次守卫**：`.load` effect 执行前后校验 `generation == state.generation`。
- **诊断**：`playback.resolve.start/ok/fail`、`playback.load.start/fail`、`playback.audio-failed`、`playback.failure offline track=… badSources=0 generation=…`、`playback.retry-on-network track=…`、`stream.exclude-sources`、`stream.offline`。不记录完整签名 URL，只记曲目 key / backend / origin / 原因码 / 坏源数量。

## 验证

- 单测（Core **1817/0**，CI verify-fast #51）：`PlaybackReducerTests`（装载失败自动重新 resolve、同曲不换歌、黑名单计数、offline/403/429 不换源、预取失败只重试瞬态、3 条源耗尽后停）、`PlaybackEngineTests`（真实引擎第一条源 load 失败→推黑名单→第二条源恢复播放、3 条源耗尽、预取直载失败回退 fresh resolve、离线失败网恢复自动重试同一首）、`StreamEngineTests`（URL 被排除后不再嗅探/返回 noSource）。
- 闸：G06 PASS（本地 verify）；`verify-fast #51`（head `d36fd8bd`）success：gates 66/66、logic 1817/0、adapters 39/0。
- **真机 r27（d36fd8bd，2.5.12 (15)，2026-12-27 22:49:52 安装）**：
  - 受控离线（控制中心开飞行模式，App 不杀进程）→ 点未缓存歌曲《红模仿》（周杰伦，`kuwo_138807`）→ 页面显示「网络不可用，等网恢复后重试」+「重试」按钮，0:00 / -3:05，**停在原曲不自动跳歌**（`device/r27-t46-28-offline-fail.png`、`r27-t46-29-offline-still.png`）。
  - 关飞行模式 → 不点任何按钮，约 18 秒后（网络恢复瞬间）自动重新取流并起播同一首《红模仿》，FLAC 929 kbps / 无损 / 酷我（`device/r27-t46-32-after-net-34.png` 0:01、`r27-t46-33-after-net-64.png` 0:04；录屏/截图见 device README）。
  - 诊断导出 `device/diagnostics-r27-t46.json`（2026-12-27T15:06:31Z，17 条）：
    - `15:05:37 playback.resolve.start track=kuwo_138807 index=46 intent=userTap excluding=0`
    - `15:05:37 stream.offline kuwo_138807`
    - `15:05:37 playback.resolve.fail track=kuwo_138807 generation=2 reason=offline`
    - `15:05:37 playback.failure offline track=kuwo_138807 badSources=0 generation=2`
    - `15:05:55 playback.retry-on-network track=kuwo_138807`（不点重试，自动）
    - `15:05:55 playback.resolve.start track=kuwo_138807 index=46 intent=userTap excluding=0`
    - `15:05:58 stream.resolved target=kuwo_138807 stage=platform backend=kuwo.xinghai source=kuwo_138807 sourceDuration=185 kbps=929 container=flac bytes=21487819`
    - `15:05:58 playback.resolve.ok track=kuwo_138807 generation=3 backend=kuwo.xinghai origin=network`
    - `15:05:58 playback.load.start … origin=network backend=kuwo.xinghai` → `15:05:59 audio.owner:acquire:music`
- 说明：AVPlayer 装载/播放失败的瞬间无法稳定人工制造，该路径由 7 条确定性单测（见上）+ 新增诊断字段覆盖；真机验证的是离线失败→网恢复自动续播（FR-SRC-008）与失败态不自动跳歌。

## 残余 / 边界

- `resolve` 阶段 `.noSource` 仍按 FR-PLAY-006 停在失败页（本次不覆盖）；若再遇到「偶发加载失败」，先导出诊断看是 `playback.resolve.fail`（取流失败）还是 `playback.failure … badSources=…`（装载失败换源耗尽），本修覆盖的是后者 + 预取直载失败 + 离线恢复。
- 离线场景中 App 若被系统终止（进程重启），内存里的失败态会丢失，无法自动续播——需重新点歌（不属于本次自动化单测范围，真机验证时保持 App 进程存活）。
- 403/429/cancelled 永不自动换源/重试（红线未动）。
