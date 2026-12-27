# T40 根因：歌手页「显示更多」——连点触发酷我限流（429「超过阈值」），10s 窗口只是把错误推迟

- 来源：老板 2026-12-27 11:07 反馈；发布群录屏 12-27 10:54（208s，`om_x100b7c3390c0c8a4b4fec0f250f7b60`，本地 `.tmp-m815/lark/12-27_105424_2526741011.mov.mov`）。
- 基线包：r22（2.5.11 (14) `52782929`）。

## 录屏帧（1 fps 抽取，`.tmp-m815/frames/`）

- 林俊杰页（0:05–0:50）：10s 内从「已显示 20 / 1225」连点到「已显示 157 / 1225」（约 8 页，每页 20 首——接口 `rn=50` 实际只回 20 条，M6 已记录）；再点「显示更多」→ 页尾转圈约 10s（21–31s）→ 32s 出现「已显示 157 / 1225 · 刚才没取到，点重试」；46s 手动重试成功 → 173 / 1225。
- 陈奕迅页（0:51–1:05）：打开到 20 / 3068；点「显示更多」→ 页尾转圈约 10s（52–63s）→ 64s 出现「已显示 20 / 3068 · 刚才没取到，点重试」。
- 结论：转圈 10 秒后仍然失败，**重试没有让页面出来**；正是老板说的“不仅没解决反而把展现错误延长了 10 秒”。

## 旧证据 + 代码（修复前）

- 真机同端点单次只读探测（`evidence/v3-M8-13/device/kuwo-artist-music-429-probe.txt`）：
  `https://wapi.kuwo.cn/api/www/artist/artistMusic?artistid=336&pn=2&rn=50` → **HTTP 429**，响应体
  `{"code":429,...,"msg":"超过阈值","profileId":"site",...,"reqId":"6d807bb0-..."}`。酷我按同一 IP 的请求频率限流。
- 修复前路径：`ArtistDetailModel.loadMore()` → `DiscoverRepository.loadArtistSongs(page)`（p≥2 不缓存）→
  `KuwoDiscoverAdapter.artistSongs` → `DiscoverAdapterRunner.fetch`（`artistMorePolicy`：3s×3 + 300ms×2，共 3 次尝试）；
  `ArtistDetailModel` 再加 `ArtistMoreWindow` 10s 假窗口（失败后 sleep 到满 10s 才 `moreFailure`）。
- 关键事实：**429 由 `RetryPolicies.isRetryable` 硬拒绝、不重试**（老板红线）。所以 429 场景下：
  1 次请求失败 → 模型白等 10s → 才显示失败。10s 窗口对“429 限流”没有任何作用；
  且连点 8 页/10s 正是触发限流的直接原因（客户端没有请求节奏控制）。

## 根因

1. **客户端每点一次「显示更多」就发一次 `artistMusic` 请求，没有节流**；连续快速点击（录屏 8 页/10s）触发酷我按 IP 的频率限制（429「超过阈值」），随后该 IP 的所有翻页请求都失败。
2. 前两轮（T25/T34）的修法都在「尝试次数 / 失败文案出现时机」上打转：429 不重试（红线），重试也在限流窗口内；**10s 恢复窗口只把错误文案推迟 10 秒**——属于症状掩盖（KB-0030），不是根因修复。

## 有效解法（T40，已落码，提交 3841c608）

- **唯一节流闸** `JZCore/RequestPacingGate`（`Sources/JZCore/Policies/RequestPacing.swift`）：同端点请求按最小间隔排队
  （`TimeBudget.kuwoArtistMusicMinInterval = 2s`）；`KuwoDiscoverAdapter.artistSongs` 在发请求前 `await artistSongsGate.waitTurn()`。
  不是重试：429/403/cancelled 仍由 `RetryPolicies.isRetryable` 硬拒绝。
- **恢复默认重试策略**：`RetryPolicies.policy(attemptBudget: TimeBudget.artistMoreAttempt = 6s)`（瞬态最多自动重试 1 次 + 200ms），
  总预算 `TimeBudget.artistMoreRequest = 20s`；删除 `artistMoreRetries/artistMorePolicy/ArtistMoreWindow` 与
  `ArtistDetailModel` 的 `failureVisibilityWindow/sleepForWindow` —— 失败**立即** `moreFailure`。
