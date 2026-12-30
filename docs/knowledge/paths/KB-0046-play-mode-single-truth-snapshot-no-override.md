# KB-0046 · 播放模式双真值：旧快照 mode 覆盖 Settings.playMode → 改成列表循环重启又变随机（T85）

- **类型**：bug
- **领域**：播放 / 设置 / PlaybackReducer / 持久化
- **关键词**：播放模式, 默认随机, 列表循环, 记住模式, 重启变随机, 模式不保存, playMode, PlaybackSnapshot, restore, mode, SettingsStore, FR-PLAY-002
- **状态**：active
- **首次发现**：2026-12-30（老板 12:41 实机反馈）
- **关联**：`ios-v3/Packages/JZCoreKit/Sources/JZCore/PlaybackReducer.swift`、`JZCore/Playback.swift`、`JZDomain/Playback/PlaybackEngine.swift`、`JZDomain/SettingsStore.swift`、`JZDomain/Playback/PlaybackSettingsAdapter.swift`、需求 `docs/requirements/2026-12-30-标签与播放模式反馈.md`

## 现象（用户可观察）

- 打开 App 播放模式是“随机播放”，老板以为默认随机；期望默认列表循环，并记住自己上次切换的模式。
- 本机实测：`Documents/Data/Settings.json` 的 `play_mode` 为 `"shuffle"`（历史点过随机写入）；在播放页点模式按钮切到 `listLoop` 后 force-kill 重启仍为列表循环（设置持久化本身正常）。

## 取证（怎么确认为真）

- 真机：`python tools/dev/device_app_files.py com.jz.musichelper cat Documents/Data/Settings.json` → `playMode:string=shuffle`；点模式按钮（`player.mode`）循环到 `listLoop` 后再次读取 → `listLoop`；`device_kill_app.py` + 重新 `launch` → 仍 `listLoop`。
- 代码事实：`PlaybackEngine.start()` 先 `state.mode = await settings.playbackMode()`，随后 `restore(snapshot)` 里 `state.mode = snapshot.mode` 覆盖之；而 `persistSnapshot` 在无队列时只写设置不写快照（R13 既有语义），导致旧快照 mode 与设置不一致时，重启恢复会被旧快照拉回随机。
- 默认值事实：`SettingsPolicies.defaultPlayMode = "listLoop"`（无历史时默认正确）；单测已有默认/持久化断言。

## 根因（为什么）

- 播放模式有两个持久化副本：`SettingsStore.playMode`（唯一真值）与 `PlaybackSnapshot.mode`；恢复路径用快照副本覆盖了真值。之前“无队列改模式只落设置不落快照”的修复进一步暴露了这个不一致。
- 旧数据遗留的 `shuffle` 被当成“默认”展示，不是默认值写错。

## 无效/错误尝试（避免重走）

- 不要只把默认值改成 listLoop/把随机按钮隐藏——旧快照覆盖/旧设置仍会让重启行为与设置不符。
- 不要为修这一个 bug 在 `PlaybackEngine` 里加“启动后强制 setMode”的定时器/特判；单一真值删掉第二来源即可。
- 不要把模式再存到第三处（UserDefaults/文件）。

## 有效解法（现在怎么做）

- `PlaybackReducer.restore` 删除 `state.mode = snapshot.mode`；模式只由 `PlaybackEngine.start()` 读入的 `SettingsStore.playMode` 决定；快照的 `mode` 保留字段用于兼容旧 JSON，但仅留档。`PlaybackSnapshot` 注释标明“仅留档”。
- 设备：通过播放页模式按钮把 `shuffle` 切回 `listLoop`（用户可见的主动切换），重启验证保持；之后用户再切随机/单曲/心动仍按设置持久化。
- 单测：`PlaybackReducerTests.testRestoreKeepsSettingsModeAndIgnoresLegacySnapshotMode`；`HeartbeatPlaybackTests.testRestoreInHeartbeatActivatesAndNextConsumesPick` 改为设置与快照一致（设置 mode 才是真值）。

## 防再犯（闸 / 结构约束）

- 单一真源：播放模式只存 `SettingsStore.playMode`（`PlaybackSettingsAdapter` 注释/映射已唯一）；恢复路径不再读快照 mode。
- 单测：Reducer 明确 old snapshot shuffle + settings listLoop → state 保持 listLoop；Engine 既有 `testModePersistsWithoutQueue` / `testModePersistsAcrossRestart` 保持。
- 交付/真机证据：`evidence/v3-M8-23/t83-t86/` 记录切回列表循环 + 重启保持的 Settings.json 截图/JSON。

## 检索提示（下次遇到什么先看这张）

- “默认随机/模式重启丢/切了列表循环又变随机/记住播放模式/playMode 不生效/旧快照覆盖设置” → 先看这张。
- 相关：FR-PLAY-002（四模式固定顺序 + 持久化）；KB-0026（设置/播放口径变更）。

## T93 追加（2026-12-30 夜）：列表「随机」被写成播放模式

- 现象：在歌曲列表点「随机」后，打开播放页看到播放模式变成随机；用户要求列表随机只是一次性打乱队列，不应改变播放模式（默认仍是列表循环）。
- 根因：`QueueStarter.shuffleAll` 在 `startQueue(shuffled)` 之前多发了一条 `.command(.setMode(.shuffle))`，把“怎么起播”写进了“播放模式”这个唯一真值源。
- 有效解法：删除该命令，只发 `startQueue`（队列本身已按 seed 打乱）；播放模式仍只由用户在播放页/设置切换。
- 防再犯：单测 `QueueStarterShuffleTests.testShuffleAllOnlyStartsQueueAndNeverChangesPlayMode` 断言只有一条 `startQueue`、没有任何 `setMode`。口径：列表「随机」= 一次性随机队列，播放模式保持当前选择。
