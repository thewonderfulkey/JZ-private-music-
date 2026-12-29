# KB-0038 · 下载 Tab 只展示「真正开始下载/完成/失败」：未开始下载（等确认/排队/解析）不展示、不计角标

- **类型**：rule
- **领域**：下载页 / 展示口径 / 角标 / 空态
- **关键词**：下载tab 进行中, 还没下载就出现, 只有标准 还要下载吗, awaitingConfirmation, queued, resolving, DownloadGroup, DownloadListQuery, activeCount, hasListed, 空态 没有匹配的歌, 角标 1
- **状态**：active
- **首次发现**：2026-12-29
- **关联**：`JZCore/Download.swift`（`DownloadGroup.group(for:)`）、`JZCore/DownloadQueries.swift`、`JZFeatures/Download/DownloadModel.swift`、`JZFeatures/Download/DownloadsScreen.swift`；单测 `DownloadReducerTests` 内 `DownloadQueriesTests`；闸 G36 T69；FR-DL-002/004/008/009/014

## 现象（用户可观察）

- 老板 2026-12-29 录屏：播放页点下载 → 弹窗「只有标准，还要下载吗？」还没点「继续下载」→ 收藏页 → 下载 Tab「进行中」已出现《别离开》，底栏下载角标显示 1。
- 老板要求：还没真正下载时不要在下载 Tab 展现，只有开始下载过程或下载完成才展现。

## 取证（怎么确认为真）

- 录屏代表帧 `.tmp-m821/frames/f_006_195.jpg`（下载 Tab 进行中《别离开》+ 提示「只有标准，还要下载吗？」）；此时 `DownloadItem.status == .awaitingConfirmation`。
- 修复前代码：`DownloadGroup.group(for:)` 把 `queued/resolving/awaitingConfirmation/downloading/verifying` 全部映射 `.active`；`DownloadModel.activeCount` 用 `status.isActive`（含 queued/resolving/awaitingConfirmation）；`DownloadsScreen` 空态用 `model.items.isEmpty`。
- `DownloadStatus.isActive` 还被状态机用于取消（`cancelRequested` 守卫允许 active）、重启对账（`appRelaunched`：active 且非 queued → failed）、`retry` 判断、`pump()` 计数 —— 不能把它改成「仅 downloading/verifying」。
- 历史查重：KB-0010 只讲 SongRow；`docs/requirements/FR-TRACE` 记「`DownloadModel.activeCount` 改 `status.isActive`（与进行中分组同口径）」，当时把「active」当「进行中」；无旧卡。归类：**新问题（口径混淆）**。

## 根因（为什么）

- 展示口径借用了状态机的 `isActive`，但「状态机活跃（还能取消/还要对账）」≠「用户能看到的下载中」：等确认/排队/解析都还没有传输字节。
- 展示分组、底栏角标、空态三处各自取数（`group(for:)`、`status.isActive`、`items.isEmpty`），没有统一到同一个查询。

## 有效解法（现在怎么做）

- `DownloadGroup.group(for:)` 收紧展示口径：`downloading/verifying` → `.active`；`completed` → `.completed`；`failed` → `.failed`（保留失败可重试）；`queued/resolving/awaitingConfirmation/cancelled` → `nil`（不展示）。
- `DownloadListQuery` 唯一纯查询：`listed(_:)`（`group != nil`）、`hasListed(_:)`、`activeCount(_:)`（`group == .active` 计数）；`sortedAll` 走 `listed`。
- `DownloadModel.activeCount` → `DownloadListQuery.activeCount(items)`；新增 `hasListedItems` → `DownloadListQuery.hasListed(items)`；`DownloadsScreen` 空态改 `if !model.hasListedItems`（只有未开始记录时走空态，不显示「没有匹配的歌 / 换个关键词再试」）。
- 不变：`DownloadStatus.isActive` 的状态机语义；下载面板的 `pendingID`/确认/取消流程；失败行仍可左滑重试；已完成/失败分组与排序不变。

## 防再犯（闸 / 结构约束）

- G36 T69 锚点：`Download.swift` 必须 `case .downloading, .verifying: return .active` 且 `case .queued, .resolving, .awaitingConfirmation, .cancelled: return nil`；`DownloadQueries` 必须有 `listed/hasListed/activeCount`；`DownloadModel` 必须用 `DownloadListQuery.activeCount(items)` 与 `hasListedItems`，禁止 `items.filter { $0.status.isActive }.count`；`DownloadsScreen` 必须 `if !model.hasListedItems`，禁止 `if model.items.isEmpty`；考试红例 3 条。
- 单测（`DownloadReducerTests` 内 `DownloadQueriesTests`）：`testOnlyStartedOrFinishedDownloadsAreListed`、`testOnlyUnstartedDownloadsHaveNoListedItems`、`testIsActiveStillCoversPreStartStatesForStateMachine`。
- 规则：下载页展示只看 `DownloadGroup.group(for:)`，角标/空态只经 `DownloadListQuery`；不要用 `DownloadStatus.isActive` 做展示判断。

## 无效/错误尝试（避免重走）

- 直接把 `DownloadStatus.isActive` 改成只含 downloading/verifying：会破坏取消/重启对账/重试守卫（排队中的记录无法取消、重启后不标 interrupted）。
- 在 `DownloadsScreen` 里按 `item.status != .awaitingConfirmation` 单独过滤：第二套口径，失败/取消/其它状态又会漏。

## 检索提示（下次遇到什么先看这张）

- 「下载 Tab 怎么多了一首没真正下载的 / 角标显示 1 但列表没有 / 空库却显示没有匹配的歌 / 等确认的歌去哪了」→ 先看这张与 `DownloadGroup.group(for:)`。
- 想在下载页加新状态展示：先改 `DownloadGroup.group(for:)` 唯一口径 + `DownloadListQuery` + 单测 + G36 锚点。