- **每一页按日缓存**：`DiscoverRepository.loadArtistSongs` 不再只缓存第 1 页（`artist-<id>-p<n>.json`，同日再来零请求）。
- **诊断**：`discover.artistSongs.ok / cache / fail`（带 `AppFailureCode`，429 与超时在真机诊断里可区分）。
- 闸：G36 R15/T40 正向锚点（节流闸、2s 常量、每页缓存、诊断）+ 反向禁止（`ArtistMoreWindow`/`sleepForWindow`/`artistMoreRetries`）。
- 测试：`RequestPacingTests`（间隔/空闲/并发槽位）、`RetryPoliciesTests`（默认 1 次重试、429/403 只 1 次、预算）、
  `RetryAdaptersTests`（连点节流 + 429 不重试）、`ArtistDetailModelTests`（失败立即暴露/成功追加/retryMore）、
  `DiscoverRepositoryTests`（每页缓存）。

## 验证（r24 真机，2026-12-27）

- 本地：Core **1807/0**、适配器 **39/0**、33 闸 + 33 考 66/66（`local/`）；CI verify-fast **#48**（`ci/`）。
- 真机 r24（`ae49521f`，IPA #24，安装 12:46:00，`device/install-r24.log`）：
  - 林俊杰页：`device/r24-t40-01-artist-open.png`（20 / 1225）→ 连续 4 次「显示更多」全部成功：
    `r24-t40-03-after-page2.png`（39 / 1225）、`r24-t40-04-after-page3.png`（59 / 1225）、
    `r24-t40-05-after-page4.png`、`r24-t40-06-after-page5.png`（91 / 1225）；每次点击后 <2.5s 页面即追加完成，
    无 10s 转圈等待、无失败文案（去重后显示 39/59/91 是因为歌手列表本身有重复曲目）。
  - 陈奕迅页：`device/r24-t40-07-eason-open.png`（20 / 3068）→ 显示更多成功：
    `r24-t40-09-eason-after-page2.png`（40 / 3068）；r22 录屏里同一路径是转圈 10s 后失败。
  - 诊断导出 `device/diagnostics-r24.json`：`discover.artistSongs.cache artist=1062 page=1 n=20`；
    `discover.artistSongs.ok artist=1062 page=2 n=20`（04:51:00Z）、`page=3`（04:51:19Z）、`page=4`（04:51:34Z）、
    `page=5`（04:51:40Z）；整个缓冲无 `discover.artistSongs.fail`。

## 验证（r26 等价代码 + r27 最终包，2026-12-27 晚）

- **r26（`9d277a5e`）**：`device/r26c-t40a-*`（自适应脚本 `.tmp-m815/t40_adaptive.py`）——
  林俊杰页 20→**280 / 1225**（`r26c-t40a-p02.png`…`r26c-t40a-p15.png`、`r26c-t40a-mid-05/09/13.png`、
  `r26c-t40a-final.png`；14 页全部成功，无 429 / 无失败 / 无 10s 等待）；录屏 `r26c-t40a-rapid.mp4`、
  逐页时序 `r26c-t40a-step-log.json`（每页 tap 间隔约 3.0–3.4s，页面加载 0.14–0.37s）。
  失败的尝试 `r26c-t40a-fail-p3.png`（固定坐标快速循环未停稳）**不作成功证据**。
  r26 与 r27（`d36fd8bd`）在 T40 路径（`DiscoverRepository` / `ArtistDetailModel` /
  `DiscoverAdapters` / `RequestPacing` / `RetryPolicies` / `Time`）上**无差异**（见 `fix-scope`）。
