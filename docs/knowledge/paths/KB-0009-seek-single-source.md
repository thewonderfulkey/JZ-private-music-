# KB-0009 · seek 单一真源：UI 不自存版本号；音频落点回传 + reducer `settleSeek`

- **类型**：bug
- **领域**：播放内核 / 进度条 / 歌词 seek
- **关键词**：seek, 拖动进度条, 歌词点行, 进度条回跳, 时间对不上, 音画不同步, seekRevision, settleSeek, displayPosition, 落点, 在途 tick, 连续 seek, 被拒 seek, 手动浏览重置
- **状态**：active
- **首次发现**：2026-12-24（M8-8 / v2.5.5）
- **来源**：`CHANGELOG.md` v2.5.5 / M8-8「根因」；`docs/dev/v3-M8-8-plan.md` §1 V1；`evidence/v3-M8-8/README.md` 第 38–39、50 行
- **关联**：commit `d69986b3`（2.5.5 r4）；闸 G34；Core 落点断言（M8-8 时 1690/0，新增 2 条）；UI `PlayerUITests`（`testProgressSeekResetsManualLyricBrowsing` 等）

## 现象（用户可观察）

- 拖进度条/点歌词 seek 后：进度条与时间/当前歌词对不上；松手后回跳；连点 seek 时旧位置/旧 tick 把进度抢回去；锁屏 seek 与 App 内不同；被拒的 seek 也会把“手动浏览”状态复位；拖动中进度/歌词没有预览或预览后跳动。

## 取证（怎么确认为真）

- `CHANGELOG.md` v2.5.5 根因原文：**两份 seek 版本号（UI/引擎）+ 音频落点不回传 + 旧 tick 可在目标容差内提前结算**；
- 旧实现 `PlayerModel` 自存 `seekRevision`，与引擎版本号两套；音频 `seek` 不返回实际落点；在途 tick 仍按旧比例结算；
- 复验：`evidence/v3-M8-8/README.md` 第 38 行（单一 `PlaybackState.seekRevision`；`AudioPlayerPort.seek` 返回实际落点；`settleSeek(position:)` 写确认位置；在途 tick 一律忽略；`PlayerModel.displayPosition = scrubPreview ?? state.position`；拖动中歌词预览；`ignoreGesture` 收手势竞态）；第 39 行 UI 用例 `PlayerUITests.testLyricsLineSeekAndBackToCurrent` 等通过。

## 根因（为什么）

- 同一件事（“现在应该播到哪”）有两个真值源：UI 的 `seekRevision` 与引擎的版本号；音频端不把实际落点回传；在途 tick 可能落在目标容差内被提前当成“已到位” → 进度回跳/错位。

## 有效解法（现在怎么做）

- **单一版本号** `PlaybackState.seekRevision`（UI 不再自存）；
- `AudioPlayerPort.seek` 返回**实际落点**；
- reducer `settleSeek(position:)` 写确认位置；**在途 tick 一律忽略**；
- `PlayerModel.displayPosition = scrubPreview ?? state.position`（拖动预览 vs 状态位置，单一展示口径）；
- 拖动中歌词预览目标行；松手后保持目标直到音频确认实际落点；锁屏 seek 走同一 `seekRevision`；连续 seek 最新胜；被拒 seek 不复位；手动浏览中拖进度后“回到当前”消失并回到当前；
- `ignoreGesture` 收手势竞态（seek 切回自动跟随时手指还在旧滚动会话的剩余回调不得把 manual 置回 true）。

## 防再犯（闸 / 结构约束）

- G34（M8-8 播放/歌词契约；含红/绿考试）钉住 `settleSeek`/单一版本号/在途 tick/拖动预览/手动浏览复位；
- Core 新增落点断言（M8-8 时 1690/0，新增 2 条）；
- UI `PlayerUITests`：`testLyricsLineSeekAndBackToCurrent`、`testProgressSeekResetsManualLyricBrowsing` 等。

## 检索提示（下次遇到什么先看这张）

- “拖动进度条回跳”“seek 后时间不对”“歌词/进度条/音频三者不同步”“连续点进度条/歌词乱”“锁屏 seek 不一样”“拖动后‘回到当前’状态错”。
- 任何“位置/版本号/状态”的双份保存：先合并成单一真源，再改行为。
