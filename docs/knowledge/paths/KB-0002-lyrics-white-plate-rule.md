# KB-0002 · 歌词白底口径：自动跟随不带白底，只有手动滑动时在屏幕中央固定常显

- **类型**：rule
- **领域**：播放页 / 歌词
- **关键词**：歌词, 白底, 白色背景, 高亮, 手动滑动, 自动跟随, 居中白底, 固定白底, 不跟行, 消失再出现, LyricsHighlightPolicy, showsCenterPlate, lyricCenterPlate, LyricLineRow
- **状态**：active
- **首次发现**：2026-12-25
- **关联**：`717d7b1e`（含 `dd0d5046` 追加）；`JZCore/Policies/LyricsHighlightPolicy.swift`；`JZFeatures/Player/LyricsList.swift`；`JZFeatures/Player/LyricLineRow.swift`；闸 G36 R7；单测 `testOnlyManualLyricBrowsingShowsFixedCenterPlate`；证据 `evidence/v3-M8-11/device/final/45-final-lyrics-auto.png`…`48-final-lyrics-back.png`、`final_lyrics_manual.mp4`、`analysis/lyrics_plate.txt`

## 现象（用户可观察）

- 旧版（本轮前）：白底挂在“最近/居中行”，手动滑动时白底随行切换跳动；自动跟随播放时当前行也常显白底。
- 老板本轮要求：
  1. 一旦开始手动滑动，白色圆角底就**固定在屏幕中间常显**，不跟行、不跳动、不出现“消失后再出现”；
  2. **追加（2026-12-25 22:05）**：不滑动（自动跟随播放）时歌词**不能有任何白色背景**；只有手动滑动时白色区域才出现。

## 取证（怎么确认为真）

- 真机截图：`45/46-final-lyrics-auto2.png`（自动跟随：当前行只是字重/颜色高亮，无白底）；`47-final-lyrics-manual.png`（手动：屏幕中央固定白底 + 时间 + “回到当前”，行内无白底）；`48-final-lyrics-back.png`（回到当前后白底消失、无行内白底）。
- 录屏逐帧：`final_lyrics_manual.mp4` 10fps 抽帧 + `analysis/lyrics_plate.txt`（中央白底采样亮度 79→104 后在 12 帧内恒定，同一 x 的上下位置亮度不变 = 白底不漂移）。
- 单测：`LyricsHighlightPolicy.showsCenterPlate(manual:)`（自动 false / 手动 true）。

## 根因（为什么）

- 这是**口径混淆**：白底的语义是“你正在手动浏览歌词（焦点在这里）”，不是“当前播放行”。把白底挂到行上（`LyricLineRow.isHighlighted`）后，它会跟着 `centeredIndex/focusedIndex/currentLyricIndex` 切换 → 跳动；第一版修复仍在自动跟随时保留行内白底，老板追加“自动无白底”后必须把行内白底整个删掉（不能只改手动分支）。
- 两份“白底来源”（行内 + 中央）就是第二真值源；只留一个策略（手动→中央块；自动→无）。

## 有效解法（现在怎么做）

- 删除 `LyricLineRow` 的 `isHighlighted` 与背景（歌词行本身不带白底；`isCurrent` 只决定字重/逐字染色）。
- `LyricsHighlightPolicy` 只保留单源：`showsCenterPlate(manual: Bool) -> Bool { manual }`（删除 `rowHighlightIndex`）。
- `LyricsList`：`manual == true` 时在 `focusCenterY`（与歌词焦点同一坐标，屏幕中央）画 `lyricCenterPlate`（宽度 `min(viewport - padding, 330)`，高度按当前字号），`allowsHitTesting(false)`、`accessibilityHidden(true)`；`manual == false` 不画任何白底。
- `manual` 状态机保持原口径：拖动/点行进入；回到当前、seek（进度条/行）、切歌、4s 自动回位退出。

## 防再犯（闸 / 结构约束）

- G36 R7（2026-12-25 更新）：
  - `need(LYRICS_LIST, ("LyricsHighlightPolicy.showsCenterPlate(manual: manual)", "lyricCenterPlate", "PlayerLayout.lyricHighlightFillOpacity"))`
  - `forbid(LYRICS_LIST, (rowHighlightIndex, isHighlighted:, isHighlighted=))`
  - `forbid(LYRIC_ROW, (isHighlighted, lyricHighlightFillOpacity))`
  - `need(LYRICS_POLICY, ("enum LyricsHighlightPolicy", "showsCenterPlate(manual: Bool) -> Bool { manual }"))`；`forbid(LYRICS_POLICY, (rowHighlightIndex,))`
  - 考试 4 条红用例：歌词行挂回白色背景 / 自动跟随也显示中央白底 / 中央固定白底丢失 / 策略改成非手动也显示白底。
- 单测 `testOnlyManualLyricBrowsingShowsFixedCenterPlate`（自动 false、手动 true）。
- UI `PlayerUITests`：手动浏览进入/回位/seek 复位用例照常（不在本闸新增断言，避免把视觉动画锁进慢 UI）。

## 检索提示（下次遇到什么先看这张）

- “歌词白底 / 歌词高亮背景 / 歌词白色区域跳来跳去 / 自动播放时也有白底 / 手动滑动白底消失 / 白底跟行”
- 任何要给歌词加“当前行背景/焦点背景”的需求：先确认是自动态还是手动浏览态；白底只属于手动浏览态。
- 修改歌词行/列表时先跑 `testOnlyManualLyricBrowsingShowsFixedCenterPlate` 和 G36 R7。
