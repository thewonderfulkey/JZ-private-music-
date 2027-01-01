# KB-0060 · 显式「播放」动作在同曲已加载暂停时不恢复播放：QueueStarter.play 只 adoptQueue（T32 口径）→ 新增 playAndStart 补 .command(.play)

- **类型**：bug
- **领域**：播放 / 队列 / 识曲结果动作
- **关键词**：识曲结果, 灵动岛, 播放键, 同曲暂停, adoptQueue, playAndStart, T32, QueueStarter, QueueStarting, 暂停不恢复, 只开播放页, 显式播放
- **状态**：active
- **首次发现**：2027-01-01（T117，老板手动录屏 r47）
- **关联**：`ios-v3/Packages/JZCoreKit/Sources/JZCore/Playback.swift`（QueueStarting）、`ios-v3/Packages/JZCoreKit/Sources/JZDomain/Playback/QueueStarter.swift`、`ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Recognize/RecognizeModel.swift`（playMain）、`ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/QueueStarterShuffleTests.swift`、`evidence/v3-M8-25/device/r47-manual-island-play-paused-t144.png`；T117

## 现象（用户可观察）

- 识曲结果《晴天》与当前播放曲同一首且暂停在 0:04；点灵动岛（或结果卡）的「播放」→ 回到 App 打开播放页，但仍暂停在 0:04 不动（r47 手动录屏 t144）。
- 期望：显式「播放」按钮必须让歌真的响（同曲已加载时从暂停恢复播放）。

## 取证（怎么确认为真）

- r47 手动录屏关键帧：`evidence/v3-M8-25/device/r47-manual-island-play-paused-t144.png`（播放页暂停，进度 0:04）。
- 代码：`QueueStarter.play` 对「同曲且已加载」只发 `.adoptQueue`（T32 列表点行口径：不重新加载/不改播放态）；`RecognizeModel.playMain()` 复用它。
- 单测（T117 新增）：`QueueStarterShuffleTests` 三条——同曲暂停 → `adoptQueue` + `.command(.play)`；同曲在播 → 仅 `adoptQueue`；换曲 → `startQueue`。

## 根因（为什么）

- T32 把「同一首歌再次点行」设计为只换队列不重载（保持播放/暂停原样）。结果页/灵动岛的「播放」按钮是**显式播放动作**，不是列表点行；复用同一路径后暂停态不会被恢复，于是只开了播放页没恢复播放。

## 有效解法

- `QueueStarting` 新增 `playAndStart(from:tapped:origin:)`；`QueueStarter` 实现：先 `play(...)`（保持 T32 的 adoptQueue/换曲口径），成功后若 `snapshot().phase == .paused` 再发 `.command(.play)`。
- `RecognizeModel.playMain()` 改走 `playAndStart`；列表点行仍走 `play`（T32 不变）。
- 单测三条覆盖三种状态。

## 防再犯（闸 / 结构约束）

- 区分「显式播放动作」与「列表点行」：显式播放走 `playAndStart`；T32 的列表点行保持 `play`（`QueueStarterShuffleTests` 断言事件序列）。
- 真机回归清单：结果页/灵动岛「播放」同曲暂停必须恢复播放；列表再点当前曲仍不重新加载。

## 检索提示（下次遇到什么先看这张）

- 「识曲播放不响 / 灵动岛播放只开播放页 / 同曲暂停不恢复 / adoptQueue / playAndStart / T32」→ 先看这张。
- 相关：KB-0059（识曲实时活动边界）、KB-0008（一套引擎）。