- **r27 最终包（`d36fd8bd`）**：分轮取证，不把不同轮次的页数、截图、诊断混写成同一次：
  - **r27-t40f（23:16:33–23:17:44）**：脚本尝试删 `artist-1062-p2+` 缓存，`r27-t40f-step-log.json` 的
    `clearedCache: []` 记录该轮**未删除任何缓存**（不据此推断目录状态，也不是“清掉了缓存”）；从发现页进林俊杰 →
    连续 12 页（p2..p13）全部成功：`device/r27-t40f-p02.png`…`r27-t40f-p13.png`；
    `device/r27-t40f-final.png` 显示 **249 / 1225**；逐页时序 `device/r27-t40f-step-log.json`
    （每页 load 0.14–0.51s）；录屏 `device/r27-t40-rapid.mp4`（记录最后一次运行，见 step-log 时间范围）。
    该轮后 App 重启过，**未保留该轮 `discover.artistSongs.ok` 诊断**，不拿后续导出冒充。
  - **`device/r27-gate-00-bottom.png`（23:21:04）**：页面显示 **304 / 1225**，仅作页面累计状态截图；
    `device/r27-gate-step-log.json` 从 23:21:22 起（artist1062Page17 0.327s → 陈奕迅 p1 6.05s），该轮无之后截图，
    不能把 304 归因于这一轮；该轮未导出诊断。
  - **r27-t40diag（2026-12-28 00:08:55–00:09:54 本地 / UTC 12-27 16:08–16:10，手机仍为 r27）**：
    `r27-t40diag-step-log.json` 记录清掉 **16** 个 `artist-1062-p2..p17` 旧缓存，随后 p2..p11 共 10 页全部成功
    （每页 0.18–0.31s）；`device/r27-t40diag-p02.png`…`r27-t40diag-p11.png`、`r27-t40diag-final.png`
    （**211 / 1225**）；导出 `device/diagnostics-r27-t40diag.json`（16:10:10Z，31 条）含
    `discover.artistSongs.ok artist=1062 page=1..11` 共 11 条（16:08:56Z→16:09:48Z），**无 `discover.artistSongs.fail`**
    （另含 15:48 gatepair 两条历史 ok）。`diagnostics-r27-gate.json`（15:26:49Z）是另一轮仅 3 条
    陈奕迅 p1 ok 的诊断，不作为多页或 2s 排队证据。
- **2 秒节流排队的真机计时证据（r27 最终包，`d36fd8bd`）**：
  - 自动化"显示更多"点击受「每页加载后需再滚 1.7–1.8 屏」限制，每页间隔约 2.6–3.4s（不足以让两次点击落进 2s 窗口）；
    改用**同一节流闸的两次真实 `artistMusic` 请求**验证排队：App 重启清内存 model、删掉 陈奕迅(47)/周杰伦(336) 的
    `artist-<id>-p1.json` 当天缓存后，点陈奕迅 → p1 网络请求；0.45s 后点返回，0.55s 后点周杰伦 → p1 网络请求；
  - `device/r27-gatepair3-step-log.json`（attempt 3）：陈奕迅 tap→p1 落盘 **0.369s**；周杰伦 tap 在陈奕迅 tap 后
    **1.445s**（两请求间隔 <2s）；周杰伦 p1 落盘 **0.840s**（对照无排队 ≈0.33–0.37s）；周杰伦落盘距陈奕迅 tap
    **2.285s**（= 2.0s 闸槽位 + ~0.3s 网络）；
  - `device/diagnostics-r27-gatepair.json`（2026-12-27T15:49:03Z 导出）：
    `15:48:44 discover.artistSongs.ok artist=47 page=1 n=20` → `15:48:46 discover.artistSongs.ok artist=336 page=1 n=20`
    （**ok 时间戳正好 2s 间隔**）；无 `fail`。
  - 之前两次尝试（attempt 1/2）周杰伦 p1 没加载（返回点太早/被转场吞掉），未作为证据；attempt 3 成功
    （`device/r27-gatepair3-ok-3.png` 为周杰伦页）。
  - 另有确定性单测：`RequestPacingTests`（间隔/等待剩余/并发槽位/取消传播）、`RetryAdaptersTests`（连点节流 +
    429 不重试）；CI verify-fast #51：gates 66/66、Core **1817/0**、adapters 39/0。
  - 说明：这证明的是「同一端点两次请求真实排队到 2s 间隔」；"显示更多"连点持续加载/无 429/无 10s 等待由
    r26c（14 页→280）、r27-t40f（12 页→249）与 r27-t40diag（清 16 个 p2+ 缓存、p2..p11→211，
    导出诊断 page=1..11 全 ok 无 fail）覆盖；`r27-gate-00-bottom.png` 的 304/1225 仅作页面状态截图、不作轮次归因；
    r27 单击节奏受自动滚动限制，不声称 8 页/10 秒。
